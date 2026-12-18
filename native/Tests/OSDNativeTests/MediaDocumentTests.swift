import XCTest
@testable import OSDNativeSupport

final class MediaDocumentTests: XCTestCase {
    func testMoviesAndSoundsAreMedia() {
        for name in ["red-frame.mp4", "clip.MOV", "a.m4v", "talk.mp3", "song.m4a", "voice.wav"] {
            XCTAssertTrue(MediaDocument.isAudiovisual(URL(fileURLWithPath: "/tmp/\(name)")), name)
        }
    }

    func testOtherDocumentsAreNot() {
        for name in ["sales.pdf", "letter.pages", "photo.png", "notes.txt", "Untitled"] {
            XCTAssertFalse(MediaDocument.isAudiovisual(URL(fileURLWithPath: "/tmp/\(name)")), name)
        }
        XCTAssertFalse(MediaDocument.isAudiovisual(nil))
    }

    func testTheNoteNamesTheWindowAndTheScreenshot() {
        let n = MediaDocument.note(title: "red-frame.mp4")
        XCTAssertTrue(n.hasPrefix("standard window red-frame.mp4"))
        XCTAssertTrue(n.contains("screenshot"))
    }
}
