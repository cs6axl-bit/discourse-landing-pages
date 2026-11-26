# frozen_string_literal: true

# 0.4.0: form fields of the no-JS lead form (POST /lp/:slug/form). Idempotent: the live forum got the column at
# runtime (LandingPages.ensure_fields_column!) before any rebuild ran this migration.
class AddFieldsToLandingPageLeads < ActiveRecord::Migration[7.0]
  def up
    unless column_exists?(:landing_page_leads, :fields)
      add_column :landing_page_leads, :fields, :jsonb, null: false, default: {}
    end
  end

  def down
    remove_column :landing_page_leads, :fields if column_exists?(:landing_page_leads, :fields)
  end
end
