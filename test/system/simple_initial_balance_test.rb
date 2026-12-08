# frozen_string_literal: true

require "application_system_test_case"

# Full flow of the simple-mode initial balance: the dashboard card opens the
# modal and saves; Mi dinero exposes the same modal to update it later.
class SimpleInitialBalanceTest < ApplicationSystemTestCase
  driven_by :selenium_chrome_headless

  setup do
    page.driver.browser.manage.window.resize_to(1400, 1000)

    @user = User.create!(name: "Saldo Simple UI",
                         email: "saldo_simple_ui_#{SecureRandom.hex(4)}@example.com",
                         password: "password123")
    @user.confirm
    @user.update!(money_tracking_mode: "simple", money_tracking_mode_selected_at: Time.current)
    @user.ensure_general_money_source!
  end

  test "configures the initial balance from the dashboard card" do
    sign_in @user
    visit dashboard_path

    assert_selector "[data-testid=onboarding-card-balance]"
    click_button I18n.t("onboarding.balance.cta")
    wait_for_modal_transition("#onboardingBalanceModal")

    fill_in "onboarding_balance_amount", with: "1500000"
    click_button I18n.t("onboarding.balance.save")

    assert_text I18n.t("onboarding.balance.saved")
    assert_no_selector "[data-testid=onboarding-card-balance]"
    assert_no_selector "[data-testid=onboarding-balance-configure]"
    assert_selector "[data-testid=onboarding-card-gmail]"
    assert_selector "[data-testid=onboarding-card-whatsapp]"
    assert_equal BigDecimal("1500000"), @user.reload.general_money_source.balance
  end

  test "updates the initial balance later from Mi dinero" do
    @user.general_money_source.update!(starting_balance: 500_000, starting_balance_set_at: Time.current)
    sign_in @user
    visit my_money_path

    click_button I18n.t("onboarding.balance.update")
    wait_for_modal_transition("#onboardingBalanceModal")

    fill_in "onboarding_balance_amount", with: "2500000"
    click_button I18n.t("onboarding.balance.save")

    assert_current_path my_money_path
    assert_text "$2.500.000"
    assert_equal BigDecimal("2500000"), @user.reload.general_money_source.balance
  end

  private

  def sign_in(user)
    visit new_user_session_path
    fill_in "Correo electrónico", with: user.email, match: :first
    fill_in "Contraseña", with: "password123", match: :first
    click_button I18n.t("auth.sign_in")
    assert_selector "aside.left-sidebar", wait: 10
  end
end
