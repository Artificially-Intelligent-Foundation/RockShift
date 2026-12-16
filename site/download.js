// Desktop downloads (home pages). A desktop Mac visitor gets "Download for Mac", which fetches the newest release's
// disk image at once (the same logic as the marsdata.ai landing). A Windows visitor gets "Download for Windows" once
// the newest release carries the installer: GitHub's releases/latest/download always names the newest release's
// OpenSkydive.dmg and OpenSkydive-Setup.exe (docs/releasing.md). Other visitors keep GitHub and Get started.
(() => {
  const ua = navigator.userAgent;
  // iPadOS Safari also says "Macintosh"; only it reports touch points.
  const mac = /Macintosh/.test(ua) && navigator.maxTouchPoints <= 1;
  const windows = /Windows NT/.test(ua) && !/Windows Phone|Xbox/.test(ua);
  const show = (kind) => {
    for (const el of document.querySelectorAll(`[data-${kind}-download]`)) el.hidden = false;
    // The download takes the primary pill; the GitHub link steps back to a ghost one.
    for (const el of document.querySelectorAll("[data-download-secondary]")) el.classList.add("btn-ghost");
  };
  if (mac) { show("mac"); return; }
  if (!windows) return;
  // No Windows button until a published release holds the installer (the answer is kept for the tab's session).
  const key = "osd-win-installer";
  const cached = sessionStorage.getItem(key);
  if (cached !== null) { if (cached === "1") show("win"); return; }
  fetch("https://api.github.com/repos/Mars-CRM-Agent/OpenSkydive/releases/latest", { headers: { Accept: "application/vnd.github+json" } })
    .then((r) => (r.ok ? r.json() : null))
    .then((release) => {
      const has = Boolean(release?.assets?.some((a) => a.name === "OpenSkydive-Setup.exe"));
      sessionStorage.setItem(key, has ? "1" : "0");
      if (has) show("win");
    })
    .catch(() => {});
})();
