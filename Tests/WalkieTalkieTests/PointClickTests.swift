import XCTest
import CoreGraphics
@testable import WalkieTalkie

/// The wheel click that points at the last picture (2026-12-18) and the
/// A → B → A highlight that was dropped (same day).
final class PointClickTests: XCTestCase {
    // MARK: the tap: a wheel click while a prompt records

    private func wheel(_ type: CGEventType, _ x: CGFloat, _ y: CGFloat) -> CGEvent {
        let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: x, y: y),
                        mouseButton: .center)!
        e.setIntegerValueField(.mouseEventButtonNumber, value: 2)
        e.flags = []
        return e
    }

    /// Logi mode, a prompt open: the held wheel press that stays a click is the
    /// pointer — both halves taken, nothing replayed, handed over where it was
    /// pressed. No event is posted (a replay would be).
    func testAWheelClickInAPromptIsThePointer() {
        let tap = HotkeyTap()
        tap.dictating = true
        let got = expectation(description: "pointed")
        var at: CGPoint?
        tap.onPointClick = { point, _ in at = point; got.fulfill() }
        XCTAssertTrue(tap.takesForTesting(.otherMouseDown, wheel(.otherMouseDown, 300, 200)))
        XCTAssertTrue(tap.takesForTesting(.otherMouseDragged, wheel(.otherMouseDragged, 304, 203)), "under the drag threshold")
        XCTAssertTrue(tap.takesForTesting(.otherMouseUp, wheel(.otherMouseUp, 304, 203)))
        wait(for: [got], timeout: 2)
        XCTAssertEqual(at, CGPoint(x: 300, y: 200), "where it was pressed")
    }

    /// A left click is not a pointer any more: it passes, and nothing is filed.
    func testALeftClickIsNeverThePointer() {
        let tap = HotkeyTap()
        tap.dictating = true
        var pointed = false
        tap.onPointClick = { _, _ in pointed = true }
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: 50, y: 50),
                            mouseButton: .left)!
            XCTAssertFalse(tap.takesForTesting(type, e))
        }
        let settled = expectation(description: "queues drained")
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { settled.fulfill() }
        wait(for: [settled], timeout: 2)
        XCTAssertFalse(pointed)
    }

    // MARK: into the frame's pixels

    /// 1728×1117 pt @2x, the main display: bottom-left origin in, top-left out.
    private let retina = ScreenCapture.Coverage(rect: CGRect(x: 0, y: 0, width: 1728, height: 1117),
                                                pixels: CGSize(width: 3456, height: 2234))
    /// A 1920×1080 @1x display to its right.
    private let side = ScreenCapture.Coverage(rect: CGRect(x: 1728, y: 0, width: 1920, height: 1080),
                                              pixels: CGSize(width: 1920, height: 1080))

    func testAPointLandsInTheFramesOwnPixelsTopLeft() {
        XCTAssertEqual(retina.pixel(of: NSPoint(x: 100, y: 1117 - 50)), CGPoint(x: 200, y: 100))
        XCTAssertEqual(side.pixel(of: NSPoint(x: 1728 + 10, y: 1080 - 20)), CGPoint(x: 10, y: 20))
        // The far corner stays inside the picture.
        XCTAssertEqual(retina.pixel(of: NSPoint(x: 1727.9, y: 0.1)), CGPoint(x: 3455, y: 2233))
        XCTAssertNil(retina.pixel(of: NSPoint(x: 1728, y: 0)), "x = maxX is the next screen")
        XCTAssertNil(retina.pixel(of: NSPoint(x: 1800, y: 10)))
    }

    func testTheNewestPictureOfThatScreenIsTheOne() {
        let frames: [Int: ScreenCapture.Coverage] = [0: retina, 1: side, 2: retina]
        let onRetina = AppDelegate.pointedFrame(NSPoint(x: 100, y: 1067), in: frames)
        XCTAssertEqual(onRetina?.number, 2)
        XCTAssertEqual(onRetina?.pixel, CGPoint(x: 200, y: 100))
        XCTAssertEqual(AppDelegate.pointedFrame(NSPoint(x: 1800, y: 500), in: frames)?.number, 1)
        // No picture of a third screen: nothing to point into.
        XCTAssertNil(AppDelegate.pointedFrame(NSPoint(x: -500, y: 500), in: frames))
    }

    // MARK: A → B → A

    func testASelectionComesBackAfterAnother() {
        let b: [AppDelegate.SelectionRecord] = [(at: 2, text: "B", source: "Chrome", marker: 2)]
        XCTAssertTrue(AppDelegate.isNovelHighlight("A", frozen: "A", extras: b))
        XCTAssertFalse(AppDelegate.isNovelHighlight("B", frozen: "A", extras: b))
        XCTAssertFalse(AppDelegate.isNovelHighlight("A", frozen: "A", extras: []))
    }

    func testTypedCopiedAndClickedRowsAreNotTheLastHighlight() {
        let rows: [AppDelegate.SelectionRecord] = [
            (at: 1, text: "B", source: "Chrome", marker: 1),
            (at: 2, text: "A", source: AppDelegate.typedSource, marker: 2),
            (at: 3, text: "📸0👆10,10", source: AppDelegate.clickSource, marker: 3),
        ]
        XCTAssertFalse(AppDelegate.isNovelHighlight("B", frozen: "A", extras: rows))
        XCTAssertTrue(AppDelegate.isNovelHighlight("A", frozen: "A", extras: rows))
    }
}
