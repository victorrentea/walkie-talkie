import XCTest
import AppKit
@testable import WalkieTalkie

/// The reply pop-up's burst to the right (2026-10-09): whole at the start,
/// gone at the end, and every piece moves right.
final class ReplyBurstTests: XCTestCase {

    private func popUp(_ size: CGSize, scale: CGFloat = 2) -> CGImage {
        let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
        ctx.scaleBy(x: scale, y: scale)
        ctx.setFillColor(NSColor(white: 0.1, alpha: 0.95).cgColor)
        ctx.addPath(CGPath(roundedRect: CGRect(origin: .zero, size: size), cornerWidth: 10, cornerHeight: 10, transform: nil))
        ctx.fillPath()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        ("walkie-talkie — Haiku vs Opus" as NSString).draw(at: NSPoint(x: 44, y: size.height - 34),
            withAttributes: [.font: NSFont.systemFont(ofSize: 15, weight: .semibold), .foregroundColor: NSColor(white: 1, alpha: 0.6)])
        ("Yes, it works on your subscription: one Claude Code kept running answers in about 0.7 s." as NSString)
            .draw(in: NSRect(x: 12, y: 12, width: size.width - 30, height: size.height - 50),
                  withAttributes: [.font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.white])
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()!
    }

    func testWholeAtTheStartGoneAtTheEnd() {
        let b = ReplyBurst(image: popUp(CGSize(width: 380, height: 110)), scale: 2, panel: CGSize(width: 380, height: 110))
        b.apply(0)
        let tiles = b.host.sublayers ?? []
        XCTAssertFalse(tiles.isEmpty)
        XCTAssertTrue(tiles.allSatisfy { $0.opacity == 1 && CATransform3DIsIdentity($0.transform) })
        b.apply(1)
        XCTAssertTrue(tiles.allSatisfy { $0.opacity == 0 }, "every piece has faded out")
        XCTAssertTrue(tiles.allSatisfy { $0.transform.m41 > 20 }, "every grain drifted right")
    }

    /// **A zoomed pop-up stays about 6000 grains** (2026-11-25): a usual one keeps
    /// its 8 pt grains, a whole-screen one gets coarser grains, not 14-29 k layers.
    func testTheGrainCountIsCappedOnAZoomedPopUp() {
        let usual = ReplyBurst.grains(for: CGSize(width: 380, height: 110))
        XCTAssertEqual(usual.cols, 48)   // 380 / 8, as before the cap
        XCTAssertEqual(usual.rows, 14)
        for panel in [CGSize(width: 1728, height: 513), CGSize(width: 1728, height: 1080),
                      CGSize(width: 2560, height: 1400), CGSize(width: 900, height: 3000)] {
            let g = ReplyBurst.grains(for: panel)
            XCTAssertLessThanOrEqual(g.cols * g.rows, 6300, "\(panel)")
            XCTAssertGreaterThan(g.cols * g.rows, 5500, "\(panel): still a fine dissolve")
        }
        let zoomed = CGSize(width: 1728, height: 1080)
        let b = ReplyBurst(image: popUp(zoomed, scale: 1), scale: 1, panel: zoomed)
        XCTAssertLessThanOrEqual(b.host.sublayers?.count ?? 0, 6300)
    }

    /// ☠️ (2026-10-14): whole at the start, gone at the end, every shard thrown
    /// away from the skull — left of it to the left, right of it to the right.
    func testTheSkullBlowsItApart() {
        let panel = CGSize(width: 380, height: 110), skull = CGPoint(x: 310, y: 92)
        let b = ReplyBurst(image: popUp(panel), scale: 2, panel: panel, style: .explode(from: skull))
        b.apply(0)
        let shards = (b.host.sublayers ?? []).filter { $0.contents != nil }
        XCTAssertGreaterThan(shards.count, 40)
        XCTAssertTrue(shards.allSatisfy { $0.opacity == 1 && CATransform3DIsIdentity($0.transform) })
        b.apply(0.5)
        // `position`, not `frame` — `frame` is the moved box. A shard flies a
        // little off its ray, so the side is held by nine in ten, not all.
        let left = shards.filter { $0.position.x - b.inset.x < skull.x - 40 }
        let right = shards.filter { $0.position.x - b.inset.x > skull.x + 40 }
        XCTAssertGreaterThan(Double(left.filter { $0.transform.m41 < -20 }.count), 0.9 * Double(left.count), "left of the skull flies left")
        XCTAssertGreaterThan(Double(right.filter { $0.transform.m41 > 20 }.count), 0.9 * Double(right.count), "right of the skull flies right")
        b.apply(1)
        XCTAssertTrue(shards.allSatisfy { $0.opacity == 0 }, "every shard has faded out")
    }

    /// 🔼 → over a ⚡ answer (2026-12-03): the pop-up turns into the left edge's
    /// question marks — no dot before it starts, most of them lit once formed, the
    /// marks ridden right by then, everything gone at the end.
    func testAFollowUpDissolvesIntoTheEdgesQuestionMarks() {
        let panel = CGSize(width: 380, height: 110)
        let b = ReplyBurst(image: popUp(panel), scale: 2, panel: panel, style: .questions)
        let layers = b.host.sublayers ?? []
        let dots = layers.filter { $0.contents == nil }
        let start = dots.map(\.position)
        XCTAssertGreaterThan(dots.count, 150 * ReplyBurst.markCount(for: panel) / 2, "the marks are made of many dots")
        XCTAssertLessThan(dots.count, 2000)
        b.apply(0)
        XCTAssertTrue(dots.allSatisfy { $0.opacity == 0 }, "no dot before it starts")
        b.apply(0.6)
        XCTAssertGreaterThan(Double(dots.filter { $0.opacity > 0.25 }.count), 0.6 * Double(dots.count), "the marks stand formed")
        let moved = zip(dots, start).filter { $0.0.position.x > $0.1.x + 10 }.count
        XCTAssertGreaterThan(moved, dots.count / 3, "the marks ride right")
        b.apply(1)
        XCTAssertTrue(layers.allSatisfy { $0.opacity == 0 }, "grains and dots all gone")
    }

    /// The marks are `v7_qmark`'s: inside the stroke, the dot and the hook; outside, the gap between them.
    func testTheQuestionMarkIsTheEdgesOwn() {
        let k = ReplyBurst.cuts[0]
        XCTAssertLessThan(ReplyBurst.qmark(CGPoint(x: 0, y: 7), r: k.r, hw: k.hw, open: k.open), 0, "the dot")
        XCTAssertLessThan(ReplyBurst.qmark(CGPoint(x: 0, y: 34 + 2 * k.r), r: k.r, hw: k.hw, open: k.open), 0, "the top of the hook")
        XCTAssertLessThan(ReplyBurst.qmark(CGPoint(x: 0, y: 30), r: k.r, hw: k.hw, open: k.open), 0, "the stem")
        XCTAssertGreaterThan(ReplyBurst.qmark(CGPoint(x: 0, y: 17.5), r: k.r, hw: k.hw, open: k.open), 0, "the gap over the dot")
        XCTAssertGreaterThan(ReplyBurst.qmark(CGPoint(x: 0, y: 34 + k.r), r: k.r, hw: k.hw, open: k.open), 0, "the hook's hollow")
    }

    /// 🔼 → over a session's pop-up (2026-12-03): the picture whole at the start, all
    /// snow mid-way (the lines gone under it), nothing at the end; the snow keeps the
    /// pop-up's rounded corners.
    func testASessionsPopUpGoesInSnow() {
        let panel = CGSize(width: 380, height: 110)
        let b = ReplyBurst(image: popUp(panel), scale: 2, panel: panel, style: .snow)
        let layers = b.host.sublayers ?? []
        let snow = layers.last!
        let lines = layers.dropLast()
        XCTAssertGreaterThan(lines.count, 10)
        b.apply(0)
        XCTAssertTrue(lines.allSatisfy { $0.opacity == 1 })
        XCTAssertEqual(snow.opacity, 0)
        b.apply(0.33 / ReplyBurst.snowSeconds)
        XCTAssertGreaterThan(snow.opacity, 0.75, "all snow")
        b.apply(0.45 / ReplyBurst.snowSeconds)
        XCTAssertTrue(lines.allSatisfy { $0.opacity == 0 }, "the picture is gone under the snow")
        b.apply(1)
        XCTAssertTrue(layers.allSatisfy { $0.opacity == 0 })
        let frames = ReplyBurst.snow(popUp(panel), panel: panel, seed: 7, count: 2)
        XCTAssertEqual(frames.count, 2)
        // The top-left pixel is outside the rounded corner: no snow there.
        let f = frames[0], data = CFDataGetBytePtr(f.dataProvider!.data)!
        XCTAssertEqual(data[3], 0, "the corner stays clear")
        XCTAssertGreaterThan(data[(f.height / 2 * f.bytesPerRow) + f.width / 2 * 4 + 3], 200, "the middle is snow")
    }

    /// `REPLY_BURST_PNG=<dir> swift test --filter ReplyBurstTests` — the burst and
    /// the blast at six moments, over a desktop-grey background, to look at.
    func testRenderForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["REPLY_BURST_PNG"] else { return }
        let panel = CGSize(width: 380, height: 110)
        try render(ReplyBurst(image: popUp(panel), scale: 2, panel: panel), "burst", dir)
        try render(ReplyBurst(image: popUp(panel), scale: 2, panel: panel, style: .explode(from: CGPoint(x: 310, y: 92))), "blast", dir)
        try render(ReplyBurst(image: popUp(panel), scale: 2, panel: panel, style: .questions), "ask", dir,
                   at: [0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.65, 0.8, 0.92])
        try render(ReplyBurst(image: popUp(panel), scale: 2, panel: panel, style: .snow), "snow", dir,
                   at: [0, 0.1, 0.2, 0.3, 0.45, 0.6, 0.8])
        // Zoomed for the room: coarser grains past `maxGrains` (2026-11-25).
        let zoomed = CGSize(width: 1728, height: 513)
        try render(ReplyBurst(image: popUp(zoomed), scale: 2, panel: zoomed), "burst-zoomed", dir)
    }

    private func render(_ b: ReplyBurst, _ name: String, _ dir: String,
                        at moments: [Double] = [0.0, 0.08, 0.2, 0.4, 0.65, 0.9]) throws {
        for u in moments {
            b.apply(u)
            let ctx = CGContext(data: nil, width: Int(b.size.width * 2), height: Int(b.size.height * 2),
                                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
            ctx.setFillColor(NSColor(white: 0.35, alpha: 1).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: b.size.width * 2, height: b.size.height * 2))
            ctx.scaleBy(x: 2, y: 2)
            b.host.render(in: ctx)
            let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
            try rep.representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "\(name)-%03d.png", Int(u * 100))))
        }
    }
}
