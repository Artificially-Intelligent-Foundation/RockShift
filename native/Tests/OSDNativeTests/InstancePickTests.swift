import XCTest
@testable import OSDNativeSupport

final class InstancePickTests: XCTestCase {
    func testEmpty() {
        XCTAssertNil(InstancePick.best([]))
    }

    func testTrayHelperListedFirstLosesToMainApp() {
        // 剪映: the tray helper (accessory, no window) and nested services share the main app's id.
        let list = [
            InstanceCandidate(pid: 58568, regular: false, hasWindow: false),
            InstanceCandidate(pid: 41834, regular: true, hasWindow: true),
            InstanceCandidate(pid: 42008, regular: false, hasWindow: false),
        ]
        XCTAssertEqual(InstancePick.best(list), 1)
    }

    func testRegularWithoutWindowBeatsAccessoryWithWindow() {
        let list = [
            InstanceCandidate(pid: 1, regular: false, hasWindow: true),
            InstanceCandidate(pid: 2, regular: true, hasWindow: false),
        ]
        XCTAssertEqual(InstancePick.best(list), 1)
    }

    func testTieKeepsListOrder() {
        let list = [
            InstanceCandidate(pid: 1, regular: true, hasWindow: true),
            InstanceCandidate(pid: 2, regular: true, hasWindow: true),
        ]
        XCTAssertEqual(InstancePick.best(list), 0)
    }

    func testVisibleBeatsHidden() {
        let list = [
            InstanceCandidate(pid: 1, regular: true, hasWindow: false, hidden: true),
            InstanceCandidate(pid: 2, regular: true, hasWindow: false, hidden: false),
        ]
        XCTAssertEqual(InstancePick.best(list), 1)
    }
}
