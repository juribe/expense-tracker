/* PWA unlock redirect.
 * A timed-out session renders a marker in the head. Only the installed app
 * (standalone display mode) opens the passkey unlock screen; regular browsers
 * keep the existing sign-in flow. */
(function () {
  "use strict";

  if (window.yogastoPwaUnlockLoaded) return;
  window.yogastoPwaUnlockLoaded = true;

  function isStandalone() {
    try {
      return (
        (window.matchMedia && window.matchMedia("(display-mode: standalone)").matches) ||
        window.navigator.standalone === true
      );
    } catch (error) {
      return false;
    }
  }

  function unlockUrl() {
    var meta = document.querySelector('meta[name="pwa-unlock-redirect"]');
    if (meta) return meta.getAttribute("content");

    var marker = document.querySelector("[data-pwa-unlock-redirect]");
    return marker ? marker.getAttribute("data-pwa-unlock-redirect") : null;
  }

  function redirect() {
    if (!isStandalone()) return;

    var url = unlockUrl();
    if (url) window.location.replace(url);
  }

  redirect();
  document.addEventListener("turbo:load", redirect);
})();
