import AppKit
import XCTest
@testable import WalkieTalkie

/// 2026-12-04: one wheel notch past Smoke drew the lightning film over a prompt
/// (relay.log 12-03 10:13:56). A destination that wears the dust takes no pick.
final class DustForcedTests: XCTestCase {
    func testEveryPromptAndTheQuestionWearTheDustWhateverIsPicked() {
        for dest in [HaloDestination.caret, .bound, .spawn, .quick] {
            XCTAssertTrue(HaloStyle.dustIsForced(for: dest, promptsWearDust: true, available: true), dest.rawValue)
        }
    }

    func testAPlainDictationKeepsItsOwnPick() {
        XCTAssertFalse(HaloStyle.dustIsForced(for: .wispr, promptsWearDust: true, available: true))
    }

    func testNoDustToForceWhenSwitchedOffOrNotBundled() {
        XCTAssertFalse(HaloStyle.dustIsForced(for: .bound, promptsWearDust: false, available: true))
        XCTAssertFalse(HaloStyle.dustIsForced(for: .bound, promptsWearDust: true, available: false))
    }

    func testTheMisheardFlashIsHisWording() {
        XCTAssertEqual(AppDelegate.misheardNotice, "🤷 Misheard? ⚠️")
        XCTAssertEqual(AppDelegate.misheardSeconds, 2)
        XCTAssertEqual(CostFloat.duration, 6, "4 s × 1.5 (2026-12-04)")
    }

    /// 2026-12-04: the stop's wave showed twice under Victor Mac' ⌥⇧ zoom — above its
    /// glass and in the film under it. Above the glass, zoom on ⇒ out of every capture.
    func testOnlyAWindowAboveTheZoomsGlassStaysOutOfItsFilm() {
        let max = Int(CGWindowLevelForKey(.maximumWindow))
        XCTAssertEqual(RoomShare.glassLevel, max + 3, "Victor Mac' ShareZoom.windowLevel")
        XCTAssertTrue(RoomShare.staysOut(level: CaptureFlash.flightLevel.rawValue, zoomOn: true), "the wave, the shot's flight")
        XCTAssertFalse(RoomShare.staysOut(level: CaptureFlash.flightLevel.rawValue, zoomOn: false), "no zoom: in the room's share")
        XCTAssertFalse(RoomShare.staysOut(level: max + 1, zoomOn: true), "the reply pop-up, the folder menu: filmed, magnified once")
        XCTAssertFalse(RoomShare.staysOut(level: NSWindow.Level.statusBar.rawValue, zoomOn: true), "the chip")
        XCTAssertFalse(RoomShare.staysOut(level: RoomShare.glassLevel, zoomOn: true))
    }
}
