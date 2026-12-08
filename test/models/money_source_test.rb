# frozen_string_literal: true

require "test_helper"

class MoneySourceTest < ActiveSupport::TestCase
  setup do
    @user = User.create!(name: "Test User", email: "money_source_test@example.com", password: "password123")
  end

  def create_source(**overrides)
    @user.money_sources.create!(
      { name: "Savings Account", kind: "account", starting_balance: 1000 }.merge(overrides)
    )
  end

  test "is valid with required attributes" do
    source = MoneySource.new(user: @user, name: "My Account", kind: "account")
    assert source.valid?
  end

  test "several sources without identifier are allowed" do
    create_source(name: "Savings")
    create_source(name: "Checking")
    assert_equal 2, @user.money_sources.count
  end

  test "name is required" do
    source = MoneySource.new(user: @user, kind: "account")
    assert_not source.valid?
    assert_includes source.errors[:name], I18n.t("errors.messages.blank")
  end

  test "kind is required and must be in KINDS" do
    source = MoneySource.new(user: @user, name: "Test")
    assert_not source.valid?
    assert_includes source.errors[:kind], I18n.t("errors.messages.blank")

    source.kind = "invalid"
    assert_not source.valid?
    assert_includes source.errors[:kind], I18n.t("errors.messages.inclusion")
  end

  test "kind is normalized to lowercase" do
    source = create_source(kind: "Account")
    assert_equal "account", source.kind
  end

  test "starting_balance defaults to 0" do
    source = MoneySource.new(user: @user, name: "Test", kind: "account")
    assert_equal BigDecimal("0"), source.starting_balance.to_d
  end

  test "a default zero starting_balance does not mark the source as configured" do
    source = create_source(name: "Zero", starting_balance: 0)

    assert_equal BigDecimal("0"), source.starting_balance.to_d
    assert_nil source.starting_balance_set_at
  end

  test "setting a starting_balance marks the source as configured" do
    source = create_source(starting_balance: 0)

    source.update!(starting_balance: 350_000)

    assert source.starting_balance_set_at.present?
  end

  test "valid KINDS are accepted" do
    MoneySource::KINDS.each do |kind|
      source = create_source(name: "Source #{kind}", kind: kind)
      assert source.persisted?, "expected #{kind} to be valid"
    end
  end

  test "active scope returns only active sources" do
    active = create_source(name: "Active", active: true)
    inactive = create_source(name: "Inactive", active: false)
    assert_includes MoneySource.active, active
    assert_not_includes MoneySource.active, inactive
  end

  test "by_kind scope filters by kind" do
    account = create_source(name: "Account", kind: "account")
    card = create_source(name: "Credit Card", kind: "credit_card")
    assert_includes MoneySource.by_kind("account"), account
    assert_not_includes MoneySource.by_kind("account"), card
  end

  test "balance includes starting_balance plus transactions" do
    source = create_source(starting_balance: 100)
    category = Category.create!(name: "Food")
    source.transactions.create!(user: @user, category: category, amount: -50, date: Date.current, kind: "expense", source: "manual")
    source.transactions.create!(user: @user, category: category, amount: 200, date: Date.current, kind: "income", source: "manual")
    assert_equal BigDecimal("250"), source.reload.balance
  end

  test "allocations are tracked for pockets only" do
    pocket = create_source(name: "Ahorros", kind: "pocket", starting_balance: 6_000_000)
    account = create_source(name: "Cuenta", kind: "account", starting_balance: 6_000_000)
    goal = Goal.create!(user: @user, pocket: pocket, name: "Viaje", target_amount: 20_000_000)
    goal.goal_allocations.create!(pocket: pocket, amount: 5_000_000, date: Date.current)

    assert_equal 5_000_000, pocket.reload.allocated_amount.to_i
    assert_equal 1_000_000, pocket.reload.unallocated_amount.to_i
    assert_equal 0, account.reload.allocated_amount.to_i
    assert_equal account.reload.balance, account.unallocated_amount
  end

  test "destroying a pocket with goals is restricted" do
    pocket = create_source(name: "Ahorros", kind: "pocket", starting_balance: 1_000_000)
    Goal.create!(user: @user, pocket: pocket, name: "Viaje", target_amount: 5_000_000)

    assert_no_difference "MoneySource.count" do
      assert_not pocket.destroy
    end
    assert pocket.errors[:base].any?
  end

  test "destroying an empty pocket works" do
    pocket = create_source(name: "Ahorros", kind: "pocket", starting_balance: 1_000_000)
    pocket.destroy
    assert pocket.destroyed?
  end

  test "balance rolls up child card transactions for debit_card parent" do
    account = create_source(name: "Checking", kind: "account", starting_balance: 500)
    card = create_source(name: "Debit Card", kind: "debit_card", parent: account)
    category = Category.create!(name: "Food")
    card.transactions.create!(user: @user, category: category, amount: -30, date: Date.current, kind: "expense", source: "manual")
    assert_equal BigDecimal("470"), account.reload.balance
  end

  test "balance subtracts outgoing transfers" do
    source_a = create_source(name: "Savings", starting_balance: 1000)
    source_b = create_source(name: "Checking", starting_balance: 0)
    Transfer.create!(user: @user, from_source: source_a, to_source: source_b, amount: 200, date: Date.current)
    assert_equal BigDecimal("800"), source_a.reload.balance
  end

  test "balance adds incoming transfers" do
    source_a = create_source(name: "Savings", starting_balance: 1000)
    source_b = create_source(name: "Checking", starting_balance: 0)
    Transfer.create!(user: @user, from_source: source_a, to_source: source_b, amount: 200, date: Date.current)
    assert_equal BigDecimal("200"), source_b.reload.balance
  end

  test "credit_card balance is negative (debt)" do
    cc = create_source(name: "Visa", kind: "credit_card", starting_balance: 0)
    category = Category.create!(name: "Shopping")
    cc.transactions.create!(user: @user, category: category, amount: -150, date: Date.current, kind: "expense", source: "manual")
    assert_equal BigDecimal("-150"), cc.reload.balance
  end

  test "credit_card? and debit_card?" do
    cc = create_source(name: "Visa", kind: "credit_card")
    dc = create_source(name: "Debit", kind: "debit_card")
    assert cc.credit_card?
    assert_not cc.debit_card?
    assert dc.debit_card?
    assert_not dc.credit_card?
  end

  test "balance_label shows arrow for debit card with parent" do
    account = create_source(name: "Checking", kind: "account")
    card = create_source(name: "Debit", kind: "debit_card", parent: account)
    assert_equal "→ Checking", card.balance_label
  end

  test "balance_label shows formatted amount for non-debit-card" do
    source = create_source(starting_balance: 100)
    assert_match(/\$100/, source.balance_label)
  end

  test "display_name includes bank when present" do
    source = create_source(name: "My Account", bank: "Bancolombia")
    assert_equal "My Account · Bancolombia", source.display_name
  end

  test "display_name omits bank when blank" do
    source = create_source(name: "My Account")
    assert_equal "My Account", source.display_name
  end

  test "parent-child relationship" do
    account = create_source(name: "Checking", kind: "account")
    card = create_source(name: "Debit", kind: "debit_card", parent: account)
    assert_equal account, card.parent
    assert_includes account.children, card
  end

  test "destroying parent nullifies children parent_id" do
    account = create_source(name: "Checking", kind: "account")
    card = create_source(name: "Debit", kind: "debit_card", parent: account)
    account.destroy
    assert_nil card.reload.parent_id
  end

  test "a parent owned by another user is invalid" do
    other_user = User.create!(name: "Other", email: "money_source_foreign_parent@example.com",
                              password: "password123")
    foreign_account = other_user.money_sources.create!(name: "Cuenta Ajena", kind: "account",
                                                       starting_balance: 1_000_000)

    card = MoneySource.new(user: @user, name: "Débito", kind: "debit_card", parent: foreign_account)

    assert_not card.valid?
    assert_includes card.errors[:parent], I18n.t("activerecord.errors.messages.other_user")
  end

  test "a parent owned by the same user is valid" do
    account = create_source(name: "Cuenta Propia", kind: "account")
    card = create_source(name: "Débito", kind: "debit_card", parent: account)

    assert card.valid?
    assert_equal account, card.parent
  end

  test "a money source cannot be its own parent" do
    source = create_source(name: "Solo", kind: "account")
    source.parent_id = source.id

    assert_not source.valid?
  end

  test "loan is a supported kind" do
    assert_includes MoneySource::KINDS, "loan"
    loan = create_source(name: "Car Loan", kind: "loan")
    assert loan.persisted?
  end

  test "loan? and debt? predicates" do
    loan = create_source(name: "Loan", kind: "loan")
    cc = create_source(name: "Visa", kind: "credit_card")
    acct = create_source(name: "Account", kind: "account")
    assert loan.loan?
    assert loan.debt?
    assert cc.debt?
    assert_not acct.debt?
    assert_not cc.loan?
  end

  test "credit_account association" do
    cc = create_source(name: "Visa", kind: "credit_card")
    cc.build_credit_account(credit_limit: 1000, card_brand: "visa", card_last_four: "1234")
    cc.save!
    assert cc.credit_account?
    assert_equal 1000, cc.credit_limit
    assert_equal "1234", cc.card_last_four
    assert_equal "visa", cc.card_brand
  end

  test "used_credit is the positive debt for a credit card" do
    cc = create_source(name: "Visa", kind: "credit_card", starting_balance: 0)
    category = Category.create!(name: "Shopping")
    cc.transactions.create!(user: @user, category: category, amount: -150, date: Date.current, kind: "expense", source: "manual")
    assert_equal BigDecimal("150"), cc.reload.used_credit
  end

  test "used_credit is zero for non-debt sources" do
    acct = create_source(name: "Account", starting_balance: 100)
    assert_equal 0, acct.used_credit
  end

  test "available_credit is credit_limit minus used_credit" do
    cc = create_source(name: "Visa", kind: "credit_card", starting_balance: 0)
    cc.build_credit_account(credit_limit: 1000)
    cc.save!
    category = Category.create!(name: "Shopping")
    cc.transactions.create!(user: @user, category: category, amount: -300, date: Date.current, kind: "expense", source: "manual")
    assert_equal BigDecimal("300"), cc.reload.used_credit
    assert_equal BigDecimal("700"), cc.available_credit
    assert_equal BigDecimal("30"), cc.credit_utilization
  end

  test "outstanding_balance reflects stored loan balance" do
    loan = create_source(name: "Car Loan", kind: "loan")
    loan.build_credit_account(principal_amount: 114, outstanding_balance: 95, installment_count: 72)
    loan.save!
    assert_equal BigDecimal("95"), loan.reload.outstanding_balance
  end

  test "remaining_installments and repayment_progress are derived" do
    loan = create_source(name: "Car Loan", kind: "loan")
    loan.build_credit_account(principal_amount: 100, outstanding_balance: 60, installment_count: 10)
    loan.save!
    loan.reload
    assert_equal 6, loan.remaining_installments
    assert_equal BigDecimal("60"), loan.repayment_progress
  end

  test "display_name includes card brand last four for credit card" do
    cc = create_source(name: "Bancolombia Visa", kind: "credit_card", bank: "Bancolombia")
    cc.build_credit_account(card_last_four: "1234")
    cc.save!
    assert_equal "Bancolombia Visa · Bancolombia · 1234", cc.reload.display_name
  end

  test "account identifier is reduced to last four digits on save" do
    source = create_source(name: "Savings", kind: "account", identifier: "1234567890")
    assert_equal "7890", source.reload.identifier
  end

  test "credit_card identifier is reduced to last four digits on save" do
    source = create_source(name: "Visa", kind: "credit_card", identifier: "4000000000001234")
    assert_equal "1234", source.reload.identifier
  end

  test "loan identifier is reduced to last four digits on save" do
    source = create_source(name: "Car Loan", kind: "loan", identifier: "987654321098")
    source.build_credit_account(principal_amount: 100)
    source.save!
    assert_equal "1098", source.reload.identifier
  end

  test "short identifier remains intact" do
    source = create_source(name: "Savings", kind: "account", identifier: "12")
    assert_equal "12", source.reload.identifier
  end

  test "last_four returns the stored identifier digits" do
    source = create_source(name: "Savings", kind: "account", identifier: "5678")
    assert_equal "5678", source.last_four
  end

  test "last_four uses only the ending digits, never a random slice" do
    source = create_source(name: "Savings", kind: "account", identifier: "9999")
    # Bypass the normalization callback to simulate a legacy over-long value.
    source.update_columns(identifier: "12345678")
    assert_equal "5678", source.last_four
  end

  test "last_four is nil with fewer than four digits" do
    source = create_source(name: "Savings", kind: "account", identifier: "12")
    assert_nil source.last_four
    assert_nil create_source(name: "Cash", kind: "cash").last_four
  end

  test "last_four falls back to the credit card last four" do
    source = create_source(name: "Visa", kind: "credit_card")
    source.build_credit_account(credit_limit: 1000000, card_last_four: "4321")
    source.save!
    assert_equal "4321", source.last_four
  end

  test "payment_origins returns the user's active payment sources ordered, without loans" do
    create_source(name: "Préstamo", kind: "loan")
    create_source(name: "Zapatos store card", kind: "wallet", active: false)
    wallet = create_source(name: "Nequi", kind: "wallet")
    card = create_source(name: "Visa", kind: "credit_card")

    origins = MoneySource.payment_origins(@user)

    assert_equal [ card.id, wallet.id ], origins.map(&:id)
  end

  test "payment_origins isolates users" do
    other = User.create!(name: "Other", email: "other_ms_#{Time.now.to_i}@example.com", password: "password123")
    other.money_sources.create!(name: "Their card", kind: "credit_card")
    mine = create_source(name: "My cash", kind: "cash")

    assert_equal [ mine.id ], MoneySource.payment_origins(@user).map(&:id)
  end

  test "revolving? is true only for loans with the revolving sub_kind" do
    assert create_source(kind: "loan", sub_kind: "revolving").revolving?
    assert_not create_source(kind: "loan", sub_kind: "personal").revolving?
    assert_not create_source(kind: "loan").revolving?
    assert_not create_source(kind: "credit_card").revolving?
  end

  test "used_credit of a revolving loan is the outstanding balance" do
    revolving = create_source(kind: "loan", sub_kind: "revolving", starting_balance: 0)
    revolving.create_credit_account!(outstanding_balance: 8_000_000, credit_limit: 10_000_000)
    revolving.reload

    assert_equal BigDecimal("8_000_000"), revolving.used_credit
    assert_equal BigDecimal("2_000_000"), revolving.available_credit
    assert_equal 80.0, revolving.credit_utilization
  end

  test "amortizing loans and cards keep their previous used_credit semantics" do
    card = create_source(name: "Visa", kind: "credit_card", starting_balance: -8_000_000)
    card.create_credit_account!(outstanding_balance: 1_234, credit_limit: 10_000_000)
    card.reload
    # The card's owed number comes from its balance, never outstanding_balance.
    assert_equal BigDecimal("8_000_000"), card.used_credit

    mortgage = create_source(name: "Hipotecario", kind: "loan", sub_kind: "mortgage", starting_balance: 0)
    mortgage.create_credit_account!(outstanding_balance: 8_000_000, credit_limit: 10_000_000)
    mortgage.reload
    # An amortizing loan has no line: its balance stays 0 and no credit is available.
    assert_equal BigDecimal("0"), mortgage.used_credit
    assert_equal BigDecimal("10_000_000"), mortgage.available_credit
  end

  test "available credit of a revolving loan without a limit stays nil" do
    revolving = create_source(kind: "loan", sub_kind: "revolving", starting_balance: 0)
    revolving.create_credit_account!(outstanding_balance: 8_000_000)

    assert_nil revolving.available_credit
  end

  test "predicado de advertencia de saldo negativo" do
    account = create_source(name: "Acc", kind: "account", starting_balance: 0)
    account.update_column(:cached_balance, -100)
    assert account.negative_balance_warning?

    positive = create_source(name: "Pos", kind: "account", starting_balance: 200)
    assert_not positive.negative_balance_warning?

    cc = create_source(name: "CC", kind: "credit_card", starting_balance: -500)
    assert_not cc.negative_balance_warning?
  end

  test "la advertencia desaparece al registrar el ingreso faltante" do
    account = create_source(name: "Acc", kind: "account", starting_balance: 0)
    account.update_column(:cached_balance, -300)
    assert account.negative_balance_warning?

    tx = account.transactions.create!(user: @user, category: @category, amount: 300, date: Date.current, kind: "income", source: "manual")
    assert_not account.reload.negative_balance_warning?
  end
end
