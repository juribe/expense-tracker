# frozen_string_literal: true

require "test_helper"

# Pwa::UnlocksController serves the passkey-only reauthentication screen for
# the installed PWA. It must stay public, avoid account data and keep a safe
# return path for the existing Devise flow.
class Pwa::UnlocksControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = User.create!(
      name: "Unlock Account",
      email: "pwa-unlock-controller@example.com",
      password: "password123",
      password_confirmation: "password123",
      confirmed_at: Time.current
    )
  end

  test "renders the passkey unlock screen without account data" do
    get pwa_unlock_path

    assert_response :success
    assert_select "h1", text: I18n.t("pwa.unlock.heading")
    assert_select "form[action='#{user_session_path}'][method='post']"
    assert_select "input[type='hidden'][name='pwa_unlock'][value='1']"
    assert_select "[data-testid='passkey-login']"
    assert_select "a[href='#{new_user_session_path}']", text: I18n.t("pwa.unlock.alternative")
    assert_select "meta[name='robots'][content='noindex, nofollow']"
    assert_no_match(/#{Regexp.escape(@user.email)}/, response.body)
    assert_no_match(/#{Regexp.escape(@user.name)}/, response.body)
  end

  test "redirects a signed-in user to the dashboard" do
    sign_in @user

    get pwa_unlock_path

    assert_redirected_to dashboard_path
  end

  test "stores the dashboard as the fallback return path" do
    get pwa_unlock_path

    assert_equal dashboard_path, session["user_return_to"]
  end

  test "keeps the return path stored by the expired session" do
    get expenses_path
    assert_redirected_to new_user_session_path
    assert_equal expenses_path, session["user_return_to"]

    get pwa_unlock_path

    assert_equal expenses_path, session["user_return_to"]
  end

  test "does not cache the unlock response" do
    get pwa_unlock_path

    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
  end
end
