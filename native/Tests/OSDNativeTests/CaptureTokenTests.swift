import XCTest
@testable import OSDNativeSupport

final class CaptureTokenTests: XCTestCase {
    func testParseValidTokens() {
        XCTAssertEqual(CaptureToken.parse("c1:0"), CaptureToken.Parsed(captureId: "c1", index: 0))
        XCTAssertEqual(CaptureToken.parse("c42:109"), CaptureToken.Parsed(captureId: "c42", index: 109))
        XCTAssertEqual(CaptureToken.parse(" c7:17 "), CaptureToken.Parsed(captureId: "c7", index: 17))
    }

    func testRejectInvalidTokens() {
        XCTAssertNil(CaptureToken.parse("17"))
        XCTAssertNil(CaptureToken.parse("c:17"))
        XCTAssertNil(CaptureToken.parse("c7:"))
        XCTAssertNil(CaptureToken.parse("x7:17"))
        XCTAssertNil(CaptureToken.parse("c7:-1"))
        XCTAssertNil(CaptureToken.parse("c7:17:2"))
        XCTAssertNil(CaptureToken.parse("num1Button"))
    }

    func testFormatRoundTrips() {
        let formatted = CaptureToken.format(captureId: "c12", index: 5)
        XCTAssertEqual(formatted, "c12:5")
        XCTAssertEqual(CaptureToken.parse(formatted), CaptureToken.Parsed(captureId: "c12", index: 5))
    }
}
