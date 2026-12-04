import XCTest
@testable import WalkieTalkie

/// The voice panel's small pure parts and the DJI Link button's remap (they sat in
/// `ChatGPTVoiceTests` until the ChatGPT app's shortcut was removed, 2026-12-04).
final class VoicePanelTests: XCTestCase {

    func testTheDjiRemapIsVolumeUpToF20() {
        XCTAssertTrue(DjiButton.mapping(on: true).contains("0xC000000E9"))
        XCTAssertTrue(DjiButton.mapping(on: true).contains("0x70000006F"))
        XCTAssertEqual(DjiButton.keyCode, 90)
    }

    /// `VoiceDialog.tail` — what the panel shows of a reply longer than its lines.
    func testThePanelShowsTheEndOfALongReplyFromAWordsStart() {
        XCTAssertEqual(VoiceDialog.tail("short", 20), "short")
        XCTAssertEqual(VoiceDialog.tail("one two three four five six", 12), "… five six")
    }
}
