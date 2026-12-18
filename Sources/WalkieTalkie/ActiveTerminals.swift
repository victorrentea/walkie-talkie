import Foundation

/// **The spawn menu's first row: the agents already running, one hover away**
/// (Victor, 2026-09-23: *"In the project pop-up … when I open a new terminal, I
/// want the first option to be a menu that says 'Recent', or 'Active
/// Terminals', and then when I hover over it, a submenu opens that lets me bind
/// this prompt to that terminal."*).
///
/// A spawn says *the session I want does not exist yet*. Half the time, half a
/// sentence in, it turns out it does — and the way back used to be a second
/// gesture (the left-plus-wheel chord) aimed at a window that may be on another
/// monitor. This is the same answer given from where the hand already is.
///
/// **Found by looking, not remembered.** A row is a Terminal.app tab
/// (`TerminalBinding.liveTitles()`) on whose tty a process owns a fresh
/// `~/.claude/cwd/.last-<pid>` — the status line's per-session file, the same
/// test `frontClaudePromptTTY` and the chip's folder label already rely on. So a
/// session he never spoke to is offered too, which is the difference from the
/// *Rebind to…* log, and a closed window or a plain shell never is.
///
/// This file is the **pure half**: what the rows say, in which order, which one
/// is ticked. It touches no process and no disk, so `swift test` can hold it to
/// its word (`Tests/WalkieTalkieTests/ActiveTerminalsTests.swift`).
enum ActiveTerminals {

    // The *Active terminals* row (2026-09-23 → 2026-11-20) is gone: what no
    // pinned row claims sits under *✨ Workspace* (`grouped(…, rest:)`).

    /// A submenu's one row while the answer is still coming (an `osascript`
    /// plus one `ps`, ~100 ms) — reached only by a hand faster than that.
    static let loadingLabel = "Looking…"

    /// One Claude Code session found in a Terminal.app tab.
    struct Session: Equatable {
        /// `ttys014` — short, as `liveTitles()` keys it.
        let tty: String
        /// The session directory Claude Code published — where the agent is
        /// **working**, which is what the chip's folder label shows too.
        let directory: String
        /// The tab's title as the agent last set it, if any.
        let title: String?
        /// **Working right now** — Claude Code's own `status: "busy"` in
        /// `~/.claude/sessions/<pid>.json`; drawn as a ⏳ in front of the row
        /// (2026-10-07, Victor: *"to have a hourglass in front of them if you
        /// detect that Claude session to be active right now"*).
        var busy: Bool = false
        /// **Told `kamikaze`: it closes when its turn ends** — drawn as a 💀
        /// in the ⏳'s place (2026-11-19).
        var kamikazed: Bool = false
        /// **When its last turn ended** — Claude Code's `statusUpdatedAt` in the
        /// same `sessions/<pid>.json`, read only while it is not busy (2026-12-18).
        var idleSince: Date? = nil
        /// **The context it holds now, in tokens** — the last main-chain assistant
        /// record's `usage` (input + cache read + cache write) (2026-12-18).
        var contextTokens: Int? = nil
    }

    /// One submenu row, already decided.
    struct Item: Equatable {
        let tty: String
        let name: String
        /// The terminal the relay is pointed at now — ticked, and still
        /// clickable: during a spawn, picking it takes the sentence back from the
        /// new session to the terminal it was already going to.
        let bound: Bool
        var busy: Bool = false
        var kamikazed: Bool = false
        /// When its last turn ended — `3m` left of the terminal icon; nil while busy
        /// (the ball) or unknown.
        var idleSince: Date? = nil
        /// The context it holds, in tokens — `142k` beside the 🤲, coloured by `heat`.
        var contextTokens: Int? = nil
    }

    /// **Sessions → rows.** The folder name alone when it is unique; when two
    /// sessions share a folder, each gets what tells them apart — the task the
    /// agent wrote into its tab title, else the tty — and a tty on top of that
    /// if the tasks read the same. Sorted by what is drawn, alphabetically, the
    /// menu's own rule (*"alfabetic"*), ties broken by tty so the order never
    /// depends on how Terminal happened to list its windows.
    static func items(_ sessions: [Session], boundTTY: String?) -> [Item] {
        let bound = boundTTY.map(short)
        let folders = sessions.map { folder(of: $0.directory) }
        var count: [String: Int] = [:]
        for f in folders { count[f, default: 0] += 1 }

        var names: [String] = []
        for (i, s) in sessions.enumerated() {
            let f = folders[i]
            guard count[f, default: 0] > 1 else { names.append(f); continue }
            if let t = task(fromTitle: s.title, folder: f) { names.append("\(f) — \(t)") }
            else { names.append("\(f) · \(short(s.tty))") }
        }
        // Two sessions in one folder whose titles also say the same thing.
        var seen: [String: Int] = [:]
        for n in names { seen[n, default: 0] += 1 }
        for i in names.indices where seen[names[i], default: 0] > 1 && !names[i].hasSuffix(short(sessions[i].tty)) {
            names[i] += " · \(short(sessions[i].tty))"
        }

        return rows(sessions, names: names, bound: bound)
    }

    private static func rows(_ sessions: [Session], names: [String], bound: String?) -> [Item] {
        sessions.indices
            .map { Item(tty: short(sessions[$0].tty), name: names[$0],
                        bound: short(sessions[$0].tty) == bound, busy: sessions[$0].busy,
                        kamikazed: sessions[$0].kamikazed,
                        idleSince: sessions[$0].busy ? nil : sessions[$0].idleSince,
                        contextTokens: sessions[$0].contextTokens) }
            // **A 💀 line comes last** (2026-11-20, Victor: *"the Kamikaze line should
            // come always the last"*) — a session on its way out is the least likely pick.
            .sorted {
                if $0.kamikazed != $1.kamikazed { return $1.kamikazed }
                let order = $0.name.localizedStandardCompare($1.name)
                return order == .orderedSame ? $0.tty < $1.tty : order == .orderedAscending
            }
    }

    // MARK: - Idle for, and how full (2026-12-18)

    // How long ago its last turn ended — left of the terminal icon, a rocking
    // half-full ball instead while it works — and the context it holds, beside
    // the 🤲 (Victor, 2026-12-18: *"when's the last time they were active … the
    // token size … as compact as you can"*, then *"timpul în stânga iconiței de
    // terminal … sau … bila pe jumate plină animată stg-dr"*).

    /// `now`, `7m`, `3h`, `2d` — minutes under an hour, hours under a day.
    static func ago(_ date: Date, now: Date = Date()) -> String {
        let s = max(0, now.timeIntervalSince(date))
        if s < 60 { return "now" }
        if s < 3600 { return "\(Int(s / 60))m" }
        if s < 86_400 { return "\(Int(s / 3600))h" }
        return "\(Int(s / 86_400))d"
    }

    /// **How full: 0 dim, 1 orange past 200k, 2 red past 500k** (2026-12-18, Victor:
    /// *"tokenii să fie portocalii peste 200k și roșii peste 500k"*).
    static func heat(_ tokens: Int) -> Int { tokens > 500_000 ? 2 : tokens > 200_000 ? 1 : 0 }

    /// **How fresh: 2 red under 15 min, 1 orange under an hour, 0 grey** (2026-12-18,
    /// Victor: *"timpul să fie portocaliu < 1h și roșu < 15m, altfel gri"*).
    static func idleHeat(_ seconds: TimeInterval) -> Int { seconds < 900 ? 2 : seconds < 3600 ? 1 : 0 }

    /// `840`, `12k`, `142k`, `1.2M`.
    static func tokens(_ n: Int) -> String {
        if n < 1000 { return "\(n)" }
        if n < 1_000_000 { return "\(Int((Double(n) / 1000).rounded()))k" }
        let m = Double(n) / 1_000_000
        return m < 10 ? String(format: "%.1fM", m) : "\(Int(m.rounded()))M"
    }

    // MARK: - Under the folder rows (2026-10-07)

    /// **Each session goes under the folder row it is working in; the rest stay
    /// under *Active Terminals*.** Victor, 2026-10-07: *"to have the active
    /// session grouped under [the projects] … And the remaining terminals that
    /// are not bound to any, should stay in the first, other active
    /// terminals."* A session belongs to a row when its directory is the row's
    /// folder or inside it (`petclinic/petclinic-backend` → `petclinic`, the
    /// rollup the old `recent_projects.py` made); with two rows nested, the deeper one
    /// wins. Keys are the rows' paths as given.
    ///
    /// **`rest` is the row that takes every session no folder row claims**
    /// (2026-11-20, Victor: *"tot ce mai rămâne pui în workspace"*) —
    /// `~/workspace`, since *Active terminals* is gone. From 2026-11-13 until then
    /// it claimed only the sessions started in `~/workspace` itself. A pinned
    /// row still wins on its own folder; with `rest` given, `rest` comes back empty.
    static func grouped(_ sessions: [Session], under folders: [String], rest catchAll: String? = nil)
        -> (byFolder: [String: [Session]], rest: [Session]) {
        var byFolder: [String: [Session]] = [:], rest: [Session] = []
        for s in sessions {
            let dir = trimmed(s.directory)
            let owner = folders
                .filter { let f = trimmed($0); return dir == f || dir.hasPrefix(f + "/") }
                .max { trimmed($0).count < trimmed($1).count }
            if let owner { byFolder[owner, default: []].append(s) }
            else if let catchAll { byFolder[catchAll, default: []].append(s) }
            else { rest.append(s) }
        }
        return (byFolder, rest)
    }

    /// **The rows of one folder's submenu.** The folder is already the parent
    /// row, so what is left to say is the task the agent wrote into its tab
    /// title — else the subfolder it works in, else the folder itself — and a
    /// tty on top when two rows would still read the same.
    static func folderItems(_ sessions: [Session], folder: String, boundTTY: String?) -> [Item] {
        let root = trimmed(folder)
        var names = sessions.map { s -> String in
            let dir = trimmed(s.directory)
            if let t = task(fromTitle: s.title, folder: self.folder(of: dir)) { return t }
            if dir.hasPrefix(root + "/") { return String(dir.dropFirst(root.count + 1)) }
            return self.folder(of: root)
        }
        var seen: [String: Int] = [:]
        for n in names { seen[n, default: 0] += 1 }
        for i in names.indices where seen[names[i], default: 0] > 1 { names[i] += " · \(short(sessions[i].tty))" }
        return rows(sessions, names: names, bound: boundTTY.map(short))
    }

    private static func trimmed(_ path: String) -> String {
        path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    /// **A prompt that told its session to close when done** — the line
    /// `kamikaze` on its own, which is how 🔼 ↓ ends a prompt (`\n\nkamikaze`)
    /// and how the word goes alone after one (`AppDelegate.sendKamikaze`). Such
    /// a session is on its way out and is not offered (2026-10-07, *"only if
    /// you've never sent Kamikaze to that session yet"*). The word inside a
    /// sentence is not the gesture.
    ///
    /// **Or the summary line ending `· 💀 kamikaze`** (2026-11-10): the
    /// `walkie-inbox` mod moves the word off its own line onto the end of
    /// `🎙️ · ☁️ · 📸 ×N`, and that is what the transcript keeps. **Since
    /// 2026-11-12 the line ends with the skull alone, `· 💀`** (Victor: *"hide
    /// this word, letting just the skull"*) — the word went to the hidden context.
    static func isKamikaze(prompt: String) -> Bool {
        prompt.split(whereSeparator: \.isNewline).contains {
            let line = $0.trimmingCharacters(in: .whitespaces).lowercased()
            return line == "kamikaze" || line.hasSuffix("· 💀 kamikaze") || line == "💀 kamikaze"
                || line.hasSuffix(" · 💀")
        }
    }

    /// **The task out of a Claude Code tab title**, or nil when it carries none.
    ///
    /// Titles look like `✳ petclinic — Spring Security upgrade changes`,
    /// `◑ Message body toggle in UI zone` (a spinner glyph while it works) or
    /// just `✳ human-review`. The leading status glyph goes, then the folder the
    /// row already prints, and whatever is left is the part that tells two
    /// sessions in one folder apart. Only the folder itself left is no task.
    static func task(fromTitle title: String?, folder: String) -> String? {
        guard var t = title?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        while let c = t.unicodeScalars.first, !CharacterSet.alphanumerics.contains(c) {
            t = String(t.unicodeScalars.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        for dash in [" — ", " – ", " - "] where t.hasPrefix(folder + dash) {
            t = String(t.dropFirst(folder.count + dash.count)).trimmingCharacters(in: .whitespaces)
            break
        }
        guard !t.isEmpty, t != folder else { return nil }
        return t
    }

    private static func folder(of directory: String) -> String {
        let name = (directory as NSString).lastPathComponent
        return name.isEmpty ? directory : name
    }

    /// `/dev/ttys014` and `ttys014` are the same terminal.
    static func short(_ tty: String) -> String { (tty as NSString).lastPathComponent }
}
