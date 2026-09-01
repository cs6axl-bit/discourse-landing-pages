# frozen_string_literal: true

module LandingPages
  # Small helpers over LandingPages::Page used by the public /lp endpoints.
  module Store
    module_function

    def find(slug)
      s = slug.to_s
      return nil unless s.match?(/\A[a-z0-9-]{1,64}\z/)
      ::LandingPages::Page.find_by(slug: s)
    end

    def phone_param_for(page)
      page&.phone_param.presence || "phone"
    end

    # Filters raw submitted interest keys down to the ones this page declares,
    # in the page's declared order, de-duped.
    def sanitize_interests(page, raw)
      return [] unless page

      submitted =
        case raw
        when Array then raw
        when String then raw.split(",")
        else []
        end
      submitted = submitted.map { |s| s.to_s.strip }.reject(&:blank?).uniq

      page.interest_keys.select { |key| submitted.include?(key) }
    end
  end
end
