# frozen_string_literal: true

# name: discourse-landing-pages
# about: Hosts marketing/landing pages at /lp/<slug>, editable from the admin UI. Logs every visit and every "request a call" lead (with all arrival URL params) to Postgres.
# version: 0.4.0
# authors: you

enabled_site_setting :landing_pages_enabled

register_asset "stylesheets/landing-pages.scss"

# Admin editor under /admin/plugins (label from client locale: js.landing_pages.title)
add_admin_route "landing_pages.title", "landing-pages"

after_initialize do
  require "json"
  require "base64"
  require "securerandom"

  require_relative "lib/landing_pages/default_templates"
  require_relative "lib/landing_pages/renderer"
  require_relative "lib/landing_pages/store"
  require_relative "app/models/landing_pages/page"

  # ---------------------------------------------------------------------------
  # Module / Engine
  # ---------------------------------------------------------------------------

  module ::LandingPages
    PLUGIN_NAME = "discourse-landing-pages"
    MOUNT_AT = "/lp"
    MAX_PARAMS_BYTES = 8_192
    MAX_PHONE_LEN = 64

    # 0.4.0 no-JS lead form (POST /lp/:slug/form): accepted fields → max length. Stored in landing_page_leads.fields (jsonb).
    FORM_FIELDS = {
      "name" => 120, "email" => 200, "company" => 160, "role" => 120, "phone" => 64,
      "best_time" => 80, "message" => 4_000,
    }.freeze
    FORM_STATES = %w[sent invalid error].freeze
    FORM_MIN_SECONDS = 3      # faster than this after the page view = a bot
    FORM_PER_IP_HOUR = 6      # submissions per IP per hour
    EMAIL_RE = /\A[^@\s<>"]+@[^@\s<>"]+\.[a-z]{2,}\z/i

    def self.ensure_fields_column!
      return @fields_column if defined?(@fields_column) && @fields_column
      DB.exec("ALTER TABLE landing_page_leads ADD COLUMN IF NOT EXISTS fields jsonb NOT NULL DEFAULT '{}'::jsonb")
      @fields_column = true
    rescue => e
      Rails.logger.warn("[#{PLUGIN_NAME}] fields column: #{e.class}: #{e.message}")
      false
    end

    def self.gen_token
      SecureRandom.urlsafe_base64(18) # 24 chars, fits string(32)
    end

    # Keep only the last 4 digits: "+1 (555) 123-4567" => "••• ••• 4567"
    def self.mask_phone(str)
      digits = str.to_s.gsub(/\D/, "")
      return nil if digits.length < 4
      "••• ••• #{digits[-4, 4]}"
    end
  end

  class ::LandingPages::Engine < ::Rails::Engine
    engine_name "landing_pages"
    isolate_namespace LandingPages
  end

  # ---------------------------------------------------------------------------
  # Controller
  # Inherits ActionController::Base (NOT ApplicationController) so the Discourse
  # auth / CSP / Ember pipeline is bypassed and we can serve raw HTML.
  # Same pattern as discourse-content-redirector and discourse-esp-webhooks.
  # ---------------------------------------------------------------------------

  class ::LandingPages::PagesController < ::ActionController::Base
    protect_from_forgery with: :null_session

    # -- GET /lp/:slug -------------------------------------------------------
    def show
      return not_found unless SiteSetting.landing_pages_enabled

      slug = params[:slug].to_s
      page = ::LandingPages::Store.find(slug)
      return not_found unless page

      # Admins can preview a disabled page with ?lp_preview=1 (not logged).
      preview = params[:lp_preview].to_s == "1" && admin?
      return not_found unless page.enabled || preview

      arrival = request.query_parameters || {}
      visit_token = ::LandingPages.gen_token

      # The redirect back from POST /lp/:slug/form (?lp_form=sent|invalid|…) is not a new visit.
      unless preview || arrival["lp_form"].present?
        begin
          DB.exec(<<~SQL, bind_visit(slug, visit_token, arrival))
            INSERT INTO landing_page_visits
              (visit_token, page_slug, landing_url, query_string, url_params,
               referrer, user_agent, ip, is_crawler, discourse_user_id, created_at)
            VALUES
              (:visit_token, :page_slug, :landing_url, :query_string, CAST(:url_params AS jsonb),
               :referrer, :user_agent, :ip, :is_crawler, :discourse_user_id, NOW())
          SQL
        rescue => e
          Rails.logger.warn("[#{::LandingPages::PLUGIN_NAME}] visit insert failed: #{e.class}: #{e.message}")
        end
      end

      phone_param = ::LandingPages::Store.phone_param_for(page)
      phone_value = arrival[phone_param].to_s

      ctx = {
        form_state: ::LandingPages::FORM_STATES.include?(arrival["lp_form"].to_s) ? arrival["lp_form"].to_s : "",
        base_url: request.base_url,
        slug: slug,
        visit_token: visit_token,
        params_json: JSON.generate(arrival),
        arrival: arrival,
        phone_present: phone_value.present?,
        phone_hint: phone_value.present? ? ::LandingPages.mask_phone(phone_value) : nil,
        preview: preview,
      }

      html = ::LandingPages::Renderer.document(page, ctx)
      return not_found if html.blank?

      no_store!
      response.headers["X-Robots-Tag"] = page.robots.to_s.include?("noindex") ? "noindex, nofollow" : "all"
      response.headers["Content-Type"] = "text/html; charset=utf-8"
      render html: html.html_safe
    rescue => e
      Rails.logger.warn("[#{::LandingPages::PLUGIN_NAME}] show error: #{e.class}: #{e.message}")
      render(plain: "error", status: 500)
    end

    # -- POST /lp/:slug/form (0.4.0) ---------------------------------------
    # Plain HTML form, no JavaScript (the forum's CSP blocks inline scripts on these pages, so the lpStart() flow below
    # never runs). Stores name / email / company / phone / best_time / message (FORM_FIELDS) + the picked interest,
    # copies the arrival data (UTMs, email_id, referrer) from the visit row, then 303-redirects to
    # /lp/:slug?lp_form=sent|invalid|error#lp-form; the page shows the matching message via {{form_state}}.
    # Spam: honeypot field "website" (silently dropped), < FORM_MIN_SECONDS after the page view, FORM_PER_IP_HOUR per IP.
    def submit_form
      return not_found unless SiteSetting.landing_pages_enabled

      slug = params[:slug].to_s
      page = ::LandingPages::Store.find(slug)
      return not_found unless page&.enabled

      back = ->(state) { redirect_to("/lp/#{slug}?lp_form=#{state}#lp-form", status: 303) }

      fields = {}
      ::LandingPages::FORM_FIELDS.each do |key, max|
        val = params[key].to_s.gsub(/\r\n?/, "\n").strip[0, max]
        fields[key] = val if val.present?
      end
      return back.call("invalid") if fields["name"].blank? || !fields["email"].to_s.match?(::LandingPages::EMAIL_RE)

      return back.call("sent") if params[:website].present? # honeypot: bots get the normal "thanks"

      visit_token = params[:visit_token].to_s[/\A[A-Za-z0-9_-]{8,32}\z/]
      visit =
        if visit_token
          DB.query(<<~SQL, visit_token: visit_token, slug: slug).first
            SELECT id, url_params::text AS url_params, query_string, landing_url, referrer,
                   EXTRACT(EPOCH FROM (NOW() - created_at)) AS age_s
            FROM landing_page_visits WHERE visit_token = :visit_token AND page_slug = :slug
          SQL
        end
      return back.call("sent") if visit && visit.age_s.to_f < ::LandingPages::FORM_MIN_SECONDS

      begin
        RateLimiter.new(nil, "lp-form-#{request.remote_ip}", ::LandingPages::FORM_PER_IP_HOUR, 1.hour).performed!
      rescue RateLimiter::LimitExceeded
        return back.call("error")
      end

      return back.call("error") unless ::LandingPages.ensure_fields_column!

      interests = ::LandingPages::Store.sanitize_interests(page, params[:interest]).join(",")
      DB.exec(<<~SQL,
        INSERT INTO landing_page_leads
          (lead_token, visit_token, visit_id, page_slug, status, phone, interests, time_on_page_ms,
           url_params, query_string, landing_url, referrer, user_agent, ip, discourse_user_id, fields, created_at, updated_at)
        VALUES
          (:lead_token, :visit_token, :visit_id, :page_slug, 'form', :phone, :interests, :time_ms,
           CAST(:url_params AS jsonb), :query_string, :landing_url, :referrer, :user_agent, :ip, :uid,
           CAST(:fields AS jsonb), NOW(), NOW())
      SQL
        lead_token: ::LandingPages.gen_token, visit_token: visit_token, visit_id: visit&.id, page_slug: slug,
        phone: fields["phone"], interests: interests, time_ms: visit ? (visit.age_s.to_f * 1000).round : nil,
        url_params: visit&.url_params.presence || "{}", query_string: visit&.query_string.to_s,
        landing_url: visit&.landing_url.to_s, referrer: (visit&.referrer.presence || request.referer).to_s,
        user_agent: request.user_agent.to_s, ip: request.remote_ip.to_s, uid: lookup_user_id,
        fields: JSON.generate(fields))
      no_store!
      back.call("sent")
    rescue => e
      Rails.logger.warn("[#{::LandingPages::PLUGIN_NAME}] submit_form error: #{e.class}: #{e.message}")
      redirect_to("/lp/#{params[:slug].to_s[/\A[a-z0-9-]{1,64}\z/]}?lp_form=error#lp-form", status: 303)
    end

    # -- POST /lp/:slug/lead ----------------------------------------------
    # Logs the "I'd like a call" click. Always creates a row, even if the
    # visitor never comes back to pick interests.
    def create_lead
      return render(json: { ok: false }, status: 404) unless SiteSetting.landing_pages_enabled

      slug = params[:slug].to_s
      page = ::LandingPages::Store.find(slug)
      return render(json: { ok: false }, status: 404) unless page

      lead_token  = ::LandingPages.gen_token
      visit_token = params[:visit_token].to_s.presence
      phone_key   = ::LandingPages::Store.phone_param_for(page)
      time_ms     = params[:time_on_page_ms].to_s[/\A\d{1,9}\z/] ? params[:time_on_page_ms].to_i : nil

      row = nil

      # Preferred path: copy the authoritative arrival data straight from the
      # matching visit row.
      if visit_token
        begin
          row =
            DB.query(<<~SQL, lead_token: lead_token, visit_token: visit_token, page_slug: slug, phone_key: phone_key, time_ms: time_ms).first
              INSERT INTO landing_page_leads
                (lead_token, visit_token, visit_id, page_slug, status, phone,
                 time_on_page_ms, url_params, query_string, landing_url, referrer,
                 user_agent, ip, discourse_user_id, created_at, updated_at)
              SELECT
                :lead_token, v.visit_token, v.id, :page_slug, 'requested',
                LEFT(v.url_params ->> :phone_key, #{::LandingPages::MAX_PHONE_LEN}),
                :time_ms, v.url_params, v.query_string, v.landing_url, v.referrer,
                v.user_agent, v.ip, v.discourse_user_id, NOW(), NOW()
              FROM landing_page_visits v
              WHERE v.visit_token = :visit_token
              RETURNING id, phone
            SQL
        rescue => e
          Rails.logger.warn("[#{::LandingPages::PLUGIN_NAME}] lead insert (from visit) failed: #{e.class}: #{e.message}")
        end
      end

      # Fallback: no matching visit row — rebuild from the body + request.
      if row.nil?
        arrival = parse_params_blob(params[:params])
        phone   = arrival[phone_key].to_s[0, ::LandingPages::MAX_PHONE_LEN].presence
        begin
          row =
            DB.query(<<~SQL, lead_token: lead_token, visit_token: visit_token, page_slug: slug, phone: phone, time_ms: time_ms, url_params: JSON.generate(arrival), query_string: request.query_string.to_s, landing_url: request.original_url.to_s, referrer: request.referer.to_s, user_agent: request.user_agent.to_s, ip: request.remote_ip.to_s, uid: lookup_user_id).first
              INSERT INTO landing_page_leads
                (lead_token, visit_token, page_slug, status, phone, time_on_page_ms,
                 url_params, query_string, landing_url, referrer, user_agent, ip,
                 discourse_user_id, created_at, updated_at)
              VALUES
                (:lead_token, :visit_token, :page_slug, 'requested', :phone, :time_ms,
                 CAST(:url_params AS jsonb), :query_string, :landing_url, :referrer,
                 :user_agent, :ip, :uid, NOW(), NOW())
              RETURNING id, phone
            SQL
        rescue => e
          Rails.logger.warn("[#{::LandingPages::PLUGIN_NAME}] lead insert (fallback) failed: #{e.class}: #{e.message}")
        end
      end

      no_store!
      phone_on_file = row&.phone.present?
      render json: {
        ok: true,
        lead_token: lead_token,
        phone_on_file: phone_on_file,
        phone_hint: phone_on_file ? ::LandingPages.mask_phone(row.phone) : nil,
      }
    rescue => e
      Rails.logger.warn("[#{::LandingPages::PLUGIN_NAME}] create_lead error: #{e.class}: #{e.message}")
      render(json: { ok: false }, status: 500)
    end

    # -- POST /lp/:slug/lead/:token/interests -----------------------------
    def update_interests
      return render(json: { ok: false }, status: 404) unless SiteSetting.landing_pages_enabled

      slug  = params[:slug].to_s
      token = params[:token].to_s
      page  = ::LandingPages::Store.find(slug)
      return render(json: { ok: false }, status: 404) unless page

      interests = ::LandingPages::Store.sanitize_interests(page, params[:interests]).join(",")
      phone     = params[:phone].to_s.strip[0, ::LandingPages::MAX_PHONE_LEN]

      begin
        DB.exec(<<~SQL, token: token, slug: slug, interests: interests, phone: phone)
          UPDATE landing_page_leads
          SET interests    = :interests,
              status       = 'interests_submitted',
              interests_at = NOW(),
              updated_at   = NOW(),
              phone        = COALESCE(NULLIF(:phone, ''), phone)
          WHERE lead_token = :token AND page_slug = :slug
        SQL
      rescue => e
        Rails.logger.warn("[#{::LandingPages::PLUGIN_NAME}] update_interests failed: #{e.class}: #{e.message}")
      end

      no_store!
      render json: { ok: true }
    rescue => e
      Rails.logger.warn("[#{::LandingPages::PLUGIN_NAME}] update_interests error: #{e.class}: #{e.message}")
      render(json: { ok: false }, status: 500)
    end

    # -- GET /lp/_admin/leads.json | /lp/_admin/visits.json ---------------
    def admin_leads
      return not_found unless admin?
      render json: { leads: dump("landing_page_leads") }
    end

    def admin_visits
      return not_found unless admin?
      render json: { visits: dump("landing_page_visits") }
    end

    # -- OPTIONS (CORS / preflight safety) -------------------------------
    def options
      response.status = 204
      self.response_body = ""
    end

    private

    def not_found
      render(plain: "not found", status: 404)
    end

    def no_store!
      response.headers["Cache-Control"] = "no-store, no-cache, must-revalidate, max-age=0"
      response.headers["Pragma"] = "no-cache"
      response.headers["Expires"] = "0"
    end

    def lookup_user
      return @lp_user if defined?(@lp_user)
      @lp_user =
        begin
          ::CurrentUser.lookup_from_env(request.env)
        rescue StandardError
          nil
        end
    end

    def lookup_user_id
      lookup_user&.id
    end

    def admin?
      !!lookup_user&.admin?
    end

    def parse_params_blob(blob)
      raw = blob.to_s
      return {} if raw.empty? || raw.bytesize > ::LandingPages::MAX_PARAMS_BYTES
      parsed = JSON.parse(raw)
      parsed.is_a?(Hash) ? parsed : {}
    rescue StandardError
      {}
    end

    def bind_visit(slug, visit_token, arrival)
      {
        visit_token: visit_token,
        page_slug: slug,
        landing_url: request.original_url.to_s,
        query_string: request.query_string.to_s,
        url_params: JSON.generate(arrival),
        referrer: request.referer.to_s,
        user_agent: request.user_agent.to_s,
        ip: request.remote_ip.to_s,
        is_crawler: crawler?,
        discourse_user_id: lookup_user_id,
      }
    end

    def crawler?
      ::CrawlerDetection.crawler?(request.user_agent)
    rescue StandardError
      false
    end

    def dump(table)
      rows = DB.query_hash("SELECT * FROM #{table} ORDER BY id DESC LIMIT 500")
      rows.each do |r|
        %w[url_params fields].each do |k|
          next unless r.key?(k) && r[k].is_a?(String)
          r[k] = (JSON.parse(r[k]) rescue r[k])
        end
      end
      rows
    end
  end

  # ---------------------------------------------------------------------------
  # Routes
  # ---------------------------------------------------------------------------

  ::LandingPages::Engine.routes.draw do
    get     "/_admin/leads.json"  => "pages#admin_leads"
    get     "/_admin/visits.json" => "pages#admin_visits"

    post    "/:slug/lead/:token/interests" => "pages#update_interests", constraints: { slug: /[a-z0-9-]+/ }
    options "/:slug/lead/:token/interests" => "pages#options"

    post    "/:slug/form" => "pages#submit_form", constraints: { slug: /[a-z0-9-]+/ }

    post    "/:slug/lead" => "pages#create_lead", constraints: { slug: /[a-z0-9-]+/ }
    options "/:slug/lead" => "pages#options"

    get     "/:slug" => "pages#show", constraints: { slug: /[a-z0-9-]+/ }
  end

  Discourse::Application.routes.append do
    mount ::LandingPages::Engine, at: "/lp"
  end

  # ---------------------------------------------------------------------------
  # Admin editor (/admin/plugins/landing-pages) — same pattern as
  # discourse-digest-campaigns / discourse-esp-webhooks.
  # ---------------------------------------------------------------------------

  Discourse::Application.routes.append do
    get "/admin/plugins/landing-pages" => "admin/plugins#index", constraints: StaffConstraint.new

    namespace :admin do
      get    "/landing-pages.json"           => "landing_pages#index"
      post   "/landing-pages.json"           => "landing_pages#create"
      get    "/landing-pages/:id.json"       => "landing_pages#show"
      put    "/landing-pages/:id.json"       => "landing_pages#update"
      delete "/landing-pages/:id.json"       => "landing_pages#destroy"
      post   "/landing-pages/:id/reset.json" => "landing_pages#reset"
    end
  end

  require_relative "app/controllers/admin/landing_pages_controller"

  # Seed built-in templates (only creates missing rows — never overwrites edits).
  ::LandingPages::Page.seed!
end
