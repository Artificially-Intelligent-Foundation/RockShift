# OpenSkydive homepage

Live at <https://openskydive.bot>. A static page with no build step, no external fonts and no scripts:
`index.html`, `style.css`, `assets/` and `CNAME`. It has four parts: the introduction with the drawing
demo, the background-mode demo, how it works (with the measured numbers and two comparison charts in
HTML bars that take their colours from the theme variables), and getting started.

## Preview

```sh
npx --yes serve site                          # http://localhost:3000
```

Check a change at 1440 px and at a 390 px phone viewport (no horizontal scroll). Headless Chrome's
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
| Get started, client chips | `README.md` "Quick start", "Supported platforms" (only clients marked Verified) |

## Assets

| File | Source |
|---|---|
| `assets/openskydive-512.png`, `assets/favicon-64.png` | `design/icon/AppIcon.appiconset/` (`icon_256x256@2x`, `icon_32x32@2x`) |
| `assets/demo/*.mp4` | `docs/images/*.gif`, re-encoded on VideoToolbox (`h264_videotoolbox -b:v 450k -maxrate 700k`, `+faststart`) |
| `assets/demo/demo-notes-pelican.jpg` | frame at 20.5 s of `docs/images/demo-notes-pelican.gif` (drawing finished) |
| `assets/demo/demo-background-calculator.jpg` | last frame of `docs/images/demo-background-calculator.gif` |

## Deploy

`.github/workflows/pages.yml` publishes `site/` to GitHub Pages on every push to `main` that touches it.
`CNAME` holds the custom domain `openskydive.bot`; its DNS points the apex at GitHub Pages
(`185.199.108-111.153` and the matching AAAA records) and `www` at `mars-crm-agent.github.io`.
