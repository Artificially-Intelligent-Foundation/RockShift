import CoreGraphics
import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

struct CapturedFrame {
    let pngBase64: String
    let width: Int
    let height: Int
    let scale: Double
    let window: WindowInfo
    let image: CGImage
}

enum FrameCapture {
    /// Capture one window using ScreenCaptureKit's single-shot `SCScreenshotManager`.
    /// No `SCStream` is created or left alive after the call returns.
    /// `maxWidth` caps the frame width (ScreenCaptureKit scales the capture itself, so a smaller frame is
    /// also cheaper to take and encode); the frame size returned is the coordinate space for input.
    static func capture(pid: pid_t, window: WindowInfo, lowRes: Bool = false, maxWidth: Int? = nil) async throws -> CapturedFrame {
        guard CGPreflightScreenCaptureAccess() else {
            throw NativeError.permission("screen-recording")
        }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let scWin = content.windows.first(where: { $0.windowID == window.id })
                ?? content.windows.first(where: { $0.owningApplication?.processID == pid && $0.frame.width > 50 && $0.frame.height > 50 }) else {
            throw NativeError.notFound("window \(window.id) not found in ScreenCaptureKit")
        }

        var scale = lowRes ? 1.0 : Double(AppResolver.scaleFactor(for: scWin.frame))
        if let maxWidth, maxWidth > 0, scWin.frame.width * scale > Double(maxWidth) {
            scale = Double(maxWidth) / Double(scWin.frame.width)
        }
        let filter = SCContentFilter(desktopIndependentWindow: scWin)
        let config = SCStreamConfiguration()
        config.width = max(1, Int((scWin.frame.width * scale).rounded()))
        config.height = max(1, Int((scWin.frame.height * scale).rounded()))
        config.showsCursor = false
        config.capturesAudio = false
        config.ignoreShadowsSingleWindow = true

        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        let pngData = try encodePNG(image)
        return CapturedFrame(
            pngBase64: pngData.base64EncodedString(),
            width: image.width,
            height: image.height,
            scale: scale,
            window: WindowInfo(id: scWin.windowID, frame: scWin.frame, title: scWin.title ?? window.title),
            image: image
        )
    }

    /// Cheap FNV-1a 32-bit hex hash of a 1x single-window screenshot.
    static func hash(pid: pid_t, window: WindowInfo) async throws -> String {
        guard CGPreflightScreenCaptureAccess() else {
            throw NativeError.permission("screen-recording")
        }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let scWin = content.windows.first(where: { $0.windowID == window.id })
                ?? content.windows.first(where: { $0.owningApplication?.processID == pid && $0.frame.width > 50 && $0.frame.height > 50 }) else {
            throw NativeError.notFound("window \(window.id) not found in ScreenCaptureKit")
        }
        let filter = SCContentFilter(desktopIndependentWindow: scWin)
        let config = SCStreamConfiguration()
        config.width = max(1, Int(scWin.frame.width.rounded()))
        config.height = max(1, Int(scWin.frame.height.rounded()))
        config.showsCursor = false
        config.capturesAudio = false
        config.ignoreShadowsSingleWindow = true

        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        guard let provider = image.dataProvider, let data = provider.data as Data? else {
            let png = try encodePNG(image)
            return fnv1aHex(png)
        }
        return fnv1aHex(data)
    }

    static func fnv1aHex(_ data: Data) -> String {
        var h: UInt32 = 0x811c9dc5
        data.withUnsafeBytes { raw in
            for b in raw {
                h ^= UInt32(b)
                h = h &* 0x01000193
            }
        }
        return String(h, radix: 16)
    }

    private static func encodePNG(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw NativeError.failed("failed to create PNG encoder")
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw NativeError.failed("failed to finalize PNG data")
        }
        return data as Data
    }
}
