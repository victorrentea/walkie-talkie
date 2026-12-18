import XCTest
import CoreGraphics
@testable import WalkieTalkie

/// The left click that points at the last picture (2026-12-18) and the
/// A → B → A highlight that was dropped (same day).
final class PointClickTests: XCTestCase {
    // MARK: the tap's test

    func testABareShortClickPoints() {
        XCTAssertTrue(HotkeyTap.isPointClick(held: 0.12, flags: [], swallowedDuring: false, inCrop: false))
        // Caps Lock / fn are not shortcuts.
        XCTAssertTrue(HotkeyTap.isPointClick(held: 0.12, flags: [.maskAlphaShift], swallowedDuring: false, inCrop: false))
    }

    func testAShortcutAHoldAChordOrACropDoNot() {
        XCTAssertFalse(HotkeyTap.isPointClick(held: 0.1, flags: [.maskCommand], swallowedDuring: false, inCrop: false))
        XCTAssertFalse(HotkeyTap.isPointClick(held: 0.1, flags: [.maskShift], swallowedDuring: false, inCrop: false))
        XCTAssertFalse(HotkeyTap.isPointClick(held: HotkeyTap.pointClickMaxHold, flags: [],
                                              swallowedDuring: false, inCrop: false))
        // ⬅️ held + 🔼 (the bind chord) swallowed the side button while it was down.
        XCTAssertFalse(HotkeyTap.isPointClick(held: 0.5, flags: [], swallowedDuring: true, inCrop: false))
        XCTAssertFalse(HotkeyTap.isPointClick(held: 0.1, flags: [], swallowedDuring: false, inCrop: true))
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
