import XCTest
@testable import OSDNativeSupport

final class StaleItemTests: XCTestCase {
    func testAChangedRowItemIsRefused() {
        let r = StaleItem.refusal(index: 192, dumped: "IMG_0413.jpg", now: "trip-1.jpg", inRow: true)
        XCTAssertNotNil(r)
        XCTAssertTrue(r!.contains("IMG_0413.jpg") && r!.contains("trip-1.jpg") && r!.contains("observe again"))
    }

    func testUnchangedOrOutsideARowOrUnknownPasses() {
        XCTAssertNil(StaleItem.refusal(index: 1, dumped: "a.jpg", now: "a.jpg", inRow: true))
        XCTAssertNil(StaleItem.refusal(index: 1, dumped: "Say", now: "Say Hello", inRow: false))
        XCTAssertNil(StaleItem.refusal(index: 1, dumped: nil, now: "x", inRow: true))
        XCTAssertNil(StaleItem.refusal(index: 1, dumped: "", now: "x", inRow: true))
    }

    func testOnlyTextRolesAreTracked() {
        XCTAssertTrue(StaleItem.tracksValue(role: "AXTextField"))
        XCTAssertTrue(StaleItem.tracksValue(role: "AXStaticText"))
        XCTAssertFalse(StaleItem.tracksValue(role: "AXButton"))
    }
}
