Rails.application.routes.draw do
  # Health check
  get "up" => "rails/health#show", as: :rails_health_check

  # PWA shell: public manifest and root-scoped service worker.
  get "manifest", to: "pwa/manifests#show", as: :pwa_manifest
  get "service-worker", to: "pwa/service_workers#show", as: :pwa_service_worker

  # Passkey-only reauthentication screen for the installed PWA. Public by
  # design: it must be reachable after the session expires and never renders
  # account data.
  get "unlock", to: "pwa/unlocks#show", as: :pwa_unlock

  # MCP endpoint for external AI agents. JSON-RPC over HTTP, stateless:
  # the Bearer token (not a request argument) identifies the user.
  post "mcp", to: "mcp/endpoint#create", as: :mcp_endpoint
  get "mcp", to: "mcp/endpoint#method_not_allowed"
  delete "mcp", to: "mcp/endpoint#method_not_allowed"

  # Public webhooks (signature-verified): WhatsApp Cloud API and Cloudflare Email Worker
  namespace :webhooks do
    get "whatsapp", to: "whatsapp#verify"
    post "whatsapp", to: "whatsapp#webhook"
    post "email", to: "email#create"
  end

  # WhatsApp linking (Settings → WhatsApp)
  get "settings/whatsapp", to: "whatsapp_settings#show", as: :whatsapp_settings
  get "settings/whatsapp/status", to: "whatsapp_settings#status", as: :status_whatsapp_settings
  delete "settings/whatsapp/pending", to: "whatsapp_settings#cancel", as: :cancel_whatsapp_settings
  delete "settings/whatsapp", to: "whatsapp_settings#destroy", as: :disconnect_whatsapp_settings

  # Playwright support: confirm users created through the sign-up form without
  # opening the confirmation email. Only available in the test environment.
  if Rails.env.test?
    post "test_support/confirm_user", to: "test_support/confirmations#create"
    post "test_support/promote_admin", to: "test_support/admins#create"
    post "test_support/grant_trial", to: "test_support/memberships#create"
    post "test_support/money_tracking", to: "test_support/tracking_modes#create"
  end

  # MCP token management (Settings → AI agents)
  get "settings/mcp", to: "mcp/settings#show", as: :mcp_settings
  post "settings/mcp", to: "mcp/settings#create"
  delete "settings/mcp/:id", to: "mcp/settings#destroy", as: :mcp_settings_token

  # Devise authentication
  devise_for :users, controllers: {
    registrations: "users/registrations",
    passwords: "users/passwords",
    sessions: "users/sessions",
    confirmations: "users/confirmations",
    passkeys: "users/passkeys",
    passkey_authentication_options: "users/passkey_authentication_options",
    passkey_registration_options: "users/passkey_registration_options",
    two_factor_authentications: "users/two_factor_authentications",
    second_factor_webauthn_credentials: "users/second_factor_webauthn_credentials",
    security_key_authentication_options: "users/security_key_authentication_options",
    security_key_registration_options: "users/security_key_registration_options"
  }

  # Allow sign out via GET as a no-JS fallback (Turbo/JS may not be loaded)
  devise_scope :user do
    # Post-sign-up state for confirmable accounts. The address comes from the
    # session set by Users::RegistrationsController#create, never from params.
    get "users/confirmation_pending",
        to: "users/registrations#confirmation_pending",
        as: :user_confirmation_pending
    get "users/sign_out", to: "users/sessions#destroy", as: :user_session_sign_out_get
    post "users/recovery_code_authentication",
         to: "users/recovery_code_authentications#create",
         as: :user_recovery_code_authentication
    post "users/totp_authentication",
         to: "users/totp_authentications#create",
         as: :user_totp_authentication
  end

  # Account security: passkeys, optional WebAuthn second factor and recovery.
  get "profile/security", to: "security_settings#show", as: :security_settings
  post "profile/security/reauthenticate",
       to: "security_settings#reauthenticate",
       as: :reauthenticate_security_settings
  post "profile/security/recovery-codes",
       to: "security_settings#regenerate_recovery_codes",
       as: :regenerate_recovery_codes_security_settings
  delete "profile/security/two-factor",
         to: "security_settings#disable_two_factor",
         as: :disable_two_factor_security_settings
  post "profile/security/totp/setup",
       to: "security_settings#start_totp_setup",
       as: :start_totp_setup_security_settings
  get "profile/security/totp/setup",
      to: "security_settings#totp_setup",
      as: :totp_setup_security_settings
  delete "profile/security/totp/setup",
         to: "security_settings#cancel_totp_setup",
         as: :cancel_totp_setup_security_settings
  post "profile/security/totp/confirm",
       to: "security_settings#confirm_totp",
       as: :confirm_totp_security_settings
  delete "profile/security/totp",
         to: "security_settings#disable_totp",
         as: :disable_totp_security_settings

  # Resources
  resources :expenses do
    collection do
      delete :bulk_destroy
      patch :bulk_update
      post :parse
      post :bulk_create
      post :assign_recurring
      post :unassign_recurring
    end
  end
  resources :expense_candidates, only: [ :index, :show, :update ] do
    member do
      post :confirm
      post :discard
      post :restore
      post :accept_suggestion
    end
    collection do
      patch :bulk_update
      post :bulk_confirm
      post :bulk_discard
    end
  end
  resources :incomes
  resources :categories do
    resource :insight, only: [:show], controller: "category_insights"
  end
  resources :category_insights, only: [:index, :show]
  resources :budgets
  resources :gmf_uvt_years, only: [ :index, :create, :update, :destroy ]
  resources :goals do
    member do
      patch :complete
      patch :link_to_pocket
    end
  end
  resources :goal_allocations, only: [ :create, :destroy ] do
    collection do
      post :reallocate
    end
  end
  resources :transaction_rules do
    collection do
      post :dismiss_suggestion
    end
    member do
      patch :toggle_active
    end
  end
  get "mi_dinero", to: "money_sources#my_money", as: :my_money
  get "money_sources/cash",         to: "money_sources#index", as: :money_sources_cash, defaults: { type: "cash" }
  get "money_sources/pockets",      to: "money_sources#index", as: :money_sources_pockets, defaults: { type: "pockets" }
  get "money_sources/credit_cards", to: "money_sources#index", as: :money_sources_credit_cards, defaults: { type: "credit_cards" }
  get "money_sources/loans",        to: "money_sources#index", as: :money_sources_loans, defaults: { type: "loans" }
  # Source Recognition: manage how money sources appear in emails
  get "money_sources/recognition", to: "money_sources#recognition", as: :money_sources_recognition
  patch "money_sources/recognition/:money_source_id", to: "money_sources#update_recognition", as: :money_source_recognition
  delete "money_sources/recognition/:money_source_id", to: "money_sources#destroy_recognition", as: :money_source_recognition_destroy

  # Entidades financieras: read-only catalog + user's custom entities +
  # private per-user recognition settings per entity
  get "financial_institutions", to: "financial_institutions#index", as: :financial_institutions
  resources :custom_financial_institutions, only: [ :new, :create, :edit, :update, :destroy ]
  resources :money_sources, id: /[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/ do
    member do
      get :extractos, to: "money_source_extracts#show", as: :extractos
      get :statement, to: "money_source_extracts#show"
      get :movements, to: "money_source_extracts#show"
      get :extracto, to: "money_source_extracts#show"
    end
    member do
      post :reset_adjustment
      patch :toggle_active
    end
    get "credits", to: "credits#show", as: :credits
    get "credits/reconstruct", to: "credits#reconstruct", as: :credit_reconstruct
    post "credits", to: "credits#build", as: :credit_build
    post "credits/quick", to: "credits#quick", as: :credit_quick
    post "credits/refresh", to: "credits#refresh", as: :credit_refresh
    post "credits/scenarios", to: "credits#create_scenario", as: :credit_scenarios
    delete "credits/scenarios/:scenario_id", to: "credits#destroy_scenario", as: :credit_scenario
    post "extra_payments", to: "extra_payments#create", as: :extra_payments
    delete "extra_payments/:extra_id", to: "extra_payments#destroy", as: :extra_payment
    resources :payments, only: [ :new, :create, :edit, :update, :destroy ] do
      collection do
        get :manual
        post :create_manual
      end
    end
    resources :statement_imports, only: [ :new, :create ] do
      collection do
        post :confirm
        post :pay
      end
    end
  end
  resources :transfers, only: [ :index, :create, :destroy ] do
    collection do
      get :quick_new
    end
  end
  resources :recurring_templates do
    member do
      post :process_transaction
      post :toggle_active
    end
  end

  resources :monthly_incomes, only: [ :index, :create, :update, :destroy ] do
    member do
      post :process_transaction
      patch :toggle_active
    end
  end

  resources :monthly_expenses, only: [ :index, :create, :update, :destroy ] do
    member do
      post :process_transaction
      patch :toggle_active
    end
  end
  resources :monthly_reports, only: [ :index, :show ]

  # Financial reports (overview, spending, debt, recurring, accounts, insights)
  scope :reports, as: :reports do
    get "/", to: "reports/overview#index", as: :overview
    get "/by_category", to: "reports/category_spending#index", as: :by_category
    get "/trends", to: "reports/spending_trend#index", as: :trends
    get "/budgets", to: "reports/budgets#index", as: :budgets
    get "/credit_cards", to: "reports/credit_cards#index", as: :credit_cards
    get "/loans", to: "reports/loans#index", as: :loans
    get "/recurring", to: "reports/recurring#index", as: :recurring
    get "/money_sources", to: "reports/money_sources#index", as: :money_sources
    get "/transfers", to: "reports/transfers#index", as: :transfers
    get "/insights", to: "reports/insights#index", as: :insights
    get "/transactions", to: "reports/transactions#index", as: :transactions
    get "/available_cycle", to: "reports/available_cycle#index", as: :available_cycle
    get "/savings_capacity", to: "reports/savings_capacity#index", as: :savings_capacity
  end

  post "imports/upload", to: "imports#upload", as: :import_upload
  get "imports/preview", to: "imports#preview", as: :import_preview
  resources :imports, only: [ :new, :create ]

  # Email source onboarding and configuration
  resources :email_sources, only: [:index, :create, :destroy] do
    member do
      post :confirm
      post :retry
    end
    collection do
      post :connect_gmail
    end
  end
  post "email_sources/verifications/:id/confirm", to: "email_sources#confirm_verification", as: :confirm_email_verification
  get "email_sources/setup_status", to: "email_sources#setup_status", as: :email_sources_setup_status
  get "settings/email", to: "email_sources#index", as: :settings_email
  get "settings/emails", to: "email_sources#index", as: :settings_emails
  get "settings/email_sources", to: "email_sources#index", as: :settings_email_sources
  get "conecta_tus_correos", to: "email_sources#index", as: :conecta_tus_correos

  # Gmail expense import
  get "settings/gmail", to: "gmail_connections#index", as: :gmail_connection
  patch "settings/gmail", to: "gmail_connections#update"
  delete "settings/gmail", to: "gmail_connections#destroy"
  post "settings/gmail/sync", to: "gmail_connections#sync", as: :sync_gmail_connection
  get "settings/gmail/sync_status", to: "gmail_connections#sync_status", as: :gmail_sync_status
  post "settings/gmail/setup_sync", to: "gmail_connections#setup_sync", as: :setup_sync_gmail_connection
  patch "settings/gmail/filters", to: "gmail_connections#update_filters", as: :update_gmail_filters
  match "settings/gmail/auth/start", to: "gmail_connections#start_auth", via: [:get, :post], as: :start_gmail_auth
  get "auth/google/callback", to: "gmail_connections#callback", as: :google_callback
  scope "gmail/reviews" do
    post ":id/approve", to: "gmail_connections#approve", as: :approve_gmail_review
    post ":id/reject", to: "gmail_connections#reject", as: :reject_gmail_review
  end

  # Spending alerts (notification center) and their settings
  resources :alerts, only: [ :index, :update ] do
    patch :mark_all_read, on: :collection
  end
  get "settings/alerts", to: "alert_settings#show", as: :alert_settings
  patch "settings/alerts", to: "alert_settings#update"

  # Settings → Día de pago (pay-cycle configuration)
  get "settings/pay", to: "pay_settings#show", as: :pay_settings
  patch "settings/pay", to: "pay_settings#update"

  # Settings → Tracking mode (simple / detailed) and first-run onboarding.
  get "settings/money_tracking", to: "money_tracking#show", as: :money_tracking
  patch "settings/money_tracking", to: "money_tracking#update"
  patch "settings/money_tracking/initial_balance", to: "money_tracking#update_initial_balance",
                                                   as: :money_tracking_initial_balance
  patch "settings/money_tracking/default_source", to: "money_tracking#update_default_source",
                                                  as: :money_tracking_default_source

  # Admin user management
  namespace :admin do
    resources :users, only: [ :index, :destroy ] do
      delete :bulk_destroy, on: :collection
    end
  end

  # Expense ingestion playground (internal testing / debugging page)
  get "expense-playground", to: "expense_playground#show", as: :expense_playground
  post "expense-playground/process", to: "expense_playground#run", as: :expense_playground_process
  post "expense-playground/process_file", to: "expense_playground#process_file", as: :expense_playground_process_file
  post "expense-playground/batch_create", to: "expense_playground#batch_create", as: :expense_playground_batch_create
  post "expense-playground/create", to: "expense_playground#create", as: :expense_playground_create
  get "expense-playground/history", to: "expense_playground#history", as: :expense_playground_history
  get "expense-playground/ai_summary", to: "expense_playground#ai_summary", as: :expense_playground_ai_summary
  get "expense-evaluations", to: "expense_evaluations#index", as: :expense_evaluations
  post "expense-evaluations/start", to: "expense_evaluations#start", as: :expense_evaluations_start
  get "expense-evaluations/:id", to: "expense_evaluations#show", as: :expense_evaluation
  get "expense-evaluations/:id/cases", to: "expense_evaluations#cases", as: :expense_evaluation_cases
  post "expense-evaluations/:id/retry", to: "expense_evaluations#retry", as: :expense_evaluation_retry
  post "expense-evaluations/:id/cases/:case_id/map", to: "expense_evaluations#map_case", as: :expense_evaluation_map_case

  # Financial chat (real-time conversational assistant)
  get "financial_chat", to: "financial_chat#show", as: :financial_chat
  post "financial_chat/messages", to: "financial_chats/messages#create", as: :financial_chat_messages
  delete "financial_chat/messages", to: "financial_chats/messages#destroy", as: :clear_financial_chat_messages

  # Financial summary (month snapshot page)
  get "financial_summary", to: "financial_summary#show", as: :financial_summary

  # Savings opportunities (Pro): deterministic analysis plus an AI narrative.
  get "savings_opportunities", to: "savings_opportunities#show", as: :savings_opportunities

  # Financial habits: deterministic behavioral analysis.
  get "financial_habits", to: "financial_habits#show", as: :financial_habits
  post "financial_habits/refresh", to: "financial_habits#refresh", as: :refresh_financial_habits
  get "financial_habits/status", to: "financial_habits#status", as: :status_financial_habits
  get "financial_habits/:key", to: "financial_habits#detail", as: :financial_habit_detail
  get "habits", to: "financial_habits#show", as: :habits
  post "savings_opportunities/refresh", to: "savings_opportunities#refresh", as: :refresh_savings_opportunities
  get "savings_opportunities/status", to: "savings_opportunities#status", as: :status_savings_opportunities
  post "savings_opportunities/scenario", to: "savings_opportunities#scenario", as: :scenario_savings_opportunities

  get "debt_capacity", to: "debt_capacity#show", as: :debt_capacity
  get "debt_capacity/comparison", to: "debt_capacity#comparison", as: :debt_capacity_comparison

  # Día de Balance (reconciliation dashboard)
  get "reconciliation", to: "reconciliations#show", as: :reconciliation
  get "reconciliation/search_expenses", to: "reconciliations#search_expenses", as: :reconciliation_search_expenses
  get "reconciliation/search_movements", to: "reconciliations#search_movements", as: :reconciliation_search_movements
  post "reconciliation/payments/:recurring_template_id/assign",
       to: "reconciliations#assign_payment", as: :reconciliation_assign_payment
  post "reconciliation/sources/:money_source_id/actual_balance",
       to: "reconciliations#set_actual_balance", as: :reconciliation_actual_balance
  post "reconciliation/sources/:money_source_id/leave_pending",
       to: "reconciliations#leave_pending", as: :reconciliation_leave_pending

  # Dashboard is the app's home
  mount PaymentEngine::Engine => "/payment_engine"

  # Development-only web UI for the emails captured by letter_opener.
  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?

  get "plans", to: "plans#index", as: :plans
  get "profile", to: "profiles#show", as: :profile
  patch "profile/communications", to: "profiles#update_communications", as: :profile_communications
  get "plans/checkout_result", to: "plans#checkout_result", as: :checkout_result_plans
  get "plans/checkout_status", to: "plans#checkout_status", as: :checkout_status_plans
  post "plans/start_trial", to: "plans#start_trial", as: :start_trial_plans
  get "plans/checkout", to: "plans#checkout", as: :checkout_plans
  post "plans/checkout", to: "plans#create_checkout", as: :create_checkout_plans

  # Public marketing pages
  # The marketing home is administered with Maglev CMS and served at "/" by
  # the engine's published page preview (see the catch-all above this file).
  # "/home" legacy alias still works with a redirect to the CMS page.
  get "home", to: redirect("/", status: 301), as: :legacy_home
  get "help", to: redirect("/ayuda", status: 301), as: :legacy_help
  get "privacy", to: redirect("/privacidad", status: 301), as: :legacy_privacy
  get "terms", to: redirect("/terminos-y-condiciones", status: 301), as: :legacy_terms
  get "security", to: redirect("/seguridad", status: 301), as: :legacy_security
  get "contactanos", to: redirect("/contact", status: 301), as: :legacy_contact
  get "ayuda/buscar", to: "help_center/search#index", as: :help_center_search
  post "ayuda/valoracion", to: "help_center/ratings#create", as: :help_center_rating
  get "sitemap", to: "public_cms/sitemap#show", defaults: { format: "xml" }
  get "sitemap.xml", to: "public_cms/sitemap#show", defaults: { format: "xml" }
  root "maglev/published_page_preview#index"
  post "contact", to: "contact_messages#create", as: :contact_message
  get "dashboard", to: "dashboard#index", as: :dashboard

  get "precios", to: "home#pricing", as: :precios
  get "pricing", to: "home#pricing", as: :pricing
  get "prices", to: "home#pricing", as: :prices
  get "home/pricing", to: "home#pricing", as: :home_pricing

  # Dashboard setup banner (onboarding): per-user permanent skips. «No ahora»
  # and the banner close button never reach the server.
  post "onboarding/skip/:step", to: "onboarding#skip", as: :onboarding_skip
  post "onboarding/skip_all", to: "onboarding#skip_all", as: :onboarding_skip_all

  # Hybrid financial setup wizard
  get "financial_setup", to: "financial_setups#show", as: :financial_setup
  get "financial_setup/done", to: "financial_setups#done", as: :financial_setup_done
  post "financial_setup/select", to: "financial_setups#select", as: :financial_setup_select
  post "financial_setup/manual", to: "financial_setups#save_manual", as: :financial_setup_manual
  post "financial_setup/upload", to: "financial_setups#process_upload", as: :financial_setup_upload
  post "financial_setup/import_confirm", to: "financial_setups#import_confirm", as: :financial_setup_import_confirm
  post "financial_setup/complete", to: "financial_setups#complete", as: :financial_setup_complete
  post "financial_setup/dismiss", to: "financial_setups#dismiss", as: :financial_setup_dismiss
  post "financial_setup/reset", to: "financial_setups#reset", as: :financial_setup_reset
  get "financial_setup/step/:step", to: "financial_setups#step", as: :financial_setup_step
  get "financial_setup/step/:step/manual", to: "financial_setups#manual", as: :financial_setup_manual_screen
  get "financial_setup/step/:step/upload", to: "financial_setups#upload", as: :financial_setup_upload_screen
  get "financial_setup/step/:step/import_review", to: "financial_setups#import_review", as: :financial_setup_import_review
  get "financial_setup/step/:step/edit_all", to: "financial_setups#edit_all", as: :financial_setup_edit_all
  post "financial_setup/save_edits", to: "financial_setups#save_edits", as: :financial_setup_save_edits
  post "financial_setup/remove_source", to: "financial_setups#remove_source", as: :financial_setup_remove_source
  # Mount Maglev engine (mainly used for the content editor)
  mount Maglev::Engine => '/maglev'

  # Handle "/:path" + "/sitemap" requests by Maglev engine
  draw 'maglev/public_preview'
end
