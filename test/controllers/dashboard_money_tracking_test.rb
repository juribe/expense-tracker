# frozen_string_literal: true

require "test_helper"

class DashboardMoneyTrackingTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "simple mode hides account metrics, sources and advanced navigation" do
    user = simple_user
    sign_in user

    get dashboard_path

    assert_response :success
    assert_select "[data-testid=dashboard-page]"
    assert_select "[data-testid=dashboard-kpi-accounts]", count: 0
    assert_select "[data-testid=dashboard-kpi-simple-balance]"
    assert_select "a", text: "Efectivo y Cuentas", count: 0
    assert_select "a", text: "Tarjetas de Crédito", count: 0
    assert_select "a", text: "Transferencias", count: 0
    assert_select "a", text: "Día de Balance", count: 0
    assert_select "a[href=?]", debt_capacity_path, count: 0
    assert_select "a", text: "Seguimiento de dinero"
  end

  test "simple dashboard does not preload money sources for hidden source columns" do
    user = simple_user
    category = Category.create!(name: "Comida simple", is_default: true, category_type: "expense")
    user.expenses.create!(amount: 18_500, date: Date.current, category: category,
                          description: "Café", money_source: user.general_money_source)
    sign_in user

    with_bullet_raising do
      get dashboard_path
    end

    assert_response :success
    assert_select "[data-testid=dashboard-recent-expenses]", text: /Café/
    assert_select "th", text: "Fuente de dinero", count: 0
  end

  test "advanced mode keeps account metrics and advanced navigation" do
    user = detailed_user
    sign_in user

    get dashboard_path

    assert_response :success
    assert_select "[data-testid=dashboard-kpi-accounts]"
    assert_select "[data-testid=dashboard-kpi-simple-balance]", count: 0
    assert_select "a", text: "Efectivo y Cuentas"
    assert_select "a", text: "Tarjetas de Crédito"
    assert_select "a", text: "Transferencias"
    assert_select "a", text: "Día de Balance"
    assert_select "a[href=?]", debt_capacity_path
    assert_select "a", text: "Seguimiento de dinero"
  end

  test "simple mode shows the General balance before the cycle income card" do
    user = simple_user
    general = user.general_money_source
    general.update!(starting_balance: 1_250_000, starting_balance_set_at: Time.current)
    sign_in user

    get dashboard_path

    assert_response :success
    assert_select "[data-testid=dashboard-kpi-simple-balance]", text: /\$1\.250\.000/
    assert_select "a[data-testid=dashboard-kpi-simple-balance][href=?]", my_money_path

    body = response.body
    balance_position = body.index('data-testid="dashboard-kpi-simple-balance"')
    incomes_position = body.index('data-testid="dashboard-kpi-incomes"')
    assert balance_position, "expected the simple balance card"
    assert incomes_position, "expected the incomes card"
    assert_operator balance_position, :<, incomes_position
  end

  test "simple mode hides money source filters from the reports" do
    user = simple_user
    sign_in user

    get reports_transactions_path

    assert_response :success
    assert_select "select[name='money_source_id']", count: 0
  end

  test "advanced mode keeps money source filters in the reports" do
    user = detailed_user
    sign_in user

    get reports_transactions_path

    assert_response :success
    assert_select "select[name='money_source_id']"
  end

  test "simple mode redirects advanced money management routes to the dashboard" do
    user = simple_user
    sign_in user

    [ money_sources_cash_path, transfers_path, reconciliation_path,
      reports_money_sources_path, reports_credit_cards_path, reports_loans_path ].each do |path|
      get path
      assert_redirected_to dashboard_path, "expected #{path} to redirect in simple mode"
    end
  end

  test "advanced mode keeps the money sources report available" do
    user = detailed_user
    sign_in user

    get reports_money_sources_path

    assert_response :success
  end

  test "a user without a selected tracking mode is sent to the tracking choice before the dashboard" do
    user = simple_user
    user.update_columns(money_tracking_mode_selected_at: nil)
    sign_in user

    get dashboard_path

    assert_redirected_to money_tracking_path
  end

  test "simple mode does not offer the account setup step in the dashboard onboarding" do
    user = simple_user
    sign_in user

    get dashboard_path

    assert_response :success
    assert_select "[data-testid=onboarding-card-initial]", count: 0
  end

  test "simple mode shows the initial balance card before Gmail and WhatsApp" do
    user = simple_user
    sign_in user

    get dashboard_path

    assert_response :success
    body = response.body
    balance_position = body.index('data-testid="onboarding-card-balance"')
    gmail_position = body.index('data-testid="onboarding-card-gmail"')
    whatsapp_position = body.index('data-testid="onboarding-card-whatsapp"')

    assert balance_position, "expected the initial balance card"
    assert gmail_position, "expected the Gmail card"
    assert whatsapp_position, "expected the WhatsApp card"
    assert_operator balance_position, :<, gmail_position
    assert_operator gmail_position, :<, whatsapp_position
    assert_select "[data-testid=onboarding-card-initial]", count: 0
  end

  test "simple mode invites the user to configure a zero initial balance" do
    user = simple_user
    sign_in user

    get dashboard_path

    assert_response :success
    assert_select "[data-testid=onboarding-balance-amount]", text: /\$0 COP/
    assert_select "[data-testid=onboarding-balance-configure]"
    assert_select "[data-testid=onboarding-balance-modal]"
  end

  test "simple mode hides the initial balance card once configured" do
    user = simple_user
    general = user.general_money_source
    general.update!(starting_balance: 500_000, starting_balance_set_at: Time.current)
    sign_in user

    get dashboard_path

    assert_response :success
    assert_select "[data-testid=onboarding-card-balance]", count: 0
    assert_select "[data-testid=onboarding-balance-amount]", count: 0
    assert_select "[data-testid=onboarding-balance-modal]", count: 0
    assert_select "[data-testid=onboarding-card-gmail]"
    assert_select "[data-testid=onboarding-card-whatsapp]"
  end

  test "a permanently skipped initial balance removes only that card" do
    user = simple_user
    OnboardingProgress.for_user(user).skip!(:balance)
    sign_in user

    get dashboard_path

    assert_response :success
    assert_select "[data-testid=onboarding-card-balance]", count: 0
    assert_select "[data-testid=onboarding-card-gmail]"
    assert_select "[data-testid=onboarding-card-whatsapp]"
  end

  test "connection cards keep the four-column grid when the initial balance is hidden" do
    user = simple_user
    OnboardingProgress.for_user(user).skip!(:balance)
    sign_in user

    get dashboard_path

    assert_response :success
    assert_select "div.col-lg-4[data-onboarding-column] [data-testid=onboarding-card-gmail]"
    assert_select "div.col-lg-4[data-onboarding-column] [data-testid=onboarding-card-whatsapp]"
    assert_select "div.col-lg-6", count: 0
  end

  test "detailed mode keeps its onboarding steps and does not show the simple balance card" do
    user = detailed_user
    sign_in user

    get dashboard_path

    assert_response :success
    assert_select "[data-testid=onboarding-card-balance]", count: 0
    assert_select "[data-testid=onboarding-card-initial]"
    assert_select "[data-testid=onboarding-card-gmail]"
    assert_select "[data-testid=onboarding-card-whatsapp]"
  end

  test "simple dashboard shows virtual goals without exposing pockets" do
    user = simple_user
    goal = Goal.create!(user: user, name: "Vacaciones dashboard", target_amount: 1_000_000)
    goal.goal_allocations.create!(amount: 250_000, date: Date.current)
    sign_in user

    get dashboard_path

    assert_response :success
    assert_select "body", text: /Vacaciones dashboard/
    assert_select "a", text: /Bolsillo/, count: 0
  end

  test "advanced dashboard keeps the source preload used by the source column" do
    user = detailed_user
    category = Category.create!(name: "Comida avanzada", is_default: true, category_type: "expense")
    source = user.money_sources.create!(name: "Cuenta avanzada", kind: "account", starting_balance: 100_000)
    user.expenses.create!(amount: 9_000, date: Date.current, category: category,
                          description: "Almuerzo", money_source: source)
    sign_in user

    with_bullet_raising do
      get dashboard_path
    end

    assert_response :success
    assert_select "[data-testid=dashboard-recent-expenses]", text: /Cuenta avanzada/
    assert_select "th", text: "Fuente de dinero"
  end

  private

  # Runs the request with Bullet raising so an unused preload fails the test
  # instead of only logging a warning in development.
  def with_bullet_raising
    Bullet.enable = true
    Bullet.raise = true
    yield
  ensure
    Bullet.enable = false
    Bullet.raise = false
  end

  def simple_user
    user = User.create!(name: "Simple Dashboard", email: "simple_dashboard_#{SecureRandom.hex(4)}@example.com",
                        password: "password123")
    user.update!(money_tracking_mode: "simple", money_tracking_mode_selected_at: Time.current)
    user.ensure_general_money_source!
    user
  end

  def detailed_user
    User.create!(name: "Advanced Dashboard", email: "advanced_dashboard_#{SecureRandom.hex(4)}@example.com",
                 password: "password123")
  end
end
