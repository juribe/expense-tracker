/* Initial balance modal (simple tracking):
 * validates the amount before sending it to the server. The app-wide money
 * mask in application.js rewrites the field to machine format on submit, so
 * this module uses MoneyInputs.sanitizeValue when available instead of
 * guessing between "1.234" (thousands) and "1.234" (decimal). */
(function () {
  "use strict";

  function sanitizedValue(input) {
    if (window.MoneyInputs && typeof window.MoneyInputs.sanitizeValue === "function") {
      return window.MoneyInputs.sanitizeValue(input.value);
    }
    return String(input.value || "").trim();
  }

  function showError(form) {
    var error = form.querySelector("[data-onboarding-balance-error]");
    if (error) error.hidden = false;
  }

  function hideError(form) {
    var error = form.querySelector("[data-onboarding-balance-error]");
    if (error) error.hidden = true;
  }

  function bindForm(form) {
    if (form.dataset.onboardingBalanceBound === "true") return;
    form.dataset.onboardingBalanceBound = "true";

    var input = form.querySelector("[data-onboarding-balance-input]");
    if (!input) return;

    input.addEventListener("input", function () { hideError(form); });

    form.addEventListener("submit", function (event) {
      var raw = String(input.value || "").trim();
      var sanitized = sanitizedValue(input);
      var value = raw === "" || sanitized === "" ? NaN : Number(sanitized);

      if (!Number.isFinite(value) || value < 0) {
        event.preventDefault();
        showError(form);
        input.focus();
      }
    });
  }

  function init() {
    document.querySelectorAll("form[data-onboarding-balance-form]").forEach(bindForm);
  }

  document.addEventListener("DOMContentLoaded", init);
  document.addEventListener("turbo:load", init);
})();
