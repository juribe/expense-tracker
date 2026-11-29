# frozen_string_literal: true

require "application_system_test_case"

# The Gmail settings page must explain Google's "unverified app" warning before
# the user leaves Yogasto. The modal reuses the existing authorization link.
class GmailOauthWarningTest < ApplicationSystemTestCase
  driven_by :selenium_chrome_headless

  setup do
    @user = User.create!(name: "Gmail Warning User", email: "gmail_warning@example.com",
                         password: "password123")
    @user.confirm
  end

  test "connecting Gmail opens the warning modal and cancel stays on the page" do
    with_google_oauth_configured { open_warning_modal }

    assert_text I18n.t("gmail.oauth_warning.title")
    assert_selector "#gmailOauthWarningModal a[href='#{start_gmail_auth_path}']"
    assert page.evaluate_script(
      "document.getElementById('gmailOauthWarningModal').contains(document.activeElement)"
    )

    click_button I18n.t("gmail.oauth_warning.cancel")

    assert_no_selector "#gmailOauthWarningModal.show", wait: 10
    assert_current_path gmail_connection_path
  end

  test "Escape closes the warning modal" do
    with_google_oauth_configured { open_warning_modal }

    find("#gmailOauthWarningModal").send_keys(:escape)

    assert_no_selector "#gmailOauthWarningModal.show", wait: 10
  end

  private

  def with_google_oauth_configured
    stub_method(Gmail::OauthClient, :configured?, true) { yield }
  end

  def open_warning_modal
    sign_in @user
    visit gmail_connection_path
    find("[data-testid='gmail-oauth-warning-trigger']").click
    assert_selector "#gmailOauthWarningModal.show", wait: 10
    wait_for_modal_transition "#gmailOauthWarningModal"
  end

  def sign_in(user)
    visit new_user_session_path
    fill_in "user_email", with: user.email
    fill_in "user_password", with: "password123"
    click_button I18n.t("auth.sign_in")
    assert_selector "aside.left-sidebar", wait: 10
  end
end
