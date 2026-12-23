# Native Background Pointer Research & Probe Matrix

Measured on macOS 27.2.1 (Build `26B131`, arm64, Apple Swift 6.4.2) on 2026-12-15.
Goal: deliver click (left/right/double), drag, and scroll into a background window (not frontmost) without moving the real cursor, changing the frontmost app, or changing the key window.

## Techniques Investigated

1. **Naive `CGEventPostToPid` + fields 91/92 (`cgevent-win`)**
   - Creates `CGEvent(mouseEventSource: .privateState, ...)` with global screen coordinates and sets `kCGMouseEventWindowUnderMousePointer` (91) and `kCGMouseEventWindowUnderMousePointerThatCanHandleThisEvent` (92) to the target `CGWindowID`.
   - **Result: Fails across all tested apps (`0` changed pixels).**
   - **Root cause (verified with an AppKit `NSApplication.sendEvent` logger):** Setting fields 91/92 alone leaves internal field `51` (`windowNumber`) at `0` and `windowLocation` at `(0, 0)`. The receiving app sees `NSEvent.windowNumber == 0`, so `NSApplication` never routes the event to the target `NSWindow`. Even setting field `51` directly on a `CGEvent` leaves `windowLocation` at `(0, 0)`, which maps to the window's top-left corner `(0, windowHeight)` instead of the requested point.

2. **`NSEvent.mouseEvent` → `CGEventPostToPid` with compensated `windowLocation` (`nsevent-win`)**
   - Constructs the event via public AppKit `NSEvent.mouseEvent(with:location:modifierFlags:timestamp:windowNumber:context:eventNumber:clickCount:pressure:)?.cgEvent`, then tags fields `91`, `92`, and `kCGEventTargetUnixProcessID` and posts with `cg.postToPid(pid)`.
   - **Coordinate transform (verified on AppKit `NSView`):** Because `windowNumber` belongs to another process, AppKit encodes `windowLocation.y = primaryScreenHeight - location.y`, and the target process decodes `locationInWindow.y = windowFrame.height - windowLocation.y`. Passing `location = CGPoint(x: localX, y: primaryScreenHeight - localYTopLeft)` delivers the exact `windowNumber` and `locationInWindow` `(localX, windowFrame.height - localYTopLeft)` to the target `NSView`.
   - **Result: Lands cleanly on AppKit, SwiftUI, and Mac Catalyst background windows — even when occluded or on another Space (`onscreen == false`) — without moving the real pointer or changing front app / key window.**
   - **Limits:**
     - **Electron (Chromium `RenderWidgetHostViewCocoa`)**: ignores synthetic background `NSEvent` mouse events when inactive.
     - **Inactive `NSTextView` (`acceptsFirstMouse == false`)** and **PencilKit / Freeform canvas**: ignore background `leftMouseDown`/`leftMouseDragged` (right-click still lands on `NSTextView`).
     - **`scrollWheel` events**: dropped by WindowServer on `CGEventPostToPid` across all 9 apps and the AppKit `EventLogger` (`0` changed pixels, both continuous phase and line units).

3. **SkyLight / CGS Private APIs**
   - Checked via `dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight")` + `dlsym` on macOS 27.2.1:
     - `SLSPostEventRecordTo` / `CGSPostEventRecordTo` / `SLSPostEventToWindow` / `SLSPostEventToConnection`: **not exported** (removed).
     - `SLEventPostToPid`: exported. Not the same as public `CGEventPostToPid`: it also tickles WindowServer's
       activity monitor, which Chromium and Catalyst views need before they treat an event as live input
       (see "SkyLight route" below; `SLPSPostEventRecordTo`, a different symbol, is exported too).
     - `SLSPostMouseEvents` / `SLSPostEventRecord`: post to the global HID stream (move the real cursor / hit frontmost window) and are disqualified.

4. **Accessibility Hit-Testing + Actions (`ax-pos` vs `ax-tree`)**
   - `AXUIElementCopyElementAtPosition(appAX, x, y)` (`ax-pos`) only hit-tests visible on-screen windows; when a window is occluded or off-Space, it falls through to `AXMenuBar`.
   - **AX-tree geometry hit-testing (`ax-tree`)**: resolves the target `AXWindow` via `_AXUIElementGetWindow == windowID` and walks children with `AXPosition`/`AXSize` containment under a strict budget (`AXUIElementSetMessagingTimeout` 0.4 s, max 300 nodes, 0.6 s deadline).
   - **Result:**
     - **Click (`AXPress`) / Right-click (`AXShowMenu`)**: works across AppKit, SwiftUI, Mac Catalyst, **and Electron (Obsidian)** even when occluded or off-Space, with zero pointer movement or focus change.
     - **Scroll (`AXScrollArea` page actions or `AXVerticalScrollBar`/`AXHorizontalScrollBar` `AXValue`)**: works cleanly in the background on AppKit (TextEdit), SwiftUI (System Settings), and Notes. Fails where the app exposes no `AXScrollArea` / scrollbar (e.g., Catalyst Stocks list, Electron webview without scrollbar, Freeform canvas).

## Probe Matrix (9 Apps, All Non-Frontmost)

Verification uses independent `SCScreenshotManager` before/after pixel diff (`px`, `%` of window pixels changed) and/or AX value readback. Front app, key window, and real pointer were recorded before and after every probe.

| App (Framework) | Op | `cgevent-win` (91/92 only) | `nsevent-win` (win# + local) | `ax-tree` (AX geometry) | Pointer / Front / Key changed? |
|---|---|---|---|---|---|
| **Calculator** (AppKit, off-Space) | Left click (`5`, `7`) | FAIL (`CALC_VAL: 0`) | **PASS** (`CALC_VAL: 7`, `1,199 px` / `1.28%`) | **PASS** (`AXPress`, `CALC_VAL: 5`, `272 px`) | No / No / No |
| **Calculator** (AppKit, off-Space) | Double click (`3`) | FAIL (`0 px`) | **PASS** (`1,106 px` / `1.18%`) | n/a | No / No / No |
| **TextEdit** (AppKit) | Left click / Drag (`NSTextView`) | FAIL (`0 px`) | FAIL (`0 px`, `acceptsFirstMouse=false`) | n/a (no `AXPress` on text) | No / No / No |
| **TextEdit** (AppKit) | Right click | n/a | **PASS** (context menu, `83,177 px` / `30.05%`) | n/a | No / No / No |
| **TextEdit** (AppKit) | Scroll | FAIL (`0 px` phase & line) | n/a | **PASS** (`scrollbar 0.62→0.87`) | No / No / No |
| **Notes** (AppKit/WebKit) | Right click | n/a | **PASS** (`218,314 px` / `13.22%`) | n/a | No / No / No |
| **Notes** (AppKit/WebKit) | Scroll | FAIL (`0 px`) | n/a | **PASS** (`scrollbar 0.00→0.25`, `85,355 px` / `5.17%`) | No / No / No |
| **Finder** (AppKit) | Right click / Drag | FAIL (`0 px`) | **PASS** (`388,897 px` / `96.95%` menu open/close) | n/a | No / No / No |
| **Finder** (AppKit) | Scroll | FAIL (`0 px`) | n/a | Timeout/no-vbar on unguarded tree (bounded in prod) | No / No / No |
| **System Settings** (SwiftUI) | Left click (`Go Back`) | FAIL (`0 px`) | **PASS** (`234,238 px` / `33.36%`) | **PASS** (`AXPress`, `147,060 px` / `20.94%`) | No / No / No |
| **System Settings** (SwiftUI) | Scroll | FAIL (`0 px`) | n/a | **PASS** (`scrollbar 0.00→0.25`, `4,899 px` / `0.70%`) | No / No / No |
| **Stocks** (Mac Catalyst) | Left click | FAIL (`0 px`) | **PASS** (`3,360 px` / `0.58%`) | **PASS** (`AXPress`, `37,277 px` / `6.47%`) | No / No / No |
| **Stocks** (Mac Catalyst) | Right click | n/a | **PASS** (`30,389 px` / `5.27%`) | **PASS** (`AXShowMenu`, `26,188 px` / `4.55%`) | No / No / No |
| **Stocks** (Mac Catalyst) | Scroll | FAIL (`0 px`) | n/a | FAIL (`ax-no-scrollarea`) | No / No / No |
| **Obsidian** (Electron) | Left click (`Create`) | FAIL (`0 px`) | FAIL (`0 px`) | **PASS** (`AXPress`, `93,023 px` / `17.89%`) | No / No / No |
| **Obsidian** (Electron) | Right click / Drag / Scroll | FAIL (`0 px`) | FAIL (`0 px`) | FAIL (`ax-scrollarea-no-vbar`) | No / No / No |
| **Preview** (AppKit) | Left click (`Rotate`) | FAIL (`0 px`) | **PASS** (`17,860 px` / `7.01%`) | **PASS** (`AXPress`, `16,408 px` / `6.44%`) | No / No / No |
| **Preview** (AppKit) | Drag / Scroll | FAIL (`0 px`) | FAIL (`0 px` on small image) | FAIL (`ax-no-scrollarea` on fitted image) | No / No / No |
| **Freeform** (Canvas) | Drag (stroke) | n/a | FAIL (`64 px` / `0.009%` blip, no stroke) | n/a | No / No / No |
| **Freeform** (Canvas) | Click / Scroll | FAIL (`0 px`) | FAIL (`0 px`) | FAIL (`ax-scrollarea-no-vbar`) | No / No / No |

## Implemented Strategy (`native/Sources/OSDNative/Pointer/`)

Implemented behind `BackgroundPointer` (`@objc(OSDPointerDriver) final class PointerDriver`):

1. **Left / right / double click**:
   - **Electron apps** (detected via `Electron Framework.framework`, `Chromium Embedded Framework.framework`, `electron.icns`, or a Chromium renderer child process): default to the **SkyLight route** (`ChromiumClick`) for left clicks when available (unless `route: "public"` is requested); fall back to bounded **AX-tree geometry hit-test** (`AXPress` / `AXShowMenu`), then `nsevent-win`.
   - **AppKit / SwiftUI / Mac Catalyst**: use **`nsevent-win`** (`NSEvent.mouseEvent` + `windowNumber` + screen-height-compensated `windowLocation` → `CGEventPostToPid`) as primary so both AX controls and custom/coordinate-only targets work, with `ax-tree` fallback if event creation fails.
2. **Drag**:
   - Uses **`nsevent-win`** interpolated `leftMouseDown` → `leftMouseDragged` (with `mouseEventDeltaX`/`Y`) → `leftMouseUp`. Never moves the real pointer or steals focus. (Canvas/PencilKit surfaces that reject inactive drag require foreground input.)
3. **Scroll**:
   - Uses bounded **AX-tree `AXScrollArea`** (`AXScroll*ByPage` actions or `AXVerticalScrollBar`/`AXHorizontalScrollBar` `AXValue` adjustment) first.
   - When the target window has no accessible `AXScrollArea`/scrollbar (WKWebView, Tauri, Electron webviews, Catalyst lists) and `SkyLight.available` (unless `route: "public"` is forced), falls back to **`SkyLightScroll`** (`Pointer/SkyLightScroll.swift`): per-process activation record, stamped `mouseMoved`, and pixel-unit `scrollWheel` ticks posted via `SLEventPostToPid` with fields 40/51/91/92 and `CGEventSetWindowLocation`. Passing `route: "skylight"` on `scroll` tries `SkyLightScroll` first.
   - If neither AX scroll nor SkyLight is available, throws `needs-focus`.

## SkyLight route (`route: "skylight"`, default for Electron)

Default delivery route for Electron targets on macOS when `SkyLight.available` (founder decision 2026-12-19);
pass `route: "public"` on `click`, `type` or `key` to force the public `CGEventPostToPid` / `ElectronFocus` path,
or `route: "skylight"` to request it for any target. It follows the technique of trycua's MIT-licensed Cua Driver
(NOTICE.md), written in Swift here: `Pointer/SkyLight.swift`, `Pointer/ChromiumClick.swift`,
`ElectronBackground.swift`. All symbols are resolved with `dlsym`; when one is missing or nothing lands, the
request falls back to the public route (and `ElectronFocus` brief focus for Electron editors). Measured present on
macOS 27.2.1: `SLEventPostToPid`, `SLEventSetAuthenticationMessage` (with `+[SLSEventAuthenticationMessage messageWithEventRecord:pid:version:]`),
`CGEventSetWindowLocation`, `SLPSPostEventRecordTo`, `SLSGetWindowOwner`, `SLSGetConnectionPSN`.

- **Post path.** `SLEventPostToPid` instead of `CGEventPostToPid`; keyboard events carry an
  `SLSEventAuthenticationMessage`, which WindowServer requires before Chromium accepts synthetic keys.
- **Key window without activation.** `SLPSPostEventRecordTo` sends AppKit's application-activated
  record and the make-key record pair for the target window to the target process only. The app
  believes it is active and its window key; WindowServer's front process, the user's key window and
  the pointer do not change. The deactivated record is sent when the request ends. The activated
  record alone was enough for a plain `<textarea>` but not for Monaco, which needs the make-key pair.
- **Electron click** (left button): the activated record, a stamped `mouseMoved`, a primer
  down/up at (-1, -1) that opens Chromium's user-activation gate, then the target pair; fields 40
  (pid), 51/91/92 (window) and 58 (click group), and the window-local point as window location. It
  clicks the exact point, where the AX fallback presses the centre of whatever element is there.
- **Electron text and keys** skip the brief focus of ElectronFocus: text is confirmed by AX readback
  (`verified: true`); when nothing landed the request falls back to the brief focus, and partial text
  is never resent. A key has no readback (`verified: false`).

Measured with `bench/skylight/run.js` (an Electron fixture whose page reports what it received, and
Cursor's Monaco editor in a throwaway profile; results in `bench/skylight/results.json`):

Run 2026-12-18 on macOS 27.2.1, 3 reps per row. "Front switched": another app came to the front
during the op (sampled every 50 ms); "focus taken": the helper reported `focusTaken`.

| Task | public | skylight |
|---|---|---|
| Fixture: click a `<div>` with a click handler | 3/3, 101 ms | 3/3, 265 ms |
| Fixture: click a `<canvas>` 110 px left of its centre (hit within 6 px) | 1/3, 105 ms | **3/3**, 298 ms |
| Fixture: type into a `<textarea>` (Chinese) | 2/3¹, 451 ms | 3/3, 573 ms |
| Fixture: Escape key | 3/3, 465 ms, **front switched 3/3** | 3/3, 369 ms, no switch |
| Cursor (Monaco): type Chinese, emoji, two lines, then Cmd-S; file on disk | 3/3, 1016 ms, **front switched 3/3** | 3/3, 1040 ms, no switch |

¹ The run's first `type` request (always `public`, which runs first) enabled the page's accessibility and found
no editable yet: an ordering effect, not a route difference.

On every row of both routes the pointer did not move and the front app's AX focused window and element
were the same before and after. The skylight route costs about 150 ms more per Electron click (the
activated record waits 50 ms, the primer 100 ms). In an earlier diagnostic run without the make-key
records, Monaco took no text (it fell back to the brief focus).

Additional real Electron apps measured 2026-12-19 with `bench/skylight/apps.js` (`bench/skylight/apps-results.json`, 3 reps):

| App & Task | public | skylight |
|---|---|---|
| Obsidian (CodeMirror 6): click editor | 3/3, 63 ms | 3/3, 209 ms, no switch |
| Obsidian: type CJK, emoji, two lines (disk readback) | 3/3, 429 ms | 3/3, 702 ms, `verified: true`, no switch |
| Obsidian: `super+a` + `Backspace` clear | 2/3, 1045 ms, **front switched 3/3** | **3/3**, 745 ms, no switch |
| Discord (Quick Switcher search): click field | 3/3, 45 ms | 3/3, 249 ms, no switch |
| Discord: type CJK + emoji (AX readback) | 3/3, 436 ms | 3/3, 506 ms, `verified: true`, no switch |
| Discord: `super+a` + `Backspace` clear | 0/3, 829 ms, **front switched 3/3** | 0/3, 613 ms, no switch |

Note: Discord's Phoenix launcher keeps `Electron Framework.framework` inside `~/Library/Application Support/discord/app-*/Discord.app`, not the outer `/Applications/Discord.app` stub; `AppResolver.isElectron(pid:)` now also checks `executableURL`'s `.app` bundle, `Contents/Resources/electron.icns`, and `Helper (Renderer).app` child processes.
