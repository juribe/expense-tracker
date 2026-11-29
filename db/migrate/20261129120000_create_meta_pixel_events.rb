# frozen_string_literal: true

class CreateMetaPixelEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :meta_pixel_events, id: :uuid do |t|
      t.string :name, null: false
      t.string :event_id, null: false
      t.references :user, type: :uuid, foreign_key: { on_delete: :cascade }, null: true
      t.jsonb :custom_data, null: false, default: {}
      t.datetime :delivered_at
      t.timestamps
    end

    add_index :meta_pixel_events, :event_id, unique: true
    add_index :meta_pixel_events, [ :user_id, :delivered_at ]
    add_index :meta_pixel_events, :delivered_at
  end
end
