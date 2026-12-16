import XCTest
@testable import WalkieTalkie

/// Where a caught highlight's flight leaves from (2026-12-16).
final class SelectionFlightTests: XCTestCase {
    // A 1000×800 primary and a second screen to its right.
    let screens = [NSRect(x: 0, y: 0, width: 1000, height: 800), NSRect(x: 1000, y: 0, width: 800, height: 600)]

    func testTheAppsOwnBoundsWinAndAreFlippedToCocoa() {
        let ax = CGRect(x: 100, y: 50, width: 200, height: 20)   // top-left origin
        let box = SelectionFlight.source(ax: ax, drag: CGRect(x: 500, y: 500, width: 50, height: 50),
                                         pointer: NSPoint(x: 900, y: 100), screens: screens, primaryHeight: 800)
        XCTAssertEqual(box, NSRect(x: 96, y: 800 - 70 - 4, width: 208, height: 28))
    }

    func testTheDragStandsInWhenTheAppSaysNothing() {
        let box = SelectionFlight.source(ax: nil, drag: CGRect(x: 1100, y: 300, width: 300, height: 40),
                                         pointer: .zero, screens: screens, primaryHeight: 800)
        XCTAssertEqual(box, NSRect(x: 1096, y: 800 - 340 - 4, width: 308, height: 48))
    }

    func testThePointerIsTheLastResort() {
        let box = SelectionFlight.source(ax: nil, drag: nil, pointer: NSPoint(x: 500, y: 400),
                                         screens: screens, primaryHeight: 800)
        XCTAssertEqual(box?.midX, 500)
        XCTAssertEqual(box?.midY, 400)
    }

    func testABoxPastTheScreenIsCutToIt() {
        // ⌘A on a long document: the bounds run far below the screen.
        let ax = CGRect(x: 10, y: 10, width: 900, height: 5000)
        let box = SelectionFlight.source(ax: ax, drag: nil, pointer: .zero, screens: screens, primaryHeight: 800)
        XCTAssertEqual(box?.minY, 0)
        XCTAssertEqual(box?.maxY, 794)   // 10 pt from the top, less the 4 pt pad
    }

    func testBoundsOffEveryScreenFallThrough() {
        let ax = CGRect(x: -5000, y: -5000, width: 100, height: 20)
        let box = SelectionFlight.source(ax: ax, drag: nil, pointer: NSPoint(x: 500, y: 400),
                                         screens: screens, primaryHeight: 800)
        XCTAssertEqual(box?.midX, 500)
    }
}
