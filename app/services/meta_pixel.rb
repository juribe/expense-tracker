# frozen_string_literal: true

# MetaPixel
# Runtime configuration and consent helpers for the Meta advertising pixel.
#
# The pixel stays disabled unless META_PIXEL_ID has a valid numeric value and
# the visitor has granted the tracking consent cookie.
#
# Example: MetaPixel.configured? # => true
module MetaPixel
  PIXEL_ID_PATTERN = /\A\d{5,20}\z/
  CONSENT_COOKIE = "yogasto_tracking_consent"
  CONSENT_GRANTED = "granted"
  CONSENT_DENIED = "denied"

  module_function

  def pixel_id
    ENV["META_PIXEL_ID"].to_s.strip.presence
  end

  def configured?
    pixel_id.to_s.match?(PIXEL_ID_PATTERN)
  end

  def consent_granted?(cookies)
    cookies[CONSENT_COOKIE] == CONSENT_GRANTED
  end

  def consent_decided?(cookies)
    [ CONSENT_GRANTED, CONSENT_DENIED ].include?(cookies[CONSENT_COOKIE])
  end
end
