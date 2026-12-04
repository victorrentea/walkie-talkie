import XCTest
@testable import WalkieTalkie

/// ⏹ on the ⚡ pop-up (2026-12-04): what the footer says after it, and what 🪏 more
/// then means — `QuickAsk.stopped`.
final class QuickStopTests: XCTestCase {
    private let dots = ReplyPanel.dots, more = ReplyPanel.more

    /// Stopped while the web is still searched: nothing was found yet, so 🪏 more goes on
    /// with that search — offered whatever round it is.
    func testAStopBeforeTheWebsAnswerLeavesTheSearchToContinue() {
        let r = QuickAsk.stopped(steps: ["🌐 Internet" + dots], webAnswered: false, dots: dots, more: more, nextRound: "")
        XCTAssertTrue(r.resumable)
        XCTAssertEqual(r.steps, ["🌐 Internet stopped " + more])
        XCTAssertEqual(ReplyPanel.plain(r.steps[0]), "🌐 Internet stopped 🪏 more")
    }

    /// Stopped while 😠 reviews: the web's answer is on screen and already offers 🪏 more
    /// (the next round) — only the review reads `stopped`.
    func testAStopDuringTheReviewKeepsTheWebsAnswer() {
        let web = "🌐 Internet " + more
        let r = QuickAsk.stopped(steps: [web, ReplyPanel.adversary + " reviewing" + dots], webAnswered: true,
                                 dots: dots, more: more, nextRound: " " + more)
        XCTAssertFalse(r.resumable)
        XCTAssertEqual(r.steps, [web, ReplyPanel.adversary + " reviewing stopped"])
    }

    /// The last round's review stopped: no further round, so no link is added.
    func testAStopInTheLastRoundsReviewOffersNothingMore() {
        let r = QuickAsk.stopped(steps: ["🌐 Internet ×3 · 8 × Sonnet", ReplyPanel.adversary + " reviewing" + dots],
                                 webAnswered: true, dots: dots, more: more, nextRound: "")
        XCTAssertFalse(r.resumable)
        XCTAssertEqual(r.steps[0], "🌐 Internet ×3 · 8 × Sonnet")
        XCTAssertTrue(r.steps[1].hasSuffix("reviewing stopped"))
    }

    /// A team stopped while digging: the same team digs again.
    func testAStoppedDigIsResumable() {
        let r = QuickAsk.stopped(steps: ["🌐 4 × Sonnet digging 2/4" + dots], webAnswered: false, dots: dots,
                                 more: more, nextRound: "")
        XCTAssertTrue(r.resumable)
        XCTAssertEqual(ReplyPanel.plain(r.steps[0]), "🌐 4 × Sonnet digging 2/4 stopped 🪏 more")
    }

    /// The ⏹ is a link of the pop-up's own, like 🪏 more — never a page.
    func testTheStopIsALinkOfItsOwn() {
        let parsed = ReplyPanel.parseLinks("🤖 Opus + 🌐 Internet " + ReplyPanel.stop)
        XCTAssertEqual(parsed.links.map(\.url), [ReplyPanel.stopURL])
        XCTAssertEqual(parsed.plain, "🤖 Opus + 🌐 Internet ⏹️")
        XCTAssertNotEqual(ReplyPanel.stopURL, ReplyPanel.moreURL)
    }

    /// The glide's target is the ⚡ corner: top-right of the screen, `cornerInset` in.
    func testTheCornerIsTheTopRight() throws {
        let screen = try XCTUnwrap(CaretHalo.retina ?? NSScreen.main, "no screen here")
        let v = screen.visibleFrame, size = NSSize(width: 428, height: 127)
        let c = ReplyPanel.corner(for: size, at: NSPoint(x: v.midX, y: v.midY))
        XCTAssertEqual(c.x + size.width, v.maxX - ReplyPanel.cornerInset.x, accuracy: 0.5)
        XCTAssertEqual(c.y + size.height, v.maxY - ReplyPanel.cornerInset.y, accuracy: 0.5)
    }
}
