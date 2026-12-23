import XCTest
@testable import OSDNativeSupport

final class ScrollDeltaTests: XCTestCase {
    func testDownOnePageSumsToNegative360() {
        let ticks = ScrollDelta.plan(direction: "down", pages: 1.0)
        XCTAssertEqual(ticks.count, 6)
        XCTAssertEqual(ticks.reduce(0) { $0 + Int($1.dy) }, -360)
        XCTAssertTrue(ticks.allSatisfy { $0.dx == 0 && $0.dy < 0 })
    }

    func testUpHalfPageSumsToPositive180() {
        let ticks = ScrollDelta.plan(direction: "up", pages: 0.5)
        XCTAssertEqual(ticks.reduce(0) { $0 + Int($1.dy) }, 180)
        XCTAssertTrue(ticks.allSatisfy { $0.dx == 0 && $0.dy > 0 })
    }

    func testHorizontalDirections() {
        let right = ScrollDelta.plan(direction: "right", pages: 0.25)
        XCTAssertEqual(right.reduce(0) { $0 + Int($1.dx) }, -90)
        XCTAssertTrue(right.allSatisfy { $0.dy == 0 && $0.dx < 0 })

        let left = ScrollDelta.plan(direction: "left", pages: 0.25)
        XCTAssertEqual(left.reduce(0) { $0 + Int($1.dx) }, 90)
        XCTAssertTrue(left.allSatisfy { $0.dy == 0 && $0.dx > 0 })
    }

    func testClampsExtremePages() {
        let tiny = ScrollDelta.plan(direction: "down", pages: 0.0)
        XCTAssertEqual(tiny.reduce(0) { $0 + Int($1.dy) }, -36)
        let huge = ScrollDelta.plan(direction: "down", pages: 99.0)
        XCTAssertEqual(huge.reduce(0) { $0 + Int($1.dy) }, -3600)
    }
}
