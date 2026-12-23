import XCTest
@testable import OSDNativeSupport

final class ShortcutSpecTests: XCTestCase {
    func testParseCmdShortcuts() {
        let save = ShortcutSpec.parseCmd("cmd+s")
        XCTAssertEqual(save?.key, "S")
        XCTAssertEqual(save?.axModifiers, 0)

        let plain = ShortcutSpec.parseCmd("cmd+shift+t")
        XCTAssertEqual(plain?.key, "T")
        XCTAssertEqual(plain?.axModifiers, 1)

        let all = ShortcutSpec.parseCmd("super+ctrl+opt+shift+g")
        XCTAssertEqual(all?.key, "G")
        XCTAssertEqual(all?.axModifiers, 7)

        XCTAssertNil(ShortcutSpec.parseCmd("Return"))
        XCTAssertNil(ShortcutSpec.parseCmd("ctrl+c"))
        XCTAssertNil(ShortcutSpec.parseCmd("cmd+Return"))
    }

    func testLetterCharactersPreserveShiftInIgnoringModifiers() {
        let lower = ShortcutSpec.letterCharacters(for: "t", shift: false)
        XCTAssertEqual(lower?.0, "t")
        XCTAssertEqual(lower?.1, "t")

        let upper = ShortcutSpec.letterCharacters(for: "t", shift: true)
        XCTAssertEqual(upper?.0, "T")
        XCTAssertEqual(upper?.1, "T")

        XCTAssertNil(ShortcutSpec.letterCharacters(for: "Return", shift: false))
    }
}
