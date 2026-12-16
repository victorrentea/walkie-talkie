import AppKit
import XCTest
@testable import WalkieTalkie

/// The keys pressed while the screen is filmed (2026-12-10): named, timed on the
/// frames' clock, and taken from the tap's own `handle` — no tap installed, no
/// key posted.
final class FilmKeysTests: XCTestCase {
    private let space: CGKeyCode = 0x31

    private func key(_ code: CGKeyCode, _ flags: CGEventFlags = [], repeated: Bool = false) -> CGEvent {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)!
        e.flags = flags
        if repeated { e.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
        return e
    }

    func testAChordIsNamedByItsKeyCap() {
        XCTAssertEqual(FilmKeys.press(code: space, flags: .maskControl, characters: " ")?.label, "⌃Space")
        XCTAssertEqual(FilmKeys.press(code: 0x23, flags: [.maskCommand, .maskShift], characters: "P")?.label, "⇧⌘P")
        // ⌃C produces U+0003: the cap names it.
        XCTAssertEqual(FilmKeys.press(code: 0x08, flags: .maskControl, characters: "\u{3}")?.label, "⌃C")
        XCTAssertEqual(FilmKeys.press(code: 0x24, flags: [], characters: "\r")?.label, "Return")
        XCTAssertEqual(FilmKeys.press(code: 0x35, flags: [], characters: "\u{1B}")?.label, "Esc")
    }

    func testASideButtonsChordIsNotAKey() {
        let gesture: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand]
        XCTAssertNil(FilmKeys.press(code: 0x76, flags: gesture, characters: ""), "🔽 ↑, ⌃⌥⌘F4")
        XCTAssertNotNil(FilmKeys.press(code: 0x76, flags: [], characters: ""), "a bare F4 is a key")
    }

    func testTypingIsGatheredIntoWords() {
        let typed = "ls -l".enumerated().map {
            FilmKeys.Press(at: 2.0 + Double($0.offset) * 0.1, label: String($0.element), text: true)
        }
        let all = [FilmKeys.Press(at: 0.5, label: "⌃Space")] + typed
            + [FilmKeys.Press(at: 2.6, label: "Return"), FilmKeys.Press(at: 5, label: "x", text: true)]
        let out = FilmKeys.gathered(all)
        XCTAssertEqual(out.map(FilmKeys.say), ["⌃Space", "typed \"ls -l\"", "Return", "typed \"x\""])
        XCTAssertEqual(out[1].at, 2.0, "at its first character")
        XCTAssertEqual(FilmKeys.line(out), "0:00.5 ⌃Space · 0:02.0 typed \"ls -l\" · 0:02.6 Return · 0:05.0 typed \"x\"")
    }

    func testALongListIsCutAndSaysSo() {
        let many = (0..<45).map { FilmKeys.Press(at: Double($0), label: "⌃Space") }
        XCTAssertTrue(FilmKeys.line(many).hasSuffix("· +5 more in keys.txt"))
        XCTAssertEqual(FilmKeys.file(many).split(separator: "\n").count, 46)
    }

    func testAKeyGoesUnderTheCellItLedTo() {
        let keys = [FilmKeys.Press(at: 0.3, label: "⌃Space"), FilmKeys.Press(at: 0.35, label: "⌃Space"),
                    FilmKeys.Press(at: 0.9, label: "⌘S"), FilmKeys.Press(at: 9, label: "Esc")]
        let cells = FilmKeys.perCell(keys, cellTimes: [0, 0.4, 0.8, 1.2])
        XCTAssertEqual(cells.map { $0.map(\.label) }, [[], ["⌃Space", "⌃Space"], [], ["⌘S", "Esc"]])
        XCTAssertEqual(FilmKeys.cellLabel(cells[1]), "keys: ⌃Space ×2")
    }

    func testTheSubtitlesAreOnTheVideosClock() {
        let srt = FilmKeys.srt([FilmKeys.Press(at: 1.0, label: "⌃Space"), FilmKeys.Press(at: 1.6, label: "⌃Space")],
                               offset: 0.4)
        XCTAssertEqual(srt, "1\n00:00:00,600 --> 00:00:01,200\n⌃Space\n\n2\n00:00:01,200 --> 00:00:02,700\n⌃Space\n\n")
    }

    /// The tap hands every key-down over while a film runs — ⌃Space, which
    /// nothing in this app takes, passes on to the front app all the same —
    /// and nothing before or after it.
    func testTheTapNotesKeysOnlyWhileAFilmRuns() {
        let tap = HotkeyTap()
        XCTAssertFalse(tap.takesForTesting(.keyDown, key(space, .maskControl)), "before: passed, not noted")
        let keys = FilmKeys.begin()
        let zero = CACurrentMediaTime()
        XCTAssertFalse(tap.takesForTesting(.keyDown, key(space, .maskControl)), "⌃Space still reaches the app")
        XCTAssertFalse(tap.takesForTesting(.keyDown, key(space, .maskControl, repeated: true)))
        XCTAssertFalse(tap.takesForTesting(.keyDown, key(space, .maskControl)))
        // 🔽 ↑'s chord, whatever the tap does with it, is not a key he pressed.
        _ = tap.takesForTesting(.keyDown, key(0x76, [.maskControl, .maskAlternate, .maskCommand]))
        FilmKeys.end(keys)
        XCTAssertFalse(tap.takesForTesting(.keyDown, key(space, .maskControl)), "after: not noted")
        let out = keys.presses(zero: zero, duration: 30)
        XCTAssertEqual(out.map(FilmKeys.say), ["⌃Space (held)", "⌃Space"])
        XCTAssertFalse(FilmKeys.recording)
    }

    /// The row an agent reads, in both envelopes.
    func testTheEnvelopeRows() {
        let keys = [FilmKeys.Press(at: 1.2, label: "⌃Space"), FilmKeys.Press(at: 1.9, label: "⌃Space")]
        XCTAssertEqual(AppDelegate.filmKeysRow(keys, film: 1),
                       "[🎦1 keys I pressed, at m:ss.t of the recording: 0:01.2 ⌃Space · 0:01.9 ⌃Space]")
        XCTAssertTrue(AppDelegate.filmKeysNote(keys).hasSuffix("0:01.2 ⌃Space · 0:01.9 ⌃Space]"))
    }

    // MARK: - Clicks (2026-12-16)

    func testTheTapNotesClicksAndLetsThemThrough() {
        let tap = HotkeyTap()
        let main = CGDisplayBounds(CGMainDisplayID())
        let p = CGPoint(x: main.midX, y: main.midY)
        func mouse(_ t: CGEventType, _ b: CGMouseButton) -> CGEvent {
            CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: b)!
        }
        let keys = FilmKeys.begin()
        let zero = CACurrentMediaTime()
        XCTAssertFalse(tap.takesForTesting(.leftMouseDown, mouse(.leftMouseDown, .left)), "the click reaches the app")
        XCTAssertFalse(tap.takesForTesting(.leftMouseUp, mouse(.leftMouseUp, .left)))
        XCTAssertFalse(tap.takesForTesting(.rightMouseDown, mouse(.rightMouseDown, .right)))
        XCTAssertFalse(tap.takesForTesting(.rightMouseUp, mouse(.rightMouseUp, .right)))
        FilmKeys.end(keys)
        _ = tap.takesForTesting(.leftMouseDown, mouse(.leftMouseDown, .left))
        _ = tap.takesForTesting(.leftMouseUp, mouse(.leftMouseUp, .left))
        let out = keys.presses(zero: zero, duration: 30)
        XCTAssertEqual(out.map(\.kind), ["left click", "right click"], "after the film: not noted")
        XCTAssertNotNil(out[0].point)
    }

    func testAClickIsPlacedInTheFramesPixels() {
        // A Retina display at (-1728, 0) points, scale 2: the frame is its pixels.
        let d = CGRect(x: -1728, y: 0, width: 1728, height: 1117)
        XCTAssertEqual(FilmKeys.framePixel(CGPoint(x: -1628, y: 50), display: d, scale: 2, crop: nil),
                       CGPoint(x: 200, y: 100))
        // An area film: the box's own pixels, nil outside it.
        let box = CGRect(x: 100, y: 40, width: 300, height: 200)
        XCTAssertEqual(FilmKeys.framePixel(CGPoint(x: -1528, y: 90), display: d, scale: 2, crop: box),
                       CGPoint(x: 200, y: 100))
        XCTAssertNil(FilmKeys.framePixel(CGPoint(x: -1700, y: 90), display: d, scale: 2, crop: box))
    }

    func testClicksAreRecordedFoldedAndDragged() {
        let main = CGDisplayBounds(CGMainDisplayID())
        let p = CGPoint(x: main.midX, y: main.midY)
        let keys = FilmKeys.begin()
        defer { FilmKeys.end(keys) }
        FilmKeys.noteMouse(button: .left, down: true, location: p, flags: [], clicks: 1, now: 10.0)
        FilmKeys.noteMouse(button: .left, down: false, location: p, flags: [], clicks: 1, now: 10.05)
        FilmKeys.noteMouse(button: .left, down: true, location: p, flags: [], clicks: 2, now: 10.2)
        FilmKeys.noteMouse(button: .left, down: false, location: p, flags: [], clicks: 2, now: 10.25)
        FilmKeys.noteMouse(button: .right, down: true, location: p, flags: .maskCommand, clicks: 1, now: 11.0)
        FilmKeys.noteMouse(button: .left, down: true, location: p, flags: [], clicks: 1, now: 12.0)
        FilmKeys.noteMouse(button: .left, down: false, location: CGPoint(x: p.x + 40, y: p.y),
                           flags: [], clicks: 1, now: 12.4)
        // The trackpad's chord is a gesture, not a click.
        FilmKeys.noteMouse(button: .left, down: true, location: p,
                           flags: [.maskControl, .maskAlternate, .maskCommand], clicks: 1, now: 12.6)
        let out = keys.presses(zero: 9.0, duration: 5)
        XCTAssertEqual(out.map(\.kind), ["double-click", "⌘ right click", "left drag"])
        XCTAssertTrue(out.allSatisfy(\.click))
        XCTAssertTrue(out[0].label.hasPrefix("double-click at "), out[0].label)
        XCTAssertTrue(out[2].label.hasPrefix("left drag "), out[2].label)
        XCTAssertTrue(out[2].label.contains("→"), out[2].label)
        XCTAssertEqual(out[0].at, 1.0, accuracy: 0.001, "at the first press")
        XCTAssertEqual(FilmKeys.cellLabel(out), "clicks: double-click · ⌘ right click · left drag")
        XCTAssertTrue(FilmKeys.file(out).contains("pixels of the frame-NNNN.jpg"))
    }

    func testAClickOutsideTheFilmedAreaSaysSo() {
        XCTAssertEqual(FilmKeys.clickLabel(kind: "left click", from: nil, to: nil, outside: true),
                       "left click outside the filmed area")
        XCTAssertEqual(FilmKeys.clickLabel(kind: "left click", from: CGPoint(x: 3, y: 4), to: nil, outside: false),
                       "left click at 3,4")
    }

    func testKeysAndClicksShareTheCellsStrip() {
        let mixed = [FilmKeys.Press(at: 0.1, label: "⌃Space"),
                     FilmKeys.Press(at: 0.2, label: "left click at 1,2", click: true,
                                    point: CGPoint(x: 1, y: 2), kind: "left click")]
        XCTAssertEqual(FilmKeys.cellLabel(mixed), "⌃Space · left click")
        XCTAssertEqual(FilmKeys.line(mixed), "0:00.1 ⌃Space · 0:00.2 left click at 1,2")
    }
}
