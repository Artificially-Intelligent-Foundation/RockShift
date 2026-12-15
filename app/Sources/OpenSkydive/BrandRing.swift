// The split-ring mark drawn in Core Graphics, a port of design/src/ring.js: a thick ring cut into two
// half rings, coloured white, peach, orange and red around the circle, with a white disc and a dark check in the
// centre. The contours are design/src/ring-data.js sampled more coarsely (inner edge every 2°).
import AppKit

extension BrandMark {
    /// Ring radius in mark units (reference pixels); the mark is drawn in SVG coordinates (y down).
    static let R: CGFloat = 400
    /// Mark scale that puts the reference tile on the 824/1024 icon tile, before the 0.86 icon factor.
    static let ringScale: CGFloat = 824 / 1070 / 0.86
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
        284, 285, 286, 288, 289, 291, 293, 294, 296, 297, 299, 300, 301, 302, 303, 303, 304, 305, 306, 307, 289, 269, 264,
        263, 264, 265, 266, 267, 268, 270, 271, 273, 274, 276, 277, 279, 280, 282, 283, 285, 286, 288, 290, 291, 293, 295,
        297, 299, 300, 302, 304, 306, 307, 307, 307, 307, 307, 307, 307, 307, 307, 307, 307, 306, 297, 279, 265, 259, 257,
        257, 257, 258, 259, 259, 261, 261, 263, 264, 265, 267, 268, 270, 271, 272, 274, 275, 277, 279, 280, 282]

    /// Centre mark: a white disc and a round-capped check (end, apex, end) in near-black.
    static let disc = CGRect(x: 2.5 - 142.5, y: -1.5 - 142.5, width: 285, height: 285)
    static let checkPoints = [CGPoint(x: -67.3, y: -23.8), CGPoint(x: 3.6, y: 39.6), CGPoint(x: 74.5, y: -23.8)]
    static let checkWidth: CGFloat = 36.6
    static let checkColour: UInt32 = 0x131312

    /// Ring colour every 10° over 0…170° (middle of the band); repeats at +180°.
    static let ringColours: [UInt32] = [
        0xfd6c26, 0xfe9b53, 0xfdc799, 0xfce8d4, 0xfcfcfc, 0xfdfdfd, 0xfcfcfc, 0xfdfdfd, 0xfdfcfc,
        0xfcf7f4, 0xfbe2cd, 0xfdc189, 0xfe9539, 0xfd6214, 0xfd4215, 0xfd3717, 0xfd3a17, 0xfd4a19]

    /// The cut through the ring at about 36° (and its turn by 180°): two points on its centre line and its width.
    static let cut = (a: CGPoint(x: 263.4, y: 199.4), b: CGPoint(x: 305.3, y: 226.8), width: CGFloat(21.7))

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

    /// The check as a stroked path; `width` thickens it for the menu-bar template.
    static func check(width: CGFloat = checkWidth) -> CGPath {
        let p = CGMutablePath()
        p.addLines(between: checkPoints)
        return p.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 10)
    }

    /// The white disc with the dark check on it.
    static func drawCentre(_ ctx: CGContext) {
        ctx.setFillColor(.white)
        ctx.fillEllipse(in: disc)
        ctx.addPath(check())
        ctx.setFillColor(rgb(checkColour))
        ctx.fillPath()
    }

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
        drawCentre(ctx)
    }
}
