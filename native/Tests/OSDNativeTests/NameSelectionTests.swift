import XCTest
@testable import OSDNativeSupport

final class NameSelectionTests: XCTestCase {
    func testAWholeNameTypedOverTheStemSelectsTheWholeName() {
        XCTAssertTrue(NameSelection.selectWhole(value: "IMG_0412.jpg", selectedLocation: 0, selectedLength: 8, typed: "trip-1.jpg"))
        XCTAssertTrue(NameSelection.selectWhole(value: "IMG_0412.jpg", selectedLocation: 0, selectedLength: 8, typed: "trip-1.JPG\n"))
    }

    func testAStemOrAnotherExtensionOrSelectionIsLeftAlone() {
        XCTAssertFalse(NameSelection.selectWhole(value: "IMG_0412.jpg", selectedLocation: 0, selectedLength: 8, typed: "trip-1"))
        XCTAssertFalse(NameSelection.selectWhole(value: "IMG_0412.jpg", selectedLocation: 0, selectedLength: 8, typed: "trip-1.png"))
        XCTAssertFalse(NameSelection.selectWhole(value: "IMG_0412.jpg", selectedLocation: 0, selectedLength: 12, typed: "trip-1.jpg"))
        XCTAssertFalse(NameSelection.selectWhole(value: "IMG_0412.jpg", selectedLocation: 3, selectedLength: 0, typed: "x.jpg"))
        XCTAssertFalse(NameSelection.selectWhole(value: "README", selectedLocation: 0, selectedLength: 6, typed: "a.md"))
        XCTAssertFalse(NameSelection.selectWhole(value: "IMG_0412.jpg", selectedLocation: 0, selectedLength: 8, typed: ".jpg"))
    }
}
