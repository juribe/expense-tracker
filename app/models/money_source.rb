# frozen_string_literal: true

# MoneySource
# Common financial-source entity (account, debit_card, credit_card, cash,
# wallet, pocket, loan). Credit/debt-specific details live on a CreditAccount.
# A pocket is generic assigned-money within the user's assets ("Bolsillo"):
# it is never a payment source (money must be moved out to a real account
# first) and it cannot pay a debt directly.
#
# Associations: belongs_to :user/parent, has_many children/transactions/
#   recurring_templates/outgoing_transfers/incoming_transfers, has_one :credit_account,
#   has_one :recognition (Source Recognition identifiers)
# Methods: balance, used_credit, available_credit, debt?, credit_card?, loan?,
#   payment_source?, funding_source?, debt_payment_target?
#
# Example: source.used_credit
class MoneySource < ApplicationRecord
  # Removed sources are archived instead of hard-deleted when they own
  # financial history. Every list/selector uses non-archived sources by
  # default; `with_deleted` reaches the preserved record when needed.
  default_scope { where(deleted_at: nil) }

  KINDS = %w[account debit_card credit_card cash wallet pocket loan general].freeze

  include Reconciliation::Invalidatable
  # Flavor within a kind, set by the wizard's loan step / statement import.
  # For loans it drives the capabilities below (revolving disburses money,
  # the rest are debts only); other kinds leave it nil.
  SUB_KINDS = %w[revolving personal vehicle mortgage education business].freeze
  # Kinds that can directly pay an expense. Credit cards pay AND receive
  # debt payments (two independent roles). Pockets are deliberately excluded:
  # their money is assigned, so it must be moved back to a real account
  # before it can be spent.
  PAYMENT_KINDS = %w[cash account debit_card wallet credit_card general].freeze

  # Kinds whose MANUAL operations must not leave a negative balance
  # (gasto/retiro/transferencia de formularios web). Automatic imports
  # (gmail, statement_file, whatsapp...) are exempt so real detected expenses
  # always register, even with insufficient balance. Debt kinds
  # (credit_card, loan) are never guarded: their negative balance IS the debt.
  BALANCE_GUARDED_KINDS = %w[account debit_card cash wallet pocket].freeze

  belongs_to :user
  belongs_to :parent, class_name: "MoneySource", optional: true
  # Optional financial institution: the global FinancialInstitution catalog
  # or the user's own CustomFinancialInstitution. Never replaces the source's
  # own name/alias, kind or last-four identifier — it only ties the source to
  # the entity behind it (and to the user's private institution recognition
  # settings). Cash and unattributed sources keep working with nil.
  belongs_to :institution, polymorphic: true, optional: true
  has_many :children, class_name: "MoneySource", foreign_key: :parent_id, dependent: :nullify
  has_many :transactions, dependent: :nullify
  has_many :recurring_templates, dependent: :nullify
  has_many :outgoing_transfers, class_name: "Transfer", foreign_key: :from_source_id, dependent: :destroy
  has_many :incoming_transfers, class_name: "Transfer", foreign_key: :to_source_id, dependent: :destroy
  # Deleting a pocket that still backs goals is blocked: the user removes the
  # goals first so nothing disappears silently.
  has_many :goals, class_name: "Goal", foreign_key: :pocket_id, dependent: :restrict_with_error
  has_many :goal_allocations, class_name: "GoalAllocation", foreign_key: :pocket_id, dependent: :delete_all
  has_one :credit_account, dependent: :destroy
  has_many :payments, foreign_key: :money_source_id, dependent: :restrict_with_error
  has_one :credit_projection, dependent: :destroy
  has_many :credit_scenarios, dependent: :destroy
  has_many :credit_extra_payments, dependent: :destroy
  has_one :recognition, class_name: "MoneySourceRecognition", dependent: :destroy
  has_many :gmf_monthly_accumulators, dependent: :destroy
  has_many :recognition_identifiers, through: :recognition, source: :recognition_identifiers

  # Whether an institution is (or is being) attached. Defined explicitly so
  # the predicate never depends on the built-in association predicate.
  def institution?
    institution_id.present? && institution_type.present?
  end

  accepts_nested_attributes_for :credit_account, allow_destroy: true

  validates :name, presence: true
  validates :kind, presence: true, inclusion: { in: KINDS }
  validates :sub_kind, inclusion: { in: SUB_KINDS }, allow_blank: true
  validates :starting_balance, numericality: true
  validates :gmf_exempt, inclusion: { in: [ true, false ] }
  validates :general, inclusion: { in: [ true, false ] }
  validates :general, uniqueness: { scope: :user_id, conditions: -> { where(deleted_at: nil) } }, if: :general?
  validate :institution_belongs_to_owner, if: :institution?
  validate :parent_belongs_to_user
  validate :parent_must_not_be_self
  validate :gmf_exempt_only_for_eligible_accounts

  scope :with_deleted, -> { unscope(where: :deleted_at) }
  scope :active, -> { where(active: true) }
  scope :by_kind, ->(kind) { where(kind: kind) }
  scope :pockets, -> { by_kind("pocket") }

  # Operation-specific source pools. Call sites chain .active so disabled
  # sources never reach the LLM, the WhatsApp lists or the resolver.
  scope :payment_sources, -> { where(kind: PAYMENT_KINDS) }
  scope :funding_sources, -> { by_kind("loan").where(sub_kind: "revolving") }
  scope :debt_payment_targets, -> { where(kind: %w[credit_card loan]) }

  # The General source survives the simple -> advanced conversion so its
  # history keeps working. An empty shell left behind for accounts that never
  # used simple mode (mode backfills, same-mode switches) is not a real
  # account and stays out of the advanced accounts list.
  scope :excluding_unused_general, lambda { |default_source_id: nil|
    where(
      "money_sources.general = FALSE " \
      "OR money_sources.id = :default_id " \
      "OR EXISTS (SELECT 1 FROM transactions WHERE transactions.money_source_id = money_sources.id) " \
      "OR EXISTS (SELECT 1 FROM money_sources children WHERE children.parent_id = money_sources.id)",
      default_id: default_source_id
    )
  }

  # Sources that can originate a payment, with credit data loaded for
  # display_name. Loans never pay an expense directly — their money lives in
  # the account they were disbursed to (see #payment_source?).
  def self.payment_origins(user)
    user.money_sources.active.payment_sources.includes(:credit_account).order(:kind, :name)
  end

  before_validation :normalize_kind
  before_validation :normalize_sub_kind
  before_validation :normalize_identifier_to_last_four

  # A new source starts with its starting balance; subsequent movements move
  # it via BalanceSync deltas.
  before_create :init_cached_balance_from_starting_balance

  # Denormalized entity label upkeep: written once per save here (the single
  # write path) and cascaded on entity renames by the institution models.
  # Views/badges/reports read institution_cached_name — the polymorphic
  # association is only loaded by code that needs its id/type or aliases.
  before_save :sync_gmf_exempt_uniqueness, if: :gmf_exempt_changed?
  before_save :sync_institution_cached_name

  # Changing the starting balance shifts the cached balance by the same delta
  # in before_update so it stays aligned (after_commit would double-apply on
  # reload patterns and flush out of the same transaction as the attribute).
  before_update :sync_cached_balance_with_starting_balance, if: :starting_balance_changed?

  # The simple onboarding distinguishes an opening balance the user actually
  # set from the untouched zero default. The timestamp is that marker; an
  # explicit zero is marked by MoneySources::InitialBalance.
  before_save :mark_starting_balance_configured, if: :starting_balance_changed?

  # Cached saldo — maintained incrementally by MoneySources::BalanceSync on
  # every transaction/transfer write. O(1) per write instead of re-aggregating
  # potentially tens of thousands of rows on every render.
  #
  # balance_offset is the persistent "Ajustar saldo" correction from the
  # reconciliation dashboard (no transaction behind it), so it is part of the
  # visible balance and survives BalanceSync.rebuild! recomputes.
  def balance
    cached_balance.to_d + balance_offset.to_d
  end

  def transactions_amount_sum
    transactions.sum(:amount).to_d
  end

  def credit_card?
    kind == "credit_card"
  end

  def loan?
    kind == "loan"
  end

  def debit_card?
    kind == "debit_card"
  end

  def cash?
    kind == "cash"
  end

  def pocket?
    kind == "pocket"
  end

  def general?
    general.present?
  end

  def soft_deleted?
    deleted_at.present?
  end

  # Hides the source while keeping its movements and history. The `general`
  # flag is preserved: the partial unique index only considers active rows, so
  # switching back to simple can reuse the archived General.
  def soft_delete!
    update!(deleted_at: Time.current, active: false)
  end

  # A converted General account may return to the basic kind only when it has
  # not acquired structures that depend on being an account (children, credit
  # data, pockets). Otherwise the account is preserved and a fresh General is
  # created for the simple flow.
  def convertible_to_general?
    return false if debt? || pocket?
    return false if parent_id.present? || credit_account.present?

    children.none? && goals.none?
  end

  # Money currently reserved for goals inside this pocket. Only meaningful
  # for pockets; the money never leaves the pocket, it is just earmarked.
  def allocated_amount
    return 0.to_d unless pocket?

    goal_allocations.sum(:amount).to_d
  end

  def unallocated_amount
    return balance unless pocket?

    [ balance - allocated_amount, 0 ].max
  end

  # Can this source pay an expense directly? Loans never pay — their money
  # lives in the account where it was disbursed, so expenses belong there.
  def payment_source?
    PAYMENT_KINDS.include?(kind)
  end

  # Does this source's manual spending have to respect its balance?
  # Accounts, cash, wallets, pockets and debit cards do; debts never do.
  def balance_guarded?
    BALANCE_GUARDED_KINDS.include?(kind)
  end

  # The source whose balance a movement actually consumes: a debit card
  # spends the parent account's money (same routing BalanceSync applies),
  # every other kind spends itself.
  def balance_guard_source
    debit_card? && parent ? parent : self
  end

  # Temporary negative balance on a non-debt source: it can only come from a
  # confirmed automatic import (manual operations are rejected), so the UI
  # warns "pending reconciliation" until an income or correction brings the
  # recalculated balance back to zero or more.
  def negative_balance_warning?
    !debt? && balance.negative?
  end

  # Can money be disbursed/obtained from this source? Only revolving loans:
  # a free-investment loan deposits into a savings account once, so the
  # account — not the loan — is the reusable funding source.
  def funding_source?
    revolving?
  end

  # A recycled line of credit: crédito rotativo / sobregiro. Its debt lives
  # on credit_account.outstanding_balance and its usage transactions raise
  # it (MoneySources::OutstandingSync), unlike an amortizing loan's fixed
  # schedule or a card's negative cash balance.
  def revolving?
    loan? && sub_kind == "revolving"
  end

  # Can this source receive debt payments? Credit cards (pay off the card
  # balance) and every loan, regardless of subtype.
  def debt_payment_target?
    debt?
  end

  def debt?
    credit_card? || loan?
  end

  # The account currently marked as GMF-exempt for this user, if any.
  def self.gmf_exempt_for(user)
    user.money_sources.find_by(gmf_exempt: true)
  end

  # Marks this account as the single GMF-exempt account for its user,
  # unmarking any other account inside the same transaction.
  def enable_gmf_exemption!
    return if gmf_exempt?

    ActiveRecord::Base.transaction do
      user.money_sources.where(gmf_exempt: true).lock.update_all(gmf_exempt: false)
      update!(gmf_exempt: true)
    end
  end

  # Removes the GMF-exempt flag from this account.
  def disable_gmf_exemption!
    update!(gmf_exempt: false) if gmf_exempt?
  end

  def credit_account?
    credit_account.present?
  end

  # Positive magnitude of what is owed. balance returns the negative for debt
  # sources so existing debt-means-negative rendering stays consistent.
  # A revolving line owes its credit_account.outstanding_balance (usage
  # transactions raise it there), not its (mostly-zero) cash balance.
  def used_credit
    return 0 unless debt?
    return outstanding_balance.to_d if revolving?

    [ -balance, 0 ].max
  end

  def outstanding_balance
    return nil unless loan?

    credit_account&.outstanding_balance || credit_account&.principal_amount
  end

  def credit_limit
    credit_account&.credit_limit
  end

  def available_credit
    return nil if credit_limit.to_i <= 0

    [ credit_limit - used_credit, 0 ].max
  end

  def credit_utilization
    return 0 if credit_limit.to_i <= 0

    (used_credit / credit_limit.to_d * 100).round(1)
  end

  delegate :principal_amount, :installment_amount, :installment_count,
           :payment_frequency, :statement_day, :payment_due_day,
           :interest_rate, :interest_rate_type, :card_brand, :card_last_four,
           :start_date, :end_date, :interest_rate_label,
           :interest_calculation_enabled, :interest_calculation_day,
           to: :credit_account, allow_nil: true

  # Informational accrued-interest estimate. Only active loans that opted into
  # the calculation produce a displayable amount; every other case returns an
  # unavailable result so callers never render a fabricated estimate. Read-only.
  def loan_interest_estimate(calculation_date: Date.current)
    return Loans::InterestCalculator.unavailable(:not_a_loan) unless loan?
    return Loans::InterestCalculator.unavailable(:inactive) unless active?

    account = credit_account
    return Loans::InterestCalculator.unavailable(:not_configured) if account.nil?
    return Loans::InterestCalculator.unavailable(:disabled) unless account.interest_calculation_enabled?

    cycle = Loans::AccrualCycle.new(
      reference_day: account.interest_calculation_day,
      calculation_date: calculation_date,
      start_date: account.start_date
    )
    return Loans::InterestCalculator.unavailable(:missing_reference_day) unless cycle.available?
    return Loans::InterestCalculator.unavailable(:before_loan_start) if cycle.before_loan_start?

    if interest_paid_in_current_cycle?(cycle)
      Loans::InterestCalculator.paid_in_cycle(
        principal_balance: outstanding_balance,
        cycle_start_date: cycle.cycle_start_date,
        next_cycle_date: cycle.next_cycle_date,
        calculation_date: calculation_date,
        accrual_start_date: cycle.accrual_start_date
      )
    else
      Loans::InterestCalculator.call(
        principal_balance: outstanding_balance,
        interest_rate: account.interest_rate,
        interest_rate_type: account.interest_rate_type,
        cycle_start_date: cycle.cycle_start_date,
        next_cycle_date: cycle.next_cycle_date,
        calculation_date: calculation_date,
        accrual_start_date: cycle.accrual_start_date
      )
    end
  end

  def estimated_accrued_interest(calculation_date: Date.current)
    estimate = loan_interest_estimate(calculation_date: calculation_date)
    estimate.estimated_interest if estimate.displayable?
  end
  alias estimated_interest estimated_accrued_interest

  def estimated_total_balance(calculation_date: Date.current)
    estimate = loan_interest_estimate(calculation_date: calculation_date)
    estimate.estimated_total_balance if estimate.displayable?
  end

  def interest_calculation_enabled?
    loan? && credit_account&.interest_calculation_enabled? || false
  end

  def remaining_installments
    return nil if installment_count.nil? || principal_amount.to_i <= 0 || outstanding_balance.nil?

    (installment_count * (outstanding_balance / principal_amount.to_d)).round
  end

  def repayment_progress
    return 0 if principal_amount.to_i <= 0 || outstanding_balance.nil?

    (outstanding_balance / principal_amount.to_d * 100).round(1)
  end

  def balance_label
    if debit_card? && parent
      "→ #{parent.name}"
    else
      ActionController::Base.helpers.number_to_currency(balance)
    end
  end

  # Display label for the institution behind this source: the associated
  # entity name, falling back to the legacy free-text bank. Both stay intact
  # during the transition (bank is never cleared, so unattributed sources
  # keep rendering exactly as before).
  def display_name
    parts = [ name ]
    parts << institution_name if institution_name.present?
    # Touch credit_account unconditionally so Bullet sees the association
    # accessed even when the list has no credit cards (nil id loads nothing).
    digits = credit_account&.card_last_four
    parts << digits if credit_card? && digits.present?
    parts.join(" · ")
  end

  # The attached entity's display name WITHOUT any database access: reads the
  # denormalized institution_cached_name (kept fresh by before_save + the
  # rename cascades). Falls back to the legacy free-text bank so historical
  # and unattached rows keep rendering exactly as before.
  def institution_name
    institution_cached_name.presence || bank.presence
  end

  # Parses the combined select value ("FinancialInstitution:12") from the
  # money source form. Only these two classes are accepted; anything else —
  # including a forged CustomFinancialInstitution id owned by another user —
  # fails the institution_belongs_to_owner validation (or is rejected here).
  def institution_ref
    institution? ? "#{institution_type}:#{institution_id}" : ""
  end

  def assign_institution_ref(ref)
    klass, id = ref.to_s.split(":", 2)
    id = UuidParams.normalize(id)
    if klass.in?(%w[FinancialInstitution CustomFinancialInstitution]) && id
      self.institution_type = klass
      self.institution_id = id
    else
      self.institution_type = nil
      self.institution_id = nil
    end
  end

  # Folded text tokens identifying the institution behind this source, for
  # services that previously matched the raw bank string. For global catalog
  # entities the folded canonical name + aliases participate; custom and
  # legacy rows keep their own folded name / bank token. The free-text bank
  # is only used as fallback when unattached, so historical rows keep
  # matching without stale secondary matches.
  def institution_aliases
    tokens = []
    if institution?
      attached = institution
      tokens.concat(attached.folded_aliases) if attached.is_a?(FinancialInstitution)
      tokens << SourceRecognition::TextNormalizer.fold(institution_name)
    else
      tokens << SourceRecognition::TextNormalizer.fold(bank) if bank.present?
    end
    tokens.uniq.reject(&:blank?)
  end

  # Whether minimum recognition configuration exists: at least one CONFIRMED
  # identifier of any kind. Persisted suggestions alone do not count — the
  # user must review and accept them first.
  def recognition_configured?
    recognition_identifiers.confirmed.any?
  end

  # The only ENDING four digits of a raw value. Digits are re-derived on
  # every read: callers never see a random or partial slice, and a raw value
  # that does not yield exactly four digits yields nil.
  def self.last_four_from(raw)
    ending = raw.to_s.gsub(/\D/, "").chars.last(4).join
    ending if ending.length == 4
  end

  # The source's last four digits, used as a recognition signal. Reads the
  # denormalized identifier first; credit-card rows without one fall back to
  # the credit_account child (its card_last_four column). Only the ENDING
  # digits are ever used. The child is NEVER touched when the identifier is
  # present (eager-loading it for those rows is what Bullet flags as unused).
  def last_four
    raw = identifier.presence
    raw = credit_account&.card_last_four if raw.nil? && credit_card?
    self.class.last_four_from(raw)
  end

  # Lazily builds the recognition record (persisted on save) without creating
  # it just for a look-up. Only payment sources may hold recognition (the
  # MoneySourceRecognition validation enforces it): loans have no available
  # money, a revolving line's usage must move to a savings account first, and
  # pockets are detached from any real account.
  def ensure_recognition
    recognition || build_recognition
  end

  # (Legacy) downcased free-text bank token, used by bank-level matching and
  # suggestion/ discovery pipelines. Renamed from #institution when the
  # polymorphic association took over that name.
  def institution_token
    bank.to_s.strip.downcase.presence
  end

  private

  # Only a payment that actually allocated interest covers the cycle. A
  # principal-only extra payment must not hide the estimate. Derived from
  # existing payments, so deleting/editing one recalculates automatically.
  def interest_paid_in_current_cycle?(cycle)
    payments
      .where("date >= ?", cycle.accrual_start_date)
      .where("date <= ?", cycle.calculation_date)
      .where("interest_amount > 0")
      .exists?
  end

  # When marking this account as exempt, unmark any other exempt account
  # for the same user inside the same save (transactional).
  def sync_gmf_exempt_uniqueness
    return unless gmf_exempt?

    user.money_sources.where(gmf_exempt: true).where.not(id: id).update_all(gmf_exempt: false)
  end

  # GMF exemption eligibility: only bank accounts (kind == "account") can be
  # marked as exempt. Debit cards inherit from their parent account.
  def gmf_exempt_only_for_eligible_accounts
    return unless gmf_exempt?
    return if kind == "account"

    errors.add(:gmf_exempt, "solo puede activarse en cuentas bancarias elegibles")
  end
  # nil when detached (so #institution_name falls back to the legacy bank).
  # The ONLY writer besides the entity rename cascades.
  def sync_institution_cached_name
    self.institution_cached_name = institution?.presence ? institution&.display_name : nil
  end

  # A custom institution must belong to the source's owner: one user must
  # never be able to attach another user's private entity (or its private
  # recognition settings) to their own sources.
  def institution_belongs_to_owner
    return if institution_type == "FinancialInstitution"
    return if institution_type == "CustomFinancialInstitution" && institution&.user_id == user_id

    errors.add(:institution, :foreign_or_missing)
  end

  # A debit card rolls its movements up to the parent account: a foreign
  # parent would route BalanceSync writes into another user's balance.
  def parent_belongs_to_user
    return if user_id.nil? || parent.nil?
    return if parent.user_id == user_id

    errors.add(:parent, :other_user)
  end

  def parent_must_not_be_self
    return if parent_id.blank? || id.blank?

    errors.add(:parent, :invalid) if parent_id == id
  end

  def init_cached_balance_from_starting_balance
    self.cached_balance = starting_balance.to_d
  end

  def sync_cached_balance_with_starting_balance
    self.cached_balance = cached_balance.to_d + (starting_balance - starting_balance_was)
  end

  def mark_starting_balance_configured
    self.starting_balance_set_at = Time.current
  end

  def normalize_kind
    self.kind = kind.to_s.downcase if kind.present?
  end

  def normalize_sub_kind
    self.sub_kind = sub_kind.to_s.downcase.presence
  end

  # SECURITY: never store a full account / card / loan number. Only the last
  # four digits are saved, regardless of what the form, import, or API provides.
  def normalize_identifier_to_last_four
    # Store NULL (not "") when no identifier was given, so the unique index on
    # (user_id, identifier) allows several sources without one.
    self.identifier = nil if identifier.blank?
    if kind == "cash" || kind == "wallet" || kind == "pocket"
      # Pockets never carry an account number: their money is detached from
      # any real deposit account.
      self.identifier = nil
      return
    end

    digits = identifier.to_s.gsub(/\D/, "")
    self.identifier = digits.chars.last(4).join if digits.present?
  end
end
