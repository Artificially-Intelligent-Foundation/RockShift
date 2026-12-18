import XCTest
@testable import OSDNativeSupport

final class TileDiffTests: XCTestCase {
    /// A width x height BGRA frame filled with one gray level.
    func gray(_ v: UInt8, width: Int = 128, height: Int = 96) -> [UInt8] {
        var f = [UInt8](repeating: 255, count: width * height * 4)
        for i in stride(from: 0, to: f.count, by: 4) { f[i] = v; f[i + 1] = v; f[i + 2] = v }
        return f
    }

    func paint(_ f: inout [UInt8], x: Int, y: Int, w: Int, h: Int, width: Int = 128, rgb: (UInt8, UInt8, UInt8)) {
        for yy in y..<(y + h) { for xx in x..<(x + w) { let i = (yy * width + xx) * 4; f[i] = rgb.2; f[i + 1] = rgb.1; f[i + 2] = rgb.0 } }
    }

    func count(_ a: [UInt8], _ b: [UInt8], width: Int = 128, height: Int = 96, stopAt: Int = .max) -> Int {
        a.withUnsafeBytes { pa in b.withUnsafeBytes { pb in
            TileDiff.changedTiles(pa, pb, width: width, height: height, rowBytes: width * 4, stopAt: stopAt)
        } }
    }

    func testIdenticalFramesChangeNothing() {
        XCTAssertEqual(count(gray(96), gray(96)), 0)
    }

    func testGrayThresholdMatchesTheMeasuredJump() {
        // LMMs-Lab: from gray 96, 132 still reused the tile and 133 did not (1 - SSIM 0.0486 vs 0.0509).
        XCTAssertEqual(count(gray(96), gray(132)), 0)
        XCTAssertEqual(count(gray(96), gray(133)), 12, "every one of the 4 x 3 tiles changed")
    }

    func testASmallMarkInsideOneTileChangesOneTile() {
        var b = gray(200)
        paint(&b, x: 34, y: 34, w: 4, h: 4, rgb: (230, 0, 0)) // a red dot inside tile (1, 1)
        XCTAssertEqual(count(gray(200), b), 1)
    }

    func testAMarkAcrossGridLinesChangesFourTiles() {
        var b = gray(200)
        paint(&b, x: 30, y: 30, w: 4, h: 4, rgb: (0, 0, 0))
        XCTAssertEqual(count(gray(200), b), 4)
    }

    func testCountingStopsEarly() {
        XCTAssertEqual(count(gray(20), gray(220), stopAt: 3), 3)
    }

    func testEdgeTilesAreCompared() {
        // 100 x 70: the last column and row of tiles are 4 and 6 pixels.
        let a = gray(90, width: 100, height: 70)
        var b = a
        paint(&b, x: 97, y: 65, w: 3, h: 5, width: 100, rgb: (255, 255, 255))
        XCTAssertEqual(a.withUnsafeBytes { pa in b.withUnsafeBytes { pb in
            TileDiff.changedTiles(pa, pb, width: 100, height: 70, rowBytes: 400)
        } }, 1)
    }
}
