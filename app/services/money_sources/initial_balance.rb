# frozen_string_literal: true

module MoneySources
  # Records the current money the user has in the General source used by
  # simple tracking. The value is stored as that source's opening balance
  # (never as an income transaction), so reports of income stay untouched
  # while the available balance reflects the user's starting point.
  #
  # Existing movements are taken into account: entering the current amount
  # always leaves the available balance exactly at that amount, even when the
  # user configures it after using the app for a while.
  #
  #   MoneySources::InitialBalance.new(user: user, amount: "1.250.000").call
  class InitialBalance
    Result = Struct.new(:success, :source, :errors, keyword_init: true) do
      def success?
        success
      end
    end

    def initialize(user:, amount:)
      @user = user
      @amount = amount
    end

    def call
      return failure(simple_only_error) unless @user&.money_tracking_simple?

      amount = parsed_amount
      return failure(invalid_amount_error) unless amount && amount >= 0

      source = General.ensure_for(@user)
      update_source(source, amount)

      Result.new(success: true, source: source, errors: [])
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotSaved => e
      failure(e.record&.errors&.full_messages)
    end

    private

    def parsed_amount
      value = MoneyFormat.normalize(@amount.to_s)
      return nil if value.blank?

      BigDecimal(value.to_s)
    rescue ArgumentError, TypeError
      nil
    end

    def update_source(source, amount)
      ActiveRecord::Base.transaction do
        source.lock!
        delta = amount - source.balance
        source.update!(
          starting_balance: source.starting_balance.to_d + delta,
          starting_balance_set_at: Time.current
        )
      end
    end

    def failure(errors)
      Result.new(success: false, source: nil, errors: Array(errors))
    end

    def invalid_amount_error
      I18n.t("onboarding.balance.invalid_amount")
    end

    def simple_only_error
      I18n.t("money_tracking.simple_only")
    end
  end
end
