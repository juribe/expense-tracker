# frozen_string_literal: true

require "test_helper"

# users/sessions: Devise sign-in flow with rate limiting on #create so a
# script can't brute force credentials (100/min outside production).
class Users::SessionsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = User.create!(name: "Login User", email: "users_sessions_test@example.com", password: "password123")
    @user.confirm
  end

  test "a session expires after the configured timeout" do
    post user_session_path, params: { user: { email: @user.email, password: "password123" } }
    assert_redirected_to root_path

    travel User.timeout_in + 1.minute do
      get dashboard_path

      assert_redirected_to dashboard_path
      assert flash[:timedout]

      follow_redirect!
      assert_redirected_to new_user_session_path
    end
  end

  test "POST rate limits the sign-in attempt after 100 posts in a minute" do
    original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new

    begin
      100.times do
        post user_session_path, params: { user: { email: @user.email, password: "wrong-password" } }
        assert_includes [ 200, 302, 422 ], response.status
      end

      post user_session_path, params: { user: { email: @user.email, password: "wrong-password" } }

      assert_equal 429, response.status
    ensure
      Rails.cache = original_cache
    end
  end

  test "a corrected sign-in attempt keeps working" do
    post user_session_path, params: { user: { email: @user.email, password: "password123" } }

    assert_redirected_to root_path
  end

  test "a timed-out session marks the sign-in page for the PWA unlock screen" do
    post user_session_path, params: { user: { email: @user.email, password: "password123" } }
    assert_redirected_to root_path

    travel User.timeout_in + 1.minute do
      get dashboard_path
      assert_redirected_to dashboard_path
      follow_redirect!
      assert_redirected_to new_user_session_path
      follow_redirect!

      assert_response :success
      assert_select "meta[name='pwa-unlock-redirect'][content='#{pwa_unlock_path}']"
      assert_select "script[src*='pwa_unlock']"
    end
  end

  test "a passkey unlock returns to the original protected path" do
    user = create_confirmed_user(email: "pwa-unlock-return@example.com")
    client = webauthn_client
    sign_in user
    register_passkey(user, client: client)
    delete destroy_user_session_path

    post user_session_path, params: { user: { email: user.email, password: "password123" } }
    assert_redirected_to root_path

    travel User.timeout_in + 1.minute do
      get expenses_path
      assert_redirected_to expenses_path
      follow_redirect!
      assert_redirected_to new_user_session_path
      follow_redirect!
      assert_response :success
      assert_select "meta[name='pwa-unlock-redirect'][content='#{pwa_unlock_path}']"

      get pwa_unlock_path
      assert_response :success

      login_with_passkey(user, client: client, extra_params: { pwa_unlock: "1" })

      assert_redirected_to expenses_path
    end
  end

  test "a passkey unlock without a stored path goes to the dashboard" do
    user = create_confirmed_user(email: "pwa-unlock-dashboard@example.com")
    client = webauthn_client
    sign_in user
    register_passkey(user, client: client)
    delete destroy_user_session_path

    get pwa_unlock_path
    assert_response :success

    login_with_passkey(user, client: client, extra_params: { pwa_unlock: "1" })

    assert_redirected_to dashboard_path
  end

  test "a failed passkey unlock stays on the unlock screen" do
    user = create_confirmed_user(email: "pwa-unlock-failure@example.com")
    user.ensure_webauthn_id!
    client = new_webauthn_client
    client.create(challenge: WebAuthn.configuration.encoder.encode(SecureRandom.random_bytes(32)),
                  rp_id: "localhost", user_verified: true)

    post user_passkey_authentication_options_path
    options = JSON.parse(response.body)
    credential = client.get(challenge: options.fetch("challenge"), rp_id: "localhost",
                            user_verified: true, user_handle: webauthn_user_handle(user))
    post user_session_path, params: { public_key_credential: credential.to_json, pwa_unlock: "1" }

    assert_redirected_to pwa_unlock_path
    assert flash[:alert].present?
    assert_nil session["warden.user.user.key"]
  end

  test "a passkey unlock ignores an external return path" do
    user = create_confirmed_user(email: "pwa-unlock-external@example.com")
    client = webauthn_client
    sign_in user
    register_passkey(user, client: client)
    delete destroy_user_session_path

    session["user_return_to"] = "https://evil.example/phish"

    login_with_passkey(user, client: client, extra_params: { pwa_unlock: "1" })

    assert_redirected_to dashboard_path
  end

  test "a passkey unlock rejects an encoded external return path" do
    user = create_confirmed_user(email: "pwa-unlock-encoded-external@example.com")
    client = webauthn_client
    sign_in user
    register_passkey(user, client: client)
    delete destroy_user_session_path

    session["user_return_to"] = "/%5Cevil.example/phish"

    login_with_passkey(user, client: client, extra_params: { pwa_unlock: "1" })

    assert_redirected_to dashboard_path
  end

  test "a passkey unlock challenge cannot be reused" do
    user = create_confirmed_user(email: "pwa-unlock-replay@example.com")
    client = webauthn_client
    sign_in user
    register_passkey(user, client: client)
    delete destroy_user_session_path

    credential = login_with_passkey(user, client: client, extra_params: { pwa_unlock: "1" })
    assert_redirected_to dashboard_path

    delete destroy_user_session_path
    post user_session_path, params: { public_key_credential: credential.to_json, pwa_unlock: "1" }

    assert_nil session["warden.user.user.key"]
  end

  private

  def create_confirmed_user(email:)
    User.create!(
      name: "Login User",
      email: email,
      password: "password123",
      password_confirmation: "password123",
      confirmed_at: Time.current
    )
  end
end
