# frozen_string_literal: true

require "erb"
require "json"
require "base64"

module ::LandingPages
  # Renders the "free consultation call with a professional health coach" landing
  # page as one self-contained HTML document (inline CSS + inline SVG, no external
  # requests unless the admin sets a hero/coach image URL).
  #
  # ctx keys:
  #   :base_url        e.g. "https://forum.example.com"
  #   :slug            "health-coach-call"
  #   :visit_token     token of the row just written to landing_page_visits
  #   :params_json     JSON string of the arrival query params
  #   :phone_present   bool  - did the visitor arrive with a phone param
  #   :phone_hint      String or nil  - masked phone ("(***) ***-1234")
  #   :coach_name      String
  #   :hero_image_url  String ("" => use inline SVG)
  #   :coach_image_url String ("" => use inline SVG)
  #   :interests       Array of [key, label]
  module HealthCoachCallPage
    module_function

    def h(str)
      ERB::Util.html_escape(str.to_s)
    end

    def html(ctx)
      base          = ctx[:base_url].to_s
      slug          = ctx[:slug].to_s
      lead_url      = "#{base}/lp/#{slug}/lead"
      interests_url = "#{base}/lp/#{slug}/lead/__TOKEN__/interests"
      coach_name    = ctx[:coach_name].presence || "Coach Marcus Hale"

      # Arrival params are visitor-controlled: ship them base64-encoded so nothing
      # in a query string can break out of the <script> block.
      params_b64 = Base64.strict_encode64(ctx[:params_json].to_s)

      cfg = {
        "visitToken" => ctx[:visit_token].to_s,
        "slug" => slug,
        "leadUrl" => lead_url,
        "interestsUrl" => interests_url,
      }
      # belt-and-braces: keep any literal "<" from ever closing the <script>
      cfg_json = cfg.to_json.gsub("<", "\\" + "u003c")

      hero_media =
        if ctx[:hero_image_url].present?
          %(<img class="hero-photo" src="#{h(ctx[:hero_image_url])}" alt="A health coach on a call" loading="lazy">)
        else
          hero_svg
        end

      coach_media =
        if ctx[:coach_image_url].present?
          %(<img class="coach-photo" src="#{h(ctx[:coach_image_url])}" alt="#{h(coach_name)}" loading="lazy">)
        else
          coach_svg
        end

      interest_cards =
        ctx[:interests]
          .map { |key, label| %(<li class="topic"><span class="topic-ic">#{topic_icon(key)}</span><span>#{h(label)}</span></li>) }
          .join("\n")

      interest_checks =
        ctx[:interests]
          .map do |key, label|
            %(<label class="pick"><input type="checkbox" class="lp-int" value="#{h(key)}"><span>#{h(label)}</span></label>)
          end
          .join("\n")

      phone_line =
        if ctx[:phone_present]
          hint = ctx[:phone_hint].present? ? " at <strong>#{h(ctx[:phone_hint])}</strong>" : ""
          %(<p class="reassure">A coach will call you#{hint} using the number you arrived with. No need to enter it again.</p>)
        else
          %(<p class="reassure">Add the best number to reach you and a coach will call within 1&ndash;2 business days.</p>) +
            %(<label class="pick pick--phone"><span>Best phone number</span><input type="tel" id="lp-phone" inputmode="tel" autocomplete="tel" placeholder="(555) 123-4567"></label>)
        end

      <<~HTML
        <!doctype html>
        <html lang="en">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <meta name="robots" content="noindex,nofollow">
          <meta name="referrer" content="no-referrer-when-downgrade">
          <title>Free call with a professional health coach</title>
          <style>
            :root{
              --bg:#eef3f5; --ink:#1b2b33; --muted:#54707c; --line:#d9e3e7;
              --brand:#0f6b6b; --brand-d:#0a4f4f; --accent:#e0812f; --card:#fff;
            }
            *{box-sizing:border-box}
            html,body{margin:0;padding:0}
            body{
              background:var(--bg); color:var(--ink);
              font:400 19px/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;
              -webkit-font-smoothing:antialiased;
            }
            .wrap{max-width:1060px;margin:0 auto;padding:0 20px}
            a{color:var(--brand-d)}
            h1,h2,h3{line-height:1.2;margin:0 0 .4em}
            h1{font-size:2.35rem;letter-spacing:-.01em}
            h2{font-size:1.7rem;margin-top:0}
            p{margin:0 0 1rem}
            .btn{
              display:inline-block;border:0;cursor:pointer;text-align:center;
              background:var(--accent);color:#fff;font-weight:700;font-size:1.15rem;
              padding:16px 30px;border-radius:10px;text-decoration:none;
              box-shadow:0 3px 0 #b9631d;transition:transform .05s ease;
            }
            .btn:hover{filter:brightness(1.04)}
            .btn:active{transform:translateY(2px);box-shadow:0 1px 0 #b9631d}
            .btn--block{display:block;width:100%}
            .topbar{background:var(--brand-d);color:#dcefef;font-size:.95rem}
            .topbar .wrap{display:flex;justify-content:space-between;align-items:center;padding:10px 20px;flex-wrap:wrap;gap:6px}
            .topbar strong{color:#fff}
            .hero{background:linear-gradient(180deg,#ffffff,#eef3f5)}
            .hero .wrap{display:grid;grid-template-columns:1.1fr .9fr;gap:44px;align-items:center;padding:56px 20px 48px}
            .hero .kicker{color:var(--brand-d);font-weight:700;text-transform:uppercase;letter-spacing:.08em;font-size:.85rem;margin-bottom:10px}
            .hero p.lead{font-size:1.2rem;color:var(--muted)}
            .hero-media{border-radius:16px;overflow:hidden;box-shadow:0 18px 40px rgba(12,60,60,.18)}
            .hero-photo,.hero-media svg{display:block;width:100%;height:auto}
            .ticks{list-style:none;margin:18px 0 26px;padding:0}
            .ticks li{display:flex;gap:10px;align-items:flex-start;margin:8px 0;font-size:1.05rem}
            .ticks svg{flex:0 0 auto;margin-top:3px}
            section.band{padding:52px 0;border-top:1px solid var(--line)}
            section.band.alt{background:#fff}
            .sub{color:var(--muted);max-width:56ch;margin-bottom:26px}
            .topics{list-style:none;margin:0;padding:0;display:grid;grid-template-columns:repeat(2,1fr);gap:14px}
            .topic{display:flex;gap:12px;align-items:center;background:var(--card);border:1px solid var(--line);border-radius:12px;padding:16px 18px;font-size:1.05rem}
            .topic-ic{flex:0 0 auto;width:34px;height:34px;display:grid;place-items:center;background:#e7f1f1;border-radius:9px}
            .coach{display:grid;grid-template-columns:150px 1fr;gap:26px;align-items:center;background:var(--card);border:1px solid var(--line);border-radius:16px;padding:26px}
            .coach-photo,.coach figure svg{width:150px;height:150px;border-radius:50%;display:block;object-fit:cover;background:#e7f1f1}
            .coach figure{margin:0}
            .steps{list-style:none;counter-reset:s;margin:0;padding:0;display:grid;grid-template-columns:repeat(3,1fr);gap:18px}
            .steps li{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:22px}
            .steps li::before{counter-increment:s;content:counter(s);display:grid;place-items:center;width:38px;height:38px;border-radius:50%;background:var(--brand);color:#fff;font-weight:700;margin-bottom:12px}
            .faq details{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:4px 20px;margin:10px 0}
            .faq summary{cursor:pointer;font-weight:700;padding:14px 0;font-size:1.08rem}
            .faq details[open] summary{border-bottom:1px solid var(--line)}
            .faq p{padding:14px 0 6px}
            #lp-widget{background:linear-gradient(180deg,#0f6b6b,#0a4f4f);color:#eafafa}
            #lp-widget .wrap{padding:48px 20px}
            #lp-widget h2{color:#fff}
            .panel{background:#fff;color:var(--ink);border-radius:16px;padding:28px;max-width:640px;margin:0 auto;box-shadow:0 18px 40px rgba(0,0,0,.25)}
            .panel h3{font-size:1.4rem}
            .reassure{background:#eef7f4;border:1px solid #cfe6dd;border-radius:10px;padding:14px 16px;color:#245}
            .picks{display:grid;grid-template-columns:repeat(2,1fr);gap:10px;margin:16px 0 22px}
            .pick{display:flex;gap:10px;align-items:center;border:1px solid var(--line);border-radius:10px;padding:12px 14px;cursor:pointer;font-size:1rem}
            .pick input{width:20px;height:20px;flex:0 0 auto}
            .pick--phone{grid-column:1/-1;flex-direction:column;align-items:stretch;cursor:auto}
            .pick--phone input{width:100%;height:auto;padding:12px;font-size:1.05rem;border:1px solid var(--line);border-radius:8px;margin-top:6px}
            .muted-link{display:inline-block;margin-top:14px;color:var(--muted);font-size:.95rem}
            .hidden{display:none !important}
            .sticky{position:fixed;left:0;right:0;bottom:0;background:#fff;border-top:1px solid var(--line);padding:10px 16px;box-shadow:0 -6px 18px rgba(0,0,0,.08);display:none;z-index:40}
            footer{padding:34px 0 90px;color:var(--muted);font-size:.9rem}
            footer .wrap p{margin:.3rem 0}
            @media (max-width:860px){
              h1{font-size:1.95rem}
              .hero .wrap{grid-template-columns:1fr;gap:26px;padding:34px 20px}
              .hero-media{order:-1}
              .topics,.picks{grid-template-columns:1fr}
              .steps{grid-template-columns:1fr}
              .coach{grid-template-columns:1fr;text-align:center;justify-items:center}
              .sticky{display:block}
              footer{padding-bottom:96px}
            }
          </style>
        </head>
        <body>
          <div class="topbar">
            <div class="wrap">
              <span><strong>Health Coaching</strong> &middot; for men 50+</span>
              <span>100% free &middot; no obligation</span>
            </div>
          </div>

          <header class="hero">
            <div class="wrap">
              <div>
                <div class="kicker">Free 15-minute consultation</div>
                <h1>Talk one-on-one with a professional health coach</h1>
                <p class="lead">A friendly, no-pressure call built for men over 50 &mdash; get straight answers about your energy, weight, blood sugar, focus and more.</p>
                <ul class="ticks">
                  <li>#{tick} <span>Speak with a real, certified coach &mdash; not a call center</span></li>
                  <li>#{tick} <span>No cost and nothing to buy on the call</span></li>
                  <li>#{tick} <span>We call the number you already gave us</span></li>
                </ul>
                <button class="btn" type="button" onclick="lpStart()">Yes, I&rsquo;d like a call</button>
              </div>
              <div class="hero-media">#{hero_media}</div>
            </div>
          </header>

          <section class="band alt">
            <div class="wrap">
              <h2>What we can talk about</h2>
              <p class="sub">Pick whatever matters to you. Your coach will focus the call on the areas you choose.</p>
              <ul class="topics">
                #{interest_cards}
              </ul>
            </div>
          </section>

          <section class="band">
            <div class="wrap">
              <h2>Your coach</h2>
              <div class="coach">
                <figure>#{coach_media}</figure>
                <div>
                  <h3 style="margin-bottom:.2em">#{h(coach_name)}</h3>
                  <p style="margin:0;color:var(--muted)">Certified health &amp; lifestyle coach with over a decade helping men in their 50s, 60s and 70s rebuild energy, steady their blood sugar and get back to doing what they love &mdash; one realistic step at a time.</p>
                </div>
              </div>
            </div>
          </section>

          <section class="band alt">
            <div class="wrap">
              <h2>How it works</h2>
              <ol class="steps">
                <li><strong>You ask for a call</strong><p style="margin:.4em 0 0;color:var(--muted)">One tap. Takes about 5 seconds.</p></li>
                <li><strong>We phone you</strong><p style="margin:.4em 0 0;color:var(--muted)">A coach calls the number on file within 1&ndash;2 business days.</p></li>
                <li><strong>15 helpful minutes</strong><p style="margin:.4em 0 0;color:var(--muted)">Real answers and a simple next step. No sales pitch.</p></li>
              </ol>
            </div>
          </section>

          <section class="band" id="lp-widget">
            <div class="wrap">
              <h2 style="text-align:center">Request your free call</h2>

              <div class="panel" id="lp-start">
                <h3>Ready when you are</h3>
                <p style="color:var(--muted)">Tap the button and a coach will reach out by phone. You can add what you&rsquo;d like to discuss on the next screen.</p>
                <button class="btn btn--block" type="button" onclick="lpStart()">Yes, I&rsquo;d like a call</button>
              </div>

              <div class="panel hidden" id="lp-interests">
                <h3>You&rsquo;re on the list &mdash; nice work</h3>
                #{phone_line}
                <p style="margin-top:18px"><strong>What would you like the call to cover?</strong> (optional)</p>
                <div class="picks">
                  #{interest_checks}
                </div>
                <button class="btn btn--block" type="button" onclick="lpSendInterests()">Send my choices</button>
                <a class="muted-link" href="#" onclick="lpSendInterests();return false;">Skip &mdash; I&rsquo;m done for now</a>
              </div>

              <div class="panel hidden" id="lp-done">
                <h3>All set &mdash; watch for our call</h3>
                <p style="color:var(--muted)">A coach will call you at the number on file within 1&ndash;2 business days. If you miss us, we&rsquo;ll try again. You can close this page now.</p>
              </div>
            </div>
          </section>

          <section class="band alt faq">
            <div class="wrap">
              <h2>Common questions</h2>
              <details><summary>Is the call really free?</summary><p>Yes. The consultation is completely free and there is nothing to buy on the call.</p></details>
              <details><summary>Who will call me?</summary><p>A certified health coach from our team. It is a real person, not an automated system.</p></details>
              <details><summary>How long does it take?</summary><p>About 15 minutes. Longer only if you want it to be.</p></details>
              <details><summary>What do you do with my details?</summary><p>We use your phone number only to arrange and make this call. See our privacy policy for more.</p></details>
            </div>
          </section>

          <footer>
            <div class="wrap">
              <p>This consultation is for general wellness and lifestyle guidance only and is not medical advice, diagnosis or treatment. Always talk to your doctor about your health and before changing medication, diet or exercise.</p>
              <p>By requesting a call you agree to be contacted by phone about this consultation.</p>
            </div>
          </footer>

          <div class="sticky">
            <button class="btn btn--block" type="button" onclick="lpStart()">Yes, I&rsquo;d like a call</button>
          </div>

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
        </body>
        </html>
      HTML
    end

    # ---- inline SVG assets ------------------------------------------------

    def tick
      %(<svg width="24" height="24" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="12" fill="#0f6b6b"/><path d="M7 12.5l3.2 3.2L17 9" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>)
    end

    def hero_svg
      <<~SVG
        <svg viewBox="0 0 640 460" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Health coaching call">
          <defs><linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#bfe3e0"/><stop offset="1" stop-color="#eef3f5"/></linearGradient></defs>
          <rect width="640" height="460" fill="url(#sky)"/>
          <circle cx="500" cy="120" r="58" fill="#f4c98a"/>
          <path d="M0 360c120-40 200 20 320-10s220-60 320-10v130H0z" fill="#8fc9c2"/>
          <path d="M0 400c140-30 240 20 340 4s200-44 300-14v70H0z" fill="#0f6b6b"/>
          <rect x="250" y="150" width="220" height="150" rx="16" fill="#ffffff" stroke="#0a4f4f" stroke-width="3"/>
          <circle cx="300" cy="210" r="24" fill="#e0812f"/>
          <rect x="336" y="192" width="110" height="14" rx="7" fill="#cfe0e0"/>
          <rect x="336" y="218" width="80" height="14" rx="7" fill="#cfe0e0"/>
          <path d="M300 250c-26 0-42 16-46 34h92c-4-18-20-34-46-34z" fill="#0f6b6b"/>
          <g transform="translate(150 250)"><circle cx="0" cy="0" r="46" fill="#1b2b33"/><circle cx="0" cy="-10" r="16" fill="#f4c98a"/><path d="M-26 40c2-24 12-38 26-38s24 14 26 38z" fill="#f4c98a"/></g>
        </svg>
      SVG
    end

    def coach_svg
      <<~SVG
        <svg viewBox="0 0 150 150" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Coach portrait">
          <rect width="150" height="150" fill="#e7f1f1"/>
          <circle cx="75" cy="60" r="26" fill="#c98f5a"/>
          <path d="M75 40c14 0 20 8 20 18 0 3-1 6-1 6s6-4 6-14C100 36 90 28 75 28S50 36 50 50c0 10 6 14 6 14s-1-3-1-6c0-10 6-18 20-18z" fill="#3a3a3a"/>
          <path d="M33 150c3-30 20-46 42-46s39 16 42 46z" fill="#0f6b6b"/>
        </svg>
      SVG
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
