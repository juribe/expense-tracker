# frozen_string_literal: true

require "test_helper"

# MetaPixelTrackingTest
# Verifies the public pixel bootstrap, CSP permissions, consent gating and the
# server-side events that are delivered to the browser exactly once.
class MetaPixelTrackingTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include PublicCmsTestSupport

  PIXEL_ID = "123456789012345"

  def with_pixel
    with_env("META_PIXEL_ID" => PIXEL_ID) { yield }
  end

  def grant_tracking
    cookies[:yogasto_tracking_consent] = "granted"
  end

  def deny_tracking
    cookies[:yogasto_tracking_consent] = "denied"
  end

  test "does not render the pixel when META_PIXEL_ID is missing" do
    grant_tracking

    with_env("META_PIXEL_ID" => nil) do
      get pricing_path
    end

    assert_response :success
    assert_select 'meta[name="meta-pixel-id"]', count: 0
    assert_select 'script[src*="meta_pixel"]', count: 0
    assert_select "[data-tracking-consent-reset]", count: 0
    refute_includes response.headers["Content-Security-Policy"].to_s, "connect.facebook.net"
  end

  test "initializes the pixel on acquisition pages with consent and CSP permissions" do
    grant_tracking

    with_pixel do
      get pricing_path
    end

    assert_response :success
    assert_select 'meta[name="meta-pixel-id"][content="123456789012345"]'
    assert_select 'meta[name="meta-pixel-page-type"][content="pricing"]'
    assert_select 'meta[name="meta-pixel-page-view"][content="true"]'
    assert_select 'script[src*="meta_pixel"]', count: 1

    policy = response.headers["Content-Security-Policy"]
    assert_includes policy, "script-src 'self' https://connect.facebook.net"
    assert_includes policy, "connect-src 'self' https://connect.facebook.net https://www.facebook.com"
    # Meta's one-click Conversions API gateway posts to per-pixel hosts outside
    # Facebook's domains, so CSP must allow its AWS and Cloud Run gateways.
    assert_includes policy, "https://*.ecs.us-east-1.on.aws"
    assert_includes policy, "https://*.cloud.run"
    assert_includes policy, "img-src 'self' data: https://www.facebook.com"
  end

  test "marks the CMS home page as a landing page with PageView" do
    create_maglev_site!
    grant_tracking

    with_pixel do
      get "/"
    end

    assert_response :success
    assert_select 'meta[name="meta-pixel-page-type"][content="landing"]'
    assert_select 'meta[name="meta-pixel-page-view"][content="true"]'
    assert_select 'script[src*="meta_pixel"]', count: 1
  end

  test "renders the cookie settings link in the shared public footer" do
    with_pixel do
      get pricing_path
    end

    assert_response :success
    assert_select ".footer-bottom [data-tracking-consent-reset]", count: 1
    assert_select ".tracking-consent-control", count: 0
  end

  test "renders the cookie settings link in the CMS footer" do
    create_maglev_site!

    with_pixel do
      get "/"
    end

    assert_response :success
    assert_select ".site-footer .footer-bottom [data-tracking-consent-reset]", count: 1
    assert_select ".tracking-consent-control", count: 0
  end

  test "renders the cookie settings link in the profile and not in the app footer" do
    user = create_user
    sign_in user

    with_pixel do
      get profile_path
    end

    assert_response :success
    assert_select ".quick-link[data-tracking-consent-reset]", count: 1
    assert_select "footer [data-tracking-consent-reset]", count: 0
  end

  test "renders the cookie settings link below the Devise form" do
    with_pixel do
      get new_user_session_path
    end

    assert_response :success
    assert_select ".auth-card [data-tracking-consent-reset]", count: 1
    assert_select ".tracking-consent-control", count: 0
  end

  test "does not render the pixel before consent is granted" do
    with_pixel do
      get pricing_path
    end

    assert_response :success
    assert_select 'meta[name="meta-pixel-id"]', count: 0
    assert_select 'script[src*="meta_pixel"]', count: 0
    refute_includes response.headers["Content-Security-Policy"].to_s, "connect.facebook.net"
    assert_select "[data-tracking-consent]", count: 1
  end

  test "does not render the pixel when tracking is rejected" do
    deny_tracking

    with_pixel do
      get pricing_path
    end

    assert_response :success
    assert_select 'meta[name="meta-pixel-id"]', count: 0
    assert_select 'script[src*="meta_pixel"]', count: 0
    assert_select "[data-tracking-consent]", count: 0
  end

  test "does not record CompleteRegistration when sign up fails" do
    grant_tracking
    email = "meta-pixel-failed-#{SecureRandom.hex(4)}@example.com"

    with_pixel do
      assert_no_difference("MetaPixelEvent.count") do
        post user_registration_path, params: {
          user: {
            name: "Meta Pixel",
            email: email,
            password: "password123",
            password_confirmation: "password123",
            terms_accepted: "0",
            privacy_accepted: "1"
          }
        }
      end
    end

    assert_response :unprocessable_entity
    refute_includes response.body, "CompleteRegistration"
  end

  test "records CompleteRegistration once after a successful sign up and delivers it once" do
    grant_tracking
    email = "meta-pixel-success-#{SecureRandom.hex(4)}@example.com"

    with_pixel do
      assert_difference("MetaPixelEvent.where(name: 'CompleteRegistration').count", 1) do
        post user_registration_path, params: {
          user: {
            name: "Meta Pixel",
            email: email,
            password: "password123",
            password_confirmation: "password123",
            terms_accepted: "1",
            privacy_accepted: "1"
          }
        }
      end

      assert_redirected_to user_confirmation_pending_path
      event = MetaPixelEvent.find_by!(event_id: "registration-#{User.find_by!(email: email).id}")
      assert_nil event.delivered_at

      follow_redirect!
      assert_response :success
      assert_select 'script[src*="meta_pixel"]', count: 1
      assert_includes response.body, "CompleteRegistration"
      refute_nil event.reload.delivered_at

      get user_confirmation_pending_path
      assert_response :success
      refute_includes response.body, "CompleteRegistration"
      assert_equal 1, MetaPixelEvent.where(name: "CompleteRegistration").count
    end
  end

  test "records FirstExpense only for the first expense and delivers it once" do
    user = create_user
    category = Category.create!(name: "Comida", user: user, category_type: "expense", is_default: false)
    sign_in user
    grant_tracking

    with_pixel do
      assert_difference("MetaPixelEvent.where(name: 'FirstExpense').count", 1) do
        post expenses_path, params: {
          expense: {
            amount: "45000",
            description: "Almuerzo",
            date: Date.current.iso8601,
            category_id: category.id
          }
        }
      end
      assert_redirected_to expenses_path

      assert_no_difference("MetaPixelEvent.where(name: 'FirstExpense').count") do
        post expenses_path, params: {
          expense: {
            amount: "18000",
            description: "Café",
            date: Date.current.iso8601,
            category_id: category.id
          }
        }
      end

      event = MetaPixelEvent.find_by!(event_id: "first-expense-#{user.id}")
      assert_equal({}, event.custom_data)

      get expenses_path
      assert_response :success
      assert_select 'meta[name="meta-pixel-page-view"][content="false"]'
      assert_includes response.body, "FirstExpense"
      refute_nil event.reload.delivered_at

      get expenses_path
      assert_response :success
      refute_includes response.body, "FirstExpense"
      assert_equal 1, MetaPixelEvent.where(name: "FirstExpense").count
    end
  end

  private

  def create_user
    User.create!(
      email: "meta-pixel-user-#{SecureRandom.hex(4)}@example.com",
      password: "password123",
      password_confirmation: "password123",
      confirmed_at: Time.current,
      financial_cycle_start_day: 1,
      debt_capacity_target_percentage: 50,
      debt_capacity_alert_percentage: 80,
      money_tracking_mode: "simple",
      money_tracking_mode_selected_at: Time.current
    )
  end
end
