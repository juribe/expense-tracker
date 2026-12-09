# frozen_string_literal: true

# SignupAttribution
# Classifies where a registration came from using campaign parameters.
# Methods: source, to_h, present?, self.capture, self.from_session
#
# Example: SignupAttribution.capture(request).source # => "meta_ads"
class SignupAttribution
  META_ADS = "meta_ads"
  FACEBOOK = "facebook"
  INSTAGRAM = "instagram"

  FACEBOOK_HOSTS = %w[facebook.com l.facebook.com m.facebook.com].freeze
  INSTAGRAM_HOSTS = %w[instagram.com l.instagram.com].freeze
  ATTRIBUTE_KEYS = %i[fbclid utm_source utm_medium utm_campaign referrer].freeze

  def self.from_session(data)
    return new if data.blank?

    new(**data.symbolize_keys.slice(*ATTRIBUTE_KEYS))
  end

  def self.capture(request)
    new(
      fbclid: request.params[:fbclid],
      utm_source: request.params[:utm_source],
      utm_medium: request.params[:utm_medium],
      utm_campaign: request.params[:utm_campaign],
      referrer: request.referer
    )
  end

  def initialize(fbclid: nil, utm_source: nil, utm_medium: nil, utm_campaign: nil, referrer: nil)
    @fbclid = fbclid.presence
    @utm_source = utm_source.presence
    @utm_medium = utm_medium.presence
    @utm_campaign = utm_campaign.presence
    @referrer = referrer.presence
  end

  def source
    return @source if defined?(@source)

    @source = classify_source
  end

  def to_h
    return {} if source.blank?

    {
      "fbclid" => fbclid,
      "utm_source" => utm_source,
      "utm_medium" => utm_medium,
      "utm_campaign" => utm_campaign,
      "referrer" => referrer
    }.compact_blank
  end

  def present?
    source.present?
  end

  private

  attr_reader :fbclid, :utm_source, :utm_medium, :utm_campaign, :referrer

  def classify_source
    return META_ADS if fbclid.present?
    return FACEBOOK if referred_from?(FACEBOOK_HOSTS)
    return INSTAGRAM if referred_from?(INSTAGRAM_HOSTS)

    utm_source
  end

  def referred_from?(hosts)
    host = referrer_host
    return false if host.blank?

    hosts.any? { |candidate| host == candidate || host.end_with?(".#{candidate}") }
  end

  def referrer_host
    return @referrer_host if defined?(@referrer_host)

    @referrer_host = referrer.present? ? URI.parse(referrer).host : nil
  rescue URI::InvalidURIError
    @referrer_host = nil
  end
end
