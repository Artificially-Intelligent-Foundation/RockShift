// Mac download (home pages): a desktop Mac visitor gets "Download for Mac", which fetches the newest release's
// disk image at once (the same logic as the marsdata.ai landing). GitHub's releases/latest/download always names
// the newest release's OpenSkydive.dmg (docs/releasing.md). Other visitors keep GitHub and Get started.
(() => {
  // iPadOS Safari also says "Macintosh"; only it reports touch points.
  const mac = /Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints <= 1;
  if (!mac) return;
  for (const el of document.querySelectorAll("[data-mac-download]")) el.hidden = false;
  // The download takes the primary pill; the GitHub link steps back to a ghost one.
  for (const el of document.querySelectorAll("[data-mac-secondary]")) el.classList.add("btn-ghost");
})();
