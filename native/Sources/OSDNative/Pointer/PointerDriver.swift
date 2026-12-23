import AppKit
import CoreGraphics
import Foundation

/// Background pointer driver discovered by `PointerLocator.shared` via `@objc(OSDPointerDriver)`.
/// Delivers clicks, drags, and scrolls into non-frontmost windows without moving the real cursor
/// or changing the frontmost app / key window.
@objc(OSDPointerDriver)
final class PointerDriver: NSObject, BackgroundPointer {
    required override init() {
        super.init()
    }

    func click(
        pid: pid_t,
        windowID: CGWindowID,
        windowFrame: CGRect,
        frameSize: CGSize,
        point: CGPoint,
        button: String,
        count: Int,
        holdMs: Int,
        flags: UInt64
    ) throws {
        let resolved = WindowEventPoster.resolvePoints(
            pixelPoint: point,
            windowFrame: windowFrame,
            frameSize: frameSize
        )

        // Electron/Chromium ignores synthetic background NSEvents; SkyLight is the default route
        // when available, falling back to bounded AX-tree actions when unavailable or `route: "public"`.
        if AppResolver.isElectron(pid: pid) {
            if InputRoute.useSkyLight(for: pid), button == "left",
               ChromiumClick.click(pid: pid, windowID: windowID, global: resolved.global, local: resolved.localTopLeft, count: count) {
                return
            }
            if AXPointerFallback.performClick(
                pid: pid,
                windowID: windowID,
                globalPoint: resolved.global,
                button: button,
                count: count
            ) {
                return
            }
        }

        // Primary for AppKit, SwiftUI, and Mac Catalyst: window-targeted NSEvent -> CGEventPostToPid.
        do {
            try WindowEventPoster.click(
                pid: pid,
                windowID: windowID,
                localTopLeft: resolved.localTopLeft,
                button: button,
                count: count,
                holdMs: holdMs,
                flags: flags
            )
        } catch {
            if AXPointerFallback.performClick(
                pid: pid,
                windowID: windowID,
                globalPoint: resolved.global,
                button: button,
                count: count
            ) {
                return
            }
            throw error
        }
    }

    func drag(
        pid: pid_t,
        windowID: CGWindowID,
        windowFrame: CGRect,
        frameSize: CGSize,
        from: CGPoint,
        to: CGPoint,
        flags: UInt64
    ) throws {
        let fromResolved = WindowEventPoster.resolvePoints(
            pixelPoint: from,
            windowFrame: windowFrame,
            frameSize: frameSize
        )
        let toResolved = WindowEventPoster.resolvePoints(
            pixelPoint: to,
            windowFrame: windowFrame,
            frameSize: frameSize
        )
        try WindowEventPoster.drag(
            pid: pid,
            windowID: windowID,
            fromLocal: fromResolved.localTopLeft,
            toLocal: toResolved.localTopLeft,
            flags: flags
        )
    }

    func scroll(
        pid: pid_t,
        windowID: CGWindowID,
        windowFrame: CGRect,
        frameSize: CGSize,
        point: CGPoint,
        direction: String,
        pages: Double
    ) throws {
        let resolved = WindowEventPoster.resolvePoints(
            pixelPoint: point,
            windowFrame: windowFrame,
            frameSize: frameSize
        )
        // Explicit `route: "skylight"` uses SkyLight wheel scroll first; otherwise prefer bounded
        // AXScrollArea / scrollbar manipulation and fall back to SkyLight wheel scroll for surfaces
        // without an accessible scrollbar (WKWebView, Tauri, Electron webviews, Catalyst lists).
        if InputRoute.requested == "skylight",
           SkyLightScroll.scroll(
               pid: pid, windowID: windowID, global: resolved.global,
               local: resolved.localTopLeft, direction: direction, pages: pages
           ) {
            return
        }
        if AXPointerFallback.performScroll(
            pid: pid,
            windowID: windowID,
            globalPoint: resolved.global,
            direction: direction,
            pages: pages
        ) {
            return
        }
        if InputRoute.requested != "public",
           SkyLightScroll.scroll(
               pid: pid, windowID: windowID, global: resolved.global,
               local: resolved.localTopLeft, direction: direction, pages: pages
           ) {
            return
        }
        throw NativeError.needsFocus(
            "background scroll requires an accessible AXScrollArea/scrollbar or SkyLight wheel route (CGEventPostToPid drops scrollWheel on macOS 27)"
        )
    }
}
