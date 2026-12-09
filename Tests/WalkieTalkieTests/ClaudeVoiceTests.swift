import XCTest
@testable import WalkieTalkie

/// 2026-12-09 — "Hey Claude" opens Claude Desktop's voice mode (`ClaudeVoice`): the
/// pure halves only — which button, which page, and the call read off the microphone.
final class ClaudeVoiceTests: XCTestCase {

    // MARK: - The button

    func testTheVoiceButtonIsFoundByItsLabelInAnyOfTheThreeAttributes() {
        XCTAssertTrue(ClaudeVoice.isStartButton(labels: ["Use voice mode"]))
        XCTAssertTrue(ClaudeVoice.isStartButton(labels: ["", "use  Voice mode "]))
        XCTAssertTrue(ClaudeVoice.isStartButton(labels: ["Send", "Use voice mode"]))
    }

    func testOtherVoiceLabelsAreNotTheStartButton() {
        XCTAssertFalse(ClaudeVoice.isStartButton(labels: ["Voice reply"]))
        XCTAssertFalse(ClaudeVoice.isStartButton(labels: ["Read aloud"]))
        XCTAssertFalse(ClaudeVoice.isStartButton(labels: ["Dictate", "Use voice mode settings"]))
        XCTAssertFalse(ClaudeVoice.isStartButton(labels: []))
    }

    func testTheEndButtonIsNeverTheStartButton() {
        for l in ClaudeVoice.endLabels {
            XCTAssertFalse(ClaudeVoice.isStartButton(labels: [l]), l)
            XCTAssertTrue(ClaudeVoice.isEndButton(labels: [l.uppercased()]), l)
        }
        XCTAssertFalse(ClaudeVoice.isEndButton(labels: ["Use voice mode"]))
    }

    func testOnlyTheNewChatsButtonIsPressed() {
        XCTAssertTrue(ClaudeVoice.pageIsNewChat(url: "https://claude.ai/new"))
        XCTAssertTrue(ClaudeVoice.pageIsNewChat(url: "https://claude.ai/new?surface=chat"))
        XCTAssertTrue(ClaudeVoice.pageIsNewChat(url: nil), "a page with no readable URL is taken on trust")
        XCTAssertFalse(ClaudeVoice.pageIsNewChat(url: "https://claude.ai/chat/8f0e1234"))
        XCTAssertFalse(ClaudeVoice.pageIsNewChat(url: "https://claude.ai/epitaxy/session_01Gy"))
        XCTAssertFalse(ClaudeVoice.pageIsNewChat(url: "https://claude.ai/newsletter"))
    }

    // MARK: - The call, on a fake clock

    func testTheCallStartsWhenItsMicrophoneOpens() {
        var w = ClaudeVoice.CallWatch(startedAt: 100)
        XCTAssertNil(w.tick(now: 100.25, mic: false, appRunning: true))
        XCTAssertEqual(w.tick(now: 101.5, mic: true, appRunning: true), .micOpened(after: 1.5))
        XCTAssertTrue(w.onCall)
        XCTAssertNil(w.tick(now: 102, mic: true, appRunning: true))
    }

    func testAMicrophoneThatNeverOpensEndsTheWatch() {
        var w = ClaudeVoice.CallWatch(startedAt: 0, openWithin: 15)
        XCTAssertNil(w.tick(now: 14.9, mic: false, appRunning: true))
        guard case .ended(let why)? = w.tick(now: 15, mic: false, appRunning: true) else { return XCTFail() }
        XCTAssertTrue(why.contains("did not open"))
        XCTAssertNil(w.tick(now: 16, mic: true, appRunning: true), "over is over")
    }

    func testTheCallEndsAfterTwoSecondsOfNoInput() {
        var w = ClaudeVoice.CallWatch(startedAt: 0, quietEnds: 2)
        _ = w.tick(now: 1, mic: true, appRunning: true)
        XCTAssertNil(w.tick(now: 10, mic: false, appRunning: true))
        XCTAssertNil(w.tick(now: 11.9, mic: false, appRunning: true))
        guard case .ended(let why)? = w.tick(now: 12, mic: false, appRunning: true) else { return XCTFail() }
        XCTAssertTrue(why.contains("off"))
        XCTAssertFalse(w.onCall)
    }

    func testABlipUnderTwoSecondsDoesNotEndIt() {
        var w = ClaudeVoice.CallWatch(startedAt: 0, quietEnds: 2)
        _ = w.tick(now: 1, mic: true, appRunning: true)
        XCTAssertNil(w.tick(now: 5, mic: false, appRunning: true))
        XCTAssertNil(w.tick(now: 6.5, mic: true, appRunning: true))
        XCTAssertNil(w.tick(now: 7, mic: false, appRunning: true))
        XCTAssertNil(w.tick(now: 8.9, mic: false, appRunning: true), "the quiet restarts after the blip")
        XCTAssertNotNil(w.tick(now: 9, mic: false, appRunning: true))
    }

    func testClaudeDesktopQuittingEndsItAtOnce() {
        var w = ClaudeVoice.CallWatch(startedAt: 0)
        _ = w.tick(now: 1, mic: true, appRunning: true)
        XCTAssertEqual(w.tick(now: 1.25, mic: false, appRunning: false), .ended("Claude Desktop quit"))
        var early = ClaudeVoice.CallWatch(startedAt: 0)
        XCTAssertEqual(early.tick(now: 0.25, mic: false, appRunning: false), .ended("Claude Desktop quit"))
    }
}
