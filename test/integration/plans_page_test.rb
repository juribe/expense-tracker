# frozen_string_literal: true

require "test_helper"

class PlansPageTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @setting = PaymentEngine::Setting.current
    @setting.update!(
      paid_access_required: true,
      free_trial_enabled: true,
      free_trial_duration_days: 30
    )

    @membership_type = PaymentEngine::MembershipType.find_or_create_by!(code: "PLANS_PAGE") do |type|
      type.name = "Plans Page"
      type.status = "active"
    end

    @monthly = PaymentEngine::PaymentOption.find_or_initialize_by(name: "Mensual")
    @monthly.update!(
      membership_type: @membership_type,
      price: 14_900,
      currency: "COP",
      mode: "recurring",
      interval: "month",
      interval_count: 1,
      trial_days: 0,
      status: "active",
      position: 1,
      access_duration_count: 1,
      access_duration_unit: "month"
    )

    @annual = PaymentEngine::PaymentOption.find_or_initialize_by(name: "Anual")
    @annual.update!(
      membership_type: @membership_type,
      price: 149_900,
      currency: "COP",
      mode: "one_time",
      interval: nil,
      interval_count: nil,
      trial_days: 0,
      status: "active",
      position: 2,
      access_duration_count: 12,
      access_duration_unit: "month"
    )

    @user = User.create!(
      name: "Plans Page User",
      email: "plans-page-#{SecureRandom.hex(6)}@example.com",
      password: "password123"
    )
    sign_in @user
  end

  test "renders the three plans with real prices and the configured trial days" do
    get plans_path

    assert_response :success
    assert_select "article.plans-card--free", count: 1
    assert_includes response.body, "Gratis"
    assert_includes response.body, "Pro mensual"
    assert_includes response.body, "Pro anual"
    assert_includes response.body, "30 días"
    assert_includes response.body, "Siempre gratis"
    assert_includes response.body, "Al terminar tus 30 días de Pro, continuarás con estas funciones sin costo"
    assert_includes response.body, "Este será tu plan al terminar la prueba."
    refute_includes response.body, "SI ACTIVAS LA PRUEBA PRO"
    refute_includes response.body, "plans-features--pro"
    refute_includes response.body, "Este será tu plan cuando termine la prueba"
    assert_includes response.body, "14.900"
    assert_includes response.body, "149.900"
    assert_includes response.body, "Ahorras $28.900 al año"
  end

  test "lists the Pro features included with both paid plans" do
    get plans_path

    assert_response :success
    assert_includes response.body, "Chat financiero con IA"
    assert_includes response.body, "Análisis de gastos y oportunidades de ahorro"
    assert_includes response.body, "Registra gastos automáticamente al recibir correos de tus bancos"
    assert_includes response.body, "Crea gastos por WhatsApp"
    assert_includes response.body, "Herramientas avanzadas de planificación financiera"
  end

  test "checkout buttons carry the InitiateCheckout metadata without a PageView" do
    cookies[:yogasto_tracking_consent] = "granted"

    with_env("META_PIXEL_ID" => "123456789012345") do
      get plans_path
    end

    assert_response :success
    assert_select 'form[data-meta-initiate-checkout="true"]', count: 2
    assert_select 'form[data-meta-value="14900.0"][data-meta-currency="COP"]', count: 1
    assert_select 'form[data-meta-value="149900.0"][data-meta-currency="COP"]', count: 1
    assert_select 'meta[name="meta-pixel-page-view"][content="false"]'
  end

  test "hides the free plan after the user has used it" do
    PaymentEngine::Membership.create!(
      owner: @user,
      membership_type: @membership_type,
      status: "expired",
      source: "trial",
      starts_at: 2.months.ago,
      expires_at: 1.day.ago
    )

    get plans_path

    assert_response :success
    assert_select "article.plans-card--free", count: 0
    assert_includes response.body, "¿Qué pasa cuando termina mi prueba Pro?"
    assert_includes response.body, "no pierdes tu cuenta ni tus datos"
  end

  test "hides the free plan for a paid member" do
    PaymentEngine::Membership.create!(
      owner: @user,
      membership_type: @membership_type,
      status: "active",
      source: "purchase",
      starts_at: 1.week.ago,
      expires_at: 1.month.from_now
    )

    get plans_path

    assert_response :success
    assert_select "article.plans-card--free", count: 0
  end

  test "does not offer free access before the user has a membership" do
    get plans_path

    assert_response :success
    assert_no_match(/Continuar con el plan gratis/, response.body)
    assert_includes response.body, "Este será tu plan al terminar la prueba."
  end

  test "offers the free plan button when paid access is not required and trials are disabled" do
    @setting.update!(paid_access_required: false, free_trial_enabled: false)

    get plans_path

    assert_response :success
    assert_includes response.body, "Continuar con el plan gratis"
    assert_no_match(/Este será tu plan al terminar la prueba/, response.body)
  end

  test "keeps the free plan note over the free button when a trial can be started" do
    @setting.update!(paid_access_required: false, free_trial_enabled: true)

    get plans_path

    assert_response :success
    assert_includes response.body, "Siempre gratis"
    assert_no_match(/Continuar con el plan gratis/, response.body)
  end

  test "highlights an active trial instead of offering a new one" do
    PaymentEngine::Membership.create!(
      owner: @user,
      membership_type: @membership_type,
      status: "active",
      source: "trial",
      starts_at: 2.days.ago,
      expires_at: 28.days.from_now
    )

    get plans_path

    assert_response :success
    assert_select "article.plans-card--free", count: 0
    assert_includes response.body, "Tu prueba Pro está activa"
    assert_no_match(/Comenzar prueba gratis/, response.body)
  end

  test "hides the trial banner when free trials are disabled" do
    @setting.update!(free_trial_enabled: false)

    get plans_path

    assert_response :success
    assert_no_match(/Disfruta de Yogasto Pro gratis/, response.body)
    assert_no_match(/Comenzar prueba gratis/, response.body)
    assert_no_match(/Al terminar tus/, response.body)
  end
end
