/// Which 32 x 32 tiles of a frame changed in a way a model would notice, compared with the last
/// frame sent. Live video gates on it: a frame goes to the model session only when enough tiles
/// changed, so a blinking caret, a spinner or a clock tick (one or two tiles) does not cost a whole
/// frame. The test per tile is structural dissimilarity, 1 - SSIM averaged over the R, G and B
/// channels, above `maxDissimilarity` (0.05, the threshold measured for GPT-6.3 Astra's video
/// compression by LMMs-Lab, 2026-12-17). Edge tiles narrower than `tile` are compared as they are.
public enum TileDiff {
    public static let tile = 32
    public static let maxDissimilarity = 0.05

    /// Changed tiles between two BGRA (or RGBA) frames of the same size, counting stops at `stopAt`.
    /// `a` and `b` hold `height` rows of `rowBytes` bytes each.
    public static func changedTiles(_ a: UnsafeRawBufferPointer, _ b: UnsafeRawBufferPointer, width: Int, height: Int,
                                    rowBytes: Int, tile: Int = tile, maxDissimilarity: Double = maxDissimilarity,
                                    stopAt: Int = .max) -> Int {
        guard width > 0, height > 0, a.count >= rowBytes * height, b.count >= rowBytes * height else { return 0 }
        var changed = 0
        var y0 = 0
        while y0 < height {
            var x0 = 0
            while x0 < width {
                let w = min(tile, width - x0), h = min(tile, height - y0)
                if dissimilarity(a, b, x0: x0, y0: y0, w: w, h: h, rowBytes: rowBytes) > maxDissimilarity {
                    changed += 1
                    if changed >= stopAt { return changed }
                }
                x0 += tile
            }
            y0 += tile
        }
        return changed
    }

    /// 1 - SSIM of one tile, the mean over the first three channels (global SSIM over the tile,
    /// constants for 8-bit values: C1 = (0.01 * 255)^2, C2 = (0.03 * 255)^2).
    static func dissimilarity(_ a: UnsafeRawBufferPointer, _ b: UnsafeRawBufferPointer, x0: Int, y0: Int, w: Int, h: Int,
                              rowBytes: Int) -> Double {
        var sa = [Double](repeating: 0, count: 3), sb = sa, saa = sa, sbb = sa, sab = sa
        for y in y0..<(y0 + h) {
            var i = y * rowBytes + x0 * 4
            for _ in 0..<w {
                for c in 0..<3 {
                    let p = Double(a[i + c]), q = Double(b[i + c])
                    sa[c] += p; sb[c] += q; saa[c] += p * p; sbb[c] += q * q; sab[c] += p * q
                }
                i += 4
            }
        }
        let n = Double(w * h), c1 = 6.5025, c2 = 58.5225
        var ssim = 0.0
        for c in 0..<3 {
            let ma = sa[c] / n, mb = sb[c] / n
            let va = saa[c] / n - ma * ma, vb = sbb[c] / n - mb * mb, cov = sab[c] / n - ma * mb
            ssim += ((2 * ma * mb + c1) * (2 * cov + c2)) / ((ma * ma + mb * mb + c1) * (va + vb + c2))
        }
        return 1 - ssim / 3
    }
}
