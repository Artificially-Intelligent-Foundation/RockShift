import XCTest
@testable import OSDNativeSupport

final class ListTypingTests: XCTestCase {
    func testAListWithTheFocusRefusesTyping() {
        let r = ListTyping.refusal(focusedRole: "AXOutline", app: "Finder")
        XCTAssertNotNil(r)
        XCTAssertTrue(r!.contains("press Return first"))
        XCTAssertNotNil(ListTyping.refusal(focusedRole: "AXList", app: "Finder"))
    }

    func testFieldsTablesAndAppsTakeTyping() {
        for role in ["AXTextField", "AXTextArea", "AXTable", "AXWebArea", "AXWindow", ""] {
            XCTAssertNil(ListTyping.refusal(focusedRole: role, app: "X"), role)
        }
    }
}
