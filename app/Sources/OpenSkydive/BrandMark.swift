// Brand drawing. The bundle carries the rendered assets from design/; this code draws a fallback
// (an infinity loop of translucent glass petals with a pointer in the centre) when they are absent,
// and renders the placeholder iconset. Pure Core Graphics, so it works offscreen.
import AppKit

enum BrandMark {
    static let petalColors: [NSColor] = [
        NSColor(srgbRed: 1.00, green: 0.42, blue: 0.36, alpha: 1), NSColor(srgbRed: 1.00, green: 0.62, blue: 0.24, alpha: 1),
        NSColor(srgbRed: 1.00, green: 0.82, blue: 0.27, alpha: 1), NSColor(srgbRed: 0.50, green: 0.85, blue: 0.38, alpha: 1),
        NSColor(srgbRed: 0.24, green: 0.80, blue: 0.74, alpha: 1), NSColor(srgbRed: 0.27, green: 0.60, blue: 1.00, alpha: 1),
        NSColor(srgbRed: 0.55, green: 0.45, blue: 1.00, alpha: 1), NSColor(srgbRed: 0.95, green: 0.42, blue: 0.80, alpha: 1),
    ]

    /// Lemniscate of Bernoulli, scaled to half-width `a`.
    static func loopPoint(_ t: CGFloat, a: CGFloat) -> CGPoint {
        let d = 1 + sin(t) * sin(t)
        return CGPoint(x: a * cos(t) / d, y: a * sin(t) * cos(t) / d)
    }

    /// Glass petals placed along the loop, each turned along its tangent.
    static func drawLoop(_ ctx: CGContext, center c: CGPoint, width: CGFloat) {
        let a = width / 2
        let n = 12
        for k in 0..<n {
            let t = CGFloat(k) / CGFloat(n) * 2 * .pi + .pi / 12
            let p = loopPoint(t, a: a), q = loopPoint(t + 0.01, a: a)
            let angle = atan2(q.y - p.y, q.x - p.x)
            petal(ctx, at: CGPoint(x: c.x + p.x, y: c.y + p.y), angle: angle,
                  size: CGSize(width: width * 0.30, height: width * 0.17), color: petalColors[k % petalColors.count])
        }
    }

    /// Petals in a ring (the cursor companion's body).
    static func drawRing(_ ctx: CGContext, center c: CGPoint, radius r: CGFloat) {
        for k in 0..<6 {
            let t = CGFloat(k) / 6 * 2 * .pi
            let p = CGPoint(x: c.x + cos(t) * r * 0.42, y: c.y + sin(t) * r * 0.42)
            petal(ctx, at: p, angle: t, size: CGSize(width: r * 1.05, height: r * 0.78), color: petalColors[(k * 3) % 8])
        }
    }

    static func petal(_ ctx: CGContext, at p: CGPoint, angle: CGFloat, size: CGSize, color: NSColor) {
        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y)
        ctx.rotate(by: angle)
        let rect = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        let path = CGPath(ellipseIn: rect, transform: nil)
        ctx.addPath(path)
        ctx.clip()
        let colors = [color.withAlphaComponent(0.78).cgColor, color.withAlphaComponent(0.42).cgColor] as CFArray
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1])!
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: rect.maxY), end: CGPoint(x: 0, y: rect.minY), options: [])
        ctx.resetClip()
        ctx.addPath(path)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.55).cgColor)
        ctx.setLineWidth(max(1, size.height * 0.04))
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// A pointer arrow with its tip at `tip` (y grows upward), `h` tall.
    static func drawPointer(_ ctx: CGContext, tip: CGPoint, height h: CGFloat, fill: NSColor = .white, stroke: NSColor = .black) {
        let s = h / 22
        let pts: [(CGFloat, CGFloat)] = [(0, 0), (0, -17), (4, -13), (7, -20), (10, -19), (7, -12), (12, -12)]
        let path = CGMutablePath()
        path.addLines(between: pts.map { CGPoint(x: tip.x + $0.0 * s, y: tip.y + $0.1 * s) })
        path.closeSubpath()
        ctx.addPath(path)
        ctx.setFillColor(fill.cgColor)
        ctx.setStrokeColor(stroke.withAlphaComponent(0.85).cgColor)
        ctx.setLineWidth(1.4 * s)
        ctx.setLineJoin(.round)
        ctx.drawPath(using: .fillStroke)
    }

    static func image(size: CGSize, draw: @escaping (CGContext, CGRect) -> Void) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            draw(ctx, rect)
            return true
        }
    }

    static func appIcon(size: CGFloat) -> NSImage {
        image(size: CGSize(width: size, height: size)) { ctx, r in
            let inset = r.insetBy(dx: r.width * 0.09, dy: r.height * 0.09)
            let tile = CGPath(roundedRect: inset, cornerWidth: inset.width * 0.225, cornerHeight: inset.width * 0.225, transform: nil)
            ctx.addPath(tile)
            ctx.clip()
            let bg = [NSColor(srgbRed: 0.10, green: 0.12, blue: 0.20, alpha: 1).cgColor,
                      NSColor(srgbRed: 0.20, green: 0.24, blue: 0.38, alpha: 1).cgColor] as CFArray
            ctx.drawLinearGradient(CGGradient(colorsSpace: nil, colors: bg, locations: [0, 1])!,
                                   start: CGPoint(x: 0, y: inset.minY), end: CGPoint(x: 0, y: inset.maxY), options: [])
            let c = CGPoint(x: r.midX, y: r.midY)
            drawLoop(ctx, center: c, width: inset.width * 0.80)
            drawPointer(ctx, tip: CGPoint(x: c.x - inset.width * 0.02, y: c.y + inset.width * 0.08), height: inset.width * 0.20)
        }
    }

    static func menuBarImage() -> NSImage {
        if let img = Bundle.main.image(forResource: "MenuBarTemplate") {
            img.isTemplate = true
            return img
        }
        let img = image(size: CGSize(width: 22, height: 16)) { ctx, r in
            let path = CGMutablePath()
            for i in 0...120 {
                let p = loopPoint(CGFloat(i) / 120 * 2 * .pi, a: 9.5)
                let q = CGPoint(x: r.midX + p.x, y: r.midY + p.y * 1.25)
                i == 0 ? path.move(to: q) : path.addLine(to: q)
            }
            ctx.addPath(path)
            ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.setLineWidth(1.8)
            ctx.strokePath()
            drawPointer(ctx, tip: CGPoint(x: r.midX - 0.5, y: r.midY + 4.5), height: 9, fill: .black, stroke: .black)
        }
        img.isTemplate = true
        return img
    }

    static func companionImage(diameter d: CGFloat) -> NSImage {
        if let img = Bundle.main.image(forResource: "companion-256") { return img }
        return image(size: CGSize(width: d, height: d)) { ctx, r in
            let c = CGPoint(x: r.midX, y: r.midY)
            drawRing(ctx, center: c, radius: d * 0.36)
            drawPointer(ctx, tip: CGPoint(x: c.x - d * 0.06, y: c.y + d * 0.14), height: d * 0.32,
                        fill: NSColor(white: 0.08, alpha: 0.92), stroke: .white)
        }
    }

    /// Writes AppIcon.iconset (16…1024 px) for iconutil.
    static func writeIconset(to dir: URL) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let px = base * scale
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                appIcon(size: CGFloat(px)).draw(in: NSRect(x: 0, y: 0, width: px, height: px))
                NSGraphicsContext.restoreGraphicsState()
                let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
                try rep.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(name))
            }
        }
    }
}
