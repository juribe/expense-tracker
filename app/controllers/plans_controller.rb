# frozen_string_literal: true

class PlansController < ApplicationController
  before_action :authenticate_user!
  REUSE_WINDOW_MINUTES = 45

  # ePayco's checkout script and modal are loaded only from the plans page;
  # keep the global policy strict for every other action.
  content_security_policy do |policy|
    policy.script_src :self, "https://*.epayco.co"
    policy.connect_src :self, "https://*.epayco.co"
    policy.frame_src :self, "https://*.epayco.co"
    meta_pixel_csp(policy)
  end

  def index
    @monthly = PaymentEngine::PaymentOption.find_by(name: "Mensual")
    @annual = PaymentEngine::PaymentOption.find_by(name: "Anual")
    @can_trial = PaymentEngine::AccessPolicy.can_start_trial?(current_user)
    @trial_days = PaymentEngine::Configuration.free_trial_duration_days
    @payments_enabled = PaymentEngine::Configuration.payments_enabled?
    @free_plan_available = user_access.free_plan_available?
    @free_access_available = !user_access.need_membership?
    @active_trial = active_trial?
    @annual_savings = annual_savings
    if session[:pending_payment_option_id].present?
      @selected_option = PaymentEngine::PaymentOption.find_by(id: session[:pending_payment_option_id])
    end

    # After an ePayco response redirect, send the user to the dedicated
    # checkout result page and drop the pending checkout session so the
    # payment modal does not open again.
    if params[:ref_payco].present?
      session.delete(:pending_checkout)
      redirect_to checkout_result_plans_path(ref_payco: params[:ref_payco]) and return
    end
  end

  def start_trial
    result = PaymentEngine::Memberships::StartFreeTrial.call(owner: current_user, actor: current_user)
    if result.success?
      session.delete(:trial_intent)
      session.delete(:pending_payment_option_id)
      redirect_to root_path, notice: "Tu prueba gratuita ha comenzado."
    else
      redirect_to plans_path, alert: result.errors.join(", ")
    end
  end

  def checkout
    @option = PaymentEngine::PaymentOption.find(params[:payment_option_id])
    @settings = PaymentEngine::Setting.current
  rescue ActiveRecord::RecordNotFound
    redirect_to plans_path, alert: "Opción no disponible."
  end

  def checkout_result
    @ref_payco = params[:ref_payco].presence
    purchase = PaymentEngine::Purchase.find_by(id: session[:pending_purchase_id]) ||
               PaymentEngine::Purchase.where(owner: current_user).order(created_at: :desc).first

    @purchase_status = normalized_status(purchase&.status)
  end

  def checkout_status
    ref = params[:ref_payco].presence
    purchase = PaymentEngine::Purchase.find_by(id: session[:pending_purchase_id]) ||
               PaymentEngine::Purchase.where(owner: current_user).order(created_at: :desc).first

    status = normalized_status(purchase&.status)

    if purchase && !terminal_status?(status)
      provider_reference = purchase.payment&.external_reference.presence || ref
      if provider_reference.present?
        result = PaymentEngine::Payments::Verify.call(
          provider: "epayco",
          reference: provider_reference,
          purchase: purchase,
          payment: purchase.payment
        )
        status = normalized_status(result.data[:state]) if result.success?
      end
    end

    render json: {
      status: status,
      ref_payco: ref,
      purchase_id: purchase&.id,
      meta_pixel_event: meta_pixel_purchase_event(purchase&.id)
    }
  end

  def create_checkout
    option = PaymentEngine::PaymentOption.find(params[:payment_option_id])
    unless PaymentEngine::Configuration.payments_enabled?
      redirect_to plans_path, alert: "Los pagos están deshabilitados." and return
    end
    unless option.status == "active"
      redirect_to plans_path, alert: "La opción ya no está disponible." and return
    end

    purchase, payment = find_or_build_purchase(option: option)

    session.delete(:pending_payment_option_id)
    session[:pending_purchase_id] = purchase.id

    # Start provider checkout when ePayco is configured. This keeps the host
    # application agnostic of ePayco internals while using the common contract.
    start_checkout(purchase: purchase, payment: payment, option: option)
  rescue StandardError => e
    redirect_to plans_path, alert: e.message
  end

  def start_checkout(purchase:, payment:, option:)
    return redirect_to plans_path, notice: "Compra iniciada. Completa el pago para activar tu membresía." unless PaymentEngine.provider_settings_for(:epayco).present? || PaymentEngine.configuration.default_provider == :epayco

    provider_settings = PaymentEngine.provider_settings_for(:epayco)
    # ePayco requires absolute HTTPS urls for response/confirmation. Prefer
    # a configured public base url, fall back to the request host.
    public_base = provider_settings[:public_base_url].presence ||
                  ENV["EPAYCO_WEBHOOK_BASE_URL"].presence ||
                  request.base_url
    confirmation_url = provider_settings[:confirmation_url].presence || "#{public_base}/payment_engine/webhooks/epayco"
    return_url = provider_settings[:response_url].presence || "#{public_base}/plans"

    begin
      provider = PaymentEngine.provider(:epayco)
      result = provider.create_payment(
        purchase: purchase,
        payment: payment,
        return_url: return_url,
        confirmation_url: confirmation_url,
        customer_ip: request.respond_to?(:remote_ip) ? request.remote_ip : nil
      )
      if result.success?
        checkout = result.data.is_a?(Hash) ? (result.data[:checkout] || result.data["checkout"]) : nil
        url = checkout.is_a?(Hash) ? (checkout[:url] || checkout["url"] || checkout[:payment_url] || checkout["payment_url"]) : nil
        if url.present?
          redirect_to url, allow_other_host: true and return
        else
          # ePayco sessions return { sessionId, token }. The host opens the
          # Smart Checkout with its own JS module and that id.
          session[:pending_checkout] = checkout
          redirect_to plans_path, notice: "Abriendo el checkout de pago..." and return
        end
      else
        redirect_to plans_path, alert: "No se pudo iniciar el pago: #{result.errors.join(', ')}"
      end
    rescue StandardError => e
      redirect_to plans_path, alert: "Error al iniciar el pago: #{e.message}"
    end
  end

  def find_or_build_purchase(option:)
    # Avoid double payments: if this user has a pending purchase for the same
    # option that has not reached the provider yet, reuse it.
    recent_pending = PaymentEngine::Purchase
      .pending_or_processing
      .where(owner: current_user, payment_option: option)
      .where("created_at >= ?", REUSE_WINDOW_MINUTES.minutes.ago)
      .order(created_at: :desc)
      .first

    if recent_pending && recent_pending.payment&.external_reference.blank?
      payment = recent_pending.payment
      return [ recent_pending, payment ] if payment

      payment = PaymentEngine::Payment.create!(
        purchase: recent_pending,
        amount: option.price,
        currency: option.currency,
        status: "pending",
        payment_method: params[:method].presence || "card",
        provider_code: "epayco"
      )
      recent_pending.update!(payment: payment)
      return [ recent_pending, payment ]
    end

    purchase = nil
    ActiveRecord::Base.transaction do
      purchase = PaymentEngine::Purchase.create!(
        owner: current_user,
        payment_option: option,
        amount: option.price,
        currency: option.currency,
        status: "pending",
        commercial_snapshot: {
          "name" => option.name,
          "price" => option.price.to_s,
          "currency" => option.currency,
          "mode" => option.mode
        }
      )
      payment = PaymentEngine::Payment.create!(
        purchase: purchase,
        amount: option.price,
        currency: option.currency,
        status: "pending",
        payment_method: params[:method].presence || "card",
        provider_code: "epayco"
      )
      purchase.update!(payment: payment)
    end
    [ purchase, purchase.payment ]
  end

  private

  def meta_pixel_purchase_event(purchase_id)
    return unless purchase_id && meta_pixel_tracking_allowed?

    purchase = PaymentEngine::Purchase.find_by(id: purchase_id)
    return unless purchase&.status == "paid"

    event = MetaPixelEvent.pending.find_by(event_id: "purchase-#{purchase.id}", user_id: current_user.id)
    return unless event

    MetaPixel::Delivery.new(user: current_user, session: session).claim_event(event)
    event.js_payload
  end

  def active_trial?
    membership = current_membership
    return false unless membership&.active?
    return false unless membership.source == "trial"

    membership.expires_at.blank? || membership.expires_at >= Time.current
  end

  def annual_savings
    return unless @monthly && @annual

    monthly_year_total = @monthly.price.to_d * 12
    savings = monthly_year_total - @annual.price.to_d
    return if savings <= 0

    @annual_savings_percent = ((savings / monthly_year_total) * 100).round
    savings
  end

  def normalized_status(status)
    case status.to_s
    when "paid", "succeeded" then "succeeded"
    when "failed", "rejected", "cancelled", "canceled" then "failed"
    when "refunded" then "refunded"
    else "pending"
    end
  end

  def terminal_status?(status)
    %w[succeeded failed refunded].include?(status)
  end
end
