# frozen_string_literal: true

class AddStartingBalanceSetAtToMoneySources < ActiveRecord::Migration[8.1]
  def up
    add_column :money_sources, :starting_balance_set_at, :datetime

    # Sources that already have an opening balance were configured before the
    # dashboard started tracking this state. Zero-valued sources stay
    # unconfigured so the simple onboarding can still invite the user.
    execute <<~SQL
      UPDATE money_sources
      SET starting_balance_set_at = updated_at
      WHERE starting_balance <> 0
    SQL
  end

  def down
    remove_column :money_sources, :starting_balance_set_at
  end
end
