# frozen_string_literal: true

module LandingPages
  class Page < ActiveRecord::Base
    self.table_name = "landing_pages"

    MAX_HTML_BYTES = 512 * 1024

    SLUG_RE = /\A[a-z0-9][a-z0-9-]{0,63}\z/
    INTEREST_KEY_RE = /\A[a-z0-9_]{1,40}\z/

    validates :slug, presence: true, uniqueness: true, format: { with: SLUG_RE }
    validates :title, presence: true
    validate :validate_interests
    validate :validate_html_size

    # Normalised [[key, label], ...] regardless of how jsonb came back.
    def interest_pairs
      Array(interests).filter_map do |pair|
        a = Array(pair)
        key = a[0].to_s.strip
        label = a[1].to_s.strip
        next if key.empty?
        [key, (label.empty? ? key : label)]
      end
    end

    def interest_keys
      interest_pairs.map(&:first)
    end

    # Seed rows from LandingPages::DEFAULT_TEMPLATES. Only creates missing rows —
    # never overwrites an admin's edits.
    def self.seed!
      return unless table_exists?

      ::LandingPages::DEFAULT_TEMPLATES.each do |slug, tpl|
        next if exists?(slug: slug)

        # Built-in pages seed ENABLED so a fresh install serves them at /lp/<slug>
        # as soon as landing_pages_enabled is on. Admin-created pages still start
        # disabled (see LandingPagesController#create).
        create!(
          slug: slug,
          title: tpl[:title],
          enabled: true,
          robots: tpl[:robots] || "noindex,nofollow",
          phone_param: tpl[:phone_param] || "phone",
          interests: tpl[:interests] || [],
          html_body: ::LandingPages::DefaultTemplates.seed_body(slug),
          config: {},
        )
      end
    rescue => e
      Rails.logger.warn("[discourse-landing-pages] seed! failed: #{e.class}: #{e.message}")
    end

    private

    def validate_interests
      unless interests.is_a?(Array)
        errors.add(:interests, "must be a list")
        return
      end
      interests.each do |pair|
        a = Array(pair)
        key = a[0].to_s
        unless key.match?(INTEREST_KEY_RE)
          errors.add(:interests, "has an invalid key: #{key.inspect} (use a-z, 0-9, _)")
        end
      end
    end

    def validate_html_size
      if html_body.to_s.bytesize > MAX_HTML_BYTES
        errors.add(:html_body, "is too large (max #{MAX_HTML_BYTES / 1024} KB)")
      end
    end
  end
end
