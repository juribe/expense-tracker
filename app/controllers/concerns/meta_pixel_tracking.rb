# frozen_string_literal: true

# MetaPixelTracking
# Controller helpers for consent-gated Meta Pixel rendering, CSP permissions
# and one-time event delivery.
module MetaPixelTracking
  extend ActiveSupport::Concern

  # Meta's one-click Conversions API gateway sends each browser event to a
  # per-pixel endpoint on AWS ECS or Cloud Run, outside Facebook's domains.
  META_CSP_CONNECT_SOURCES = %w[
    https://connect.facebook.net
    https://www.facebook.com
    https://*.ecs.us-east-1.on.aws
    https://*.ecs.us-east-2.on.aws
    https://*.ecs.us-west-1.on.aws
    https://*.ecs.us-west-2.on.aws
    https://*.ecs.eu-west-1.on.aws
    https://*.a.run.app
    https://*.cloud.run
  ].freeze

  included do
    before_action :clear_foreign_meta_pixel_session

    helper_method :meta_pixel_configured?,
                  :meta_pixel_consent_decided?,
                  :meta_pixel_active?,
                  :meta_pixel_page_type,
                  :meta_pixel_page_view?,
                  :meta_pixel_pending_events_json
  end

  def meta_pixel_configured?
    MetaPixel.configured?
  end

  def meta_pixel_consent_decided?
    MetaPixel.consent_decided?(cookies)
  end

  def meta_pixel_tracking_allowed?
    meta_pixel_configured? && MetaPixel.consent_granted?(cookies)
  end

  def meta_pixel_page_type
    return @meta_pixel_page_type if defined?(@meta_pixel_page_type)

    @meta_pixel_page_type = determine_meta_pixel_page_type
  end

  def meta_pixel_page_view?
    %w[landing features pricing registration].include?(meta_pixel_page_type)
  end

  def meta_pixel_active?
    return false unless request.get? && request.format.html?
    return false unless meta_pixel_tracking_allowed?

    meta_pixel_page_type.present? || meta_pixel_pending_events.any?
  end

  def meta_pixel_pending_events_json
    meta_pixel_claimed_events.map(&:js_payload).to_json
  end

  # Appends the Meta hosts only to the response that actually loads the pixel.
  def meta_pixel_csp(policy)
    return unless meta_pixel_active?

    append_csp_sources(policy, :script_src, %w[https://connect.facebook.net])
    append_csp_sources(policy, :connect_src, META_CSP_CONNECT_SOURCES)
    append_csp_sources(policy, :img_src, %w[https://www.facebook.com https://connect.facebook.net])
  end

  private

  def meta_pixel_pending_events
    return [] unless meta_pixel_tracking_allowed?

    @meta_pixel_pending_events ||= delivery.pending_events
  end

  def meta_pixel_claimed_events
    return [] unless meta_pixel_active?

    @meta_pixel_claimed_events ||= delivery.claim_pending_events
  end

  def delivery
    MetaPixel::Delivery.new(user: current_user, session: session)
  end

  def determine_meta_pixel_page_type
    case [ controller_path, action_name ]
    when [ "home", "pricing" ]
      "pricing"
    when [ "users/registrations", "new" ]
      "registration"
    when [ "plans", "index" ], [ "plans", "checkout_result" ]
      "app"
    when [ "maglev/published_page_preview", "index" ]
      public_cms_page_type
    end
  end

  def public_cms_page_type
    return "landing" if request.path == "/" || request.path == "/finanzas-personales-colombia"
    return "features" if request.path.start_with?("/funciones/")

    nil
  end

  def append_csp_sources(policy, directive, sources)
    key = directive.to_s.tr("_", "-")
    current = Array(policy.directives[key])
    policy.public_send(directive, *(current + sources).uniq)
  end

  # A browser can be used by more than one account. Registration events are
  # kept in the session for the unconfirmed user; never deliver them to a
  # different signed-in account.
  def clear_foreign_meta_pixel_session
    owner_id = session[:meta_pixel_event_owner_id]
    return if owner_id.blank? || !user_signed_in?
    return if current_user.id == owner_id

    session.delete(:meta_pixel_event_ids)
    session.delete(:meta_pixel_event_owner_id)
  end
end
