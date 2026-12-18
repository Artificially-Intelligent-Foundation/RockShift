import XCTest
@testable import OSDNativeSupport

final class FieldRoleTests: XCTestCase {
    func testTextInputsAreFields() {
        XCTAssertTrue(FieldRole.isField(role: "AXTextField", subrole: ""))
        XCTAssertTrue(FieldRole.isField(role: "AXTextArea", subrole: ""))
        XCTAssertTrue(FieldRole.isField(role: "AXTextField", subrole: "AXSearchField"))
        XCTAssertTrue(FieldRole.isField(role: "AXUnknown", subrole: "AXSearchField"))
    }

    func testButtonsAndCellsAreNot() {
        XCTAssertFalse(FieldRole.isField(role: "AXButton", subrole: ""))
        XCTAssertFalse(FieldRole.isField(role: "AXCell", subrole: ""))
        XCTAssertFalse(FieldRole.isField(role: "AXStaticText", subrole: ""))
    }

    func testAfterFocusPressesControlsAndPointsAtChipsThatTakeNoText() {
        XCTAssertEqual(FieldRole.afterFocus(takesText: true, pressable: false), .done)
        XCTAssertEqual(FieldRole.afterFocus(takesText: true, pressable: true), .press)
        XCTAssertEqual(FieldRole.afterFocus(takesText: false, pressable: true), .press)
        // Reminders' time chip: an AXTextField with no value, no selection and no actions.
        XCTAssertEqual(FieldRole.afterFocus(takesText: false, pressable: false), .pointer)
    }
}
