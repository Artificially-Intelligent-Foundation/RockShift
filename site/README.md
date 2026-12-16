# OpenSkydive homepage

Live at <https://openskydive.bot>. A static page with no build step and no external fonts or libraries:
`index.html`, `style.css`, `assets/` and `CNAME`. Its own script is the light/dark toggle: the page follows the
system theme (`prefers-color-scheme`) until the toggle pins one on `<html data-theme>` (saved in `localStorage`).
The one outside script is the Intercom support launcher (workspace `ehh8276t`, loaded after `load`): it boots
as a visitor only, takes `--orange` as its colour and follows the theme toggle; the shared workspace brand in its header is swapped for “OpenSkydive Support”
(exact text match only). Signed-in support is in the app.
It has four parts: the introduction with the drawing demo, the background-mode demo, how it works (with the
measured numbers and two comparison charts in HTML bars that take their colours from the theme variables), and
getting started.

## Preview

```sh
npx --yes serve site                          # http://localhost:3000
```

Check a change at 1440 px and at a 390 px phone viewport (no horizontal scroll), in both themes (Playwright
`colorScheme: "light" | "dark"`). Colours come from the custom properties at the top of `style.css`; never hardcode one. Headless Chrome's
`--window-size` cannot go below about 500 px, so use a real mobile viewport (Playwright `viewport` +
`isMobile`) for the phone check.

## Keep it true

Every claim on the page comes from the repository `README.md`. When one of these changes, update the page with it:

| Page section | Source |
|---|---|
| Introduction, background mode | `README.md` "Features", "Background mode", "Product interface" |
| How it works cards | `README.md` "Features", "Our own kernel" |
| Numbers | `README.md` "Speed against traditional computer use" and its tool comparison table |
| Chart "One call per intent vs a model turn per click" | `README.md` "Measured" table, headless Claude row (medians of 4 runs, 2026-12-15); same numbers as `docs/charts/build.js` `LOOP`. Bar length is each value over the step-by-step value |
| Chart "Same background tasks, three computer-use tools" | `bench/compare/results/tools/<backend>.json` read with `loadTools` from `docs/charts/tools.js` (median `wallMs` of 3 runs, run of 2026-12-16 SGT); bar length is ms / 5000. The table under it is the README tool comparison table (runs passed, fastest of the three, event taps). Re-read the medians with that loader when the results change |
| Pricing page (`pricing.html`, `pricing.css`, `pricing.js`) | `README.md` "Account and plans"; prices also in `docs/account.md` "Plans" and `src/account/cloud.js` `FALLBACK_PLANS`. The page reads live prices from `GET /api/openskydive/plans` and keeps its own numbers when that fails |
| Context hub page (`context-hub.html`) | `docs/context-hub.md`; keep its status line true to what ships (today: long-term memory for the command bar only). Its FAQ text is repeated in the page's FAQPage JSON-LD; change both together |
| Get started, client chips | `README.md` "Quick start", "Supported platforms" (only clients marked Verified) |

## Assets

| File | Source |
|---|---|
| `assets/openskydive-512.png`, `assets/favicon-64.png` | `design/icon/AppIcon.appiconset/` (`icon_256x256@2x`, `icon_32x32@2x`) |
| `assets/demo/demo-notes-pelican.mp4` | the original English Notes take (4096x2304, 120 fps screen recording, not in this repository): same crop and speed-ups as `docs/images/demo-notes-pelican.gif` (crop 2030:1640:720:60), 1440x1164, 30 fps, `h264_videotoolbox -q:v 62` |
| `assets/demo/demo-background-calculator.mp4` | the original English background take (5120x2880, not in this repository): crop 2470:1470:820:100 as the GIF, 1760x1048, 30 fps, same encoder settings |
| `assets/demo/demo-notes-pelican.jpg` | frame at 20.5 s of its MP4 (drawing finished) |
| `assets/demo/demo-background-calculator.jpg` | last frame of its MP4 |

## Deploy

`.github/workflows/pages.yml` publishes `site/` to GitHub Pages on every push to `main` that touches it.
`CNAME` holds the custom domain `openskydive.bot`; its DNS points the apex at GitHub Pages
(`185.199.108-111.153` and the matching AAAA records) and `www` at `mars-crm-agent.github.io`.

## Search engines

`sitemap.xml` lists every public page and `robots.txt` points at it. Add a `<url>` (with `lastmod`) for each new
page, and bump `lastmod` when a page's content changes.

`indexnow-15bd2c83dbbbae18cac32530bcfd8136.txt` is the IndexNow key file (the same public key as marsdata.ai):
maintainers push new and changed sitemap URLs to IndexNow (Bing, Yandex, Naver, Seznam) with it.
`BingSiteAuth.xml` and `google0d5c67fcd1ef3af7.html` verify the site in Bing Webmaster Tools and Google Search Console;
keep both, or the site loses its verification.
