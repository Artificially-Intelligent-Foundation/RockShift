# OpenSkydive mark and icons

The chosen mark (founder 2026-12-15) is `f-swirl-orb`: a vector redraw of the founder's raster reference, a
glowing white-gold-orange-crimson orb of translucent spiral ribbons on a deep burgundy tile, with a dark burgundy
rounded pointer in the luminous orange centre. Concepts A to E are kept for reference. Everything here is generated
from code; edit `src/` and re-render, never hand-edit a PNG.

## Files

| Path | What | Used by |
|---|---|---|
| `concepts/<id>.svg/.png` | Six concepts on their own tile, 1024 px | founder choice |
| `concepts/<id>-<light/dark>.svg/.png` | The same mark on the opposite tile | founder choice |
| `icon/OpenSkydive.svg`, `icon/OpenSkydive-1024.png` | Chosen concept as a macOS app icon: 824 px continuous-corner tile on the 1024 grid (100 px margin), 10 px drop shadow | app bundle, README |
| `icon/AppIcon.appiconset/` | 16 to 512 pt at @1x and @2x with `Contents.json` | `app/` asset catalog |
| `icon/OpenSkydive.icns` | `iconutil` build of the same set | `app/` bundle without an asset catalog |
| `glyph/companion.svg`, `glyph/companion-{64,128,256}.png` | Mark without tile, transparent | HUD cursor companion |
| `menubar/MenuBarTemplate.svg`, `MenuBarTemplate.png`, `MenuBarTemplate@2x.png` | Monochrome ring with pointer, 18 pt | `NSStatusItem` image (`isTemplate = true`) |

## Concepts

| Id | Petals | Loop | Pointer | Tile |
|---|---|---|---|---|
| `a-petal-loop` | 24 narrow, across the loop | round | white, ink edge | dark |
| `b-ribbon` | 18, along the loop, multiply | tall | ink, white edge | light |
| `c-twin-bloom` | two 7-petal rosettes, one per lobe | two blooms | white, ink edge | dark |
| `d-wide-glass` | 12 wide, along the loop | wide and flat | frosted glass | midnight |
| `e-petal-ring` | four lenses in a pinwheel ring (`src/bloom.js`) | open centre | dark navy, blurred, glowing | charcoal |
| `f-swirl-orb` (chosen) | eight translucent spiral ribbons in a glowing fiery orb (`src/orb.js`) | orb | dark burgundy, rounded | deep burgundy |

The icon, glyph and menu-bar image are rendered from `f-swirl-orb`. In Orca, "Change Project Icon" accepts
`icon/AppIcon.appiconset/icon_256x256.png` (PNG, under 256 KB).

## Render

```sh
node design/src/render.js [concept-id]   # default f-swirl-orb
```

Needs `playwright-core` (set `PLAYWRIGHT_CORE` to its `index.js`) and Google Chrome (`CHROME_PATH`); Chrome runs
headless. `iconutil` builds the `.icns`.

## Originality

The petals, loop geometry, pointer outline and tiles are drawn from scratch in `src/mark.js`. No asset, icon or
visual from Skydive or OpenAI is used; their glass blob was a contrast reference only.
