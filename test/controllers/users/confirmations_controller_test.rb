# frozen_string_literal: true

require "test_helper"

# users/confirmations: resending a confirmation email is rate limited per IP.
class Users::ConfirmationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(
      name: "Confirm User",
      email: "confirm-rate@example.com",
      password: "password123"
    )
  end

  test "POST rate limits confirmation requests after 5 posts in a minute" do
    original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new

    begin
      5.times do
        post user_confirmation_path, params: { user: { email: @user.email } }
        assert_includes [ 200, 302, 303 ], response.status
      end

      post user_confirmation_path, params: { user: { email: @user.email } }

      assert_equal 429, response.status
    ensure
      Rails.cache = original_cache
    end
  end

  test "resending from the confirmation pending page returns to that page" do
    email = "resend-pending-#{SecureRandom.hex(4)}@example.com"

    post user_registration_path, params: {
      user: {
        name: "Reenvío Pendiente",
        email: email,
        password: "password123",
        terms_accepted: "1",
        privacy_accepted: "1"
      }
    }
    assert_redirected_to user_confirmation_pending_path

    assert_emails 1 do
      post user_confirmation_path, params: {
        user: { email: email },
        return_to: "confirmation_pending"
      }
    end

    assert_redirected_to user_confirmation_pending_path
    follow_redirect!
    assert_response :success
    assert_select ".alert-success", text: /nuevo correo de confirmación/
    assert_select "[data-testid='confirmation-email']", text: /#{Regexp.escape(email)}/
  end
end
