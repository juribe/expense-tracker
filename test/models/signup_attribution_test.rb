# frozen_string_literal: true

require "test_helper"

class SignupAttributionTest < ActiveSupport::TestCase
  test "classifies a fbclid as Meta Ads" do
    attribution = SignupAttribution.new(fbclid: "fb-123")

    assert_equal "meta_ads", attribution.source
    assert_equal({ "fbclid" => "fb-123" }, attribution.to_h)
  end

  test "classifies Facebook referrals" do
    [ "https://www.facebook.com/", "https://l.facebook.com/" ].each do |referrer|
      assert_equal "facebook", SignupAttribution.new(referrer: referrer).source
    end
  end

  test "classifies Instagram referrals" do
    assert_equal "instagram",
                 SignupAttribution.new(referrer: "https://www.instagram.com/").source
  end

  test "uses the UTM source when there is no referral" do
    assert_equal "google", SignupAttribution.new(utm_source: "google").source
  end

  test "ignores internal referrals" do
    attribution = SignupAttribution.new(referrer: "https://yogasto.co/users/sign_up")

    assert_nil attribution.source
    assert_equal({}, attribution.to_h)
  end

  test "leaves the source empty without signals" do
    attribution = SignupAttribution.new

    assert_nil attribution.source
    assert_equal({}, attribution.to_h)
  end

  test "restores the attribution from a session hash" do
    attribution = SignupAttribution.from_session(
      "fbclid" => "abc",
      "utm_source" => "facebook"
    )

    assert_equal "meta_ads", attribution.source
    assert_equal "abc", attribution.to_h["fbclid"]
    assert_equal "facebook", attribution.to_h["utm_source"]
  end
end
