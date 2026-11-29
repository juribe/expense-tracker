// Cookie and tracking consent for Meta Pixel.
// The pixel is only rendered server-side after this cookie is set to "granted";
// rejecting keeps it disabled. Both choices reload the page so the layout and
// CSP match the stored preference.
(function () {
  "use strict";

  var COOKIE = "yogasto_tracking_consent";
  var MAX_AGE = 60 * 60 * 24 * 180;

  function writeConsent(value) {
    var secure = window.location.protocol === "https:" ? "; Secure" : "";
    document.cookie = COOKIE + "=" + value + "; Path=/; Max-Age=" + MAX_AGE + "; SameSite=Lax" + secure;
  }

  function clearConsent() {
    document.cookie = COOKIE + "=; Path=/; Max-Age=0; SameSite=Lax";
  }

  function bind() {
    var banner = document.querySelector("[data-tracking-consent]");
    if (banner) {
      banner.removeAttribute("hidden");
      var choices = banner.querySelectorAll("[data-tracking-consent-choice]");
      Array.prototype.forEach.call(choices, function (button) {
        if (button.dataset.trackingConsentBound === "true") return;

        button.dataset.trackingConsentBound = "true";
        button.addEventListener("click", function () {
          writeConsent(button.dataset.trackingConsentChoice);
          window.location.reload();
        });
      });
    }

    var resets = document.querySelectorAll("[data-tracking-consent-reset]");
    Array.prototype.forEach.call(resets, function (button) {
      if (button.dataset.trackingConsentBound === "true") return;

      button.dataset.trackingConsentBound = "true";
      button.addEventListener("click", function () {
        clearConsent();
        window.location.reload();
      });
    });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", bind);
  } else {
    bind();
  }
  document.addEventListener("turbo:load", bind);
})();
