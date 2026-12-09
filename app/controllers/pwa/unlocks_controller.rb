# frozen_string_literal: true

# Pwa::UnlocksController
# GET /unlock — passkey-only reauthentication screen for the installed PWA.
#
# Public by design: it must be reachable after Devise expires the session, and
# it never renders account data. The regular browser sign-in flow is unchanged;
# the client-side redirect only opens this screen in standalone display mode.
module Pwa
  class UnlocksController < ApplicationController
    layout "pwa_unlock"

    skip_before_action :authenticate_user!
    skip_before_action :require_membership_selection
    skip_before_action :require_money_tracking_selection
    skip_before_action :prepare_membership_expiry_banner
    skip_before_action :redirect_signed_in_from_cms_home

    def show
      return redirect_to dashboard_path if user_signed_in?

      store_location_for(:user, dashboard_path) if session["user_return_to"].blank?
      response.headers["Cache-Control"] = "no-store"
    end
  end
end
