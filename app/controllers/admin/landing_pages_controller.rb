# frozen_string_literal: true

module Admin
  # CRUD for landing pages (/admin/plugins/landing-pages). Admin-only — the
  # html_body is raw HTML/CSS served on the forum's own origin.
  class LandingPagesController < Admin::AdminController
    requires_plugin ::LandingPages::PLUGIN_NAME

    before_action :ensure_admin_only

    def index
      visit_counts = grouped_counts("landing_page_visits")
      lead_counts  = grouped_counts("landing_page_leads")

      pages =
        ::LandingPages::Page.order(:slug).map do |p|
          page_json(p, include_body: false).merge(
            visits: visit_counts[p.slug].to_i,
            leads: lead_counts[p.slug].to_i,
            url: "#{Discourse.base_url}/lp/#{p.slug}",
          )
        end

      render_json_dump(
        pages: pages,
        base_url: Discourse.base_url,
        placeholders: %w[interests_cards interests_checkboxes phone_line visit_token title],
      )
    end

    def show
      render_json_dump(page: page_json(find_page, include_body: true))
    end

    def create
      page =
        ::LandingPages::Page.new(
          slug: params[:slug].to_s.strip.downcase,
          title: params[:title].to_s.strip,
          enabled: false,
          robots: params[:robots].to_s.strip.presence || "noindex,nofollow",
          phone_param: params[:phone_param].to_s.strip.presence || "phone",
          interests: parse_interests(params[:interests]),
          html_body: params[:html_body].presence || ::LandingPages::DefaultTemplates::STARTER_BODY,
          config: {},
          created_by_id: current_user.id,
          updated_by_id: current_user.id,
        )

      if page.save
        render_json_dump(page: page_json(page, include_body: true))
      else
        render_json_error(page.errors.full_messages.join(", "))
      end
    end

    def update
      page = find_page

      page.title = params[:title].to_s.strip if params.key?(:title)
      page.enabled = to_bool(params[:enabled]) if params.key?(:enabled)
      page.robots = params[:robots].to_s.strip.presence || "noindex,nofollow" if params.key?(:robots)
      page.phone_param = params[:phone_param].to_s.strip.presence || "phone" if params.key?(:phone_param)
      page.interests = parse_interests(params[:interests]) if params.key?(:interests)
      page.html_body = params[:html_body].to_s if params.key?(:html_body)
      page.updated_by_id = current_user.id

      if page.save
        render_json_dump(page: page_json(page, include_body: true))
      else
        render_json_error(page.errors.full_messages.join(", "))
      end
    end

    def destroy
      find_page.destroy!
      render json: success_json
    end

    def reset
      page = find_page
      tpl = ::LandingPages::DefaultTemplates.template_for(page.slug)
      return render_json_error("No built-in template for '#{page.slug}'", status: 422) unless tpl

      page.update!(
        html_body: tpl[:html_body],
        interests: tpl[:interests],
        updated_by_id: current_user.id,
      )
      render_json_dump(page: page_json(page, include_body: true))
    end

    private

    def ensure_admin_only
      raise Discourse::InvalidAccess unless current_user&.admin?
    end

    def find_page
      ::LandingPages::Page.find(params[:id])
    end

    def grouped_counts(table)
      DB.query_hash("SELECT page_slug, COUNT(*) AS c FROM #{table} GROUP BY page_slug")
        .to_h { |r| [r["page_slug"], r["c"].to_i] }
    rescue StandardError
      {}
    end

    def to_bool(value)
      ActiveModel::Type::Boolean.new.cast(value)
    end

    def parse_interests(raw)
      list =
        case raw
        when Array then raw
        when String then (JSON.parse(raw) rescue [])
        else []
        end
      list = [] unless list.is_a?(Array)

      list.filter_map do |row|
        h = row.respond_to?(:to_unsafe_h) ? row.to_unsafe_h : row
        h = {} unless h.is_a?(Hash)
        key = (h["key"] || h[:key]).to_s.strip.downcase
        label = (h["label"] || h[:label]).to_s.strip
        next if key.empty?
        [key, label.presence || key]
      end
    end

    def page_json(page, include_body:)
      json = {
        id: page.id,
        slug: page.slug,
        title: page.title,
        enabled: page.enabled,
        robots: page.robots,
        phone_param: page.phone_param,
        interests: page.interest_pairs.map { |key, label| { key: key, label: label } },
        updated_at: page.updated_at,
        resettable: ::LandingPages::DEFAULT_TEMPLATES.key?(page.slug),
      }
      json[:html_body] = page.html_body if include_body
      json
    end
  end
end
