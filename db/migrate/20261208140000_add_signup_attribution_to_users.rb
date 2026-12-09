# frozen_string_literal: true

class AddSignupAttributionToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :signup_source, :string
    add_column :users, :signup_attribution, :jsonb, default: {}, null: false
  end
end
