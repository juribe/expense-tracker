# frozen_string_literal: true

class User < ApplicationRecord
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable, :confirmable, :timeoutable,
         :passkey_authenticatable, :webauthn_two_factor_authenticatable

  attr_accessor :terms_accepted, :privacy_accepted, :marketing_consent, :registration_form

  NAME_MAX_LENGTH = 255
  MONEY_TRACKING_MODES = %w[simple detailed].freeze

  # Associations destroyed with an account. Eager-loaded when deleting users
  # so the cascade does not issue an N+1 per account.
  DELETION_DEPENDENCIES = %i[
    webauthn_credentials recurring_templates
    gmail_connections mail_inbound_deliveries processed_emails
    reconciliation_states reconciliation_snapshots balance_adjustments
    statement_format_mappings spreadsheet_format_mappings ai_requests
    categories goals gmf_monthly_accumulators transfers financial_setups
    budgets spending_alerts transaction_rules
    expense_playground_runs evaluation_runs activity_classifications
    expense_candidates expense_clarifications custom_financial_institutions
    email_sources email_forwarding_verifications mcp_access_tokens recovery_codes
    user_consents whatsapp_connections pending_whatsapp_connections
    meta_pixel_events
  ].freeze

  validates :name, presence: true, if: :name_required?
  validates :name, length: { maximum: NAME_MAX_LENGTH }
  validates :financial_cycle_start_day,
            numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 28 }
  validates :inbound_email_token, uniqueness: true, allow_nil: true
  validates :money_tracking_mode, inclusion: { in: MONEY_TRACKING_MODES }

  before_create :generate_inbound_email_token
  before_create :initialize_money_tracking_mode
  before_destroy :capture_premium_identities, prepend: true
  after_create :record_registration_consents, if: :registration_form?, prepend: true
  after_create :ensure_general_money_source, if: :registration_form?
  after_update :record_premium_account_email_identity, if: :saved_change_to_email?

  validates :debt_capacity_target_percentage, :debt_capacity_alert_percentage,
            numericality: { greater_than: 0, less_than_or_equal_to: 100 }
  validate :debt_capacity_thresholds_are_ordered
  validate :default_money_source_belongs_to_user
  validate :registration_consents_accepted, on: :create, if: :registration_form?
  validate :account_email_not_claimed_by_another_premium_account, if: :email_identity_changing?

  # A start day of 1 means plain calendar months; anything else turns on the
  # pay-cycle grouping everywhere (reports, budgets, dashboard, cuadre).
  def financial_cycles_enabled?
    financial_cycle_start_day.to_i != 1
  end

  def money_tracking_simple?
    money_tracking_mode == "simple"
  end

  def money_tracking_detailed?
    money_tracking_mode == "detailed"
  end

  def money_tracking_mode_selected?
    money_tracking_mode_selected_at.present?
  end

  # The single General source used by the simple flow. Reading it creates the
  # source on demand for legacy or directly-created accounts, so every
  # movement channel can rely on it without a separate setup step.
  def general_money_source
    return nil unless persisted?

    money_sources.find_by(general: true) || MoneySources::General.ensure_for(self)
  end

  def ensure_general_money_source!
    MoneySources::General.ensure_for(self)
  end

  has_many :incomes, dependent: :destroy
  has_many :expenses, dependent: :destroy
  has_many :transactions, dependent: :destroy
  has_many :recurring_templates, dependent: :destroy
  has_many :gmail_connections, dependent: :destroy
  has_many :mail_inbound_deliveries, dependent: :destroy
  has_many :processed_emails, dependent: :destroy
  # Records that also reference money sources must be removed before the
  # sources themselves, so their foreign keys and (for payments) balance
  # effects stay consistent.
  has_many :reconciliation_states, dependent: :destroy
  has_many :reconciliation_snapshots, dependent: :destroy
  has_many :balance_adjustments, dependent: :destroy
  has_many :statement_format_mappings, dependent: :destroy
  has_many :spreadsheet_format_mappings, dependent: :destroy
  has_many :ai_requests, dependent: :destroy
  has_many :mcp_idempotency_records, dependent: :delete_all
  has_many :mcp_tool_invocations, dependent: :delete_all
  has_many :categories, dependent: :destroy
  has_many :goals, dependent: :destroy
  has_many :money_sources, dependent: :destroy
  belongs_to :default_money_source, class_name: "MoneySource", optional: true
  has_many :gmf_monthly_accumulators, dependent: :destroy
  has_many :transfers, dependent: :destroy
  has_many :financial_setups, dependent: :destroy
  has_many :budgets, dependent: :destroy
  has_one :financial_chat, dependent: :destroy
  has_many :spending_alerts, dependent: :destroy
  has_many :transaction_rules, dependent: :destroy
  has_many :expense_playground_runs, dependent: :destroy
  has_many :evaluation_runs, dependent: :destroy
  has_many :activity_classifications, dependent: :destroy
  has_many :expense_candidates, dependent: :destroy
  has_many :expense_clarifications, dependent: :destroy
  has_many :custom_financial_institutions, dependent: :destroy
  has_one :alert_preference, dependent: :destroy
  has_one :onboarding_progress, dependent: :destroy
  has_many :email_sources, dependent: :destroy
  has_many :email_forwarding_verifications, dependent: :destroy
  has_many :mcp_access_tokens, dependent: :destroy
  has_many :recovery_codes, dependent: :destroy
  has_one :totp_credential, dependent: :destroy
  has_many :user_consents, dependent: :destroy, inverse_of: :user
  has_many :meta_pixel_events, dependent: :delete_all

  # WhatsApp linking: connections and pending tokens die with the account;
  # identities only nullify their claim so the historical row survives.
  has_many :whatsapp_connections, dependent: :destroy
  has_many :pending_whatsapp_connections, dependent: :destroy
  has_many :whatsapp_identities, foreign_key: :claimed_by_user_id, dependent: :nullify, inverse_of: :claimed_by_user
  has_many :premium_identities, foreign_key: :first_user_id, dependent: :nullify, inverse_of: :first_user
  has_many :released_premium_identities, class_name: "PremiumIdentity",
           foreign_key: :released_by_user_id, dependent: :nullify, inverse_of: :released_by_user

  # Loading the cascade up front keeps bulk account deletion from issuing an
  # N+1 across each account's dependent records.
  scope :with_deletion_dependencies, -> {
    includes(*DELETION_DEPENDENCIES,
             transactions: [ :payments, :expense_candidates ],
             incomes: [ :payments, :expense_candidates ],
             expenses: [ :payments, :expense_candidates ],
             money_sources: [ :outgoing_transfers, :incoming_transfers, :goals, :payments,
                              :credit_scenarios, :credit_extra_payments,
                              :gmf_monthly_accumulators ])
  }

  # Admin user list metrics in one query: correlated subqueries keep the
  # paginated list free of N+1 without join fan-out.
  scope :with_admin_metrics, -> {
    select(
      "users.*",
      "(SELECT COUNT(*) FROM money_sources ms WHERE ms.user_id = users.id AND ms.deleted_at IS NULL) AS money_sources_count",
      "EXISTS (SELECT 1 FROM money_sources ms WHERE ms.user_id = users.id AND ms.deleted_at IS NULL AND (ms.starting_balance_set_at IS NOT NULL OR ms.starting_balance <> 0)) AS initial_balance_set",
      "EXISTS (SELECT 1 FROM gmail_connections gc WHERE gc.user_id = users.id AND gc.active = TRUE) AS gmail_connected",
      "EXISTS (SELECT 1 FROM whatsapp_connections wc WHERE wc.user_id = users.id AND wc.disconnected_at IS NULL) AS whatsapp_connected",
      "(SELECT COUNT(*) FROM transactions t WHERE t.user_id = users.id) AS transactions_count"
    )
  }

  # Two-factor authentication is opt-in. A passkey is a complete primary
  # authentication method and does not enable a second factor by itself.
  # Password logins require a second factor when the user has either a
  # second-factor WebAuthn key or TOTP configured.
  def second_factor_enabled?
    second_factor_webauthn_credentials.exists? || totp_enabled?
  end

  def totp_enabled?
    totp_credential.present?
  end

  # Persisted alert toggles, auto-built with defaults on first access so the
  # alert engine and settings page never deal with a nil row.
  def alert_prefs
    alert_preference || create_alert_preference!
  end

  # Transaction-rule suggestions the user dismissed, indexed by normalized
  # merchant text so the suggestion panels hide them without re-asking.
  def dismiss_rule_suggestion!(merchant)
    normalized = merchant.to_s.strip.downcase
    return if normalized.blank?
    return if rule_suggestion_dismissed?(normalized)

    update!(dismissed_rule_suggestions: dismissed_rule_suggestions + [ normalized ])
  end

  def rule_suggestion_dismissed?(merchant)
    dismissed_rule_suggestions.include?(merchant.to_s.strip.downcase)
  end

  # Lazily mint a stable token so users created without callbacks (fixtures,
  # direct inserts) still get a usable forwarding address.
  def inbound_email_token
    value = self[:inbound_email_token]
    return value if value.present?

    generate_inbound_email_token
    if persisted? && self[:inbound_email_token].present?
      update_column(:inbound_email_token, self[:inbound_email_token])
    end
    self[:inbound_email_token]
  end

  # Stable, unique forwarding address for this user. The shared mailbox
  # receives everything; the alias identifies the recipient.
  def forwarding_address
    base = ENV["INBOUND_EMAIL_RECIPIENT"].presence || "recibido@expense-tracker.com"
    local, domain = base.split("@", 2)
    return base if local.blank? || domain.blank? || inbound_email_token.blank?

    "#{local}+#{inbound_email_token}@#{domain}"
  end
  alias inbound_email_address forwarding_address
  alias email_alias forwarding_address
  alias inbound_email_alias forwarding_address
  alias personalized_email forwarding_address
  alias forwarding_email forwarding_address
  alias inbound_alias forwarding_address

  def ensure_inbound_email_token!
    generate_inbound_email_token if inbound_email_token.blank?
    save! if changed?
    inbound_email_token
  end

  private

  # Sign-up users start in the simple flow and must confirm the mode before
  # their first dashboard. Direct records (fixtures, admin scripts, legacy
  # tests) keep the advanced behavior they already had.
  def initialize_money_tracking_mode
    if registration_form?
      self.money_tracking_mode = "simple"
      self.money_tracking_mode_selected_at = nil
    else
      self.money_tracking_mode = "detailed" if money_tracking_mode.blank?
      self.money_tracking_mode_selected_at ||= Time.current
    end
  end

  def ensure_general_money_source
    MoneySources::General.ensure_for(self)
  end

  def default_money_source_belongs_to_user
    return if default_money_source_id.blank? || id.blank?
    return if default_money_source&.user_id == id

    errors.add(:default_money_source, :other_user)
  end

  def account_email_not_claimed_by_another_premium_account
    return unless persisted?

    return if PremiumIdentities::Protection.available?(
      identity_type: "account_email",
      value: pending_account_email,
      user: self
    )

    errors.add(:email, "ya fue utilizada por una cuenta con membresía premium")
  end

  # Closing an account must not release its premium identities. This also
  # captures memberships created before the protection existed.
  def capture_premium_identities
    return unless PaymentEngine::Membership.where(owner: self).exists?

    PremiumIdentities::Capture.call(self)
  end

  def email_identity_changing?
    return true if will_save_change_to_email?

    respond_to?(:will_save_change_to_unconfirmed_email?) &&
      will_save_change_to_unconfirmed_email? &&
      unconfirmed_email.present?
  end

  def pending_account_email
    unconfirmed_email.presence || email
  end

  # A premium account keeps changing its main email over time. The new address
  # is also a premium identity, otherwise closing the account would free it for
  # a fresh trial.
  def record_premium_account_email_identity
    membership = PaymentEngine::Membership.where(owner: self).order(expires_at: :desc).first
    return unless membership

    PremiumIdentities::Protection.claim!(
      identity_type: "account_email",
      value: email,
      user: self,
      membership: membership
    )
  rescue PremiumIdentities::Protection::Conflict => e
    Rails.logger.warn("Premium identity email change skipped for user #{id}: #{e.message}")
  end

  def name_required?
    registration_form? || (persisted? && will_save_change_to_name?)
  end

  def registration_form?
    ActiveModel::Type::Boolean.new.cast(registration_form)
  end

  def registration_consents_accepted
    errors.add(:base, I18n.t("auth.consents.terms_required")) unless accepted_value?(terms_accepted)
    errors.add(:base, I18n.t("auth.consents.privacy_required")) unless accepted_value?(privacy_accepted)
  end

  def record_registration_consents
    UserConsent.record_registration_acceptances!(
      self,
      marketing_granted: accepted_value?(marketing_consent)
    )
  end

  def accepted_value?(value)
    ActiveModel::Type::Boolean.new.cast(value) == true
  end

  def generate_inbound_email_token
    return if self[:inbound_email_token].present?

    loop do
      token = SecureRandom.alphanumeric(8).downcase
      break self.inbound_email_token = token unless self.class.exists?(inbound_email_token: token)
    end
  end

  def debt_capacity_thresholds_are_ordered
    return if debt_capacity_target_percentage.blank? || debt_capacity_alert_percentage.blank?
    return if debt_capacity_alert_percentage >= debt_capacity_target_percentage

    errors.add(:debt_capacity_alert_percentage, :greater_than_or_equal_to_target)
  end
end
