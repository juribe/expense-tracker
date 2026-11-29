# frozen_string_literal: true

require "test_helper"

class GmailConnectionsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = User.create!(name: "Gmail Ctl User", email: "gmail_ctl_test@example.com", password: "password123")
    sign_in @user
  end

  test "requires authentication" do
    sign_out :user

    get gmail_connection_path

    assert_redirected_to new_user_session_path
  end

  test "index renders the settings page" do
    get gmail_connection_path

    assert_response :success
    assert_select "h1", text: I18n.t("gmail.title")
    assert_select ".page-subtitle", text: I18n.t("gmail.subtitle")
    # The "how it works" guide is localized content, not hardcoded English.
    assert_select ".gmail-step", count: 4
    assert_select ".gmail-step", text: /Evitamos duplicados/
    assert_select ".gmail-how-closing", text: /^¡Así puedes mantener tus gastos al día/
  end

  test "index explains the Google warning before starting the Gmail OAuth flow" do
    with_env({ "GOOGLE_CLIENT_ID" => "client-id", "GOOGLE_CLIENT_SECRET" => "client-secret" }) do
      get gmail_connection_path
    end

    assert_response :success
    assert_select "[data-testid='gmail-oauth-warning-trigger'][data-bs-target='#gmailOauthWarningModal']",
                  text: /#{I18n.t("gmail.connect")}/
    assert_select "#gmailOauthWarningModal[role='dialog'][aria-labelledby='gmailOauthWarningTitle']"
    assert_select "#gmailOauthWarningTitle", text: I18n.t("gmail.oauth_warning.title")
    assert_select "#gmailOauthWarningModal .gmail-oauth-warning-steps li", count: 5
    assert_select "#gmailOauthWarningModal", text: /Configuración avanzada/
    assert_select "#gmailOauthWarningModal", text: /Yogasto está trabajando para completar esta verificación/
    assert_select "#gmailOauthWarningModal a[href='#{start_gmail_auth_path}']",
                  text: /#{I18n.t("gmail.oauth_warning.continue")}/
    assert_select "#gmailOauthWarningModal a[href='#{start_gmail_auth_path}'] i", count: 0
    assert_select "#gmailOauthWarningModal button[data-bs-dismiss='modal']",
                  text: I18n.t("gmail.oauth_warning.cancel")
  end

  test "index omits the Gmail OAuth warning once an account is connected" do
    GmailConnection.create!(user: @user, email: "me@gmail.com")

    get gmail_connection_path

    assert_response :success
    assert_select "#gmailOauthWarningModal", count: 0
    assert_select "[data-testid='gmail-oauth-warning-trigger']", count: 0
  end

  test "index renders the identification criteria form for a configured connection" do
    GmailConnection.create!(user: @user, email: "me@gmail.com",
                            search_config: { senders: [ "a@bank.com" ], domains: [ "bank.com" ],
                                             subject_keywords: [ "compra" ] })

    get gmail_connection_path

    assert_response :success
    assert_select "[data-testid='config-completed-card']"
    assert_select "form[action='#{gmail_connection_path}'] textarea[name='search_config[senders]']", count: 1
    assert_select "textarea[name='search_config[domains]']", count: 1
    assert_select "textarea[name='search_config[subject_keywords]']", count: 1
    assert_select "input[type='submit'][value='#{I18n.t("gmail.save_criteria")}']"
  end

  test "index prefills gmail criteria from confirmed recognition when search config is empty" do
    GmailConnection.create!(user: @user, email: "me@gmail.com",
                            setup_suggestions: { "scanned" => 1, "passed" => 1, "suggestions" => 0,
                                                 "senders" => [], "domains" => [],
                                                 "subject_keywords" => [], "subject_templates" => [] })
    source = @user.money_sources.create!(name: "Davibank", kind: "account",
                                         starting_balance: 0, bank: "Davibank", identifier: "5678")
    source.ensure_recognition.replace_identifiers(
      sender: [ "DAVIbankInforma@davibank.com" ],
      domain: [ "davibank.com" ]
    )

    get gmail_connection_path

    assert_response :success
    assert_select "textarea[name='search_config[senders]']",
                  text: /DAVIbankInforma@davibank\.com/
    assert_select "textarea[name='search_config[domains]']",
                  text: /davibank\.com/
  end

  test "index marks imported expenses to open in the expense drawer" do
    @user.expenses.create!(description: "Compra importada", amount: 12.50, date: Date.current, source: "gmail",
                           category: Category.create!(user: @user, name: "Otros", category_type: "expense"),
                           money_source: @user.money_sources.first || @user.money_sources.create!(name: "Cuenta", kind: "account", starting_balance: 1_000_000))

    get gmail_connection_path

    assert_response :success
    assert_select "a[data-expense-drawer][data-view-url]"
  end

  test "index points the setup suggestions CTA to the recognition page" do
    GmailConnection.create!(user: @user, email: "me@gmail.com")
    GmailConnection.first.update!(setup_suggestions: { "opened" => 10, "passed" => 2,
                                                       "senders" => [ { "value" => "a@b.com", "count" => 2 } ] })

    get gmail_connection_path
    assert_select "[data-testid='setup-suggestions-card'] a[href='#{money_sources_recognition_path}']"  end

  test "index renders the initial-sync button with a loading spinner for an unconfigured connection" do
    GmailConnection.create!(user: @user, email: "me@gmail.com")

    get gmail_connection_path

    assert_response :success
    assert_select "button", text: /#{I18n.t("gmail.find_notifications")}/
    assert_select "button[data-turbo-submits-with]"    # The initial-sync button carries the status endpoint: the page JS starts
    # polling right away and keeps it across the redirect to the recognition
    # page, so the results appear without a manual reload.
    assert_select "form.button_to[action='#{setup_sync_gmail_connection_path}'] [data-sync-status-path]",
                  count: 1
  end

  test "start_auth redirects to google when oauth is configured" do
    source = @user.money_sources.create!(name: "Davibank", kind: "account", starting_balance: 0, bank: "davibank")
    source.ensure_recognition.replace_identifiers(keyword: [ "davi" ])

    with_env({ "GOOGLE_CLIENT_ID" => "client-id", "GOOGLE_CLIENT_SECRET" => "client-secret" }) do
      post start_gmail_auth_path

      assert_response :redirect
      assert_match(%r{\Ahttps://accounts\.google\.com/o/oauth2/v2/auth}, @response.headers["Location"])
      assert_includes @response.headers["Location"], "client_id=client-id"
      refute_nil session[:gmail_oauth_state]
    end
  end

  test "start_auth blocks gmail when the user has no money sources" do
    with_env({ "GOOGLE_CLIENT_ID" => "client-id", "GOOGLE_CLIENT_SECRET" => "client-secret" }) do
      post start_gmail_auth_path

      assert_redirected_to money_sources_recognition_path
      assert_equal I18n.t("money_sources.recognition.gmail_blocked"), flash[:alert]
      assert_nil session[:gmail_oauth_state]
    end
  end

  test "start_auth allows gmail without recognition configuration (first sync discovers it)" do
    @user.money_sources.create!(name: "Davibank", kind: "account", starting_balance: 0, bank: "davibank")

    with_env({ "GOOGLE_CLIENT_ID" => "client-id", "GOOGLE_CLIENT_SECRET" => "client-secret" }) do
      post start_gmail_auth_path

      assert_response :redirect
      assert_match(%r{\Ahttps://accounts\.google\.com/o/oauth2/v2/auth}, @response.headers["Location"])
      assert_includes @response.headers["Location"], "client_id=client-id"
      refute_nil session[:gmail_oauth_state]
    end
  end

  test "start_auth allows gmail when a source is recognition-configured" do
    source = @user.money_sources.create!(name: "Davibank", kind: "account", starting_balance: 0, bank: "davibank")
    source.ensure_recognition.replace_identifiers(keyword: [ "davi" ])

    with_env({ "GOOGLE_CLIENT_ID" => "client-id", "GOOGLE_CLIENT_SECRET" => "client-secret" }) do
      post start_gmail_auth_path

      assert_response :redirect
      assert_match(%r{\Ahttps://accounts\.google\.com/o/oauth2/v2/auth}, @response.headers["Location"])
    end
  end

  test "start_auth explains missing configuration instead of failing" do
    with_env({ "GOOGLE_CLIENT_ID" => nil, "GOOGLE_CLIENT_SECRET" => nil }) do
      post start_gmail_auth_path

      assert_redirected_to gmail_connection_path
      assert_match(/configurado/, flash[:alert])
    end
  end

  test "callback rejects mismatched oauth state (CSRF)" do
    get google_callback_path, params: { code: "abc", state: "evil-state" }

    assert_redirected_to gmail_connection_path
    assert_match(/estado/i, flash[:alert])
    assert_equal 0, GmailConnection.count
  end

  test "callback connects the gmail account and stores tokens" do
    source = @user.money_sources.create!(name: "Davibank", kind: "account", starting_balance: 0, bank: "davibank")
    source.ensure_recognition.replace_identifiers(keyword: [ "davi" ])

    with_env({ "GOOGLE_CLIENT_ID" => "client-id", "GOOGLE_CLIENT_SECRET" => "client-secret" }) do
      post start_gmail_auth_path
      assert_response :redirect
      state = session[:gmail_oauth_state]

      exchange_result = { access_token: "at", refresh_token: "rt", expires_at: 1.hour.from_now, id_token: nil }
      stub_method(Gmail::OauthClient, :exchange_code, exchange_result) do
        stub_method(Gmail::OauthClient, :userinfo, { sub: "google-sub-123", email: "me@gmail.com", email_verified: true }) do
          get google_callback_path, params: { code: "abc", state: state }
        end
      end
    end

    assert_redirected_to gmail_connection_path
    assert_not_nil flash[:notice]

    connection = @user.gmail_connections.reload.last
    assert_equal "me@gmail.com", connection.email
    assert_equal "google-sub-123", connection.google_account_id
    assert_equal "at", connection.access_token
    assert_equal "rt", connection.refresh_token
    assert connection.active?
    assert_nil session[:gmail_oauth_state]
  end

  test "callback rejects an unverified Google email" do
    @user.money_sources.create!(name: "Gmail Unverified Bank", kind: "account",
                                starting_balance: 0, bank: "davibank")
    with_env({ "GOOGLE_CLIENT_ID" => "client-id", "GOOGLE_CLIENT_SECRET" => "client-secret" }) do
      post start_gmail_auth_path
    end
    state = session[:gmail_oauth_state]
    exchange_result = { access_token: "at", refresh_token: "rt", expires_at: 1.hour.from_now, id_token: nil }

    stub_method(Gmail::OauthClient, :exchange_code, exchange_result) do
      stub_method(Gmail::OauthClient, :userinfo,
                  { sub: "google-sub-unverified", email: "unverified@gmail.com", email_verified: false }) do
        get google_callback_path, params: { code: "abc", state: state }
      end
    end

    assert_redirected_to gmail_connection_path
    assert_match(/verific/i, flash[:alert])
    assert_equal 0, GmailConnection.where(email: "unverified@gmail.com").count
    assert_nil PremiumIdentity.find_by(identity_type: "gmail")
  end

  test "update saves search criteria under the search_config column" do
    GmailConnection.create!(user: @user, email: "me@gmail.com")

    patch gmail_connection_path, params: {
      search_config: { senders: "notifications@bank.com, alerts@nequi.co", domains: "", subject_keywords: "" }
    }

    assert_redirected_to gmail_connection_path
    assert_equal I18n.t("gmail_messages.criteria_updated"), flash[:notice]

    connection = @user.gmail_connections.last
    assert_equal [ "notifications@bank.com", "alerts@nequi.co" ], connection.search_config_hash[:senders]
    assert_equal [], connection.search_config_hash[:domains]
    assert_equal [], connection.search_config_hash[:subject_keywords]
  end

  test "setup_sync enqueues the setup scan job without claiming the connection" do
    GmailConnection.create!(user: @user, email: "me@gmail.com")

    with_active_job_adapter(:test) do
      assert_enqueued_with(job: GmailSetupSyncJob) do
        post setup_sync_gmail_connection_path
      end
    end

    # The recognition results live on the recognition page: land there.
    assert_redirected_to money_sources_recognition_path
    # The job owns the syncing claim; the controller only enqueues it.
    assert_nil @user.gmail_connections.last.reload.syncing
  end

  test "saving setup criteria with next=recognition lands on the recognition page" do
    GmailConnection.create!(user: @user, email: "me@gmail.com")

    patch gmail_connection_path, params: {
      next: "recognition",
      search_config: { senders: "notifications@bank.com", domains: "", subject_keywords: "pago" }
    }

    assert_redirected_to money_sources_recognition_path
    assert_equal [ "notifications@bank.com" ], @user.gmail_connections.last.search_config_hash[:senders]
  end

  test "disconnect removes the connection but keeps processed email history" do
    GmailConnection.create!(user: @user, email: "me@gmail.com")
    ProcessedEmail.create!(user: @user, provider: "gmail", message_id: "m1", status: "processed")

    delete gmail_connection_path

    assert_redirected_to gmail_connection_path
    assert_equal 0, GmailConnection.count
    assert_equal 1, ProcessedEmail.count
  end

  test "sync enqueues a background job instead of blocking the request" do
    GmailConnection.create!(user: @user, email: "me@gmail.com")

    with_active_job_adapter(:test) do
      assert_enqueued_with(job: GmailSyncJob) do
        post sync_gmail_connection_path
      end
    end

    assert_redirected_to gmail_connection_path
    assert_match(/segundo plano/, flash[:notice])
  end

  test "sync leaves the syncing claim to the job" do
    GmailConnection.create!(user: @user, email: "me@gmail.com")

    with_active_job_adapter(:test) do
      post sync_gmail_connection_path
    end

    assert_redirected_to gmail_connection_path
    assert_nil GmailConnection.last.reload.syncing
  end

  test "sync refuses to enqueue while another sync is running" do
    GmailConnection.create!(user: @user, email: "me@gmail.com", syncing: Time.current)

    with_active_job_adapter(:test) do
      assert_no_enqueued_jobs only: [ GmailSyncJob, GmailSetupSyncJob ] do
        post sync_gmail_connection_path
        post setup_sync_gmail_connection_path
      end
    end

    assert_redirected_to gmail_connection_path
    assert_equal I18n.t("gmail_messages.sync_in_progress"), flash[:alert]
  end

  test "setup_sync refuses to enqueue while another sync is running" do
    GmailConnection.create!(user: @user, email: "me@gmail.com", syncing: Time.current)

    with_active_job_adapter(:test) do
      assert_no_enqueued_jobs only: GmailSetupSyncJob do
        post setup_sync_gmail_connection_path
      end
    end

    assert_redirected_to gmail_connection_path
    assert_equal I18n.t("gmail_messages.sync_in_progress"), flash[:alert]
  end

  test "a stale syncing flag does not block a new sync" do
    GmailConnection.create!(user: @user, email: "me@gmail.com",
                            syncing: GmailConnection::STALE_SYNC_TIMEOUT.ago - 1.minute)

    with_active_job_adapter(:test) do
      assert_enqueued_with(job: GmailSyncJob) do
        post sync_gmail_connection_path
      end
    end

    assert_redirected_to gmail_connection_path
  end

  test "index disables sync buttons and shows the loader while a sync runs" do
    GmailConnection.create!(user: @user, email: "me@gmail.com",
                           search_config: { senders: [ "notifications@bank.com" ] },
                           syncing: Time.current)
    get gmail_connection_path

    assert_response :success
    assert_select "button[disabled]", count: 1
    assert_select "[data-sync-in-progress]"
    assert_select "[data-testid='sync-running-badge']"  end

  test "sync_status reports a running sync" do
    connection = GmailConnection.create!(user: @user, email: "me@gmail.com")
    connection.update_column(:syncing, Time.current)

    get gmail_sync_status_path

    assert_response :success
    body = JSON.parse(response.body)
    assert_equal true, body["syncing"]
    assert_nil body["summary"]
  end

  test "sync_status reports the stored summary once complete" do
    GmailConnection.create!(user: @user, email: "me@gmail.com")
    GmailConnection.first.update!(syncing: nil, last_sync_summary: { fetched: 3, created: 2, failed: 1 })

    get gmail_sync_status_path

    assert_response :success
    body = JSON.parse(response.body)
    assert_equal false, body["syncing"]
    assert_equal 3, body["summary"]["fetched"]
  end

  test "sync runs the job which reports the summary" do
    GmailConnection.create!(user: @user, email: "me@gmail.com",
                           search_config: { senders: [ "notifications@bank.com" ] })
    connection = GmailConnection.first
    summary = { fetched: 0, created: 0, ignored: 0, needs_review: 0, failed: 0, skipped: 0 }
    calls = 0
    stub_method(Gmail::SyncService, :call, ->(*) { calls += 1; summary }) do
      with_active_job_adapter(:inline) do
        GmailSyncJob.perform_later(connection_id: connection.id)
      end
    end

    assert_equal 1, calls
  end

  test "approve creates expenses from a reviewed transaction" do
    category = Category.create!(name: "Restaurants", is_default: true, category_type: "expense")
    payment_source = @user.money_sources.create!(name: "Visa", kind: "credit_card", identifier: "1234")
    review = ProcessedEmail.create!(
      user: @user,
      provider: "gmail",
      message_id: "msg-review-1",
      status: "needs_review",
      payload: {
        subject: "Compra",
        transactions: [
          {
            "type" => "expense", "amount" => 48_500, "currency" => "COP",
            "merchant" => "Restaurante XYZ", "category" => "restaurants",
            "occurred_at" => "2026-08-23T14:30:00", "confidence" => 0.4,
            "card_last_four" => "1234"
          }
        ]
      }.to_json
    )

    post approve_gmail_review_path(review)

    assert_redirected_to gmail_connection_path
    review.reload
    assert_equal "processed", review.status

    expense = Expense.find(review.expense_id)
    assert_equal BigDecimal("-48500.0"), expense.amount
    assert_equal "gmail", expense.source
    assert_equal category.id, expense.category_id
    assert_equal "msg-review-1", expense.gmail_message_id
    assert_equal payment_source, expense.money_source
  end

  test "approve creates a reviewable candidate when the category does not resolve" do
    review = ProcessedEmail.create!(
      user: @user,
      provider: "gmail",
      message_id: "msg-review-candidate",
      status: "needs_review",
      payload: {
        subject: "Compra",
        transactions: [
          {
            "type" => "expense", "amount" => 48_500, "currency" => "COP",
            "merchant" => "SAO", "category" => "groceries",
            "occurred_at" => "2026-08-23T14:30:00", "confidence" => 0.4
          }
        ]
      }.to_json
    )

    assert_no_difference -> { Expense.count } do
      assert_no_difference -> { Category.count } do
        assert_difference -> { ExpenseCandidate.count }, 1 do
          post approve_gmail_review_path(review)
        end
      end
    end

    assert_redirected_to gmail_connection_path
    assert_equal "processed", review.reload.status
    assert_nil review.expense_id

    candidate = ExpenseCandidate.last
    assert_equal "gmail", candidate.source
    assert_nil candidate.category_id
    assert_nil candidate.category_suggestion
    assert_equal "msg-review-candidate", candidate.metadata["gmail_message_id"]
    assert_equal "groceries", candidate.metadata["category_hint"]
    assert_equal "Compra", candidate.original_input
    assert_equal 48_500.to_d, candidate.amount
    assert_equal Date.new(2026, 8, 23), candidate.date
    assert_equal "SAO", candidate.description
    assert_equal "needs_review", candidate.status
  end

  test "reject discards a reviewed transaction without creating expenses" do
    review = ProcessedEmail.create!(user: @user, provider: "gmail", message_id: "msg-review-2",
                                    status: "needs_review", payload: "{}")

    post reject_gmail_review_path(review)

    assert_redirected_to gmail_connection_path
    assert_equal "ignored", review.reload.status
    assert_equal 0, Expense.count
  end

  test "users cannot touch other users' reviews" do
    other_user = User.create!(name: "Other", email: "gmail_other@example.com", password: "password123")
    foreign = ProcessedEmail.create!(user: other_user, provider: "gmail", message_id: "foreign-msg",
                                     status: "needs_review", payload: "{}")

    post approve_gmail_review_path(foreign)
    assert_response :not_found
  end

  test "index shows a re-authorization prompt when the sync failed with invalid_grant" do
    GmailConnection.create!(user: @user, email: "me@gmail.com",
                            last_sync_summary: { "error" => "Google OAuth request failed (HTTP 400): invalid_grant" })

    get gmail_connection_path

    assert_response :success
    assert_select "[data-testid='reauth-alert']"
  end

  test "index does not show the re-authorization prompt for a healthy connection" do
    GmailConnection.create!(user: @user, email: "me@gmail.com")

    get gmail_connection_path

    assert_response :success
    assert_select "[data-testid='reauth-alert']", count: 0
  end

  test "sync_status exposes the authorization_expired flag" do
    GmailConnection.create!(user: @user, email: "me@gmail.com",
                            last_sync_summary: { "error" => "invalid_grant" })

    get gmail_sync_status_path

    assert_response :success
    assert_equal true, JSON.parse(response.body)["authorization_expired"]
  end

  test "index lists only the current user's pending reviews" do
    other_user = User.create!(name: "Other Reviews", email: "gmail_other_reviews@example.com",
                              password: "password123")
    pending_review_for(@user, "own-review", "Cafe Propio")
    pending_review_for(other_user, "foreign-review", "Cafe Ajeno")

    get gmail_connection_path

    assert_response :success
    assert_select "[data-testid='review-row']", count: 1
    assert_select "[data-testid='review-row']", text: /Cafe Propio/
    assert_no_match(/Cafe Ajeno/, response.body)
  end

  test "callback records the connected Gmail address as a premium identity" do
    connect_gmail_callback(email: "premium-inbox@gmail.com")

    assert_redirected_to gmail_connection_path
    identity = PremiumIdentity.find_by(
      identity_type: "gmail",
      fingerprint: PremiumIdentities::Fingerprint.call(identity_type: "gmail", value: "premium-inbox@gmail.com")
    )
    assert identity
    assert_equal @user.id, identity.first_user_id
  end

  test "callback rejects a Gmail address already used by another account" do
    owner = User.create!(name: "Gmail Owner", email: "gmail_owner@example.com", password: "password123")
    PremiumIdentities::Protection.claim!(identity_type: "gmail", value: "blocked-inbox@gmail.com", user: owner)

    connect_gmail_callback(email: "blocked-inbox@gmail.com")

    assert_redirected_to gmail_connection_path
    assert_match(/otra cuenta/i, flash[:alert])
    assert_equal 0, @user.gmail_connections.count
  end

  test "disconnecting Gmail keeps the identity blocked for other accounts" do
    connect_gmail_callback(email: "kept-inbox@gmail.com")
    connection = @user.gmail_connections.last
    delete gmail_connection_path(connection)
    assert_redirected_to gmail_connection_path

    other = User.create!(name: "Other Gmail", email: "other_gmail_identity@example.com", password: "password123")
    identity = PremiumIdentity.find_by(identity_type: "gmail")
    assert identity
    assert_not identity.released?
    assert_not PremiumIdentities::Protection.available?(
      identity_type: "gmail", value: "kept-inbox@gmail.com", user: other
    )
  end

  private

  def connect_gmail_callback(email:)
    @user.money_sources.create!(name: "Gmail Callback Bank", kind: "account",
                                starting_balance: 0, bank: "davibank")
    with_env({ "GOOGLE_CLIENT_ID" => "client-id", "GOOGLE_CLIENT_SECRET" => "client-secret" }) do
      post start_gmail_auth_path
    end
    state = session[:gmail_oauth_state]
    exchange_result = { access_token: "at", refresh_token: "rt", expires_at: 1.hour.from_now, id_token: nil }

    stub_method(Gmail::OauthClient, :exchange_code, exchange_result) do
      stub_method(Gmail::OauthClient, :userinfo, { sub: "google-sub-#{SecureRandom.hex(4)}", email: email, email_verified: true }) do
        get google_callback_path, params: { code: "abc", state: state }
      end
    end
  end

  def pending_review_for(user, message_id, merchant)
    ProcessedEmail.create!(
      user: user,
      provider: "gmail",
      message_id: message_id,
      status: "needs_review",
      payload: {
        subject: "Compra",
        transactions: [ {
          "type" => "expense", "amount" => 10_000, "merchant" => merchant,
          "occurred_at" => "2026-08-23T14:30:00", "confidence" => 0.4
        } ]
      }.to_json
    )
  end
end
