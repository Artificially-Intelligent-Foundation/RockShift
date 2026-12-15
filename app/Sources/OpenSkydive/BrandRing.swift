// The split-ring mark drawn in Core Graphics, a port of design/src/ring.js: a thick ring cut into two
// half rings, coloured white, peach, orange and red around the circle, with a white rounded pointer.
// The contours are design/src/ring-data.js sampled more coarsely (inner edge every 2°, pointer every 6°).
import AppKit

extension BrandMark {
    /// Ring radius in mark units (reference pixels); the mark is drawn in SVG coordinates (y down).
    static let R: CGFloat = 378
    /// Mark scale that puts the reference tile on the 824/1024 icon tile, before the 0.86 icon factor.
    static let ringScale: CGFloat = 824 / 1015 / 0.86
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    static func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
                blue: CGFloat(hex & 0xff) / 255, alpha: a)
    }

    static func gradient(_ stops: [(CGFloat, UInt32, CGFloat)]) -> CGGradient {
        CGGradient(colorsSpace: space, colors: stops.map { rgb($0.1, $0.2) } as CFArray, locations: stops.map { $0.0 })!
    }

    /// Inner edge radius every 2° over 0…178°; the second half ring repeats it at +180°.
    static let inner: [CGFloat] = [
        270, 272, 274, 275, 277, 278, 280, 282, 283, 285, 286, 287, 289, 290, 291, 293, 294, 296, 298, 297, 259, 247, 243,
        241, 242, 243, 243, 245, 246, 247, 248, 249, 250, 252, 253, 255, 256, 257, 259, 261, 262, 263, 265, 267, 269, 270,
        272, 274, 275, 277, 279, 281, 283, 284, 286, 288, 289, 291, 292, 293, 294, 294, 294, 292, 285, 269, 251, 244, 242,
        242, 243, 244, 244, 245, 246, 247, 249, 250, 251, 253, 254, 256, 257, 259, 260, 262, 264, 265, 267, 269]

    /// Pointer contour radius every 6° around its centre `pointerAt`.
    static let pointerAt = CGPoint(x: -10.2, y: -14.5)
    static let pointerR: [CGFloat] = [
        131, 125, 117, 106, 91, 82, 77, 75, 76, 78, 84, 94, 109, 119, 127, 132, 133, 133, 130, 123, 115, 106, 99, 94, 91,
        89, 87, 87, 88, 90, 93, 97, 102, 110, 119, 126, 130, 133, 132, 130, 124, 117, 109, 101, 96, 92, 89, 88, 88, 88,
        89, 91, 95, 100, 107, 117, 125, 130, 133, 133]

    /// Ring colour every 10° over 0…170° (middle of the band); repeats at +180°.
    static let ringColours: [UInt32] = [
        0xfe7a35, 0xfea461, 0xfecea1, 0xfeeedc, 0xfefefe, 0xfefefe, 0xfefefe, 0xfefefe, 0xfefefe,
        0xfefcfb, 0xfeefdf, 0xfecfa0, 0xfda254, 0xfc7828, 0xfc5626, 0xfc4a26, 0xfb4c27, 0xfd5b29]

    /// The cut through the ring at about 36° (and its turn by 180°): two points on its centre line and its width.
    static let cut = (a: CGPoint(x: 251.5, y: 185.4), b: CGPoint(x: 290.2, y: 208.8), width: CGFloat(18.3))

    static func polar(_ r: CGFloat, _ deg: CGFloat) -> CGPoint {
        CGPoint(x: r * cos(deg * .pi / 180), y: r * sin(deg * .pi / 180))
    }

    /// Smooth closed curve through `pts` (Catmull-Rom as cubic Béziers), as in ring.js `spline`.
    static func spline(_ pts: [CGPoint]) -> CGMutablePath {
        let p = CGMutablePath(), n = pts.count
        p.move(to: pts[0])
        for i in 0..<n {
            let p0 = pts[(i + n - 1) % n], p1 = pts[i], p2 = pts[(i + 1) % n], p3 = pts[(i + 2) % n]
            p.addCurve(to: p2, control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                       control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
        }
        p.closeSubpath()
        return p
    }

    /// Outer circle plus inner contour, for an even-odd fill or clip.
    static let ringPath: CGPath = {
        let p = spline((0..<180).map { i in polar(inner[i % 90], CGFloat(i * 2)) })
        p.addEllipse(in: CGRect(x: -R, y: -R, width: 2 * R, height: 2 * R))
        return p
    }()

    static let pointer: CGPath = spline(pointerR.enumerated().map { i, r in
        let q = polar(r, CGFloat(i * 6))
        return CGPoint(x: pointerAt.x + q.x, y: pointerAt.y + q.y)
    })

    /// A large square with the two cuts in it, for an even-odd clip that keeps everything but the cuts.
    static func cutsMask(width: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.addRect(CGRect(x: -600, y: -600, width: 1200, height: 1200))
        let dx = cut.b.x - cut.a.x, dy = cut.b.y - cut.a.y, len = hypot(dx, dy), ux = dx / len, uy = dy / len
        let nx = -uy * width / 2, ny = ux * width / 2
        for s: CGFloat in [1, -1] {
            let a = CGPoint(x: s * (cut.a.x - ux * 140), y: s * (cut.a.y - uy * 140))
            let b = CGPoint(x: s * (cut.b.x + ux * 140), y: s * (cut.b.y + uy * 140))
            p.addLines(between: [CGPoint(x: a.x + nx, y: a.y + ny), CGPoint(x: b.x + nx, y: b.y + ny),
                                 CGPoint(x: b.x - nx, y: b.y - ny), CGPoint(x: a.x - nx, y: a.y - ny)])
            p.closeSubpath()
        }
        return p
    }

    /// Clips to the ring with its two cuts; `cutWidth` widens the cuts for small sizes.
    static func clipRing(_ ctx: CGContext, cutWidth: CGFloat = cut.width) {
        ctx.addPath(ringPath)
        ctx.clip(using: .evenOdd)
        ctx.addPath(cutsMask(width: cutWidth))
        ctx.clip(using: .evenOdd)
    }

    /// The split-ring mark centred on (0,0), ring radius `R`, in the current (y-down) coordinates.
    static func drawRing(_ ctx: CGContext) {
        ctx.saveGState()
        clipRing(ctx)
        // Conic colour as 1° wedges, the colour list twice round, clockwise on screen from +x.
        for deg in 0..<360 {
            let t = CGFloat(deg % 180) / 10, i = Int(t), f = t - CGFloat(i)
            let a = ringColours[i % 18], b = ringColours[(i + 1) % 18]
            func mix(_ s: UInt32) -> CGFloat { (CGFloat(a >> s & 0xff) * (1 - f) + CGFloat(b >> s & 0xff) * f) / 255 }
            let w = CGMutablePath()
            w.addLines(between: [.zero, polar(R + 20, CGFloat(deg) - 0.6), polar(R + 20, CGFloat(deg) + 1.6)])
            ctx.addPath(w)
            ctx.setFillColor(CGColor(srgbRed: mix(16), green: mix(8), blue: mix(0), alpha: 1))
            ctx.fillPath()
        }
        ctx.restoreGState()
        ctx.addPath(pointer)
        ctx.setFillColor(.white)
        ctx.fillPath()
    }
}
