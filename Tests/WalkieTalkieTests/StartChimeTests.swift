import XCTest
@testable import WalkieTalkie

/// 📻 One radio for every sentence (2026-12-05): the bound start, its mirror at the close,
/// the paper tear on a cancel.
final class StartChimeTests: XCTestCase {
    func testEverySentenceOpensWithTheRogerRadio() {
        XCTAssertEqual(StartChime.file(bound: false), "chat-voice-on.wav")
    }

    /// Already connected: no squelch, straight to the beeps.
    func testTheBoundTerminalOpensOnTheBeepsAlone() {
        XCTAssertEqual(StartChime.file(bound: true), "roger-beep.wav")
    }

    func testEveryCloseIsTheFallingRoger() {
        XCTAssertEqual(StartChime.file(bound: false, closing: true), "chat-voice-off.wav")
        XCTAssertEqual(StartChime.file(bound: true, closing: true), "chat-voice-off.wav")
    }

    func testACancelIsTheErrorBeep() {
        XCTAssertEqual(StartChime.file(bound: false, closing: true, cancelled: true), "cancel-error.wav")
        XCTAssertEqual(StartChime.file(bound: true, closing: true, cancelled: true), "cancel-error.wav")
    }
}
