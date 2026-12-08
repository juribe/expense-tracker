# frozen_string_literal: true

# Dashboard::Onboarding
# Derives the dashboard setup banner state for a user. A step is completed
# when its real data exists, skipped when the user skipped it permanently
# (OnboardingProgress), and pending otherwise. The banner only renders
# pending steps; skip!/skip_all! never depend on this presentation layer.
#
# Simple tracking starts with the General account's initial balance; advanced
# tracking keeps its account/card setup step. The balance card belongs to the
# initial setup: it disappears as soon as the user configures it or skips it.
#
# Methods: call, pending_steps, pending_keys, visible?, visible_steps,
#          balance_card_visible?, balance_pending?, general_balance
#
# Example: Dashboard::Onboarding.new(user: current_user).pending_steps
class Dashboard::Onboarding
  SIMPLE_STEPS = %w[balance gmail whatsapp].freeze
  DETAILED_STEPS = %w[initial gmail whatsapp].freeze

  Step = Data.define(:key, :completed, :skipped) do
    def pending?
      !completed && !skipped
    end
  end

  def initialize(user:)
    @user = user
  end

  def call
    @steps ||= visible_steps.index_with do |key|
      Step.new(key: key, completed: completed?(key), skipped: progress.skipped?(key))
    end
  end

  # The account/card setup step belongs to the advanced flow. Simple accounts
  # get the General initial balance first, then the optional connections.
  def visible_steps
    @user.money_tracking_simple? ? SIMPLE_STEPS : DETAILED_STEPS
  end

  def pending_steps
    call.values.select(&:pending?)
  end

  def pending_keys
    pending_steps.map(&:key)
  end

  def visible?
    pending_steps.any?
  end

  def pending_count
    pending_steps.count
  end

  # The simple balance card is part of the initial setup: pending shows the
  # invitation, skipped or configured removes it from the reminder.
  def balance_card_visible?
    balance_pending?
  end

  def balance_pending?
    balance_step&.pending? || false
  end

  def general_balance
    @general_balance ||= (@user.general_money_source&.balance || 0).to_d
  end

  # The state read is a fixed number of scoped lookups (one per visible step
  # plus the skip row); no per-row loading or N+1 is possible.
  def progress
    @progress ||= OnboardingProgress.for_user(@user)
  end

  private

  def balance_step
    call["balance"]
  end

  def completed?(step)
    case step
    when "initial" then @user.financial_setups.exists?(status: "completed")
    when "balance" then @user.money_sources.find_by(general: true)&.starting_balance_set_at.present?
    when "gmail" then @user.gmail_connections.active.exists?
    when "whatsapp" then @user.whatsapp_connections.active.exists?
    end
  end
end
