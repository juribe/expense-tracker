# frozen_string_literal: true

require "test_helper"

# MetaPixelEvent
# Persisted browser events awaiting delivery to the Meta Pixel.
#
# Methods: record, js_payload
#
# Example: MetaPixelEvent.record(name: "Purchase", event_id: "purchase-1", user: user)
class MetaPixelEventTest < ActiveSupport::TestCase
  setup do
    @user = User.create!(
      email: "meta-pixel-event-#{SecureRandom.hex(4)}@example.com",
      password: "password123",
      password_confirmation: "password123"
    )
  end

  test "records an event with safe custom data" do
    event = MetaPixelEvent.record(
      name: "Purchase",
      event_id: "purchase-1",
      user: @user,
      custom_data: { "value" => 14900.0, "currency" => "COP" }
    )

    assert event.persisted?
    assert_equal "Purchase", event.name
    assert_equal @user, event.user
    assert_nil event.delivered_at
  end

  test "does not duplicate an event with the same id" do
    assert_difference("MetaPixelEvent.count", 1) do
      2.times do
        MetaPixelEvent.record(name: "CompleteRegistration", event_id: "registration-1", user: @user)
      end
    end
  end

  test "rejects custom data that could expose financial information" do
    forbidden = {
      "description" => "Almuerzo",
      "merchant" => "Restaurante",
      "category" => "Comida",
      "amount" => 48_500,
      "balance" => 1_200_000,
      "card_number" => "4111111111111111"
    }

    event = MetaPixelEvent.new(
      name: "FirstExpense",
      event_id: "first-expense-1",
      user: @user,
      custom_data: forbidden
    )

    refute event.valid?
    assert event.errors[:custom_data].any?
  end

  test "serializes only the event name, id and custom data" do
    event = MetaPixelEvent.record(
      name: "FirstExpense",
      event_id: "first-expense-1",
      user: @user
    )

    assert_equal(
      { "name" => "FirstExpense", "event_id" => "first-expense-1", "params" => {} },
      JSON.parse(event.js_payload.to_json)
    )
  end

  test "exposes the pixel id only when it is configured and numeric" do
    with_env("META_PIXEL_ID" => nil) do
      refute MetaPixel.configured?
      assert_nil MetaPixel.pixel_id
    end

    with_env("META_PIXEL_ID" => "not-a-pixel") do
      refute MetaPixel.configured?
    end

    with_env("META_PIXEL_ID" => "123456789012345") do
      assert MetaPixel.configured?
      assert_equal "123456789012345", MetaPixel.pixel_id
    end
  end
end
