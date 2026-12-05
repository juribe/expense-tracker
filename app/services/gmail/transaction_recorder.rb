# frozen_string_literal: true

module Gmail
  # Persists one extracted Gmail transaction as an Expense only when both its
  # category resolves to an existing user category AND the money source is
  # known; anything without either lands as a reviewable ExpenseCandidate.
  # Never creates categories. A `prefill` (Gmail::CategoryPrefill::Prefill)
  # carries the category already resolved for the email, so the recorder does
  # not resolve it twice. A matching transaction rule always outranks that
  # guessed category.
  #
  #   Gmail::TransactionRecorder.new(user: user, gmail_message_id: id, subject: subject)
  #     .call(transaction, money_source: source, prefill: prefill)
  class TransactionRecorder
    Result = Struct.new(:expense, :candidate, keyword_init: true) do
      def expense?
        expense.present?
      end

      def candidate?
        candidate.present?
      end
    end

    def initialize(user:, gmail_message_id:, subject: nil, source: "gmail")
      @user = user
      @gmail_message_id = gmail_message_id.to_s
      @subject = subject.to_s
      @source = source.to_s
    end

    def call(transaction, money_source: nil, prefill: nil)
      transaction = transaction.to_h.symbolize_keys
      category = prefill ? prefill.category : resolve_category(transaction)
      suggestion = prefill&.suggestion
      money_source = MoneySources::DefaultSourceResolver.new(
        user: @user,
        explicit: money_source
      ).resolve
      matching_rule_category = rule_category(transaction, money_source)
      category = matching_rule_category || category
      suggestion = nil if matching_rule_category
      # A real expense without a funding source would breach the money-source
      # rule; the candidate pipeline collects these for review instead.
      if money_source.blank? || category.nil?
        return create_candidate(transaction, money_source, category, suggestion)
      end

      create_expense(transaction, category, money_source, prefer_rules: matching_rule_category.present?)
    end

    private

    # A user-authored rule outranks the category guessed by the import
    # pipeline (AI extraction, AI suggestion or learned classification).
    def rule_category(transaction, money_source)
      probe = Expense.new(user: @user, amount: transaction[:amount],
                          description: transaction[:merchant], money_source: money_source)
      TransactionRules::Applicator.new(@user).matching_category_rule(probe)&.category
    end

    def resolve_category(transaction)
      Categories::ClosestResolver.call(
        user: @user,
        name: transaction[:category],
        activity: transaction[:merchant]
      ).category
    end

    def create_expense(transaction, category, money_source, prefer_rules: false)
      expense = Expenses::Create.call(
        user: @user,
        amount: transaction[:amount],
        description: transaction[:merchant],
        category: category,
        occurred_at: occurred_at_for(transaction),
        source: @source,
        gmail_message_id: @gmail_message_id,
        money_source: money_source,
        prefer_rules: prefer_rules
      )
      Result.new(expense: expense)
    end

    def create_candidate(transaction, money_source, category = nil, suggestion = nil)
      existing = existing_candidate(transaction)
      return Result.new(candidate: existing) if existing

      candidate = ExpenseCandidate.create!(
        user: @user,
        amount: transaction[:amount],
        date: occurred_at_for(transaction).to_date,
        description: transaction[:merchant],
        category: category,
        money_source: money_source,
        source: @source,
        confidence: transaction[:confidence],
        category_suggestion: suggestion.presence,
        original_input: @subject.presence,
        metadata: candidate_metadata(transaction)
      )
      Result.new(candidate: candidate)
    end

    # A message reprocessed after a mid-pipeline failure must not duplicate its
    # review candidate: the same email, amount and date are already represented.
    # Reuse the existing row regardless of its status (pending, confirmed or
    # discarded) so a retry neither reopens nor duplicates the review.
    def existing_candidate(transaction)
      return if @gmail_message_id.blank?

      ExpenseCandidate.where(
        user_id: @user.id,
        amount: transaction[:amount].to_d.abs,
        date: occurred_at_for(transaction).to_date
      ).where("metadata ->> 'gmail_message_id' = ?", @gmail_message_id).first
    end

    def candidate_metadata(transaction)
      {
        "gmail_message_id" => @gmail_message_id,
        "category_hint" => transaction[:category],
        "currency" => transaction[:currency],
        "bank" => transaction[:bank],
        "card_last_four" => transaction[:card_last_four]
      }.compact
    end

    def occurred_at_for(transaction)
      Time.zone.parse(transaction[:occurred_at].to_s) || Time.current
    rescue ArgumentError, TypeError
      Time.current
    end
  end
end
