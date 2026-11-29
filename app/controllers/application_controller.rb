class ApplicationController < ActionController::Base
  helper :mailer
  # Shared page size for every paginated list (expenses, expense candidates,
  # applied payments) so pagination behaves consistently app-wide.
  PER_PAGE = 25

  include Chartkick::Helper
  include PremiumAccess
  include MetaPixelTracking

  layout :layout_for_request

  # Maglev engine controllers inherit ApplicationController (the Maglev editor
  # gate is provided by Maglev itself through `config.is_authenticated`), but
  # the published CMS pages and the sitemap must stay publicly accessible.
  before_action :authenticate_user!, unless: :maglev_request?
  before_action :authorize_maglev_preview!
  before_action :require_membership_selection, if: -> { user_signed_in? }
  before_action :require_money_tracking_selection, if: -> { user_signed_in? }
  before_action :set_page_title, if: -> { request.get? }
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # A stale/invalid CSRF token (e.g. a page left open across a sign-in, or a
  # Turbo-cached form) must not surface as a cryptic JSON 500: send the user
  # back with a clear "please retry" message.
  rescue_from ActionController::InvalidAuthenticityToken do
    redirect_back fallback_location: root_path,
                  alert: t("errors.csrf_retry", default: "Tu sesión cambió. Inténtalo de nuevo.")
  end

  # rescue_from StandardError do |exception|
  #   render json: { status: 'error', message: exception.message }, status: :internal_server_error
  # end

  rescue_from Maglev::Errors::NotAuthorized, with: :redirect_maglev_editor_unauthorized

  before_action :redirect_signed_in_from_cms_home

  def set_page_title
    key = "#{controller_name}-#{action_name}"
    @page_title = I18n.t("page.titles.#{key}", default: nil)
  end

  private

  # The current membership of the signed-in user for dashboards, banners and
  # plan cards.
  def current_membership
    return nil unless user_signed_in?
    user_access.current_membership
  end
  helper_method :current_membership

  # Commercial access questions for the signed-in user. Child controllers and
  # views can use it to decide membership and premium access.
  def user_access
    @user_access ||= PaymentEngine::UserAccess.new(current_user&.id)
  end
  helper_method :user_access

  def money_tracking_simple?
    user_signed_in? && current_user.money_tracking_simple?
  end
  helper_method :money_tracking_simple?

  def money_tracking_detailed?
    user_signed_in? && current_user.money_tracking_detailed?
  end
  helper_method :money_tracking_detailed?

  # The dashboard renewal hero: the user had a membership and currently has
  # no PRO access. Free users without membership history are not prompted.
  def membership_renewal_prompt?
    return false unless user_signed_in?

    user_access.renewal_prompt?
  end
  helper_method :membership_renewal_prompt?

  # Controls the once-per-day membership expiry banner. It is only visible
  # while the membership is active and within the five days before its
  # expiration date.
  def membership_expiry_banner?
    return false unless user_signed_in?
    return false unless user_access.membership_expiring_within_days?(5)
    return false if cookies[:membership_expiry_banner] == Date.current.to_s

    true
  end

  def require_membership_selection
    return unless user_signed_in?
    return unless user_access.need_membership?
    return if allowed_without_membership?

    redirect_to plans_path, alert: "Selecciona una membresía para continuar." and return
  end

  def allowed_without_membership?
    controller_name.in?(%w[
      plans home sessions registrations confirmations passwords
      security_settings passkeys passkey_authentication_options
      passkey_registration_options two_factor_authentications
      second_factor_webauthn_credentials security_key_authentication_options
      security_key_registration_options recovery_code_authentications
      totp_authentications
    ]) ||
      (controller_name == "payment_engine" && action_name == "create") ||
      maglev_request?
  end

  # New users must choose how they follow their money before entering the
  # dashboard. Existing accounts are backfilled as already selected.
  def require_money_tracking_selection
    return if current_user.money_tracking_mode_selected?
    return if allowed_without_money_tracking?

    redirect_to money_tracking_path, alert: t("money_tracking.select_before_continue")
  end

  def allowed_without_money_tracking?
    controller_name == "money_tracking" || allowed_without_membership?
  end

  # Advanced money management (sources, cards, loans, transfers, reconciliation
  # and account setup) is hidden and blocked in the simple flow. Routes and
  # records stay intact.
  def require_detailed_money_tracking
    return if money_tracking_detailed?

    redirect_to dashboard_path, alert: t("money_tracking.advanced_only")
  end

  # Requests handled by the Maglev engine (editor, published pages, sitemap,
  # assets). Maglev applies its own authentication to the editor portion.
  def maglev_request?
    controller_path&.start_with?("maglev/")
  end
  helper_method :maglev_request?

  def prepare_membership_expiry_banner
    return unless membership_expiry_banner?

    @show_membership_expiry_banner = true
    cookies[:membership_expiry_banner] = {
      value: Date.current.to_s,
      expires: 1.day.from_now,
      path: "/"
    }
  end

  before_action :prepare_membership_expiry_banner, if: :user_signed_in?

  # Meta Pixel runs only on consent-gated acquisition pages. The allowed hosts
  # are added to this response's policy rather than to every application page.
  content_security_policy do |policy|
    meta_pixel_csp(policy)
  end

  # Admin-only areas redirect regular users to the dashboard instead of
  # revealing their contents.
  def require_admin!
    return if current_user&.admin?

    redirect_to root_path, alert: t("errors.not_authorized")
  end

  # Maglev CMS editor authorization: the engine calls this method through
  # Devise-enabled Maglev controllers (they inherit ApplicationController).
  # Only users flagged as admin can open the editor, manage pages, upload
  # media and publish content.
  def maglev_editor_allowed?(_site = nil)
    current_user&.admin? == true
  end

  def redirect_maglev_editor_unauthorized
    if user_signed_in?
      redirect_to main_app.root_path, alert: t("errors.not_authorized")
    else
      redirect_to main_app.new_user_session_path
    end
  end

  # The CMS home page (root) would end the marketing page for every visitor.
  # Keep the historical behavior of HomeController#index: signed-in users are
  # taken straight to their dashboard.
  # The engine's preview controller renders the draft working copy of a page,
  # not the published one. It is the only Maglev controller outside the editor
  # gate, so it needs the same admin check.
  def authorize_maglev_preview!
    return unless controller_path == "maglev/page_preview"
    return if current_user&.admin?

    if user_signed_in?
      redirect_to main_app.root_path, alert: t("errors.not_authorized")
    else
      redirect_to main_app.new_user_session_path
    end
  end

  def redirect_signed_in_from_cms_home
    return unless user_signed_in?
    return unless request.path == "/"
    return unless controller_path == "maglev/published_page_preview"
    return if action_name != "index" || request.format != :html

    redirect_to main_app.dashboard_path
  end

  # Signed-out Devise screens (sign in/up, password recovery, confirmations)
  # use the branded auth layout. Profile management stays in the application
  # shell; the password reset action also signs the user in before rendering
  # its success state, so session state is not a reliable discriminator.
  def layout_for_request
    return "application" unless devise_controller?
    return "application" if controller_name == "registrations" && %w[edit update destroy].include?(action_name)

    "auth"
  end
end
