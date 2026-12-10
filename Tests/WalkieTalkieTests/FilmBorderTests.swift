import AppKit
import XCTest
@testable import WalkieTalkie

final class FilmBorderTests: XCTestCase {
    /// `FILM_BORDER_PNG=<dir> swift test --filter FilmBorderTests` — the recording
    /// badge in the top-right corner, dot lit, over a light and a dark page.
    func testRenderForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["FILM_BORDER_PNG"] else { return }
        let size = CGSize(width: 1728, height: 1117), scale: CGFloat = 2
        let view = FilmBorder.content(size: size, menuBar: 33, scale: scale)
        for (name, grey) in [("light", 0.95), ("dark", 0.12)] {
            let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
            ctx.setFillColor(NSColor(white: grey, alpha: 1).cgColor)
            ctx.fill(CGRect(origin: .zero, size: CGSize(width: size.width * scale, height: size.height * scale)))
            ctx.scaleBy(x: scale, y: scale)
            view.layer!.render(in: ctx)
            // The whole display: one badge, top-right (2026-12-10).
            try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: dir).appendingPathComponent("film-badge-\(name).png"))
        }
    }

    /// The last five seconds before the 30 s ceiling are counted on the badge
    /// (2026-12-10), in place of `REC` and exactly as wide, so nothing moves.
    func testTheLastSecondsAreCountedDown() {
        XCTAssertNil(ScreenFilm.secondsLeft(elapsed: 0))
        XCTAssertNil(ScreenFilm.secondsLeft(elapsed: 24.9))
        XCTAssertEqual(ScreenFilm.secondsLeft(elapsed: 25.0), 5)
        XCTAssertEqual(ScreenFilm.secondsLeft(elapsed: 25.1), 5)
        XCTAssertEqual(ScreenFilm.secondsLeft(elapsed: 26.0), 4)
        XCTAssertEqual(ScreenFilm.secondsLeft(elapsed: 29.9), 1)
        XCTAssertNil(ScreenFilm.secondsLeft(elapsed: 30))
        XCTAssertEqual(FilmBorder.countdownString(5), " 5s")
        for k in [1, FilmBorder.areaBadgeScale] {
            XCTAssertEqual(FilmBorder.recText(k: k, FilmBorder.countdownString(3)).size().width,
                           FilmBorder.recText(k: k).size().width, accuracy: 0.5)
        }
    }

    /// `FILM_BORDER_PNG=<dir>` — the half-size badge at 3 s left, on dark and light.
    func testRenderCountdownForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["FILM_BORDER_PNG"] else { return }
        let scale: CGFloat = 2, k = FilmBorder.areaBadgeScale
        let size = FilmBorder.badgeSize(k: k)
        let pad: CGFloat = 20
        for (name, grey) in [("light", 0.95), ("dark", 0.12)] {
            let w = Int((size.width + 2 * pad) * scale), h = Int((size.height + 2 * pad) * scale)
            let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
            ctx.setFillColor(NSColor(white: grey, alpha: 1).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.scaleBy(x: scale, y: scale)
            ctx.translateBy(x: pad, y: pad)
            FilmBorder.badgeLayer(scale: scale, k: k, left: 3).render(in: ctx)
            try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: dir).appendingPathComponent("film-countdown-\(name).png"))
        }
    }

    func testTheWholeDisplayHasOneBadgeTopRight() {
        let size = CGSize(width: 1728, height: 1117)
        let origins = FilmBorder.badgeOrigins(size: size, menuBar: 33)
        XCTAssertEqual(origins.count, 1)
        XCTAssertGreaterThan(origins[0].x, size.width / 2)
        XCTAssertGreaterThan(origins[0].y, size.height / 2, "bottom-left origin: the top half")
    }

    /// One badge for an area, whole on the screen wherever the box is (2026-12-10).
    func testAnAreaHasOneBadgeOnTheScreen() {
        let screen = NSRect(x: 0, y: 0, width: 1728, height: 1084)
        let b = FilmBorder.badgeSize(k: FilmBorder.areaBadgeScale)
        let boxes = [NSRect(x: 500, y: 400, width: 600, height: 300),     // middle: above it
                     NSRect(x: 1500, y: 900, width: 228, height: 184),    // top-right corner
                     NSRect(x: 0, y: 900, width: 80, height: 184),        // top-left, narrower than the badge
                     NSRect(x: 0, y: 0, width: 1728, height: 1084)]       // the whole screen
        for box in boxes {
            let f = FilmBorder.areaBadgeFrame(area: box, badge: b, screen: screen)
            XCTAssertTrue(screen.contains(f), "\(box) → \(f) falls off the screen")
        }
        let middle = FilmBorder.areaBadgeFrame(area: boxes[0], badge: b, screen: screen)
        XCTAssertGreaterThan(middle.minY, boxes[0].maxY, "above the box when there is room")
        let corner = FilmBorder.areaBadgeFrame(area: boxes[1], badge: b, screen: screen)
        XCTAssertLessThan(corner.maxY, boxes[1].minY, "below the box when the top has no room")
    }

    /// The ring and the half-size badge round a wheel-dragged area (2026-11-21).
    func testRenderAreaForReview() throws {
        let screen = NSRect(x: 0, y: 0, width: 1728, height: 1117)
        let area = NSRect(x: 500, y: 400, width: 600, height: 300)
        guard let dir = ProcessInfo.processInfo.environment["FILM_BORDER_PNG"] else { return }
        let scale: CGFloat = 2
        let view = FilmBorder.areaContent(area: area, screen: screen, scale: scale)
        let ctx = CGContext(data: nil, width: Int(screen.width * scale), height: Int(screen.height * scale),
                            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
        ctx.setFillColor(NSColor(white: 0.95, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: screen.width * scale, height: screen.height * scale))
        ctx.scaleBy(x: scale, y: scale)
        view.layer!.render(in: ctx)
        try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("film-area.png"))
    }

    /// A discrete keyframe animation with as many key times as values is ignored
    /// by Core Animation — the badge and border never blinked until 2026-10-16.
    func testBlinkHasOneMoreKeyTimeThanValues() throws {
        let a = try XCTUnwrap(FilmBorder.blink(values: [1.0, 0.0], duration: 2) as? CAKeyframeAnimation)
        XCTAssertEqual(a.keyTimes?.count, (a.values?.count ?? 0) + 1)
        XCTAssertEqual(a.keyTimes?.last, 1)
    }
}
