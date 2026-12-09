# frozen_string_literal: true

class Users::SessionsController < Devise::SessionsController
  # Devise probes Warden in require_no_authentication before the create action.
  # That probe can run the passkey strategy and consume the one-time challenge
  # before the real authenticate! call. Guard signed-in users from the session
  # instead and let create perform the single authentication attempt.
  before_action :redirect_authenticated_users, only: :create

  def require_no_authentication
    return if action_name == "create"

    super
  end

  # Warden's failure app re-renders the sign-in form with 422 when a passkey is
  # unknown or belongs to someone else. Those are authentication failures, not
  # invalid forms, so send the visitor back to sign in with a clear message.
  def create
    return super if params[:public_key_credential].blank?

    resource = warden.authenticate(auth_options)

    if resource
      set_flash_message!(:notice, :signed_in)
      sign_in(resource_name, resource)
      respond_with resource, location: after_sign_in_path_for(resource)
    else
      redirect_to passkey_failure_path, alert: passkey_failure_message
    end
  rescue JSON::ParserError, TypeError
    redirect_to passkey_failure_path, alert: passkey_failure_message
  end

  def after_sign_in_path_for(resource)
    if session[:trial_intent] || session[:pending_payment_option_id]
      plans_path
    elsif params[:pwa_unlock].present?
      pwa_unlock_return_path(resource)
    else
      super
    end
  end

  def destroy
    session.delete(:security_reauthenticated_at)
    super
  end

  private

  def redirect_authenticated_users
    return if session["warden.user.user.key"].blank?

    user = warden.user(resource_name)
    return if user.blank?

    redirect_to after_sign_in_path_for(user)
  end

  # A passkey failure that started from the PWA unlock screen must stay there
  # so the user can retry without losing the flow.
  def passkey_failure_path
    params[:pwa_unlock].present? ? pwa_unlock_path : new_user_session_path
  end

  def passkey_failure_message
    message = warden.message

    if message.in?(%i[passkey_not_found passkey_verification_failed webauthn_challenge_expired])
      t("devise.failure.#{message}")
    else
      t("devise.failure.passkey_not_found")
    end
  end

  # After a PWA unlock, return to the path that expired. Devise strips external
  # domains when storing the location; validate it again so a manipulated
  # session value can never become an open redirect. Root, the unlock screen
  # itself and the regular sign-in page are not useful destinations.
  def pwa_unlock_return_path(resource)
    location = stored_location_for(resource)
    return dashboard_path unless safe_local_path?(location)

    path = URI.parse(location).path
    return dashboard_path if path.in?([ "/", pwa_unlock_path, new_user_session_path ])

    location
  end

  def safe_local_path?(location)
    return false if location.blank? || location.include?("\\")
    return false if location.match?(/%(2f|5c)/i) || location.match?(/[[:cntrl:]]/)

    uri = URI.parse(location)
    uri.scheme.nil? && uri.host.nil? && location.start_with?("/") && !location.start_with?("//")
  rescue URI::InvalidURIError
    false
  end

  # Credential guessing is the cheapest attack on the app: check the counter
  # before Devise validates anything. The counter must not depend on the user
  # (a wrong guess must not be able to lock someone out), so it is per IP:
  # limits are loose in dev, strict in production. Names keep the two branch
  # definitions from sharing one rate-limit key.
  rate_limit to: 100, within: 1.minute, only: :create, name: "login",
             store: RateLimitProxy.new, if: -> { !Rails.env.production? }
  rate_limit to: 10, within: 1.minute, only: :create, name: "login",
             store: RateLimitProxy.new, if: -> { Rails.env.production? }
end
