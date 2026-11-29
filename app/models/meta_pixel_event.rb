# frozen_string_literal: true

# MetaPixelEvent
# A browser event waiting to be sent to Meta Pixel.
#
# Associations: belongs_to :user (optional)
# Methods: record, js_payload
#
# Example: MetaPixelEvent.record(name: "FirstExpense", event_id: "first-expense-1", user: user)
class MetaPixelEvent < ApplicationRecord
  EVENT_NAMES = %w[CompleteRegistration FirstExpense Purchase].freeze
  # Only non-sensitive, advertising-relevant fields may reach Meta, and each
  # event has its own allowlist. Expense amounts, merchants, descriptions,
  # categories, balances and account data are deliberately absent.
  ALLOWED_CUSTOM_DATA_KEYS = {
    "CompleteRegistration" => [],
    "FirstExpense" => [],
    "Purchase" => %w[value currency]
  }.freeze

  belongs_to :user, optional: true

  validates :name, presence: true, inclusion: { in: EVENT_NAMES }
  validates :event_id, presence: true, uniqueness: true, length: { maximum: 255 }
  validate :custom_data_is_safe

  scope :pending, -> { where(delivered_at: nil) }

  def self.record(name:, event_id:, user: nil, custom_data: {})
    create!(name: name, event_id: event_id, user: user, custom_data: custom_data)
  rescue ActiveRecord::RecordNotUnique
    find_by!(event_id: event_id)
  rescue ActiveRecord::RecordInvalid => error
    Rails.logger.warn("[MetaPixel] event not recorded: #{error.class}")
    nil
  end

  def js_payload
    { name: name, event_id: event_id, params: custom_data }
  end

  private

  def custom_data_is_safe
    unless custom_data.is_a?(Hash)
      errors.add(:custom_data, "must be an object")
      return
    end

    allowed = ALLOWED_CUSTOM_DATA_KEYS.fetch(name, [])
    unsupported = custom_data.keys.map(&:to_s) - allowed
    errors.add(:custom_data, "contains unsupported keys: #{unsupported.join(', ')}") if unsupported.any?
  end
end
