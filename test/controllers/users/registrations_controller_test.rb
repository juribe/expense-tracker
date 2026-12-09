# frozen_string_literal: true

require "test_helper"

class Users::RegistrationsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = User.create!(
      name: "Old Name",
      email: "registrations_ctrl_test@example.com",
      password: "password123"
    )
    @user.confirm
    sign_in @user
  end

  test "PUT /users stays signed in with a changed name without passwords" do
    put user_registration_path, params: {
      user: {
        name: "Nuevo Nombre",
        email: @user.email,
        password: "",
        password_confirmation: "",
        current_password: ""
      }
    }

    assert_redirected_to root_path
    @user.reload
    assert_equal "Nuevo Nombre", @user.name
  end

  test "sign up without legal acceptances is rejected" do
    sign_out :user

    assert_no_difference("User.count") do
      assert_no_difference("UserConsent.count") do
        post user_registration_path, params: {
          user: sign_up_params(terms_accepted: "0", privacy_accepted: "0")
        }
      end
    end

    assert_response :unprocessable_entity
    assert_select "#user_consents_error"
    assert_select "#user_terms_accepted[aria-describedby='user_consents_error']"
    assert_select "#user_privacy_accepted[aria-describedby='user_consents_error']"
    assert_includes response.body, I18n.t("auth.consents.terms_required", default: "Debes aceptar los Términos y condiciones para crear tu cuenta.")
    assert_includes response.body, I18n.t("auth.consents.privacy_required", default: "Debes aceptar la Política de privacidad para crear tu cuenta.")
  end

  test "sign up without a name is rejected" do
    sign_out :user

    assert_no_difference("User.count") do
      post user_registration_path, params: {
        user: sign_up_params(name: "")
      }
    end

    assert_response :unprocessable_entity
    assert_select "#error_explanation"
    assert_includes response.body, I18n.t("errors.messages.blank", default: "no puede estar en blanco")
  end

  test "sign up requires privacy acceptance independently from terms" do
    sign_out :user

    assert_no_difference("User.count") do
      post user_registration_path, params: {
        user: sign_up_params(terms_accepted: "1", privacy_accepted: "0")
      }
    end

    assert_response :unprocessable_entity
    assert_includes response.body, I18n.t("auth.consents.privacy_required", default: "Debes aceptar la Política de privacidad para crear tu cuenta.")
    refute_includes response.body, I18n.t("auth.consents.terms_required", default: "Debes aceptar los Términos y condiciones para crear tu cuenta.")
  end

  test "sign up rejects a password shorter than the minimum" do
    sign_out :user

    assert_no_difference("User.count") do
      post user_registration_path, params: {
        user: sign_up_params(password: "short1234", password_confirmation: "short1234")
      }
    end

    assert_response :unprocessable_entity
  end

  test "sign up requires terms acceptance independently from privacy" do
    sign_out :user

    assert_no_difference("User.count") do
      post user_registration_path, params: {
        user: sign_up_params(terms_accepted: "0", privacy_accepted: "1")
      }
    end

    assert_response :unprocessable_entity
    assert_includes response.body, I18n.t("auth.consents.terms_required", default: "Debes aceptar los Términos y condiciones para crear tu cuenta.")
    refute_includes response.body, I18n.t("auth.consents.privacy_required", default: "Debes aceptar la Política de privacidad para crear tu cuenta.")
  end

  test "sign up records legal acceptances with version, user and timestamp" do
    sign_out :user
    email = "legal-consents-#{SecureRandom.hex(4)}@example.com"

    assert_difference("User.count", 1) do
      assert_difference("UserConsent.count", 3) do
        assert_emails 1 do
          post user_registration_path, params: {
            user: sign_up_params(email: email)
          }
        end
      end
    end

    user = User.find_by!(email: email)
    legal = user.user_consents.legal.order(:consent_type)

    assert_equal %w[privacy terms], legal.map(&:consent_type)
    assert_equal [ "2026-11-29", "2026-11-06" ], legal.map(&:document_version)
    assert legal.all? { |consent| consent.occurred_at.present? }
    assert_equal [ user.id ], legal.map(&:user_id).uniq
  end

  test "sign up records declined marketing consent by default" do
    sign_out :user
    email = "declined-marketing-#{SecureRandom.hex(4)}@example.com"

    post user_registration_path, params: {
      user: sign_up_params(email: email, marketing_consent: "0")
    }

    marketing = User.find_by!(email: email).user_consents.marketing.first

    assert marketing.present?
    refute marketing.granted?
    assert marketing.occurred_at.present?
  end

  test "sign up records granted marketing consent when selected" do
    sign_out :user
    email = "granted-marketing-#{SecureRandom.hex(4)}@example.com"

    post user_registration_path, params: {
      user: sign_up_params(email: email, marketing_consent: "1")
    }

    marketing = User.find_by!(email: email).user_consents.marketing.first

    assert marketing.present?
    assert marketing.granted?
    assert marketing.occurred_at.present?
  end

  test "sign up ignores an admin parameter" do
    sign_out :user

    assert_difference("User.count") do
      assert_emails 1 do
        post user_registration_path, params: {
          user: sign_up_params(
            name: "Sneaky Admin",
            email: "sneaky-admin@example.com",
            admin: true
          )
        }
      end
    end

    refute User.find_by(email: "sneaky-admin@example.com").admin?
  end

  test "profile update ignores an admin parameter" do
    put user_registration_path, params: {
      user: {
        name: @user.name,
        email: @user.email,
        password: "",
        password_confirmation: "",
        current_password: "",
        admin: true
      }
    }

    assert_redirected_to root_path
    refute @user.reload.admin?
  end

  test "email change without the current password is rejected" do
    put user_registration_path, params: {
      user: {
        name: @user.name,
        email: "new-email@example.com",
        password: "",
        password_confirmation: "",
        current_password: ""
      }
    }

    assert_response :unprocessable_entity
    @user.reload
    assert_equal "registrations_ctrl_test@example.com", @user.email
  end

  test "email change with the current password is queued for confirmation" do
    put user_registration_path, params: {
      user: {
        name: @user.name,
        email: "new-email@example.com",
        password: "",
        password_confirmation: "",
        current_password: "password123"
      }
    }

    assert_redirected_to root_path
    @user.reload
    assert_equal "registrations_ctrl_test@example.com", @user.email
    assert_equal "new-email@example.com", @user.unconfirmed_email
  end

  test "deleting the account without the current password is rejected" do
    assert_no_difference("User.count") do
      delete user_registration_path, params: { confirmation: "ELIMINAR" }
    end

    assert_redirected_to profile_path
    assert User.exists?(@user.id)
  end

  test "deleting the account without the confirmation word is rejected" do
    assert_no_difference("User.count") do
      delete user_registration_path, params: { current_password: "password123", confirmation: "BORRAR" }
    end

    assert_redirected_to profile_path
    assert User.exists?(@user.id)
  end

  test "deleting an account without a second factor requires password and word" do
    assert_difference("User.count", -1) do
      delete user_registration_path, params: { current_password: "password123", confirmation: "ELIMINAR" }
    end

    assert_redirected_to root_path
  end

  test "deleting a second-factor account without the code is rejected" do
    @user.create_totp_credential!(secret: TotpCredential.generate_secret)

    assert_no_difference("User.count") do
      delete user_registration_path, params: { current_password: "password123", confirmation: "ELIMINAR" }
    end

    assert_redirected_to profile_path
    assert User.exists?(@user.id)
  end

  test "deleting a second-factor account with a TOTP code succeeds" do
    credential = @user.create_totp_credential!(secret: TotpCredential.generate_secret)
    code = ROTP::TOTP.new(credential.secret).now

    assert_difference("User.count", -1) do
      delete user_registration_path, params: {
        current_password: "password123",
        confirmation: "ELIMINAR",
        totp_code: code
      }
    end

    assert_redirected_to root_path
  end

  test "deleting a second-factor account with a recovery code succeeds" do
    @user.create_totp_credential!(secret: TotpCredential.generate_secret)
    recovery_code = RecoveryCode.generate_for(@user).first

    assert_difference("User.count", -1) do
      delete user_registration_path, params: {
        current_password: "password123",
        confirmation: "ELIMINAR",
        recovery_code: recovery_code
      }
    end

    assert_redirected_to root_path
  end

  test "sign up without password confirmation succeeds with the current password rules" do
    sign_out :user
    email = "no-password-confirmation-#{SecureRandom.hex(4)}@example.com"

    assert_difference("User.count", 1) do
      post user_registration_path, params: {
        user: {
          name: "Sin Confirmación",
          email: email,
          password: "password123",
          terms_accepted: "1",
          privacy_accepted: "1"
        }
      }
    end

    user = User.find_by!(email: email)
    assert user.valid_password?("password123")
    assert_not user.confirmed?
    assert_redirected_to user_confirmation_pending_path
  end

  test "sign up still rejects a password that does not meet the minimum length without confirmation" do
    sign_out :user

    assert_no_difference("User.count") do
      post user_registration_path, params: {
        user: {
          name: "Contraseña Corta",
          email: "short-password-without-confirmation@example.com",
          password: "short",
          terms_accepted: "1",
          privacy_accepted: "1"
        }
      }
    end

    assert_response :unprocessable_entity
    assert_select "#user_password_error"
  end

  test "confirmation pending page shows the address used to sign up" do
    sign_out :user
    email = "pending-email-#{SecureRandom.hex(4)}@example.com"

    post user_registration_path, params: {
      user: {
        name: "Pendiente",
        email: email,
        password: "password123",
        terms_accepted: "1",
        privacy_accepted: "1"
      }
    }

    assert_redirected_to user_confirmation_pending_path
    follow_redirect!

    assert_response :success
    assert_select "[data-testid='confirmation-email']", text: /#{Regexp.escape(email)}/
    assert_select "form[action='#{user_confirmation_path}'] input[name='user[email]'][value='#{email}']"
  end

  test "confirmation pending page without a pending sign up redirects to sign in" do
    sign_out :user

    get user_confirmation_pending_path

    assert_redirected_to new_user_session_path
    follow_redirect!
    assert_response :success
    assert_select ".alert-danger"
  end

  test "sign up stores Meta Ads attribution from fbclid and UTM parameters" do
    sign_out :user
    params = sign_up_params(email: "meta-attribution-#{SecureRandom.hex(4)}@example.com")

    get new_user_registration_path(
      fbclid: "fb-123",
      utm_source: "facebook",
      utm_medium: "cpc",
      utm_campaign: "registros"
    ), headers: { "HTTP_REFERER" => "https://l.facebook.com/" }

    assert_response :success

    post user_registration_path, params: { user: params }

    user = User.find_by!(email: params[:email])
    assert_equal "meta_ads", user.signup_source
    assert_equal "fb-123", user.signup_attribution["fbclid"]
    assert_equal "facebook", user.signup_attribution["utm_source"]
    assert_equal "cpc", user.signup_attribution["utm_medium"]
    assert_equal "registros", user.signup_attribution["utm_campaign"]
    assert_equal "https://l.facebook.com/", user.signup_attribution["referrer"]
  end

  test "sign up stores a Facebook referral when there is no fbclid" do
    sign_out :user
    params = sign_up_params(email: "facebook-referral-#{SecureRandom.hex(4)}@example.com")

    get new_user_registration_path, headers: { "HTTP_REFERER" => "https://www.facebook.com/" }

    assert_response :success

    post user_registration_path, params: { user: params }

    user = User.find_by!(email: params[:email])
    assert_equal "facebook", user.signup_source
  end

  test "sign up without external attribution leaves the source empty" do
    sign_out :user
    params = sign_up_params(email: "no-attribution-#{SecureRandom.hex(4)}@example.com")

    get new_user_registration_path

    assert_response :success

    post user_registration_path, params: { user: params }

    user = User.find_by!(email: params[:email])
    assert_nil user.signup_source
    assert_equal({}, user.signup_attribution)
  end

  private

  def sign_up_params(overrides = {})
    {
      name: "Consent User",
      email: "consent-#{SecureRandom.hex(4)}@example.com",
      password: "password123",
      password_confirmation: "password123",
      terms_accepted: "1",
      privacy_accepted: "1"
    }.merge(overrides)
  end
end
