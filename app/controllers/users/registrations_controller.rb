# frozen_string_literal: true

class Users::RegistrationsController < Devise::RegistrationsController
  ACCOUNT_DELETION_CONFIRMATION = "ELIMINAR"

  before_action :store_commercial_intent, only: [ :new, :create ]
  before_action :verify_account_deletion!, only: :destroy

  # Devise's default update_resource always demands the current password,
  # even for name-only edits. Only password/e-mail changes keep the
  # confirmation; a blank password updates the remaining profile freely.
  #
  # Closing an account destroys the user and, transitively, every MoneySource.
  # Each source's `outgoing_transfers` / `incoming_transfers` associations are
  # destroyed in turn; loading them lazily per source is an N+1 that Bullet
  # flags (and raises on in development). Eager-load them up front so the
  # cascade stays a single query batch. The redirect lands on the app root
  # (the sign-in screen once signed out) instead of the meaningless /users.
  def destroy
    self.resource = User.with_deletion_dependencies.find(resource.id)
    super
  end

  def new
    remember_signup_attribution
    super
  end

  def create
    super do |resource|
      next unless resource.persisted?

      remember_pending_confirmation(resource)
      record_registration_event(resource)
      session.delete(:signup_attribution)
    end
  end

  # The confirmation screen is reached right after sign-up. The address is read
  # from the session so it can never be supplied or probed through the URL.
  def confirmation_pending
    return redirect_to root_path if user_signed_in?

    # The page already explains the next step, so Devise's generic sign-up
    # notice would only duplicate the message.
    flash.delete(:notice) if flash[:notice] == t("devise.registrations.signed_up_but_unconfirmed")

    @pending_confirmation_email = session[:pending_confirmation_email].to_s
    return if @pending_confirmation_email.present?

    redirect_to new_session_path(resource_name),
                alert: t("auth.registration.confirmation.email_missing")
  end

  protected

  def update_resource(resource, params)
    if sensitive_change?(resource, params)
      resource.update_with_password(params)
    else
      safe_params = params.except(:password, :password_confirmation, :current_password)
      resource.update(safe_params)
    end
  end

  private

  # Closing the account destroys every financial record and is irreversible, so
  # it needs a fresh proof of identity, not just an authenticated session.
  def verify_account_deletion!
    unless current_user.valid_password?(params[:current_password])
      return redirect_to profile_path, alert: t("profile.deletion.password_required")
    end

    unless params[:confirmation].to_s.strip.casecmp?(ACCOUNT_DELETION_CONFIRMATION)
      return redirect_to profile_path, alert: t("profile.deletion.confirmation_required")
    end

    return unless current_user.second_factor_enabled?
    return if second_factor_confirmed?

    redirect_to profile_path, alert: t("profile.deletion.second_factor_required")
  end

  def second_factor_confirmed?
    credential = current_user.totp_credential
    return true if credential&.verify_and_consume!(params[:totp_code])

    RecoveryCode.consume!(current_user, params[:recovery_code]).present?
  end

  def remember_pending_confirmation(resource)
    return unless resource.respond_to?(:confirmed?) && !resource.confirmed?

    session[:pending_confirmation_email] = resource.email
  end

  def remember_signup_attribution
    attribution = SignupAttribution.capture(request)
    return unless attribution.present?

    session[:signup_attribution] = attribution.to_h
  end

  def apply_signup_attribution(resource)
    attribution = SignupAttribution.from_session(session[:signup_attribution])
    return unless attribution.present?

    resource.signup_source = attribution.source
    resource.signup_attribution = attribution.to_h
  end

  def record_registration_event(resource)
    event = MetaPixel::Recorder.registration(resource)
    return unless event

    session[:meta_pixel_event_ids] = (Array(session[:meta_pixel_event_ids]) | [ event.id ])
    session[:meta_pixel_event_owner_id] = resource.id
  end

  # The registration form carries virtual consent fields. Mark the resource so
  # the model validates and records them only for this flow.
  def build_resource(hash = {})
    super
    return unless action_name == "create"

    resource.registration_form = true
    apply_signup_attribution(resource)
  end

  # `admin` is intentionally never permitted here or in account_update_params:
  # the role is not assignable through public sign-up or profile updates.
  def sign_up_params
    params.expect(user: [
      :name,
      :email,
      :password,
      :password_confirmation,
      :terms_accepted,
      :privacy_accepted,
      :marketing_consent
    ])
  end

  def sensitive_change?(resource, params)
    email_changing = params[:email].present? && params[:email] != resource.email
    password_changing = params[:password].present? || params[:password_confirmation].present?

    email_changing || password_changing
  end

  def account_update_params
    params.require(:user).permit(:name, :email, :password, :password_confirmation, :current_password)
  end

  private

  def store_commercial_intent
    session[:trial_intent] = true if params[:trial].present? || params[:trial_intent].present?
    session[:pending_payment_option_id] = params[:payment_option_id] if params[:payment_option_id].present?
  end

  protected

  def after_inactive_sign_up_path_for(resource)
    return user_confirmation_pending_path if resource.inactive_message == :unconfirmed

    super
  end
end
