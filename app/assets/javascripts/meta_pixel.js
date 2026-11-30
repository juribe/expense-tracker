// Meta Pixel bootstrap for Yogasto.
// The server renders the pixel id, page type and pending conversion events only
// after consent. This module initializes the official fbevents.js once, emits a
// single PageView per navigation and forwards queued conversion events once.
(function () {
  "use strict";

  var STANDARD_EVENTS = {
    PageView: true,
    ViewContent: true,
    CompleteRegistration: true,
    InitiateCheckout: true,
    Purchase: true
  };

  // content_type is intentionally omitted: Meta only accepts product or
  // product_group, and these pages do not reference catalog items.
  var VIEW_CONTENT = {
    landing: { content_name: "Yogasto", content_category: "landing" },
    features: { content_name: "Funcionalidades", content_category: "features" },
    pricing: { content_name: "Planes y precios", content_category: "pricing" }
  };

  function metaContent(name) {
    var element = document.querySelector('meta[name="' + name + '"]');
    return element ? element.getAttribute("content") : null;
  }

  function config() {
    var id = metaContent("meta-pixel-id");
    if (!id) return null;

    var events = [];
    var rawEvents = metaContent("meta-pixel-events");
    if (rawEvents) {
      try {
        events = JSON.parse(rawEvents) || [];
      } catch (error) {
        events = [];
      }
    }

    return {
      id: id,
      pageType: metaContent("meta-pixel-page-type") || "",
      pageView: metaContent("meta-pixel-page-view") === "true",
      events: events
    };
  }

  function ensureFbq() {
    if (window.fbq) return;

    var fbq = function () {
      if (fbq.callMethod) {
        fbq.callMethod.apply(fbq, arguments);
      } else {
        fbq.queue.push(arguments);
      }
    };
    fbq.push = fbq;
    fbq.loaded = true;
    fbq.version = "2.0";
    fbq.queue = [];
    window.fbq = fbq;
    window._fbq = fbq;
  }

  function loadScript() {
    if (document.querySelector('script[src*="connect.facebook.net"]')) return;

    var script = document.createElement("script");
    script.id = "yogasto-meta-pixel-sdk";
    script.async = true;
    script.src = "https://connect.facebook.net/en_US/fbevents.js";

    var firstScript = document.getElementsByTagName("script")[0];
    if (firstScript && firstScript.parentNode) {
      firstScript.parentNode.insertBefore(script, firstScript);
    } else {
      document.head.appendChild(script);
    }
  }

  function state() {
    if (!window.__yogastoMetaPixel) {
      window.__yogastoMetaPixel = { pixelId: null, initialized: false, lastHref: null };
    }
    return window.__yogastoMetaPixel;
  }

  function init(cfg) {
    var current = state();
    if (current.initialized && current.pixelId === cfg.id) return;

    ensureFbq();
    loadScript();
    window.fbq("init", cfg.id);
    current.pixelId = cfg.id;
    current.initialized = true;
  }

  function track(name, params, eventId) {
    var cfg = config();
    if (!cfg || !cfg.id) return;

    init(cfg);

    var current = state();
    if (eventId) {
      if (!current.firedEventIds) current.firedEventIds = {};
      if (current.firedEventIds[eventId]) return;

      current.firedEventIds[eventId] = true;
    }

    var payload = params || {};
    if (eventId) {
      window.fbq(STANDARD_EVENTS[name] ? "track" : "trackCustom", name, payload, { eventID: eventId });
    } else {
      window.fbq(STANDARD_EVENTS[name] ? "track" : "trackCustom", name, payload);
    }
  }

  function trackPage(cfg) {
    if (!cfg.pageView) {
      state().lastHref = null;
      return;
    }

    init(cfg);
    var current = state();
    var href = window.location.pathname + window.location.search;
    if (current.lastHref === href) return;

    current.lastHref = href;
    track("PageView");

    var viewContent = VIEW_CONTENT[cfg.pageType];
    if (viewContent) track("ViewContent", viewContent);
  }

  function trackPending(cfg) {
    (cfg.events || []).forEach(function (event) {
      if (!event || !event.name) return;
      track(event.name, event.params || {}, event.event_id);
    });
  }

  function bindInitiateCheckout() {
    var forms = document.querySelectorAll("form[data-meta-initiate-checkout]");
    Array.prototype.forEach.call(forms, function (form) {
      if (form.dataset.metaCheckoutBound === "true") return;

      form.dataset.metaCheckoutBound = "true";
      form.addEventListener("submit", function () {
        if (form.dataset.metaCheckoutFired === "true") return;

        form.dataset.metaCheckoutFired = "true";
        var value = parseFloat(form.dataset.metaValue);
        var params = { num_items: 1 };
        if (!isNaN(value)) params.value = value;
        if (form.dataset.metaCurrency) params.currency = form.dataset.metaCurrency;
        track("InitiateCheckout", params);
      });
    });
  }

  function boot() {
    var cfg = config();
    if (!cfg) {
      // A Turbo visit to an untracked page must not suppress the next tracked
      // PageView when the visitor returns.
      state().lastHref = null;
      return;
    }

    init(cfg);
    trackPage(cfg);
    trackPending(cfg);
    bindInitiateCheckout();
  }

  if (!window.YogastoMetaPixel) {
    window.YogastoMetaPixel = { track: track };
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", boot);
  } else {
    boot();
  }
  document.addEventListener("turbo:load", boot);
})();
