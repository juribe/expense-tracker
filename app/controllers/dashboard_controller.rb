class DashboardController < ApplicationController
  before_action :authenticate_user!

  # Chartkick/Chart.js render charts with inline styles; only the chart
  # dashboard relaxes the strict global style-src (see the CSP initializer).
  content_security_policy do |policy|
    policy.style_src :self, "https://fonts.googleapis.com", :unsafe_inline
  end

  def index
    load_dashboard
  rescue ArgumentError
    flash.now[:alert] = I18n.t("dashboard.invalid_month", default: "El mes no es válido; se muestra el mes actual.")
    params.delete(:month)
    params.delete(:cycle)
    load_dashboard
  end

  def load_dashboard
    resolve_period
    @expense_summary = Expense.dashboard_summary(
      user: current_user, range: @span, include_money_source: money_tracking_detailed?
    )
    @cycle_summary = Dashboard::CycleSummary.new(user: current_user, span: @span, previous_span: previous_span).call
    @budgets = current_user.budgets.includes(:category)
    @spending_by_category_id = @budgets.any? ? Expense.spending_by_category_id(user: current_user, range: @span) : {}
    goal_includes = money_tracking_detailed? ? [ :pocket, :goal_allocations ] : [ :goal_allocations ]
    @goals = current_user.goals.includes(goal_includes).order(:created_at, :id)
    @pending_candidates = current_user.expense_candidates.pending.includes(:category).limit(10)
    @position = Dashboard::PositionSnapshot.call(user: current_user)
    @onboarding = Dashboard::Onboarding.new(user: current_user)
  end

  # The equivalent previous window (a month back, or the prior cycle), so the
  # dashboard can show deltas against a like-for-like period.
  def previous_span
    length = (@span.last - @span.first).to_i + 1
    (@span.first - length.days)..(@span.first - 1.day)
  end

  # Calendar month by default; a pay cycle when the user configured paydays,
  # navigable with ?cycle=<any date in the cycle>. The cycle (or nil) is
  # exposed for the header banner so the current financial cycle is visible.
  def resolve_period
    @budget_period = nil
    @cycle = nil
    if Reports::Period.cycles_enabled?(current_user)
      anchor = params[:cycle].present? ? Date.parse(params[:cycle]) : Date.current
      @budget_period = PayCycle.containing(current_user, anchor)
      @cycle = @budget_period
      @span = @budget_period.to_range
      @period_label = @budget_period.label
    else
      @month = parse_month(params[:month]) || Time.zone.today
      @budget_period = @month
      @span = @month.beginning_of_month..@month.end_of_month
      @period_label = I18n.l(@month, format: :month_year)
    end
  end

  # The period selector submits "YYYY-MM"; Date.parse does not accept that
  # format on its own. Full dates remain valid for direct links.
  def parse_month(value)
    value = value.to_s
    return nil if value.blank?

    value.match?(/\A\d{4}-\d{2}\z/) ? Date.strptime(value, "%Y-%m") : Date.parse(value)
  end
end
