// The swirl orb mark drawn in Core Graphics, a port of design/src/orb.js: colour field, translucent
// spiral ribbons, glowing core, tapered filaments, rim light and a dark burgundy rounded pointer.
import AppKit

extension BrandMark {
    /// Orb radius in mark units (design/src/orb.js); the mark is drawn in SVG coordinates (y down).
    static let R: CGFloat = 368
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    static func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
                blue: CGFloat(hex & 0xff) / 255, alpha: a)
    }

    static func gradient(_ stops: [(CGFloat, UInt32, CGFloat)]) -> CGGradient {
        CGGradient(colorsSpace: space, colors: stops.map { rgb($0.1, $0.2) } as CFArray, locations: stops.map { $0.0 })!
    }

    /// Spiral from radius `r0` to `r1`, sweeping clockwise (on screen) from `a0` degrees by `turn`.
    static func spiral(_ a0: CGFloat, _ turn: CGFloat, _ r0: CGFloat, _ r1: CGFloat, ease: CGFloat) -> [CGPoint] {
        (0...48).map { i in
            let t = CGFloat(i) / 48, r = r0 - (r0 - r1) * pow(t, ease), a = (a0 + turn * t) * .pi / 180
            return CGPoint(x: r * cos(a), y: r * sin(a))
        }
    }

    /// Translucent crescent ribbon between two spirals.
    static func ribbon(_ a0: CGFloat, _ w: CGFloat, _ turn: CGFloat, r0: CGFloat = R + 8, lead: CGFloat = 172, tail: CGFloat = 236) -> CGPath {
        let p = CGMutablePath()
        p.addLines(between: spiral(a0, turn, r0, lead, ease: 1.05) + spiral(a0 + w, turn * 0.92, r0, tail, ease: 1.25).reversed())
        p.closeSubpath()
        return p
    }

    /// Luminous filament along a spiral, tapering to zero at both ends.
    static func filament(_ a0: CGFloat, _ turn: CGFloat, _ r0: CGFloat, _ r1: CGFloat, _ maxW: CGFloat, ease: CGFloat = 1.1) -> CGPath {
        let c = spiral(a0, turn, r0, r1, ease: ease)
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in 0...48 {
            let t = CGFloat(i) / 48, a = c[max(0, i - 1)], b = c[min(48, i + 1)]
            let len = max(hypot(b.x - a.x, b.y - a.y), 1), nx = -(b.y - a.y) / len, ny = (b.x - a.x) / len
            let w = maxW * sin(pow(t, 0.72) * .pi) * (1 - 0.35 * t)
            left.append(CGPoint(x: c[i].x + nx * w, y: c[i].y + ny * w))
            right.append(CGPoint(x: c[i].x - nx * w, y: c[i].y - ny * w))
        }
        let p = CGMutablePath()
        p.addLines(between: left + right.reversed())
        p.closeSubpath()
        return p
    }

    /// Rounded pointer: tip up-left, broad upper-right edge, concave lower-right notch.
    static let pointer: CGPath = {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -82, y: -104))
        p.addQuadCurve(to: CGPoint(x: 104, y: -26), control: CGPoint(x: -4, y: -82))
        p.addQuadCurve(to: CGPoint(x: 6, y: 102), control: CGPoint(x: 34, y: 12))
        p.addQuadCurve(to: CGPoint(x: -82, y: -104), control: CGPoint(x: -46, y: 6))
        p.closeSubpath()
        return p
    }()

    /// Fills `path` with a linear gradient across its bounding box (SVG objectBoundingBox x1,y1 → x2,y2).
    static func fill(_ ctx: CGContext, _ path: CGPath, _ g: CGGradient, from: CGPoint = .zero, to: CGPoint = CGPoint(x: 1, y: 1), alpha: CGFloat = 1) {
        let b = path.boundingBox
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.addPath(path)
        ctx.clip()
        ctx.drawLinearGradient(g, start: CGPoint(x: b.minX + from.x * b.width, y: b.minY + from.y * b.height),
                               end: CGPoint(x: b.minX + to.x * b.width, y: b.minY + to.y * b.height), options: [])
        ctx.restoreGState()
    }

    /// A soft colour blob (stands in for the SVG's Gaussian-blurred circles).
    static func blob(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ hex: UInt32, _ a: CGFloat = 1) {
        ctx.drawRadialGradient(gradient([(0, hex, a), (0.55, hex, a * 0.75), (1, hex, 0)]),
                               startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r * 1.35, options: [])
    }

    /// The swirl orb mark centred on (0,0), orb radius `R`, in the current (y-down) coordinates.
    static func drawOrb(_ ctx: CGContext) {
        for (x, y, r, c) in [(-90, -95, 290, 0xff8448), (105, -85, 285, 0xff6a00), (80, 105, 285, 0xdc081c), (-80, 105, 280, 0xc40020)] as [(CGFloat, CGFloat, CGFloat, UInt32)] {
            blob(ctx, x, y, r, c, 0.55)
        }
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: -R, y: -R, width: 2 * R, height: 2 * R))
        ctx.clip()
        ctx.setFillColor(rgb(0xb80412))
        ctx.fill(CGRect(x: -R, y: -R, width: 2 * R, height: 2 * R))
        for (x, y, r, c) in [(-215, -145, 195, 0xffffff), (-155, -105, 185, 0xfcd2b4), (85, -225, 205, 0xffbe18), (235, -90, 205, 0xfc8000),
                             (245, 95, 200, 0xf24400), (110, 255, 220, 0xa80012), (-95, 245, 225, 0x820010), (-235, 85, 175, 0xdf1e28)] as [(CGFloat, CGFloat, CGFloat, UInt32)] {
            blob(ctx, x, y, r, c)
        }
        let white = gradient([(0, 0xffffff, 0.96), (0.45, 0xffcca8, 0.52), (1, 0xff5808, 0.04)])
        let gold = gradient([(0, 0xffdf38, 0.90), (0.5, 0xfc7800, 0.54), (1, 0xc80810, 0.06)])
        let ruby = gradient([(0, 0xff2840, 0.72), (0.5, 0xc60216, 0.45), (1, 0xff8060, 0.10)])
        let ribbons: [(CGFloat, CGFloat, CGFloat, CGGradient, CGFloat, CGFloat)] = [
            (178, 50, 162, white, 0.88, 0.22), (214, 46, 170, white, 0.72, 0.25), (256, 50, 174, gold, 0.82, 0.28),
            (304, 52, 178, gold, 0.72, 0.32), (352, 52, 180, ruby, 0.65, 0.36), (44, 54, 178, ruby, 0.72, 0.38),
            (94, 54, 174, ruby, 0.74, 0.34), (138, 48, 168, ruby, 0.68, 0.26)]
        for (a, w, t, g, op, sh) in ribbons {
            ctx.addPath(ribbon(a + 14, w * 0.7, t, r0: R + 4, lead: 178, tail: 240))
            ctx.setFillColor(rgb(0x4a0008, sh))
            ctx.fillPath()
            let isRuby = g === ruby
            fill(ctx, ribbon(a, w, t), g, from: isRuby ? CGPoint(x: 1, y: 1) : .zero, to: isRuby ? .zero : CGPoint(x: 1, y: 1), alpha: op)
        }
        let core = gradient([(0, 0xff7a14, 0.98), (0.48, 0xf64404, 0.90), (0.82, 0xc80e0a, 0.58), (1, 0x8a000e, 0)])
        ctx.drawRadialGradient(core, startCenter: CGPoint(x: -9.8, y: -29.3), startRadius: 0,
                               endCenter: CGPoint(x: -9.8, y: -29.3), endRadius: 268, options: [])
        blob(ctx, -20, -28, 168, 0xff6c10, 0.38)
        let filaments: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, UInt32, CGFloat)] = [
            (176, 155, R - 2, 182, 5.5, 0xffffff, 0.96), (196, 164, R - 10, 178, 3.6, 0xfff2e4, 0.82),
            (222, 166, R - 8, 180, 3.2, 0xffe4b8, 0.76), (256, 166, R - 3, 186, 4.2, 0xffe048, 0.88),
            (302, 170, R - 6, 184, 3.4, 0xff9410, 0.76), (352, 170, R - 6, 188, 3.2, 0xff5218, 0.68),
            (46, 166, R - 4, 188, 3.6, 0xff3450, 0.78), (96, 164, R - 5, 184, 3.8, 0xff5c6c, 0.78),
            (138, 160, R - 6, 182, 4.0, 0xffc4b4, 0.84)]
        for (a, t, r0, r1, w, c, op) in filaments {
            ctx.addPath(filament(a, t, r0, r1, w))
            ctx.setFillColor(rgb(c, op))
            ctx.fillPath()
        }
        ctx.addPath(filament(166, 98, R - 2, R - 22, 8, ease: 0.9))
        ctx.setFillColor(rgb(0xffffff, 0.92))
        ctx.fillPath()
        let rim = gradient([(0.78, 0xffffff, 0), (0.95, 0xffd2a6, 0.32), (1, 0xffffff, 0.16)])
        ctx.drawRadialGradient(rim, startCenter: CGPoint(x: -0.12 * R, y: -0.12 * R), startRadius: 0,
                               endCenter: CGPoint(x: -0.12 * R, y: -0.12 * R), endRadius: 1.12 * R, options: [])
        ctx.restoreGState()
        // Rounded pointer: fill plus a round-joined 82-unit stroke, painted with the burgundy gradient.
        let b = pointer.boundingBox.insetBy(dx: -41, dy: -41)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        roundedPointer(ctx, width: 82)
        ctx.setBlendMode(.sourceIn)
        ctx.drawLinearGradient(gradient([(0, 0x7a0409, 1), (0.55, 0x4e0107, 1), (1, 0x300005, 1)]),
                               start: CGPoint(x: b.minX + 0.2 * b.width, y: b.minY), end: CGPoint(x: b.minX + 0.6 * b.width, y: b.maxY), options: [])
        ctx.endTransparencyLayer()
    }

    /// Fills and strokes the pointer with round joins in `color`.
    static func roundedPointer(_ ctx: CGContext, width: CGFloat, color: CGColor = .black) {
        ctx.addPath(pointer)
        ctx.setFillColor(color)
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        ctx.setLineJoin(.round)
        ctx.drawPath(using: .fillStroke)
    }
}
