# frozen_string_literal: true

# MoneyTrackingController
# GET/PATCH /settings/money_tracking
# PATCH /settings/money_tracking/initial_balance (simple only)
# First-run choice of the tracking mode (simple / detailed) and the settings
# page that changes it later. The membership and its dates are never touched.
class MoneyTrackingController < ApplicationController
  before_action :authenticate_user!
  before_action :require_detailed_money_tracking, only: :update_default_source
  before_action :require_simple_money_tracking, only: :update_initial_balance

  def show
    if current_user.money_tracking_mode_selected?
      @selected_mode = current_user.money_tracking_mode
      if current_user.money_tracking_detailed?
        @default_source_options = current_user.money_sources.active.payment_sources
                                              .includes(:credit_account).order(:kind, :name)
      end
      render :show
    else
      @selected_mode = "simple"
      render :onboarding
    end
  end

  def update_default_source
    source_id = UuidParams.normalize(params[:default_money_source_id])
    source = source_id && current_user.money_sources.active.payment_sources.find_by(id: source_id)
    if source_id.present? && source.nil?
      redirect_to money_tracking_path, alert: t("money_tracking.invalid_default_source")
      return
    end

    current_user.update!(default_money_source: source)
    redirect_to money_tracking_path, notice: t("money_tracking.default_source_updated")
  end

  def update
    mode = params[:money_tracking_mode].to_s
    unless mode.in?(User::MONEY_TRACKING_MODES)
      redirect_to money_tracking_path, alert: t("money_tracking.invalid_mode")
      return
    end

    if requires_mode_confirmation?(mode)
      @selected_mode = mode
      render :confirm
      return
    end

    was_selected = current_user.money_tracking_mode_selected?
    result = MoneySources::ModeSwitch.new(user: current_user, mode: mode).call

    if result.success?
      redirect_to(was_selected ? money_tracking_path : dashboard_path,
                  notice: t("money_tracking.updated"))
    else
      redirect_to money_tracking_path, alert: result.errors.to_sentence
    end
  end

  # Simple tracking starts from the money currently available in General. The
  # value lives as that source's opening balance, not as an income movement.
  def update_initial_balance
    result = MoneySources::InitialBalance.new(user: current_user, amount: params[:amount]).call

    if result.success?
      redirect_to initial_balance_return_path, notice: t("onboarding.balance.saved")
    else
      redirect_to initial_balance_return_path, alert: result.errors.to_sentence
    end
  end

  private

  # The dashboard and Mi dinero both host the modal. Only those two internal
  # destinations are accepted, so a forged return_to cannot redirect off-site.
  def initial_balance_return_path
    candidate = params[:return_to].to_s
    candidate.in?([ dashboard_path, my_money_path ]) ? candidate : dashboard_path
  end

  def require_simple_money_tracking
    return if money_tracking_simple?

    redirect_to dashboard_path, alert: t("money_tracking.simple_only")
  end

  # Every mode change from the settings screen asks for confirmation. The
  # first selection during onboarding does not, so new accounts still reach
  # the app in a single step.
  def requires_mode_confirmation?(mode)
    return false unless current_user.money_tracking_mode_selected?
    return false if params[:confirmed].to_s == "1"

    current_user.money_tracking_mode != mode
  end
end
