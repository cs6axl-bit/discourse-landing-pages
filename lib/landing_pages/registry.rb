# frozen_string_literal: true

module ::LandingPages
  # ---------------------------------------------------------------------------
  # Registry of hosted landing pages, keyed by URL slug (/lp/<slug>).
  #
  # To add a new landing page:
  #   1. add an entry here with its :title, :phone_param and :interests
  #   2. add a page module with a `.html(ctx)` method
  #   3. wire the slug -> module dispatch in `render_html` below
  # ---------------------------------------------------------------------------
  PAGES = {
    "health-coach-call" => {
      title: "A free call with a professional health coach",
      # which arrival query param holds the visitor's phone number
      phone_param: "phone",
      # allow-list of call-interest options: [key, human label]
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
    },
  }.freeze

  def self.page(slug)
    PAGES[slug.to_s]
  end

  def self.known_slug?(slug)
    PAGES.key?(slug.to_s)
  end

  # Returns the configured phone param name for a page (falls back to site
  # setting, then "phone").
  def self.phone_param_for(slug)
    p = page(slug)
    return "phone" unless p
    (SiteSetting.landing_pages_hcc_phone_param.presence if slug.to_s == "health-coach-call") ||
      p[:phone_param].presence ||
      "phone"
  end

  # Filters a raw list/string of interest keys down to the ones this page allows,
  # preserving the page's declared order, de-duped.
  def self.sanitize_interests(slug, raw)
    p = page(slug)
    return [] unless p

    submitted =
      case raw
      when Array then raw
      when String then raw.split(",")
      else []
      end
    submitted = submitted.map { |s| s.to_s.strip }.reject(&:blank?).uniq

    p[:interests].map { |key, _| key }.select { |key| submitted.include?(key) }
  end

  # Dispatches to the correct page module and returns a full HTML document string.
  def self.render_html(slug, ctx)
    case slug.to_s
    when "health-coach-call"
      ::LandingPages::HealthCoachCallPage.html(ctx)
    end
  end
end
