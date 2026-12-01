# frozen_string_literal: true

class Users::ConfirmationsController < Devise::ConfirmationsController
  rate_limit to: 5, within: 1.minute, only: :create, store: RateLimitProxy.new

  protected

  # The post-sign-up screen resends through this same Devise action. Return
  # there instead of the generic sign-in screen so the instructions and the
  # address stay visible after a resend.
  def after_resending_confirmation_instructions_path_for(resource_name)
    if params[:return_to] == "confirmation_pending" &&
       session[:pending_confirmation_email].present?
      flash[:notice] = t("auth.registration.confirmation.resent")
      return user_confirmation_pending_path
    end

    super
  end

  def after_confirmation_path_for(resource_name, resource)
    if session[:trial_intent]
      # Route to plans page where user (now signed in after confirmation? confirmation doesn't sign in automatically)
      # Keep session; redirect to login? Devise confirmation signs in if allow_unconfirmed_access? no.
      new_user_session_path
    elsif session[:pending_payment_option_id]
      new_user_session_path
    else
      super
    end
  end
end
