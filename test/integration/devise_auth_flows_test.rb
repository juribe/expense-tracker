# frozen_string_literal: true

require "test_helper"

class DeviseAuthFlowsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include PublicCmsTestSupport

  setup do
    @user = User.create!(
      name: "Test User",
      email: "auth_flow@example.com",
      password: "password123"
    )
    @user.confirm
  end

  test "sign up page renders the conversion layout and required fields" do
    get new_user_registration_path
    assert_response :success
    assert_select "h1", text: /Empieza a entender a dónde se va tu plata/
    assert_select "h2", text: "Crea tu cuenta gratis"
    assert_select ".auth-benefit", count: 3
    assert_select ".auth-benefit", text: /Ten tus gastos e ingresos en un solo lugar/
    assert_select ".auth-benefit", text: /Registra tus movimientos fácilmente/
    assert_select ".auth-benefit", text: /Visualiza tus hábitos y encuentra oportunidades de ahorro/
    assert_select "#user_name[required]"
    assert_select "#user_name[maxlength='255']"
    assert_select "#user_name[autocomplete='name']"
    assert_select "#user_name[autofocus]", count: 0
    assert_select "#user_email[autocomplete='email']"
    assert_select "#user_password[autocomplete='new-password']"
    assert_select "#user_password_confirmation", count: 0
    assert_select "#user_terms_accepted"
    assert_select "#user_privacy_accepted"
    assert_select "#user_marketing_consent"
    assert_select "a[href='/terminos-y-condiciones']", minimum: 1,
                  text: I18n.t("auth.consents.terms_link", default: "Términos y condiciones")
    assert_select "a[href='/privacidad']", minimum: 1,
                  text: I18n.t("auth.consents.privacy_link", default: "Política de privacidad")
    assert_select "button[type='submit']", text: /Crear mi cuenta gratis/
    assert_select "a[href='#{new_user_session_path}']", text: I18n.t("auth.log_in")
    assert_select "a[href='#{new_user_confirmation_path}']", count: 0
    assert_select "meta[name='description']"
  end

  test "sign up offers one keyboard accessible password visibility toggle" do
    get new_user_registration_path

    assert_select ".auth-toggle", count: 1
    assert_select ".auth-toggle[data-toggle-pw-target='#user_password']"
    assert_select ".auth-toggle[tabindex='-1']", count: 0
    assert_select ".auth-toggle[aria-pressed='false']"
  end

  test "sign up page makes legal consents required and leaves marketing optional" do
    get new_user_registration_path

    assert_select "#user_terms_accepted[required]"
    assert_select "#user_privacy_accepted[required]"
    assert_select "#user_terms_accepted[checked]", count: 0
    assert_select "#user_privacy_accepted[checked]", count: 0
    assert_select "#user_marketing_consent[required]", count: 0
    assert_select "#user_marketing_consent[checked]", count: 0
  end

  test "sign up page renders inside the dedicated auth layout with a simple header" do
    get new_user_registration_path

    assert_response :success
    assert_select "[data-testid='auth-page']", count: 1
    assert_select ".auth-register-header"
    assert_select ".auth-intro-register"
    assert_select ".auth-card form.auth-form"
    assert_select "#main-wrapper", count: 0
  end

  test "sign in page renders inside the dedicated auth layout" do
    get new_user_session_path

    assert_response :success
    assert_select "[data-testid='auth-page']", count: 1
    assert_select ".auth-intro"
    assert_select ".auth-card form.auth-form"
    assert_select "#main-wrapper", count: 0
  end

  test "auth layout brand logo links to the public home" do
    get new_user_session_path

    assert_response :success
    assert_select "a.auth-brand-link[href='#{root_path}']" do
      assert_select "img.auth-brand-logo", count: 2
    end
  end

  test "forgot password page renders inside the dedicated auth layout" do
    get new_user_password_path

    assert_response :success
    assert_select "[data-testid='auth-page']", count: 1
    assert_select ".auth-card form.auth-form"
    assert_select "#main-wrapper", count: 0
  end

  test "reset password page renders inside the dedicated auth layout" do
    token = @user.send_reset_password_instructions
    get edit_user_password_path(reset_password_token: token)

    assert_response :success
    assert_select "[data-testid='auth-page']", count: 1
    assert_select ".auth-card form.auth-form"
    assert_select "#main-wrapper", count: 0
  end

  test "registration edit keeps the signed-in application shell" do
    sign_in @user
    get edit_user_registration_path

    assert_response :success
    assert_select "#main-wrapper", count: 1
    assert_select "[data-testid='auth-page']", count: 0
    assert_select "#user_name[required]"
    assert_select "#user_name[maxlength='255']"
  end

  test "sign up creates an unconfirmed user without asking for password confirmation" do
    assert_difference("User.count", 1) do
      assert_emails 1 do
        post user_registration_path, params: {
          user: {
            name: "Jane Doe",
            email: "jane@example.com",
            password: "password123",
            terms_accepted: "1",
            privacy_accepted: "1",
            marketing_consent: "0"
          }
        }
      end
    end
    user = User.find_by(email: "jane@example.com")
    assert_equal "Jane Doe", user.name
    assert user.valid_password?("password123")
    assert_not user.confirmed?
    assert_equal 2, user.user_consents.legal.count
    assert_equal 1, user.user_consents.marketing.count
    assert_redirected_to user_confirmation_pending_path
  end

  test "sign up lands on a clear confirmation pending page with the email and resend action" do
    post user_registration_path, params: {
      user: {
        name: "Jane Doe",
        email: "jane@example.com",
        password: "password123",
        terms_accepted: "1",
        privacy_accepted: "1",
        marketing_consent: "0"
      }
    }
    assert_redirected_to user_confirmation_pending_path
    follow_redirect!

    assert_response :success
    assert_select "h1", text: "¡Tu cuenta está casi lista!"
    assert_select "[data-testid='confirmation-email']", text: /jane@example.com/
    assert_select ".auth-pending-steps li", count: 3
    assert_select "form[action='#{user_confirmation_path}'] button[type='submit']", text: /Reenviar correo/
    assert_select "a[href='#{new_user_session_path}']", text: /Volver a iniciar sesión/
    assert_select "meta[name='robots'][content*='noindex']"
  end

  test "sign up with an existing email shows the error next to the email field" do
    assert_no_difference("User.count") do
      post user_registration_path, params: {
        user: {
          name: "Jane Doe",
          email: @user.email,
          password: "password123",
          terms_accepted: "1",
          privacy_accepted: "1"
        }
      }
    end

    assert_response :unprocessable_entity
    assert_select "#user_email_error", text: /ya está en uso/
    assert_select "#user_email[value='#{@user.email}']"
    assert_select "#error_explanation"
    assert_select ".auth-error-title", text: "Revisa los datos de tu cuenta:"
  end

  test "sign up without a name shows the error next to the name field" do
    post user_registration_path, params: {
      user: {
        name: "",
        email: "jane@example.com",
        password: "password123",
        terms_accepted: "1",
        privacy_accepted: "1"
      }
    }

    assert_response :unprocessable_entity
    assert_select "#user_name_error", text: /no puede estar en blanco/
    assert_select "#user_name"
  end

  test "sign up with mismatched passwords re-renders the form with an inline password error" do
    assert_no_difference("User.count") do
      post user_registration_path, params: {
        user: {
          name: "Jane Doe",
          email: "jane@example.com",
          password: "password123",
          password_confirmation: "different123",
          terms_accepted: "1",
          privacy_accepted: "1"
        }
      }
    end
    assert_response :unprocessable_entity
    assert_select "#error_explanation"
    assert_select ".alert-danger"
    assert_select "#user_password_error", text: /no coincide/
    assert_select "[data-testid='auth-page']", count: 1
  end

  test "sign in page renders fields, remember me, forgot password and sign up link" do
    get new_user_session_path
    assert_response :success
    assert_select "h1", text: I18n.t("auth.sign_in")
    assert_select "#user_email"
    assert_select "#user_password"
    assert_select "#user_remember_me"
    assert_select "a[href='#{new_user_password_path}']", text: I18n.t("auth.forgot_password")
    assert_select "a[href='#{new_user_registration_path}']", text: I18n.t("auth.sign_up")
    assert_select "a[href='#{new_user_confirmation_path}']", count: 0
  end

  test "sign in page keeps the password form and adds the passkey option below it" do
    get new_user_session_path

    assert_response :success
    assert_select "form.auth-form #user_email"
    assert_select "form.auth-form #user_password"
    assert_select "[data-testid='auth-divider']", text: /O continúa de otra manera/
    assert_select "[data-testid='passkey-login']"
    assert_select "script[type='module'][src*='devise/webauthn']"
  end

  test "sign in with valid credentials redirects to the dashboard" do
    post user_session_path, params: {
      user: { email: @user.email, password: "password123" }
    }
    assert_redirected_to root_path
    follow_redirect!
    assert_equal @user.id, session["warden.user.user.key"].first.first
  end

  test "sign in with invalid credentials re-renders the form with an error" do
    post user_session_path, params: {
      user: { email: @user.email, password: "wrongpassword" }
    }
    assert_response :unprocessable_entity
    assert_select ".alert-danger"
    assert_select "[data-testid='auth-page']", count: 1
  end

  test "forgot password page renders email field and back to sign in link" do
    get new_user_password_path
    assert_response :success
    assert_select "h1", text: I18n.t("auth.forgot_password")
    assert_select "#user_email"
    assert_select "button[type='submit']", text: I18n.t("devise.passwords.send_reset", default: "Enviar enlace de restablecimiento")
    assert_select "a[href='#{new_user_session_path}']", text: I18n.t("auth.back_to_sign_in")
  end

  test "forgot password sends a reset link and shows inline success" do
    assert_emails 1 do
      post user_password_path, params: { user: { email: @user.email } }
    end
    assert_response :success
    assert_select "h1", text: I18n.t("devise.passwords.sent_title", default: "Revisa tu bandeja de entrada")
    assert_select ".alert-success", /correo/
    assert_select ".auth-card .alert-success", count: 1
    assert_select "[data-testid='auth-page']", count: 1
    assert_equal @user.email, ActionMailer::Base.deliveries.last.to.first
  end

  test "forgot password with unknown email shows an error state" do
    assert_no_emails do
      post user_password_path, params: { user: { email: "nobody@example.com" } }
    end
    assert_response :unprocessable_entity
    assert_select "#error_explanation"
  end

  test "reset password page renders new password fields" do
    token = @user.send_reset_password_instructions
    get edit_user_password_path(reset_password_token: token)
    assert_response :success
    assert_select "h1", text: I18n.t("devise.passwords.reset_title", default: "Restablece tu contraseña")
    assert_select "#user_password"
    assert_select "#user_password_confirmation"
    assert_select "button[type='submit']", text: I18n.t("devise.passwords.reset_button", default: "Restablecer contraseña")
  end

  test "reset password updates the password and shows inline success" do
    token = @user.send_reset_password_instructions
    patch user_password_path, params: {
      user: {
        reset_password_token: token,
        password: "newpassword456",
        password_confirmation: "newpassword456"
      }
    }
    assert_response :success
    assert_select "h1", text: I18n.t("devise.passwords.updated_title", default: "Contraseña actualizada")
    assert_select ".alert-success", /contraseña/
    assert_select ".auth-card .alert-success", count: 1
    assert_select "[data-auto-redirect-to='#{root_path}']"
    assert_select "[data-testid='auth-page']", count: 1
    assert @user.reload.valid_password?("newpassword456")
    assert_equal @user.id, session["warden.user.user.key"].first.first
  end

  test "reset password with mismatched confirmation shows errors" do
    token = @user.send_reset_password_instructions
    patch user_password_path, params: {
      user: {
        reset_password_token: token,
        password: "newpassword456",
        password_confirmation: "different456"
      }
    }
    assert_response :unprocessable_entity
    assert_select "#error_explanation"
    assert_not @user.reload.valid_password?("newpassword456")
  end
end
