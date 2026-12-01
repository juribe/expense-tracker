(function () {
  // Password visibility toggle
  document.querySelectorAll("[data-toggle-pw-target]").forEach(function (button) {
    button.addEventListener("click", function () {
      var input = document.querySelector(button.getAttribute("data-toggle-pw-target"));
      if (!input) return;
      var showPassword = input.getAttribute("type") === "password";
      input.setAttribute("type", showPassword ? "text" : "password");
      button.setAttribute("aria-pressed", showPassword ? "true" : "false");

      var label = showPassword
        ? button.getAttribute("data-hide-label")
        : button.getAttribute("data-show-label");
      if (label) {
        button.setAttribute("aria-label", label);
        button.setAttribute("title", label);
      }

      var icon = button.querySelector("i");
      if (icon) {
        icon.classList.toggle("ti-eye", !showPassword);
        icon.classList.toggle("ti-eye-off", showPassword);
      }
    });
  });

  function setSubmitting(form, button, submitting) {
    var label = button.querySelector("span");

    if (submitting) {
      if (label) {
        button.dataset.originalLabel = label.textContent;
        if (button.dataset.loadingText) label.textContent = button.dataset.loadingText;
      }

      if (!button.querySelector(".spinner-border")) {
        var spinner = document.createElement("span");
        spinner.className = "spinner-border spinner-border-sm me-2";
        spinner.setAttribute("role", "status");
        spinner.setAttribute("aria-hidden", "true");
        button.prepend(spinner);
      }
    } else {
      if (label && button.dataset.originalLabel) {
        label.textContent = button.dataset.originalLabel;
      }

      var existingSpinner = button.querySelector(".spinner-border");
      if (existingSpinner) existingSpinner.remove();
    }

    button.disabled = submitting;
    form.dataset.submitting = submitting ? "true" : "false";
  }

  // Disable the submit button and show a spinner while the request is in flight.
  // A second submit event is ignored so the account is never created twice.
  document.querySelectorAll("form.auth-form").forEach(function (form) {
    form.addEventListener("submit", function (event) {
      if (form.dataset.submitting === "true") {
        event.preventDefault();
        return;
      }

      var button = form.querySelector('button[type="submit"], input[type="submit"]');
      if (!button) return;
      setSubmitting(form, button, true);
    });
  });

  // Restore the button if the browser returns to the page from its back/forward
  // cache after the request was cancelled.
  window.addEventListener("pageshow", function () {
    document.querySelectorAll("form.auth-form[data-submitting='true']").forEach(function (form) {
      var button = form.querySelector('button[type="submit"], input[type="submit"]');
      if (button) setSubmitting(form, button, false);
    });
  });

  // Auto-redirect after a successful password reset
  var redirectEl = document.querySelector("[data-auto-redirect-to]");
  if (redirectEl) {
    setTimeout(function () {
      window.location.href = redirectEl.getAttribute("data-auto-redirect-to");
    }, 3000);
  }
})();
