import XCTest
@testable import WalkieTalkie

/// *💀 Recently closed ›* (2026-12-05): which transcripts are offered, and what
/// a row says about each.
final class RecentlyClosedTests: XCTestCase {

    private var home: URL!

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("rc-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home.appendingPathComponent(".claude/sessions"),
                                                withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: home)
    }

    /// A transcript in `~/.claude/projects/<folder>/`, its mtime `ago` seconds back.
    @discardableResult
    private func transcript(_ id: String = UUID().uuidString.lowercased(), cwd: String, entrypoint: String = "cli",
                            lines extra: [String] = [], ago: TimeInterval) throws -> String {
        let folder = home.appendingPathComponent(".claude/projects/-x")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("\(id).jsonl")
        let lines = [#"{"type":"user","entrypoint":"\#(entrypoint)","cwd":"\#(cwd)","message":{"content":"hi"}}"#] + extra
        try (lines.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-ago)], ofItemAtPath: file.path)
        return id
    }

    func testOffersTerminalSessionsClosedInTheLastDayNewestFirst() throws {
        let cwd = home.path
        let older = try transcript(cwd: cwd, lines: [#"{"type":"ai-title","aiTitle":"Older one"}"#], ago: 3600)
        let newer = try transcript(cwd: cwd, lines: [#"{"type":"ai-title","aiTitle":"Newer one"}"#], ago: 60)
        try transcript(cwd: cwd, entrypoint: "sdk-cli", ago: 30)          // claude -p
        try transcript(cwd: cwd, ago: 2 * 24 * 3600)                     // too old
        try transcript(cwd: "/no/such/folder", ago: 10)                  // folder gone
        let found = RecentlyClosed.scan(home: home)
        XCTAssertEqual(found.map(\.id), [newer, older])
        XCTAssertEqual(found.map(\.title), ["Newer one", "Older one"])
        XCTAssertEqual(found.first?.directory, cwd)
    }

    func testALiveSessionIsNotOffered() throws {
        let live = try transcript(cwd: home.path, ago: 5)
        let file = home.appendingPathComponent(".claude/sessions/\(getpid()).json")
        try #"{"pid":\#(getpid()),"sessionId":"\#(live)"}"#.write(to: file, atomically: true, encoding: .utf8)
        XCTAssertTrue(RecentlyClosed.scan(home: home).isEmpty)
    }

    func testAKamikazeIsMarked() throws {
        try transcript(cwd: home.path, lines: [#"{"type":"user","message":{"content":"done?\n\nkamikaze"}}"#], ago: 5)
        let s = try XCTUnwrap(RecentlyClosed.scan(home: home).first)
        XCTAssertTrue(s.kamikazed)
        XCTAssertTrue(RecentlyClosed.headline(s).hasPrefix("☠️ "))
    }

    func testTheTitleTheWindowWore() {
        let ai = #"{"type":"ai-title","aiTitle":"From the AI"}"#
        let custom = #"{"type":"custom-title","customTitle":"Renamed \"by hand\""}"#
        let live = #"{"type":"assistant","message":{"content":[{"type":"text","text":"Done.\n\n<context>title: Live task now</context>"}]}}"#
        let quoted = #"{"type":"assistant","message":{"content":[{"type":"text","text":"the hook asks for <context>title: …</context>"}]}}"#
        XCTAssertEqual(RecentlyClosed.title(fromTail: ai), "From the AI")
        XCTAssertEqual(RecentlyClosed.title(fromTail: [ai, custom].joined(separator: "\n")), "Renamed \"by hand\"")
        XCTAssertEqual(RecentlyClosed.title(fromTail: [ai, custom, live].joined(separator: "\n")), "Live task now")
        // An ellipsis quoted from the hook is no title: the one before it is.
        XCTAssertEqual(RecentlyClosed.title(fromTail: [live, quoted].joined(separator: "\n")), "Live task now")
        XCTAssertEqual(RecentlyClosed.title(fromTail: quoted), nil)
    }

    func testAgoNeverTheClock() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let now = ISO8601DateFormatter().date(from: "2026-12-05T22:00:00Z")!
        func ago(_ minutes: Double) -> String { RecentlyClosed.ago(now.addingTimeInterval(-minutes * 60), now: now, calendar: cal) }
        XCTAssertEqual(ago(0.3), "just now")
        XCTAssertEqual(ago(12), "12 min ago")
        XCTAssertEqual(ago(70), "1 hour ago")
        XCTAssertEqual(ago(185), "3 hours ago")
        XCTAssertEqual(ago(23 * 60), "yesterday")
        // Past midnight, minutes still read as minutes.
        let justAfter = ISO8601DateFormatter().date(from: "2026-12-06T00:10:00Z")!
        XCTAssertEqual(RecentlyClosed.ago(justAfter.addingTimeInterval(-20 * 60), now: justAfter, calendar: cal), "20 min ago")
    }
}
