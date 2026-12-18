import XCTest
@testable import OSDNativeSupport

final class ItemClickTests: XCTestCase {
    func testLabelsIconsAndUnfocusableNamesSelectTheRow() {
        XCTAssertTrue(ItemClick.selectsRow(role: "AXStaticText", focusable: false))
        XCTAssertTrue(ItemClick.selectsRow(role: "AXImage", focusable: false))
        XCTAssertTrue(ItemClick.selectsRow(role: "AXTextField", focusable: false))
    }

    func testAnEditableFieldAndAButtonKeepTheirOwnClick() {
        XCTAssertFalse(ItemClick.selectsRow(role: "AXTextField", focusable: true))
        XCTAssertFalse(ItemClick.selectsRow(role: "AXButton", focusable: false))
        XCTAssertFalse(ItemClick.selectsRow(role: "AXCheckBox", focusable: false))
    }

    func testOpenIsADoubleClickOnly() {
        XCTAssertFalse(ItemClick.actions(count: 1).contains("AXOpen"))
        XCTAssertEqual(ItemClick.actions(count: 2), ["AXOpen"])
        XCTAssertEqual(ItemClick.actions(count: 3), [])
    }
}
