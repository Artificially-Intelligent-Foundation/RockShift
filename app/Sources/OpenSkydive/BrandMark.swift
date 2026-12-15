// Brand drawing. The bundle carries the rendered assets from design/; this code draws a fallback
// (the fiery crimson-gold swirl orb with a dark burgundy pointer, after design/src/orb.js)
// when they are absent, and renders the placeholder iconset. Pure Core Graphics, so it works offscreen.
import AppKit

enum BrandMark {
    /// Moves the origin to `c` and scales mark units by `scale`, y pointing down as in the SVG.
    static func enterMark(_ ctx: CGContext, center c: CGPoint, scale: CGFloat) {
        ctx.translateBy(x: c.x, y: c.y)
        ctx.scaleBy(x: scale, y: -scale)
    }

    static func image(size: CGSize, draw: @escaping (CGContext, CGRect) -> Void) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            draw(ctx, rect)
            return true
        }
    }

    /// Full icon, after design/src/concepts.js iconSvg: deep burgundy tile on the 824/1024 grid, orb at 0.86 × 1.02.
    static func appIcon(size: CGFloat) -> NSImage {
        image(size: CGSize(width: size, height: size)) { ctx, r in
            let u = r.width / 1024, tileRect = r.insetBy(dx: 100 * u, dy: 100 * u)
            let tile = CGPath(roundedRect: tileRect, cornerWidth: 185 * u, cornerHeight: 185 * u, transform: nil)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -10 * u), blur: 20 * u, color: rgb(0, 0.3))
            ctx.addPath(tile)
            ctx.setFillColor(rgb(0x39010d))
            ctx.fillPath()
            ctx.restoreGState()
            ctx.saveGState()
            ctx.addPath(tile)
            ctx.clip()
            ctx.drawLinearGradient(gradient([(0, 0x5e030d, 1), (1, 0x39010d, 1)]),
                                   start: CGPoint(x: 0, y: tileRect.maxY), end: CGPoint(x: 0, y: tileRect.minY), options: [])
            enterMark(ctx, center: CGPoint(x: r.midX, y: r.midY), scale: u * 0.86 * 1.02)
            drawOrb(ctx)
            ctx.restoreGState()
            ctx.addPath(tile)
            ctx.setStrokeColor(rgb(0xc52947, 0.55))
            ctx.setLineWidth(max(0.5, 2 * u))
            ctx.strokePath()
        }
    }

    /// Menu-bar template after orb.js swirlOrbMenubar: an orb ring with a solid pointer.
    static func menuBarImage() -> NSImage {
        if let img = Bundle.main.image(forResource: "MenuBarTemplate") {
            img.isTemplate = true
            return img
        }
        let img = image(size: CGSize(width: 18, height: 18)) { ctx, r in
            enterMark(ctx, center: CGPoint(x: r.midX, y: r.midY), scale: 0.5)
            ctx.setStrokeColor(.black)
            ctx.setFillColor(.black)
            ctx.setLineWidth(2.6)
            ctx.strokeEllipse(in: CGRect(x: -14.6, y: -14.6, width: 29.2, height: 29.2))
            ctx.scaleBy(x: 0.068, y: 0.068)
            ctx.addPath(pointer)
            ctx.fillPath()
        }
        img.isTemplate = true
        return img
    }

    /// Cursor-companion glyph after concepts.js glyphSvg: the mark without the tile, at 1.06 × 1.02.
    static func companionImage(diameter d: CGFloat) -> NSImage {
        if let img = Bundle.main.image(forResource: "companion-256") { return img }
        return image(size: CGSize(width: d, height: d)) { ctx, r in
            enterMark(ctx, center: CGPoint(x: r.midX, y: r.midY), scale: d / 1024 * 1.06 * 1.02)
            drawOrb(ctx)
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
