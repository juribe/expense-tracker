# frozen_string_literal: true

require "test_helper"

class MoneySources::InitialBalanceTest < ActiveSupport::TestCase
  setup do
    @user = User.create!(name: "Initial Balance", email: "initial_balance_#{SecureRandom.hex(4)}@example.com",
                         password: "password123")
    @user.update!(money_tracking_mode: "simple", money_tracking_mode_selected_at: Time.current)
    @general = @user.ensure_general_money_source!
  end

  test "records a Colombian formatted amount on the General source" do
    result = MoneySources::InitialBalance.new(user: @user, amount: "1.250.000,50").call

    assert result.success?
    assert_equal BigDecimal("1250000.50"), @general.reload.starting_balance
    assert @general.starting_balance_set_at.present?
    assert_equal BigDecimal("1250000.50"), @general.balance
  end

  test "an explicit zero marks the balance as configured without changing the available balance" do
    result = MoneySources::InitialBalance.new(user: @user, amount: "0").call

    assert result.success?
    assert_equal BigDecimal("0"), @general.reload.starting_balance
    assert @general.starting_balance_set_at.present?
    assert_equal BigDecimal("0"), @general.balance
  end

  test "makes the available balance match the entered amount after previous movements" do
    @general.transactions.create!(user: @user, amount: -20_000, date: Date.current, kind: "expense",
                                  source: "manual", description: "Gasto previo")

    result = MoneySources::InitialBalance.new(user: @user, amount: "500.000").call

    assert result.success?
    assert_equal BigDecimal("500000"), @general.reload.balance
    assert_equal BigDecimal("520000"), @general.starting_balance
  end

  test "rejects invalid amounts without changing the source" do
    [ nil, "", "no-es-un-monto", "-10.000" ].each do |amount|
      result = MoneySources::InitialBalance.new(user: @user, amount: amount).call

      assert_not result.success?
      assert_includes result.errors.join(" "), I18n.t("onboarding.balance.invalid_amount")
      assert_equal BigDecimal("0"), @general.reload.starting_balance
      assert_nil @general.starting_balance_set_at
    end
  end

  test "does not run for detailed tracking" do
    @user.update!(money_tracking_mode: "detailed", money_tracking_mode_selected_at: Time.current)

    result = MoneySources::InitialBalance.new(user: @user, amount: "500.000").call

    assert_not result.success?
    assert_equal BigDecimal("0"), @general.reload.starting_balance
    assert_nil @general.starting_balance_set_at
  end

  test "does not create income transactions or additional money sources" do
    @user.money_sources.create!(name: "Otra cuenta", kind: "account", starting_balance: 75_000)

    assert_no_difference -> { Transaction.where(user: @user, kind: "income").count } do
      assert_no_difference -> { @user.money_sources.count } do
        result = MoneySources::InitialBalance.new(user: @user, amount: "900.000").call
        assert result.success?
      end
    end

    assert_equal BigDecimal("900000"), @general.reload.starting_balance
    assert_equal BigDecimal("75000"), @user.money_sources.find_by(name: "Otra cuenta").starting_balance
  end
end
