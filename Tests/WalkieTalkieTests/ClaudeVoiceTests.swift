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

    // MARK: - 2026-12-14: the DJI Link button pauses the call

    func testTheMicrophoneSwitchSaysWhichWayItGoes() {
        XCTAssertEqual(ClaudeVoice.micButton(labels: ["Turn off microphone"]), .mutes)
        XCTAssertEqual(ClaudeVoice.micButton(labels: ["", "turn ON  microphone"]), .unmutes)
        XCTAssertEqual(ClaudeVoice.micButton(labels: ["Unmute"]), .unmutes)
        XCTAssertNil(ClaudeVoice.micButton(labels: ["Stop"]))
        XCTAssertNil(ClaudeVoice.micButton(labels: ["Use voice mode"]))
        XCTAssertTrue(ClaudeVoice.muteLabels.isDisjoint(with: ClaudeVoice.unmuteLabels))
        XCTAssertTrue(ClaudeVoice.muteLabels.isDisjoint(with: ClaudeVoice.endLabels))
    }

    func testAMutedMicrophoneDoesNotEndTheCall() {
        var w = ClaudeVoice.CallWatch(startedAt: 0, quietEnds: 2)
        _ = w.tick(now: 1, mic: true, appRunning: true)
        for t in stride(from: 2.0, through: 120, by: 0.25) {
            XCTAssertNil(w.tick(now: t, mic: false, appRunning: true, muted: true), "\(t)")
        }
        XCTAssertTrue(w.onCall)
    }

    func testUnmutedTheMicrophoneHasAGraceToComeBack() {
        var w = ClaudeVoice.CallWatch(startedAt: 0, quietEnds: 2)
        _ = w.tick(now: 1, mic: true, appRunning: true)
        XCTAssertNil(w.tick(now: 10, mic: false, appRunning: true, muted: true))
        XCTAssertNil(w.tick(now: 20, mic: false, appRunning: true))
        XCTAssertNil(w.tick(now: 24.9, mic: false, appRunning: true), "grace + quietEnds not yet out")
        XCTAssertNil(w.tick(now: 25.5, mic: true, appRunning: true), "it came back")
        XCTAssertNil(w.tick(now: 26, mic: false, appRunning: true))
        XCTAssertNotNil(w.tick(now: 28, mic: false, appRunning: true), "the ordinary quiet again")
    }

    func testVoiceModeClosedWhilePausedEndsTheCall() {
        var w = ClaudeVoice.CallWatch(startedAt: 0)
        _ = w.tick(now: 1, mic: true, appRunning: true)
        XCTAssertNil(w.tick(now: 5, mic: false, appRunning: true, muted: true))
        guard case .ended(let why)? = w.tick(now: 9, mic: false, appRunning: true, muted: true, voiceGone: true)
        else { return XCTFail() }
        XCTAssertTrue(why.contains("closed"))
        XCTAssertEqual(ClaudeVoice.CallWatch(startedAt: 0).onCall, false)
    }

    func testClaudeDesktopQuittingEndsItAtOnce() {
        var w = ClaudeVoice.CallWatch(startedAt: 0)
        _ = w.tick(now: 1, mic: true, appRunning: true)
        XCTAssertEqual(w.tick(now: 1.25, mic: false, appRunning: false), .ended("Claude Desktop quit"))
        var early = ClaudeVoice.CallWatch(startedAt: 0)
        XCTAssertEqual(early.tick(now: 0.25, mic: false, appRunning: false), .ended("Claude Desktop quit"))
    }
}

/// 2026-12-10 — maximized on the Retina, not full screen: AppKit's rectangle in AX's coordinates.
final class ClaudeVoiceFrameTests: XCTestCase {
    func testTheVisibleFrameIsFlippedAgainstThePrimaryScreen() {
        // A 1728×1117 Retina as primary, a 25 pt menu bar, no Dock.
        let f = ClaudeVoice.axFrame(of: CGRect(x: 0, y: 0, width: 1728, height: 1092), primaryHeight: 1117)
        XCTAssertEqual(f, CGRect(x: 0, y: 25, width: 1728, height: 1092))
    }

    func testARetinaBelowAnExternalPrimaryGetsANegativeOrLargeY() {
        // External 2560×1440 primary; the Retina under it (AppKit y = -1117).
        let f = ClaudeVoice.axFrame(of: CGRect(x: 400, y: -1117, width: 1728, height: 1117), primaryHeight: 1440)
        XCTAssertEqual(f, CGRect(x: 400, y: 1440, width: 1728, height: 1117))
    }
}

/// 2026-12-10 — the highlight at the start goes into the chat, quoted, with its window.
final class ClaudeVoiceSelectionTests: XCTestCase {
    func testTheSelectionIsQuotedLineByLineUnderItsWindow() {
        XCTAssertEqual(ClaudeVoice.selectionBlock("a\n\nb", in: "Code — notes.txt"),
                       "Text I had selected in 'Code — notes.txt':\n> a\n> \n> b\n")
        XCTAssertEqual(ClaudeVoice.selectionBlock("x", in: nil), "Text I had selected:\n> x\n")
    }
}

/// The DJI Link press arrives as the receiver's own mute (2026-12-15).
final class ClaudeVoiceHardwareMuteTests: XCTestCase {
    func testAMuteEdgeTurnsClaudesMicrophoneOffAndAnUnmuteOn() {
        XCTAssertEqual(ClaudeVoice.followHardwareMute(was: false, now: true, claudeMuted: false), true)
        XCTAssertEqual(ClaudeVoice.followHardwareMute(was: true, now: false, claudeMuted: true), false)
    }
    func testNoEdgeNoUnknownAndNoFightWithAHandClick() {
        XCTAssertNil(ClaudeVoice.followHardwareMute(was: true, now: true, claudeMuted: false))
        XCTAssertNil(ClaudeVoice.followHardwareMute(was: nil, now: true, claudeMuted: false))
        XCTAssertNil(ClaudeVoice.followHardwareMute(was: false, now: nil, claudeMuted: false))
        XCTAssertNil(ClaudeVoice.followHardwareMute(was: false, now: true, claudeMuted: true))
    }
}
