# frozen_string_literal: true

module MetaPixel
  # MetaPixel::Recorder
  # Persists the advertising events that are later delivered by the browser.
  # Recording is a no-op when the pixel is not configured, and it never raises
  # into the financial workflow that triggered it.
  module Recorder
    module_function

    def registration(user)
      record("CompleteRegistration", "registration-#{user.id}", user)
    end

    def first_expense(expense)
      return unless MetaPixel.configured?
      return unless expense.expense? && expense.user_id

      first_id = Expense.where(user_id: expense.user_id).order(:created_at, :id).limit(1).pick(:id)
      return unless first_id == expense.id

      record("FirstExpense", "first-expense-#{expense.user_id}", expense.user)
    end

    def purchase(purchase_id)
      purchase = PaymentEngine::Purchase.find_by(id: purchase_id)
      return unless purchase&.status == "paid" && purchase.owner.is_a?(User)

      record(
        "Purchase",
        "purchase-#{purchase.id}",
        purchase.owner,
        custom_data: {
          "value" => purchase.amount.to_f,
          "currency" => purchase.currency.to_s
        }
      )
    end

    def record(name, event_id, user, custom_data: {})
      return unless MetaPixel.configured?

      MetaPixelEvent.record(name: name, event_id: event_id, user: user, custom_data: custom_data)
    rescue StandardError => error
      Rails.logger.warn("[MetaPixel] #{name} not recorded: #{error.class}")
      nil
    end
  end
end
