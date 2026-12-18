// Site analytics: page views and the clicks that lead to an install (download, GitHub, console, pricing, free trial).
// Cookieless: PostHog keeps its id in sessionStorage for this tab only, records no text, no replays and no
// autocapture, and stays off when the browser sends Do Not Track or Global Privacy Control.
// Events land in the same PostHog project as the console with product=openskydive, so the growth data
// (mars_data ph.events) can line site visits and download clicks up with sign-ins.
(() => {
  if (navigator.doNotTrack === "1" || navigator.globalPrivacyControl === true) return;
  if (!/^(www\.)?openskydive\.bot$/.test(location.hostname)) return;
  const TOKEN = "phc_AQGJHRbMWPkJSfg9Qg2JkDBhMDcmxmTGek7a6NA3tqem";
  const queue = [];
  let ph = null;
  const capture = (event, props) => (ph ? ph.capture(event, props, { send_instantly: true, transport: "sendBeacon" }) : queue.push([event, props]));

  const s = document.createElement("script");
  s.async = true;
  s.src = "https://us-assets.i.posthog.com/static/array.full.js";
  s.onload = () => {
    if (!window.posthog) return;
    window.posthog.init(TOKEN, {
      api_host: "https://us.i.posthog.com",
      persistence: "sessionStorage",
      person_profiles: "identified_only",
      autocapture: false,
      capture_pageview: true,
      capture_pageleave: true,
      disable_session_recording: true,
      disable_surveys: true,
      mask_all_text: true,
      mask_all_element_attributes: true,
      loaded: (client) => {
        client.register({ product: "openskydive", site_lang: document.documentElement.lang || "en" });
        ph = client;
        for (const [e, p] of queue.splice(0)) capture(e, p);
      },
    });
  };
  document.head.appendChild(s);

  const os = /Windows NT/.test(navigator.userAgent) ? "win" : /Macintosh/.test(navigator.userAgent) ? "mac" : "other";
  document.addEventListener("click", (ev) => {
    const a = ev.target.closest && ev.target.closest("a[href]");
    if (!a) return;
    const url = new URL(a.href, location.href);
    const placement = a.closest("section[id], header, footer, nav")?.id || a.closest("header, footer, nav")?.tagName.toLowerCase() || "";
    const base = { placement, visitor_os: os, label: (a.dataset.track || "").slice(0, 40) };
    if (a.dataset.track === "trial") {
      capture("osd_trial_click", base);
    } else if (url.hostname === location.hostname && url.pathname.startsWith("/download/")) {
      const asset = url.pathname.slice("/download/".length);
      capture("osd_download_click", { ...base, asset, platform: asset.endsWith(".dmg") ? "mac" : asset.endsWith(".exe") ? "win" : "other" });
    } else if (url.hostname === "github.com") {
      capture("osd_github_click", { ...base, path: url.pathname.split("/").slice(3, 4).join("") || "repo" });
    } else if (url.hostname === location.hostname && url.pathname.startsWith("/console")) {
      capture("osd_console_click", { ...base, path: url.pathname });
    } else if (/checkout|pricing/.test(url.pathname)) {
      capture("osd_pricing_click", { ...base, path: url.pathname, plan: url.searchParams.get("plan") || null, currency: url.searchParams.get("currency") || null });
    }
  }, { capture: true });
})();
