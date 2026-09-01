# frozen_string_literal: true

class CreateLandingPages < ActiveRecord::Migration[7.0]
  def change
    create_table :landing_pages do |t|
      t.string   :slug,        limit: 64, null: false
      t.string   :title,       limit: 255, null: false, default: ""
      t.boolean  :enabled,     null: false, default: false
      t.string   :robots,      limit: 64,  null: false, default: "noindex,nofollow"
      t.string   :phone_param, limit: 64,  null: false, default: "phone"
      t.jsonb    :interests,   null: false, default: []
      t.text     :html_body,   null: false, default: ""
      t.jsonb    :config,      null: false, default: {}
      t.bigint   :created_by_id
      t.bigint   :updated_by_id
      t.timestamps null: false
    end

    add_index :landing_pages, :slug, unique: true
  end
end
