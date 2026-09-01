# frozen_string_literal: true

class CreateLandingPageLeads < ActiveRecord::Migration[7.0]
  def change
    create_table :landing_page_leads do |t|
      t.string   :lead_token,       limit: 32,  null: false
      t.string   :visit_token,      limit: 32
      t.bigint   :visit_id
      t.string   :page_slug,        limit: 64,  null: false
      t.string   :status,           limit: 32,  null: false, default: "requested"
      t.string   :phone,            limit: 64
      t.text     :interests
      t.integer  :time_on_page_ms
      t.jsonb    :url_params,       null: false, default: {}
      t.text     :query_string
      t.text     :landing_url
      t.text     :referrer
      t.text     :user_agent
      t.string   :ip,               limit: 45
      t.bigint   :discourse_user_id
      t.datetime :interests_at
      t.datetime :created_at,       null: false
      t.datetime :updated_at,       null: false
    end

    add_index :landing_page_leads, :lead_token, unique: true
    add_index :landing_page_leads, :visit_token
    add_index :landing_page_leads, :page_slug
    add_index :landing_page_leads, :status
    add_index :landing_page_leads, :created_at
  end
end
