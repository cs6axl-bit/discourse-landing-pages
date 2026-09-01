# frozen_string_literal: true

module LandingPages
  # Built-in page templates. These SEED the `landing_pages` table on first boot
  # and back the "Reset to template" button — they are never used to render a
  # page directly once a row exists (the admin owns the row after that).
  module DefaultTemplates
    module_function

    def template_for(slug)
      DEFAULT_TEMPLATES[slug.to_s]
    end

    def seed_body(slug)
      tpl = template_for(slug)
      tpl ? tpl[:html_body].to_s : ""
    end

    # Minimal body handed to a brand-new admin-created page. Contains the required
    # lead-capture widget hooks (#lp-widget / #lp-start / #lp-interests / #lp-done
    # / .lp-int / #lp-phone via {{phone_line}}).
    STARTER_BODY = <<~HTML
      <style>
        body{margin:0;font:400 18px/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Arial,sans-serif;color:#1b2b33;background:#eef3f5}
        .wrap{max-width:760px;margin:0 auto;padding:40px 20px}
        .btn{display:inline-block;border:0;cursor:pointer;background:#e0812f;color:#fff;font-weight:700;font-size:1.1rem;padding:14px 26px;border-radius:10px}
        .btn--block{display:block;width:100%}
        .panel{background:#fff;border-radius:14px;padding:24px;margin:16px 0;box-shadow:0 10px 30px rgba(0,0,0,.12)}
        .picks{display:grid;gap:10px;margin:14px 0}
        .pick{display:flex;gap:10px;align-items:center;border:1px solid #d9e3e7;border-radius:10px;padding:12px 14px}
        .pick--phone{flex-direction:column;align-items:stretch}
        .pick--phone input{width:100%;padding:10px;margin-top:6px;border:1px solid #d9e3e7;border-radius:8px}
        .reassure{background:#eef7f4;border:1px solid #cfe6dd;border-radius:10px;padding:12px 14px}
        .hidden{display:none !important}
      </style>

      <div class="wrap">
        <h1>New landing page</h1>
        <p>Edit this HTML in the admin editor. Keep the request-a-call widget below.</p>

        <section id="lp-widget">
          <div class="panel" id="lp-start">
            <h3>Request a call</h3>
            <button class="btn btn--block" type="button" onclick="lpStart()">Yes, I'd like a call</button>
          </div>

          <div class="panel hidden" id="lp-interests">
            <h3>You're on the list</h3>
            {{phone_line}}
            <p><strong>What would you like the call to cover?</strong> (optional)</p>
            <div class="picks">
              {{interests_checkboxes}}
            </div>
            <button class="btn btn--block" type="button" onclick="lpSendInterests()">Send my choices</button>
          </div>

          <div class="panel hidden" id="lp-done">
            <h3>All set</h3>
            <p>We'll be in touch by phone shortly.</p>
          </div>
        </section>
      </div>
    HTML

    HEALTH_COACH_CALL_BODY = <<~HTML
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
        .hero-media img,.hero-media svg{display:block;width:100%;height:auto}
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
        .coach figure{margin:0}
        .coach figure img,.coach figure svg{width:150px;height:150px;border-radius:50%;display:block;object-fit:cover;background:#e7f1f1}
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
              <li><svg width="24" height="24" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="12" fill="#0f6b6b"/><path d="M7 12.5l3.2 3.2L17 9" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg> <span>Speak with a real, certified coach &mdash; not a call center</span></li>
              <li><svg width="24" height="24" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="12" fill="#0f6b6b"/><path d="M7 12.5l3.2 3.2L17 9" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg> <span>No cost and nothing to buy on the call</span></li>
              <li><svg width="24" height="24" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="12" fill="#0f6b6b"/><path d="M7 12.5l3.2 3.2L17 9" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg> <span>We call the number you already gave us</span></li>
            </ul>
            <button class="btn" type="button" onclick="lpStart()">Yes, I&rsquo;d like a call</button>
          </div>
          <div class="hero-media">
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
          </div>
        </div>
      </header>

      <section class="band alt">
        <div class="wrap">
          <h2>What we can talk about</h2>
          <p class="sub">Pick whatever matters to you. Your coach will focus the call on the areas you choose.</p>
          <ul class="topics">
            {{interests_cards}}
          </ul>
        </div>
      </section>

      <section class="band">
        <div class="wrap">
          <h2>Your coach</h2>
          <div class="coach">
            <figure>
              <svg viewBox="0 0 150 150" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Coach portrait">
                <rect width="150" height="150" fill="#e7f1f1"/>
                <circle cx="75" cy="60" r="26" fill="#c98f5a"/>
                <path d="M75 40c14 0 20 8 20 18 0 3-1 6-1 6s6-4 6-14C100 36 90 28 75 28S50 36 50 50c0 10 6 14 6 14s-1-3-1-6c0-10 6-18 20-18z" fill="#3a3a3a"/>
                <path d="M33 150c3-30 20-46 42-46s39 16 42 46z" fill="#0f6b6b"/>
              </svg>
            </figure>
            <div>
              <h3 style="margin-bottom:.2em">Coach Marcus Hale</h3>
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
            {{phone_line}}
            <p style="margin-top:18px"><strong>What would you like the call to cover?</strong> (optional)</p>
            <div class="picks">
              {{interests_checkboxes}}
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
    HTML

    DEFAULT_TEMPLATES = {
      "health-coach-call" => {
        title: "Free call with a professional health coach",
        robots: "noindex,nofollow",
        phone_param: "phone",
        interests: [
          ["male_performance", "Male performance & vitality"],
          ["weight_loss",      "Weight loss & metabolism"],
          ["diabetes",         "Diabetes & blood sugar"],
          ["brain_fog",        "Brain fog, memory & focus"],
          ["heart_health",     "Heart health & blood pressure"],
          ["joint_pain",       "Joint pain & mobility"],
          ["low_energy",       "Low energy & fatigue"],
          ["sleep",            "Sleep quality"],
        ],
        html_body: HEALTH_COACH_CALL_BODY,
      },
    }.freeze
  end

  DEFAULT_TEMPLATES = DefaultTemplates::DEFAULT_TEMPLATES
end
