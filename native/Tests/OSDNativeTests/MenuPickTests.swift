import XCTest
@testable import OSDNativeSupport

final class MenuPickTests: XCTestCase {
    let types = ["2D Column", "2D Stacked Column", "2D Bar", "2D Stacked Bar", "2D Pie", "", "3D Bar"]

    func testExactTitleWins() {
        XCTAssertEqual(MenuPick.index(of: "2D Bar", in: types), 2)
    }

    func testCaseAndSpacesAreIgnored() {
        XCTAssertEqual(MenuPick.index(of: " 2d bar ", in: types), 2)
        XCTAssertEqual(MenuPick.index(of: "Save As...", in: ["Save", "Save As…"]), 1)
    }

    func testUniquePrefixOrSubstring() {
        XCTAssertEqual(MenuPick.index(of: "2D Stacked B", in: types), 3)
        XCTAssertEqual(MenuPick.index(of: "Pie", in: types), 4)
    }

    func testAmbiguousOrMissingPicksNothing() {
        XCTAssertNil(MenuPick.index(of: "Bar", in: types), "2D Bar, 2D Stacked Bar and 3D Bar all contain it")
        XCTAssertNil(MenuPick.index(of: "2D Stacked", in: types))
        XCTAssertNil(MenuPick.index(of: "Radar", in: types))
        XCTAssertNil(MenuPick.index(of: "  ", in: types))
    }
}
