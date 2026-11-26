# frozen_string_literal: true

require "erb"
require "json"
require "base64"
require "uri"
require "cgi"

module LandingPages
  # Turns a stored LandingPages::Page row into a full HTML document:
  #   * substitutes {{placeholders}} in page.html_body with per-request fragments
  #   * wraps it in <!doctype><html><head>…</head><body>…</body>
  #   * appends the fixed lead-capture <script> (NOT editable by admins)
  #
  # ctx keys (from PagesController#show):
  #   :base_url  :slug  :visit_token  :params_json
  #   :phone_present (bool)  :phone_hint (String|nil)  :preview (bool)
  module Renderer
    module_function

    PLACEHOLDER_RE = /\{\{\s*([a-z_]+)\s*\}\}/

    def h(str)
      ERB::Util.html_escape(str.to_s)
    end

    def document(page, ctx)
      pairs = page.interest_pairs

      fragments = {
        "interests_cards" => interests_cards(pairs),
        "interests_checkboxes" => interests_checkboxes(pairs),
        "phone_line" => phone_line(ctx),
        "visit_token" => h(ctx[:visit_token]),
        "title" => h(page.title),
        # 0.4.0 no-JS form: <form method="post" action="{{form_action}}"> + <div data-lp-form="{{form_state}}">
        # (state = sent | invalid | error after the redirect back, else empty; the page's CSS shows the matching message)
        "form_action" => h("/lp/#{ctx[:slug]}/form"),
        "form_state" => h(ctx[:form_state].to_s),
      }

      body = page.html_body.to_s.gsub(PLACEHOLDER_RE) { fragments[Regexp.last_match(1)] || "" }
      body = attribute_links(body, ctx[:arrival] || {})

      # Hoist a leading <style>…</style> block into <head> so the document stays valid.
      head_style = ""
      if body =~ %r{\A\s*(<style\b[^>]*>.*?</style>)}m
        head_style = Regexp.last_match(1)
        body = body.sub(%r{\A\s*<style\b[^>]*>.*?</style>}m, "")
      end

      ribbon = ctx[:preview] ? preview_ribbon : ""

      <<~HTML
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="robots" content="#{h(page.robots)}">
        <meta name="referrer" content="no-referrer-when-downgrade">
        <title>#{h(page.title)}</title>
        #{head_style}
        </head>
        <body>
        #{ribbon}
        #{body}
        #{lead_capture_script(ctx)}
        </body>
        </html>
      HTML
    end

    # Bridge attribution (2026-10-21): visitors from our emails arrive with ?email_id=<20 digits>&subid2=<u>-<t>-<id>.
    # Carry them onto outbound offer links server-side (inline JS is blocked by the forum's CSP header):
    #   hop.clickbank.net → extclid=<email_id> (read by the ClickBank S2S postback)
    #   mweb*/maxweb* hosts → subid2 (same format our emails use; read by the MaxWeb postback)
    #   primora-labs.com → email_id (kept in the Shopify order's landing URL)
    # Numeric values only; links that already carry the key are left alone.
    EMAIL_ID_RE = /\A[0-9]{6,32}\z/
    SUBID2_RE = /\A[0-9-]{6,80}\z/

    def attribute_links(body, arrival)
      id = arrival["email_id"].to_s
      return body unless id.match?(EMAIL_ID_RE)
      s2 = arrival["subid2"].to_s
      s2 = nil unless s2.match?(SUBID2_RE)
      body.gsub(/href="(https?:\/\/[^"]+)"/) do
        url = Regexp.last_match(1)
        host = (URI.parse(CGI.unescapeHTML(url)).host rescue nil).to_s.downcase
        key, val =
          if host.match?(/(\A|\.)hop\.clickbank\.net\z/) then ["extclid", id]
          elsif host.match?(/\A(mweb|maxweb)/) && s2 then ["subid2", s2]
          elsif host.match?(/(\A|\.)primora-labs\.com\z/) then ["email_id", id]
          end
        if key.nil? || url.match?(/[?&;]#{key}=/)
          %(href="#{url}")
        else
          sep = url.include?("?") ? "&amp;" : "?"
          %(href="#{url}#{sep}#{key}=#{val}")
        end
      end
    end

    def preview_ribbon
      <<~HTML
        <div style="position:fixed;top:0;left:0;right:0;z-index:9999;background:#b9631d;color:#fff;
                    font:700 13px/1 -apple-system,Segoe UI,Roboto,sans-serif;text-align:center;
                    letter-spacing:.08em;text-transform:uppercase;padding:6px 10px;">
          Preview &mdash; not logged, not public
        </div>
      HTML
    end

    # ---- per-request fragments ------------------------------------------

    def interests_cards(pairs)
      pairs
        .map { |key, label| %(<li class="topic"><span class="topic-ic">#{topic_icon(key)}</span><span>#{h(label)}</span></li>) }
        .join("\n")
    end

    def interests_checkboxes(pairs)
      pairs
        .map { |key, label| %(<label class="pick"><input type="checkbox" class="lp-int" value="#{h(key)}"><span>#{h(label)}</span></label>) }
        .join("\n")
    end

    def phone_line(ctx)
      if ctx[:phone_present]
        hint = ctx[:phone_hint].present? ? " at <strong>#{h(ctx[:phone_hint])}</strong>" : ""
        %(<p class="reassure">A coach will call you#{hint} using the number you arrived with. No need to enter it again.</p>)
      else
        %(<p class="reassure">Add the best number to reach you and a coach will call within 1&ndash;2 business days.</p>) +
          %(<label class="pick pick--phone"><span>Best phone number</span><input type="tel" id="lp-phone" inputmode="tel" autocomplete="tel" placeholder="(555) 123-4567"></label>)
      end
    end

    # ---- fixed lead-capture script (contract for the editable body) -----
    #
    # The body HTML must contain:
    #   #lp-widget           wrapper that gets scrolled into view
    #   #lp-start #lp-interests #lp-done   the three swap panels (.hidden toggles)
    #   a CTA with onclick="lpStart()"
    #   input.lp-int         one checkbox per interest (value = interest key)
    #   #lp-phone (optional) phone <input> shown when no phone arrived
    def lead_capture_script(ctx)
      base = ctx[:base_url].to_s
      slug = ctx[:slug].to_s

      cfg = {
        "visitToken" => ctx[:visit_token].to_s,
        "slug" => slug,
        "leadUrl" => "#{base}/lp/#{slug}/lead",
        "interestsUrl" => "#{base}/lp/#{slug}/lead/__TOKEN__/interests",
      }
      cfg_json = cfg.to_json.gsub("<", "\\" + "u003c")
      params_b64 = Base64.strict_encode64(ctx[:params_json].to_s)

      <<~HTML
        <script>
          (function(){
            var CFG = #{cfg_json};
            var PARAMS_RAW = "";
            try { PARAMS_RAW = atob("#{params_b64}"); } catch(e){ PARAMS_RAW = "{}"; }
            var startedAt = (window.performance && performance.now) ? performance.now() : Date.now();
            var leadToken = null;
            var leadInFlight = false;

            function now(){ return (window.performance && performance.now) ? performance.now() : Date.now(); }

            function post(url, data){
              try{
                return fetch(url, {
                  method:"POST",
                  headers:{"Content-Type":"application/x-www-form-urlencoded;charset=UTF-8"},
                  body:new URLSearchParams(data).toString(),
                  keepalive:true
                }).then(function(r){ return r.json().catch(function(){return {};}); })
                  .catch(function(){ return {}; });
              }catch(e){ return Promise.resolve({}); }
            }

            function show(id){
              ["lp-start","lp-interests","lp-done"].forEach(function(x){
                var el = document.getElementById(x);
                if(el){ el.classList.toggle("hidden", x !== id); }
              });
              var w = document.getElementById("lp-widget");
              if(w){ w.scrollIntoView({behavior:"smooth", block:"center"}); }
            }

            window.lpStart = function(){
              if(leadToken){ show("lp-interests"); return; }
              show("lp-interests");
              if(leadInFlight){ return; }
              leadInFlight = true;
              var elapsed = Math.max(0, Math.round(now() - startedAt));
              post(CFG.leadUrl, {
                visit_token: CFG.visitToken,
                page_slug: CFG.slug,
                time_on_page_ms: elapsed,
                params: PARAMS_RAW
              }).then(function(res){
                leadInFlight = false;
                if(res && res.lead_token){ leadToken = res.lead_token; }
              });
            };

            window.lpSendInterests = function(){
              var picks = Array.prototype.slice.call(document.querySelectorAll(".lp-int:checked")).map(function(x){ return x.value; });
              var phoneEl = document.getElementById("lp-phone");
              var phone = phoneEl ? (phoneEl.value || "").trim() : "";
              show("lp-done");
              function send(){
                post(CFG.interestsUrl.replace("__TOKEN__", encodeURIComponent(leadToken)), {
                  interests: picks.join(","),
                  phone: phone
                });
              }
              if(leadToken){ send(); return; }
              var tries = 0;
              var iv = setInterval(function(){
                tries++;
                if(leadToken){ clearInterval(iv); send(); }
                else if(tries > 20){ clearInterval(iv); }
              }, 150);
            };
          })();
        </script>
      HTML
    end

    # ---- inline SVG icons (used by interests_cards) --------------------

    def tick
      %(<svg width="24" height="24" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="12" fill="#0f6b6b"/><path d="M7 12.5l3.2 3.2L17 9" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>)
    end

    def topic_icon(key)
      d =
        case key
        when "male_performance" then '<path d="M14 5h5v5M19 5l-7 7M11 8a5 5 0 103 9 5 5 0 00-3-9z" fill="none" stroke="#0f6b6b" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'
        when "weight_loss"      then '<path d="M4 8h16l-2 11H6L4 8zm4 0a4 4 0 018 0" fill="none" stroke="#0f6b6b" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'
        when "diabetes"         then '<path d="M12 3s6 7 6 11a6 6 0 11-12 0c0-4 6-11 6-11z" fill="none" stroke="#0f6b6b" stroke-width="2" stroke-linejoin="round"/>'
        when "brain_fog"        then '<path d="M9 4a4 4 0 00-4 4 4 4 0 00-1 6 3 3 0 003 4h6a4 4 0 004-4V8a4 4 0 00-4-4H9zM9 4v16" fill="none" stroke="#0f6b6b" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'
        when "heart_health"     then '<path d="M12 20S4 14 4 9a4 4 0 018-2 4 4 0 018 2c0 5-8 11-8 11z" fill="none" stroke="#0f6b6b" stroke-width="2" stroke-linejoin="round"/>'
        when "joint_pain"       then '<path d="M8 4v6a4 4 0 008 0M8 20v-6a4 4 0 018 0" fill="none" stroke="#0f6b6b" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'
        when "low_energy"       then '<path d="M13 2L4 14h7l-1 8 9-12h-7l1-8z" fill="none" stroke="#0f6b6b" stroke-width="2" stroke-linejoin="round"/>'
        when "sleep"            then '<path d="M20 13A8 8 0 018 3a8 8 0 1012 10z" fill="none" stroke="#0f6b6b" stroke-width="2" stroke-linejoin="round"/>'
        else '<circle cx="12" cy="12" r="7" fill="none" stroke="#0f6b6b" stroke-width="2"/>'
        end
      %(<svg width="20" height="20" viewBox="0 0 24 24" aria-hidden="true">#{d}</svg>)
    end
  end
end
