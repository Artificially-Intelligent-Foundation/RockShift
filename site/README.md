# OpenSkydive homepage

A static page with no build step, no external fonts and no scripts: `index.html`, `style.css` and `assets/`.
It introduces the two modes (background by default, foreground on request) and the compatible platforms.

## Preview

```sh
open -g site/index.html                       # or serve it:
npx --yes serve site                          # http://localhost:3000
```

Check a change at 1440 px and at a 390 px phone viewport (no horizontal scroll). Headless Chrome's
`--window-size` cannot go below about 500 px, so use a real mobile viewport (Playwright `viewport` +
`isMobile`) for the phone check.

## Keep it true

Every claim on the page comes from the repository. When one of these changes, update the page with it:

| Page section | Source |
|---|---|
| Background mode | `src/executor/openskydive.js`, `src/tools.js` (`observe`, `act` are background only) |
| Foreground mode | `src/agent/tools.js` (`activate_app`, `wantsFront`), `src/agent/loop.js` (an unrequested switch is refused) |
| Cursor companion | `app/Sources/OpenSkydive/CursorCompanion.swift` |
| Platforms and "Verified" badges | `README.md` "Connect an agent", `docs/clients/<client>.md` status lines |
| Numbers | `README.md` "Measured" table |

A client gets the "Verified" badge only when its `docs/clients/` guide (or the README benchmark) records an end-to-end
check. Clients that only have a documented config line show "Standard MCP config".

## Assets

| File | Source |
|---|---|
| `assets/openskydive-512.png`, `assets/favicon-64.png` | `design/icon/AppIcon.appiconset/` (`icon_256x256@2x`, `icon_32x32@2x`) |
| `assets/companion-128.png` | `design/glyph/companion-128.png` |
| `assets/clients/workbuddy.png` | WorkBuddy AI.app 5.11.4 bundle icon (`icon.icns`), 256 px |
| `assets/clients/doubao.png` | Doubao.app 2.40.20 bundle icon (`app.icns`), 256 px |
| `assets/clients/grok-bot.png` | Grok Bot.app 1.11.3 bundle icon (`icon.icns`), 256 px |
| `assets/clients/antigravity.png` | Antigravity.app bundle icon (`icon.icns`), 256 px |
| `assets/clients/claude-code.svg`, `deepseek.svg`, `grok.svg`, `mcp.svg` | `@lobehub/icons-static-svg` 1.107.0 (MIT), `grok` and `mcp` recoloured white |

Re-export an app icon with `sips -s format png -Z 256 "/Applications/<App>.app/Contents/Resources/<icon>.icns" --out <file>.png`.

Third-party names and icons identify compatible clients only; the footer carries the trademark and no-affiliation
statement. Codex CLI is shown with a neutral `>_` tile because the repository rules keep OpenAI icons out of this
project's visuals.

## Deploy

Not deployed yet. The GitHub repository stays private until the macOS app is done; the page can then go to GitHub
Pages from `site/`. Until then the per-client guides are referenced by path (`docs/clients/`), not by link.
