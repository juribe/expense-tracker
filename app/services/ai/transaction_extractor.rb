# frozen_string_literal: true

module Ai
  # Extracts structured financial transactions from an email using an LLM with
  # strict JSON output (same Mistral endpoint used by the expense resolver).
  #
  #   result = Ai::TransactionExtractor.new.call(subject:, body:, today: Date.current)
  #     => { ok?: true,
  #          data: { transactions: [ { type:, amount:, currency:, merchant:,
  #                                   category:, occurred_at:, confidence:,
  #                                   card_last_four:, bank:, transaction_type: } ],
  #                  should_ignore: false, reason: nil },
  #          error: nil }
  class TransactionExtractor
    include Expenses::ValueParsing

    AUTO_TYPES = %w[expense].freeze
    KNOWN_TYPES = %w[expense refund reversal failed other].freeze
    DEFAULT_CURRENCY = "COP"
    DEFAULT_MERCHANT = "Transacción bancaria"

    class ExtractionError < StandardError; end

    class << self
      # Validates + normalizes a raw AI payload into the canonical structure.
      # Raises ExtractionError when the payload is unusable.
      def parse(raw, today: Date.current)
        new.parse_payload(raw, today)
      end

      # Shared prompt definition, used by the routing task.
      def system_prompt(categories: [])
        new.send(:system_prompt, categories: categories)
      end
    end

    def parse_payload(raw, today)
      raise ExtractionError, "AI response is not a JSON object" unless raw.is_a?(Hash)

      should_ignore = raw["should_ignore"].nil? ? false : !!raw["should_ignore"]
      reason = normalize_reason(raw["reason"])

      entries = raw["transactions"]
      raise ExtractionError, "missing 'transactions' array" unless entries.is_a?(Array)

      transactions = entries.filter_map { |entry| normalize_transaction(entry, today) }

      if !should_ignore && transactions.empty?
        raise ExtractionError, "no valid transactions extracted"
      end

      {
        transactions: transactions,
        should_ignore: should_ignore || transactions.empty?,
        reason: reason
      }
    end

    def call(subject:, body:, today: Date.current, categories: [])
      result = Ai::Router.call(task: :transaction_extraction,
                               input: { subject: subject, body: body, categories: Array(categories) },
                               context: { today: today })
      return failure(result.error || "AI extraction failed.") unless result.ok?

      { ok?: true, data: result.data, error: nil }
    end

    private

    def failure(message)
      { ok?: false, data: nil, error: message }
    end

    def system_prompt(categories: [])
      category_list = categories.any? ? categories.join(", ") : "(none)"

      <<~PROMPT
        You analyze bank / credit-card notification emails and extract financial transactions.
        Decide whether the email reports money leaving the user's account.
        Rules:
        - Card purchases, debit transactions, approved payments and outgoing bank transfers are expenses.
        - Credit card statements, payment reminders, minimum payment notices, promotions, marketing,
          balance notifications and security alerts must be ignored.
        - Refunds, reversed transactions and failed/declined charges must be reported with their type
          but they do not create expenses.
        - One email may contain several transactions; return one entry per transaction.
        - When the email does not name a merchant (e.g. PSE payments, transfers), set merchant to
          the transaction label shown in the email and also report that label in transaction_type.
        - card_last_four must be the last four digits of the card or account/product number shown
          in the email; never the customer's identification number.
        - Amounts must be positive numbers in the smallest published unit shown by the bank
          ("$48.500" COP means 48500).
        - Use ISO datetimes for occurred_at. When the email does not state a date, use today's
          date from the user message instead of inventing one.
        - Category rules:
          - When no label matches literally, infer the category from the merchant: a recognizable
            merchant selling food, snacks or bakery items (e.g. "PANQUESUDO VILLA CAROL") maps to
            the matching food / snacks category the user has ("Domicilios y antojos" when present).
          - report "null" ONLY for emails with nothing identifiable (no merchant, product or
            transaction label): when the email names any business, product or service, pick the
            closest label from the list instead of null.
        - Category must be exactly one of these labels or null: #{category_list}
        - Never invent, translate, or pluralize a category name.
        Respond with ONLY JSON of the shape:
        {"transactions":[{"type":"expense","amount":48500,"currency":"COP","merchant":"Restaurante XYZ",
          "transaction_type":"Pago PSE","category":null,"occurred_at":"2026-08-23T14:30:00","confidence":0.98,
          "card_last_four":"1234","bank":"Bancolombia"}],
         "should_ignore":false,"reason":null}
        When nothing applies respond with {"transactions":[],"should_ignore":true,"reason":"..."}.
      PROMPT
    end

    # ------------------------------------------------------------- normalization

    def normalize_reason(value)
      value.is_a?(String) ? value.presence : nil
    end

    # LLMs answer the literal string "null" for a missing category. Treat the
    # common placeholders as unassigned instead of a category name.
    PLACEHOLDER_CATEGORIES = %w[null none nil n/a].freeze

    def normalize_category(value)
      text = value.to_s.strip
      return if text.blank?
      return if PLACEHOLDER_CATEGORIES.include?(text.downcase)

      text
    end

    def normalize_transaction(entry, today)
      return nil unless entry.is_a?(Hash)

      amount = parse_amount(entry["amount"])
      return nil if amount.nil?

      merchant = normalize_merchant(entry)
      occurred_at = parse_occurred_at(entry["occurred_at"], today)

      {
        type: normalize_type(entry["type"]),
        amount: amount,
        currency: normalize_currency(entry["currency"]),
        merchant: merchant,
        category: normalize_category(entry["category"]),
        occurred_at: occurred_at.iso8601,
        confidence: normalize_confidence(entry["confidence"]),
        card_last_four: normalize_card(entry["card_last_four"]),
        bank: entry["bank"].to_s.strip.presence
      }
    end

    def parse_amount(value)
      numeric =
        case value
        when Numeric
          value.to_f
        else
          parse_amount_text(value.to_s)
        end
      return nil unless numeric.is_a?(Numeric) && numeric.positive? && numeric.finite?

      BigDecimal(numeric.to_s)
    rescue ArgumentError, TypeError
      nil
    end

    # Handles plain numbers plus Colombian formatting: "48500", "48.500"
    # (thousands) and "48,50" (decimal comma).
    def parse_amount_text(text)
      return 0.0 if text.blank?

      if text.match?(/\A\d{1,3}(?:\.\d{3})+\z/)
        text.delete(".").to_f
      elsif text.match?(/\A\d+(?:,\d{1,2})\z/)
        text.tr(",", ".").to_f
      else
        text.gsub(/[^0-9.\-]/, "").to_f
      end
    end

    def normalize_merchant(entry)
      entry["merchant"].to_s.strip.presence ||
        entry["transaction_type"].to_s.strip.presence ||
        DEFAULT_MERCHANT
    end

    def normalize_type(value)
      type = value.to_s.downcase
      case type
      when "", "purchase", "compra", "debit", "débito", "cargo", "payment", "transfer"
        "expense"
      when *KNOWN_TYPES
        type
      else
        "other"
      end
    end

    def normalize_currency(value)
      currency = value.to_s.strip.upcase
      currency.match?(/\A[A-Z]{3}\z/) ? currency : DEFAULT_CURRENCY
    end

    def normalize_card(value)
      digits = value.to_s.scan(/\d/).join
      digits[-4..]&.then { |last4| last4.length == 4 ? last4 : nil }
    end

    def parse_occurred_at(value, today)
      return Time.zone.now if value.blank?

      Time.zone.parse(value.to_s) || today.beginning_of_day
    rescue ArgumentError, TypeError
      today.beginning_of_day
    end
  end
end
