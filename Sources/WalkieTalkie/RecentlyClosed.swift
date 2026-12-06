import Foundation

/// **The Claude Code sessions closed in the last day — to take one back**
/// (2026-12-05, Victor: *"un nou submeniu … când promptez un terminal nou, în
/// care să-mi arăți sesiunile abia închise. Cu kamikaze, și ideal și fără
/// kamikaze, să le pot relua ușor. Deseori închid o sesiune și apoi vreau să o
/// iau … când am închis, acum cât timp în urmă și ce titlu avea"*).
///
/// **Found on disk, nothing recorded by this app.** A transcript is
/// `~/.claude/projects/<folder>/<session id>.jsonl`; Claude Code appends its
/// `cost-state` / `api-request-route` records **as it exits**, so the file's
/// mtime is the moment the session closed (measured 2026-12-05: a session idle
/// from 10:17 had its file last written at 15:28, when it was closed). A
/// session is live while some `~/.claude/sessions/<pid>.json` names it and that
/// pid is alive — those are left out.
///
/// **Terminal sessions only**: a transcript whose records say
/// `"entrypoint":"cli"`. `claude -p` (the ⚡ quick question, Flux, cron jobs)
/// writes `sdk-cli` and is not something to resume in a window.
///
/// **The title is the one the window wore**, by the precedence
/// `~/.claude/hooks/terminal-title.sh` uses: the last `<context>title: …
/// </context>` the session ended a turn with, else its `/rename`
/// (`custom-title`), else Claude's own `ai-title`.
///
/// Off the main thread — it stats every transcript (~4 500, a few tens of ms)
/// and reads the tail of the dozen that qualify.
enum RecentlyClosed {

    struct Session: Equatable {
        /// Claude Code's session id — what `claude --resume` takes.
        let id: String
        /// The folder it was started in: an id is scoped to it, so the resume
        /// `cd`s there first.
        let directory: String
        let title: String?
        let closedAt: Date
        /// Told `kamikaze` — it closed itself (`TerminalBinding.sentKamikaze`).
        let kamikazed: Bool

        var folder: String { (directory as NSString).lastPathComponent }
        /// The title, else the folder.
        var name: String { title ?? folder }
    }

    /// How far back the list goes.
    static let window: TimeInterval = 24 * 3600
    /// At most this many rows, the most recently closed first.
    static let limit = 15

    static func scan(now: Date = Date(),
                     home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [Session] {
        let fm = FileManager.default
        let projects = home.appendingPathComponent(".claude/projects")
        let live = liveSessionIDs(home: home)
        guard let folders = try? fm.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil) else { return [] }
        var candidates: [(url: URL, mtime: Date)] = []
        for folder in folders {
            guard let files = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey],
                                                         options: [.skipsHiddenFiles]) else { continue }
            for file in files where file.pathExtension == "jsonl" {
                guard let mtime = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                      now.timeIntervalSince(mtime) <= window,
                      !live.contains(file.deletingPathExtension().lastPathComponent) else { continue }
                candidates.append((file, mtime))
            }
        }
        var out: [Session] = []
        for (url, mtime) in candidates.sorted(by: { $0.mtime > $1.mtime }) {
            guard out.count < limit else { break }
            let id = url.deletingPathExtension().lastPathComponent
            guard UUID(uuidString: id) != nil,
                  let head = read(url, head: 256 * 1024), let start = opening(of: head),
                  FileManager.default.fileExists(atPath: start.cwd) else { continue }
            let tail = read(url, tail: 512 * 1024) ?? ""
            out.append(Session(id: id, directory: start.cwd,
                               title: title(fromTail: tail) ?? title(fromTail: head),
                               closedAt: mtime,
                               kamikazed: TerminalBinding.sentKamikaze(transcript: url)))
        }
        return out
    }

    /// The ids of the sessions running now — `~/.claude/sessions/<pid>.json`
    /// whose pid answers.
    static func liveSessionIDs(home: URL) -> Set<String> {
        let dir = home.appendingPathComponent(".claude/sessions")
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return [] }
        var ids = Set<String>()
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let id = json["sessionId"] as? String,
                  let pid = (json["pid"] as? NSNumber)?.int32Value,
                  kill(pid, 0) == 0 || errno == EPERM else { continue }
            ids.insert(id)
        }
        return ids
    }

    /// **The session's first `cwd`, if it ran in a terminal** (`entrypoint`
    /// `cli`); nil for a `claude -p` run or a file with no record carrying both.
    static func opening(of head: String) -> (cwd: String, entrypoint: String)? {
        var entry: String?, cwd: String?
        for line in head.split(separator: "\n") {
            if entry == nil, let e = field("entrypoint", in: line) { entry = e }
            if cwd == nil, let c = field("cwd", in: line) { cwd = c }
            if entry != nil && cwd != nil { break }
        }
        guard let entry, entry == "cli", let cwd, !cwd.isEmpty else { return nil }
        return (cwd, entry)
    }

    /// **The title the window wore**, from the end of a transcript: the last
    /// `<context>title: …</context>`, else the last `customTitle`, else the last
    /// `aiTitle` — the title hook's own order.
    static func title(fromTail text: String) -> String? {
        let ns = text as NSString
        // From the last one back: a transcript that *quotes* the hook's own
        // instruction (`<context>title: …</context>`) has an ellipsis for a title.
        for match in contextTitle.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed() {
            if let t = unescape(ns.substring(with: match.range(at: 1))), isTitle(t) { return t }
        }
        for key in ["customTitle", "aiTitle"] {
            for line in text.split(separator: "\n").reversed() where line.contains("\"\(key)\"") {
                if let t = field(key, in: line), isTitle(t) { return t }
            }
        }
        return nil
    }

    /// Words, not a placeholder: at least one letter or digit, one line, not absurdly long.
    static func isTitle(_ t: String) -> Bool {
        t.count <= 120 && !t.contains("\n") && t.unicodeScalars.contains { CharacterSet.alphanumerics.contains($0) }
    }

    // `\\n` is how a newline inside the tag looks in the JSON line.
    private static let contextTitle = try! NSRegularExpression(
        pattern: #"<context>title:(?:\s|\\n)*(.+?)(?:\s|\\n)*</context>"#)

    /// `"key":"value"` out of one JSON line, the value unescaped — without
    /// parsing a line that can be megabytes of tool output.
    static func field(_ key: String, in line: Substring) -> String? {
        guard let start = line.range(of: "\"\(key)\":\"") else { return nil }
        var value = "", escaped = false
        for c in line[start.upperBound...] {
            if escaped { value.append("\\"); value.append(c); escaped = false; continue }
            if c == "\\" { escaped = true; continue }
            if c == "\"" { return unescape(value) }
            value.append(c)
        }
        return nil
    }

    /// A JSON string body (escapes still in) as its text.
    private static func unescape(_ body: String) -> String? {
        guard let data = "\"\(body)\"".data(using: .utf8),
              let s = try? JSONDecoder().decode(String.self, from: data) else { return body }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func read(_ url: URL, head bytes: Int) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        return (try? h.read(upToCount: bytes)).map { String(decoding: $0, as: UTF8.self) }
    }

    private static func read(_ url: URL, tail bytes: Int) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        guard let size = try? h.seekToEnd() else { return nil }
        try? h.seek(toOffset: size > UInt64(bytes) ? size - UInt64(bytes) : 0)
        return (try? h.readToEnd()).map { String(decoding: $0, as: UTF8.self) }
    }

    // MARK: - The resumed session coming up

    /// **Wait until the Claude Code resumed on `tty` can take a sentence** — a
    /// process on that tty has registered itself in `~/.claude/sessions/<pid>.json`
    /// (it does so as it starts), plus `grace` for its prompt box to be drawn.
    /// Typed before that, the words would reach the launcher's shell, which the
    /// shell guard refuses — the sentence would be lost to an undelivered row.
    /// Returns false after `timeout`: the caller sends anyway and the guard decides.
    /// Blocks — off the main thread.
    static func waitForSession(onTTY tty: String, timeout: TimeInterval = 30, grace: TimeInterval = 1.5,
                               home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let short = (tty as NSString).lastPathComponent
        let sessions = home.appendingPathComponent(".claude/sessions")
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let up = pids(onTTY: short).contains {
                FileManager.default.fileExists(atPath: sessions.appendingPathComponent("\($0).json").path)
            }
            if up {
                Thread.sleep(forTimeInterval: grace)
                return true
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return false
    }

    private static func pids(onTTY short: String) -> [Int32] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/ps")
        p.arguments = ["-t", short, "-o", "pid="]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self).split(whereSeparator: \.isWhitespace).compactMap { Int32($0) }
    }

    // MARK: - What a row says

    /// **How long ago, never the clock** (2026-12-05, Victor: *"nu mai afișa data
    /// efectivă … doar acum cât timp în urmă s-a închis … minutes ago sau one hour
    /// ago … sau yesterday"*): `just now`, `12 min ago`, `1 hour ago`, `3 hours
    /// ago` — `yesterday` once it was before midnight and over an hour back.
    static func ago(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(date) / 60))
        if minutes == 0 { return "just now" }
        if minutes < 60 { return "\(minutes) min ago" }
        if !calendar.isDate(date, inSameDayAs: now) { return "yesterday" }
        let hours = minutes / 60
        return hours == 1 ? "1 hour ago" : "\(hours) hours ago"
    }

    /// The row's second line: `walkie-talkie · closed 12 min ago`.
    static func detail(_ s: Session, now: Date = Date()) -> String {
        "\(s.folder) · closed \(ago(s.closedAt, now: now))"
    }

    /// The row's first line: `☠️ ` in front of a session that killed itself.
    static func headline(_ s: Session) -> String {
        (s.kamikazed ? "☠️ " : "") + s.name
    }
}
