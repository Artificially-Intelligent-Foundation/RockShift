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

    func testACellOfARowStandsForTheRow() {
        XCTAssertTrue(ItemClick.cellStandsForRow(role: "AXCell", parentRole: "AXRow", rowsSettable: true, cellsSettable: false))
        XCTAssertFalse(ItemClick.cellStandsForRow(role: "AXCell", parentRole: "AXTable", rowsSettable: true, cellsSettable: false))
        XCTAssertFalse(ItemClick.cellStandsForRow(role: "AXTextField", parentRole: "AXRow", rowsSettable: true, cellsSettable: false))
    }

    func testACellKeepsItsClickUnlessTheListSelectsRowsOnly() {
        XCTAssertFalse(ItemClick.cellStandsForRow(role: "AXCell", parentRole: "AXRow", rowsSettable: true, cellsSettable: true))
        XCTAssertFalse(ItemClick.cellStandsForRow(role: "AXCell", parentRole: "AXRow", rowsSettable: false, cellsSettable: false))
    }

    func testOpenIsADoubleClickOnly() {
        XCTAssertFalse(ItemClick.actions(count: 1).contains("AXOpen"))
        XCTAssertEqual(ItemClick.actions(count: 2), ["AXOpen"])
        XCTAssertEqual(ItemClick.actions(count: 3), [])
    }
}
