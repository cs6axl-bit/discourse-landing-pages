# frozen_string_literal: true

class CreateLandingPageVisits < ActiveRecord::Migration[7.0]
  def change
    create_table :landing_page_visits do |t|
      t.string   :visit_token,      limit: 32,  null: false
      t.string   :page_slug,        limit: 64,  null: false
      t.text     :landing_url
      t.text     :query_string
      t.jsonb    :url_params,       null: false, default: {}
      t.text     :referrer
      t.text     :user_agent
      t.string   :ip,               limit: 45
      t.boolean  :is_crawler,       null: false, default: false
      t.bigint   :discourse_user_id
      t.datetime :created_at,       null: false
    end

    add_index :landing_page_visits, :visit_token, unique: true
    add_index :landing_page_visits, :page_slug
    add_index :landing_page_visits, :created_at
  end
end
