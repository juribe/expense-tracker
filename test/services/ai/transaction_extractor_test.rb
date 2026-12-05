# frozen_string_literal: true

require "test_helper"

module Ai
  class TransactionExtractorTest < ActiveSupport::TestCase
    def extractor
      @extractor ||= Ai::TransactionExtractor.new
    end

    test "cascades cheap then strong so the cheap model can serve the gmail import" do
      assert_equal %i[cheap strong], Ai::Tasks::TransactionExtraction.new.tiers
    end

    test "tells the model today's date and how to use it when the email has no date" do
      today = Date.new(2026, 11, 24)
      messages = Ai::Tasks::TransactionExtraction.new.messages(
        { subject: "Compra", body: "hiciste una compra", categories: [] },
        { today: today }
      )

      assert_match(/use today's\s+date/, messages.first[:content])
      assert_includes messages.last[:content], "Today's date: 2026-11-24"
    end

    def parse(raw, today = Date.current)
      Ai::TransactionExtractor.parse(raw, today: today)
    end

    test "normalizes the canonical purchase example" do
      data = parse(
        {
          "transactions" => [
            {
              "type" => "expense", "amount" => 48_500, "currency" => "COP",
              "merchant" => "Restaurante XYZ", "category" => "restaurants",
              "occurred_at" => "2026-08-23T14:30:00", "confidence" => 0.98,
              "card_last_four" => "1234"
            }
          ],
          "should_ignore" => false, "reason": nil
        }.deep_stringify_keys
      )

      transaction = data[:transactions].first
      assert_equal "expense", transaction[:type]
      assert_equal BigDecimal(48_500.to_s), transaction[:amount]
      assert_equal "COP", transaction[:currency]
      assert_equal "Restaurante XYZ", transaction[:merchant]
      assert_equal "restaurants", transaction[:category]
      assert_equal "1234", transaction[:card_last_four]
      assert_in_delta 0.98, transaction[:confidence], 0.001
      assert_equal false, data[:should_ignore]
    end

    test "keeps multiple transactions in one email" do
      data = parse(
        "transactions" => [
          { "type" => "expense", "amount" => 1000, "merchant" => "A" },
          { "type" => "expense", "amount" => 2000, "merchant" => "B" }
        ]
      )
      assert_equal 2, data[:transactions].size
    end

    test "maps synonyms to the expense type and defaults currency to COP" do
      data = parse("transactions" => [ { "type" => "compra", "amount" => "48.500", "merchant" => "Tienda" } ])
      assert_equal "expense", data[:transactions].first[:type]
      assert_equal BigDecimal(48_500.to_s), data[:transactions].first[:amount]
      assert_equal "COP", data[:transactions].first[:currency]
    end

    test "falls back gracefully on missing optional fields" do
      today = Date.new(2026, 8, 23)
      data = parse({ "transactions" => [ { "type" => "purchase", "amount" => 5000, "merchant" => "Cafe" } ] }, today)

      transaction = data[:transactions].first
      assert_nil transaction[:category]
      assert_equal 0.5, transaction[:confidence]
      assert_nil transaction[:card_last_four]
      assert_match(/\A\d{4}-\d{2}-\d{2}T/, transaction[:occurred_at])
    end

    test "treats a literal null category as unassigned" do
      data = parse("transactions" => [ { "type" => "expense", "amount" => 5000, "merchant" => "EDS",
                                         "category" => "null" } ])

      assert_nil data[:transactions].first[:category]
    end

    # Regression: a PSE payment notification has no merchant name, so the
    # extractor used to drop it and mark the email as failed.
    test "accepts a bank payment without a merchant using the transaction type as description" do
      data = parse(
        "transactions" => [
          {
            "type" => "expense", "amount" => 2_817_668, "currency" => "COP",
            "merchant" => nil, "transaction_type" => "Pago PSE",
            "occurred_at" => "2026-10-21T14:52:19", "confidence" => 0.98,
            "card_last_four" => "4879", "bank" => "DAVIbank"
          }
        ],
        "should_ignore" => false, "reason" => nil
      )

      transaction = data[:transactions].first
      assert_equal "Pago PSE", transaction[:merchant]
      assert_equal BigDecimal(2_817_668.to_s), transaction[:amount]
      assert_equal false, data[:should_ignore]
    end

    test "falls back to a generic description when merchant and transaction type are missing" do
      data = parse("transactions" => [ { "type" => "expense", "amount" => 100 } ])

      assert_equal "Transacción bancaria", data[:transactions].first[:merchant]
    end

    test "raises when transactions are missing or invalid" do
      assert_raises(Ai::TransactionExtractor::ExtractionError) { parse({}) }
      assert_raises(Ai::TransactionExtractor::ExtractionError) do
        parse("transactions" => [ { "merchant" => "Tienda" } ])
      end
      assert_raises(Ai::TransactionExtractor::ExtractionError) do
        parse("transactions" => [])
      end
    end

    test "system prompt lists the user's categories and requires an exact label or null" do
      prompt = Ai::TransactionExtractor.system_prompt(categories: [ "Mercado", "Transporte" ])

      assert_includes prompt, "Mercado"
      assert_includes prompt, "Transporte"
      assert_includes prompt, "null"
      refute_includes prompt, "groceries"
    end

    test "system prompt asks for payment labels and account digits" do
      prompt = Ai::TransactionExtractor.system_prompt

      assert_includes prompt, "transaction_type"
      assert_includes prompt, "account/product number"
    end

    test "system prompt infers the category from the merchant when no label matches literally" do
      prompt = Ai::TransactionExtractor.system_prompt(categories: [ "Domicilios y antojos" ])

      assert_includes prompt, "Domicilios y antojos"
      assert_includes prompt, "PANQUESUDO"
      assert_includes prompt, "infer the category from the merchant"
    end

    test "system prompt reserves null for emails with nothing identifiable" do
      prompt = Ai::TransactionExtractor.system_prompt

      assert_includes prompt, "nothing identifiable"
    end

    test "call sends the user's categories to the AI system prompt" do
      payload = {
        transactions: [ { type: "expense", amount: 48_500, merchant: "SAO" } ],
        should_ignore: false, reason: nil
      }.to_json
      strong = FakeAiProvider.new(responses: [ payload ])

      result = nil
      stub_method(Ai::Providers, :strong, ->(*) { strong }) do
        with_env({ "MISTRAL_API_KEY" => "test-key" }) do
          result = extractor.call(subject: "Compra", body: "SAO $48.500", categories: [ "Mercado" ])
        end
      end

      assert result[:ok?], result[:error].inspect
      system_prompt = strong.calls.first.find { |message| message[:role] == "system" }[:content]
      assert_includes system_prompt, "Mercado"
    end

    test "call fails cleanly without an API key configured" do
      result = with_env({ "MISTRAL_API_KEY" => nil }) do
        extractor.call(subject: "Compra", body: "$10 en tienda")
      end

      assert_not result[:ok?]
      assert_match(/not configured/, result[:error])
    end

    test "call returns parsed transactions through the routing layer" do
      payload = {
        transactions: [ { type: "expense", amount: 48_500, merchant: "Restaurante XYZ",
                          occurred_at: "2026-08-23T14:30:00", confidence: 0.98 } ],
        should_ignore: false, reason: nil
      }.to_json
      strong = FakeAiProvider.new(responses: [ payload ])

      result = nil
      stub_method(Ai::Providers, :strong, ->(*) { strong }) do
        with_env({ "MISTRAL_API_KEY" => "test-key" }) do
          result = extractor.call(subject: "Compra", body: "Te notificamos una compra por $48.500")
        end
      end

      assert result[:ok?], result[:error].inspect
      assert_equal "Restaurante XYZ", result.dig(:data, :transactions, 0, :merchant)
      assert_equal BigDecimal(48_500.to_s), result.dig(:data, :transactions, 0, :amount)

      row = AiRequest.where(task: "transaction_extraction").last
      assert_equal "strong_ai", row.strategy
      assert_equal "ok", row.status
    end

    test "call succeeds for a payment notification without a merchant" do
      payload = {
        transactions: [ { type: "expense", amount: 2_817_668, merchant: nil,
                          transaction_type: "Pago PSE", occurred_at: "2026-10-21T14:52:19",
                          confidence: 0.98, card_last_four: "7273", bank: "DAVIbank" } ],
        should_ignore: false, reason: nil
      }.to_json
      strong = FakeAiProvider.new(responses: [ payload ])

      result = nil
      stub_method(Ai::Providers, :strong, ->(*) { strong }) do
        with_env({ "MISTRAL_API_KEY" => "test-key" }) do
          result = extractor.call(subject: "DAVIbank en Linea", body: "Pago PSE 2,817,668")
        end
      end

      assert result[:ok?], result[:error].inspect
      assert_equal "Pago PSE", result.dig(:data, :transactions, 0, :merchant)
      assert_equal BigDecimal(2_817_668.to_s), result.dig(:data, :transactions, 0, :amount)
    end
  end
end
