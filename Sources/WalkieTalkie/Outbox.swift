import Foundation

/// Append-only JSONL queue read by the agent side (a blocking `wc -l`
/// watcher armed by the skill). One line = one message from Victor.
///
/// Appends are serialised on a private queue and written with a single
/// `write(2)` of a newline-terminated blob, so a watcher that wakes mid-append
/// can never read half a line.
enum Outbox {

    /// `~/.walkie-talkie` unless overridden with `--home`.
    static var home = defaultHome

    static let defaultHome = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".walkie-talkie")

    static var outboxURL = home.appendingPathComponent("outbox.jsonl")

    /// **Where the bound tty is published**, for the status line to read.
    ///
    /// The chip says which session the words go to, and it says it beside the
    /// cursor — which is the one place Victor is not looking while an agent
    /// works, and which macOS hides the moment he touches the keyboard. In a
    /// screen of identical terminals that left *which of these is bound?* with
    /// no answer anywhere in the window itself. The status line is the row that
    /// is always at the bottom of the right terminal, so a microphone in front
    /// of it is the receipt that cannot be missed.
    ///
    /// A file rather than the `GET /target` route that already answers this: the
    /// bar re-renders every second in every open session, and an HTTP call on
    /// that beat is exactly the per-second cost this repo's status line is
    /// written to avoid. Reading a small file that is usually absent is a failed
    /// `read`, no subprocess at all.
    static var boundTTYURL = home.appendingPathComponent("bound-tty")

    /// Write the bound tty, or take the file away when nothing is bound.
    ///
    /// **Removed rather than emptied**, so the reader's fast path is a file that
    /// does not exist — and so a relay that dies leaves no marker claiming a
    /// binding that went with it. `AppDelegate` clears it at launch and at
    /// termination for the same reason; a stale microphone on somebody else's
    /// row is worse than none, since the whole point is that it can be trusted.
    ///
    /// **One fact, one line: the bare `ttys006`.** The status line wears a
    /// yellow badge while the tty matches its own, and that is the whole
    /// vocabulary — *this is the session the words would come to*.
    static func publishBound(tty: String?) {
        // The photo run shares this home with the installed app and must not
        // clear its binding marker at launch or quit (2026-10-21).
        guard !RelayWindow.shooting else { return }
        guard let tty = tty else {
            try? FileManager.default.removeItem(at: boundTTYURL)
            return
        }
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try? Data(tty.utf8).write(to: boundTTYURL)
    }

    /// **Screenshots live in Caches, not next to the outbox, and not in `/tmp`.**
    ///
    /// They are a staging area, never an archive: each retina JPG is a megabyte
    /// or two, Victor dictates all day, and what any of them is *for* is over
    /// within the turn that reads it. Caches is the one folder that emptying the
    /// Trash, Storage Management and every cleaner tool actually reach, and macOS
    /// may purge it under disk pressure — all of which is welcome here. `/tmp`
    /// only clears on reboot and on a 3-day sweep, neither of which is "when the
    /// disk is full". It is the same call `ScreenshotManager` makes in Victor
    /// Addons, for the same reason.
    ///
    /// The **outbox stays where it is**: it is the log of what Victor said, the
    /// record that outlives the session, and a log the system may delete under
    /// pressure is not a log.
    static let cacheRoot = FileManager.default
        .urls(for: .cachesDirectory, in: .userDomainMask)[0]
        // **The old bundle id, on purpose.** The app is Walkie Talkie now, but its
        // identity to macOS is unchanged — see `build-app.sh` — because TCC keys
        // Accessibility, Screen Recording and the microphone to that string, and
        // a new one costs three grants Victor has to re-tick in System Settings.
        // The Caches folder follows the bundle id rather than the name, so it is
        // the one place the old name survives, and it survives for a reason.
        .appendingPathComponent("ro.victorrentea.wispr-relay/shots")

    /// One folder per relay session, stamped with when it started.
    ///
    /// Shots are named by **where in the dictation** they were taken, so two
    /// sessions produce `shot-00:00(…)` over and over; without a folder between
    /// them the second run would overwrite the first's pictures — including ones
    /// an outbox line still points at. The stamp is taken once, at launch, so a
    /// session's shots stay together however long it runs.
    static let sessionStamp: String = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HH-mm-ss"
        return f.string(from: Date())
    }()

    /// **Made again whenever it is asked for** (2026-12-18). The WAVs, live
    /// corrections, Wispr's take and the films are written straight into it, and
    /// none of them made the folder: a second instance's launch cleanup
    /// (`ScreenCapture.dropEmptySessions`) removed this one while it sat empty,
    /// and every take after that failed with *cannot write mic-….wav* until the
    /// app was restarted. One `mkdir` per write, nothing when it exists.
    static var shotsDir: URL {
        get {
            try? FileManager.default.createDirectory(at: shotsDirStored, withIntermediateDirectories: true)
            return shotsDirStored
        }
        set { shotsDirStored = newValue }
    }
    private static var shotsDirStored = cacheRoot.appendingPathComponent(sessionStamp)

    /// **One folder per dictation, stamped with the date and second it opened**
    /// (2026-10-01; nested inside the session's folder from 2026-09-20).
    ///
    /// A folder per dictation exists because every sentence numbers its
    /// pictures from `📸0`: in one shared folder the second sentence collided
    /// with the first and `uniqueBase` hung an unreadable `-2` on it. So `📁` in
    /// the envelope means *this sentence's artifacts*, and every picture in it
    /// is `screenshot-<n>` with nothing appended.
    ///
    /// **Flat, not `<session>/<dictation>`.** Victor, reading
    /// `$WALKIE_SHOTS/2026-09-30-23-56-21/07-20-31`: *"Shouldn't it just be the
    /// date and then the hour and the second of the start of the dictation?
    /// Why are there 2 subfolders?"* The session stamp told the agent nothing it
    /// could use, and the dictation stamp alone, with its date, is already
    /// unique. `prune` counts top-level folders, so it sees these directly.
    ///
    /// - Parameter start: when the dictation opened — its stamp names the
    ///   folder. Nil (a shutter with no sentence around it) keeps the session
    ///   folder, which is where such a picture has always gone.
    static func dictationDir(_ start: Date?) -> URL {
        guard let start = start else { return shotsDir }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HH-mm-ss"
        let dir = cacheRoot.appendingPathComponent(f.string(from: start))
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// **Where a cancelled dictation's audio waits out its five minutes.**
    ///
    /// A sibling of `shots`, not a child: `ScreenCapture.prune` walks `cacheRoot`
    /// and counts every `.jpg` under it, and a folder of WAVs inside that walk is
    /// a folder something else is already responsible for. Caches for the shots'
    /// reason — it is a staging area with an expiry measured in minutes, and the
    /// system reclaiming it early costs nothing anyone will miss.
    static var cancelledDir = cacheRoot.deletingLastPathComponent()
        .appendingPathComponent("cancelled")

    private static let queue = DispatchQueue(label: "ro.victorrentea.wispr-relay.outbox")

    static func prepare() {
        adoptLegacyHome()
        // **A kept cancellation does not survive a launch.** The five minutes are
        // held by a timer in the running process and the menu row is driven by
        // what that process remembers, so a WAV left behind by a quit or a crash
        // is a file nothing can offer him — and it is his own voice, sitting in
        // Caches, with no way to ask for it back.
        try? FileManager.default.removeItem(at: cancelledDir)
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: shotsDir, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: outboxURL.path) {
            FileManager.default.createFile(atPath: outboxURL.path, contents: Data())
        }
        retireLegacyShots()
    }

    /// The home folder was `~/.wispr-relay` until the app was renamed, and it is
    /// **moved rather than recreated**: it holds the voice corpus — 300 MB of
    /// Victor's own speech paired with transcripts, and the one thing in this app
    /// that cannot be regenerated at any price. Starting fresh beside it would
    /// have orphaned every sample.
    ///
    /// **A merge, not a rename, and that distinction was not theoretical.** The
    /// first version moved the whole folder and skipped itself if the new one
    /// already existed — which it did within the minute: the VS Code extension
    /// publishes its listener into `~/.walkie-talkie/ide/` and creates the folder
    /// doing so, and the skill's `install.sh` does the same with `mkdir -p`. Both
    /// run before the first renamed relay ever starts, so a rename-if-absent would
    /// have skipped forever and left the corpus stranded under a name nothing
    /// reads any more.
    ///
    /// So each entry moves only when the destination has no entry of that name,
    /// and a directory present on both sides is merged one level down instead of
    /// being refused whole. Nothing is ever overwritten: where both sides have a
    /// file, the new one wins and the old one is left where it is, which is the
    /// safe direction — the only files that can collide are the ones something has
    /// already written under the new name, i.e. the current truth.
    ///
    /// **A `--home` override skips it**, and that has to be checked rather than
    /// assumed: without the guard, a test instance pointed at a scratch directory
    /// would drag Victor's real corpus into it — the one folder here that cannot
    /// be regenerated, moved somewhere he would never think to look.
    ///
    /// This is the one place the old name is allowed to appear in a path, and it
    /// is here precisely so that it appears nowhere else.
    private static func adoptLegacyHome() {
        guard home == defaultHome else { return }
        let legacy = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".wispr-relay")
        guard FileManager.default.fileExists(atPath: legacy.path) else { return }
        let moved = merge(from: legacy, into: home)
        if moved > 0 { Log.info("adopted \(moved) item(s) from \(legacy.lastPathComponent)") }
        // Only when it is genuinely empty — an entry that could not move is a
        // reason to keep the folder, not to delete it.
        if (try? FileManager.default.contentsOfDirectory(atPath: legacy.path))?.isEmpty == true {
            try? FileManager.default.removeItem(at: legacy)
        }
    }

    /// Moves everything in `source` into `destination`, recursing only where a
    /// directory of the same name exists on both sides. Returns how many entries
    /// actually moved.
    @discardableResult
    private static func merge(from source: URL, into destination: URL) -> Int {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(atPath: source.path) else { return 0 }
        try? fm.createDirectory(at: destination, withIntermediateDirectories: true)

        var moved = 0
        for name in entries {
            let from = source.appendingPathComponent(name)
            let to = destination.appendingPathComponent(name)
            var fromIsDir: ObjCBool = false
            var toIsDir: ObjCBool = false
            fm.fileExists(atPath: from.path, isDirectory: &fromIsDir)

            guard fm.fileExists(atPath: to.path, isDirectory: &toIsDir) else {
                if (try? fm.moveItem(at: from, to: to)) != nil { moved += 1 }
                else { Log.error("could not move \(from.path)") }
                continue
            }
            guard fromIsDir.boolValue, toIsDir.boolValue else { continue }
            moved += merge(from: from, into: to)
            if (try? fm.contentsOfDirectory(atPath: from.path))?.isEmpty == true {
                try? fm.removeItem(at: from)
            }
        }
        return moved
    }

    /// Shots used to live in `~/.wispr-relay/shots`, and moving them to Caches
    /// left the old pile behind with **nothing that would ever clean it**.
    ///
    /// `ScreenCapture.prune` walks `cacheRoot` and only `cacheRoot`, so the cap
    /// of 300 has never applied there; Storage Management and every cleaner tool
    /// reach Caches and not a dotfolder in `$HOME`; and nothing writes there any
    /// more, so it cannot even shrink by being overwritten. Measured before this
    /// was written: **382 MB in 209 retina JPGs**, going back to the first day
    /// the relay ran, sitting where no amount of tidying would find them.
    ///
    /// **To the Trash, not to `rm`.** Old outbox lines still name these files,
    /// and a picture Victor might still want to open is not something to delete
    /// out from under him on a launch he did not ask a question with. The Trash
    /// is also literally the answer he asked for — they go when he empties it —
    /// and it is the one destination that needs no new habit.
    ///
    /// One-shot by nature: nothing recreates the folder, so the second launch
    /// finds nothing to do.
    private static func retireLegacyShots() {
        let legacy = home.appendingPathComponent("shots")
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: legacy.path, isDirectory: &isDir),
              isDir.boolValue else { return }

        let files = (try? FileManager.default.contentsOfDirectory(
            at: legacy, includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles])) ?? []
        let bytes = files.reduce(0) { sum, url in
            sum + ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        do {
            try FileManager.default.trashItem(at: legacy, resultingItemURL: nil)
            Log.info("retired the pre-Caches shot folder to the Trash — \(files.count) file(s), \(bytes / 1_048_576) MB")
        } catch {
            Log.error("could not retire \(legacy.path): \(error)")
        }
    }

    /// `kind` is one of `dictation` / `typed` / `screenshot` / `selection`.
    /// `text` carries the message; `selection` the screen text stashed before
    /// dictation started (nil when there was none); `paths` any screenshots that
    /// belong to this message — always an array, because shots taken while
    /// dictating are delivered together with that dictation.
    /// `screen` is the automatic capture of the display Victor was looking at
    /// when he started talking — offered as context to consult if the words need
    /// it, as opposed to `paths`, which are shots he deliberately took.
    /// `elements` are the DOM nodes he ⌘-clicked in Chrome while this message was
    /// being assembled: each one is a CSS selector plus what the thing said, so
    /// "this button" in the transcript has something to resolve to.
    /// `selections` are highlights he made **later in the same dictation**, each
    /// `{at, seconds, text, in}` — `at` as `m:ss` from the moment he started
    /// talking, `seconds` the same offset as a number (added 2026-09-13, because
    /// `m:ss` is for reading and arithmetic on it is a parser), and `in` the
    /// window the highlight was read in, the same reading `sources` carries for
    /// a frame.
    ///
    /// `selection` above is untouched and still carries the first one, so
    /// nothing that reads this queue today has to learn a key to keep working —
    /// which matters, because the `relay` skill documents these fields by name.
    /// A reader that wants the whole sequence takes `selections`; one that wants
    /// the subject takes `selection`, exactly as before.
    /// **ISO-8601 with milliseconds**, for every stamp the test surface answers
    /// in (`/test/state`, `/test/sink`, the `delivery` field).
    ///
    /// Deliberately *not* the formatter behind the outbox line's own `ts`, which
    /// has been second-resolution since the first line was written and is
    /// documented by name in the `relay` skill. The two failures these routes
    /// exist for are hundreds of milliseconds apart — a second-resolution stamp
    /// cannot order a settle against the click that landed inside it.
    static func iso(_ date: Date) -> String { isoFormatter.string(from: date) }
    /// The inverse of `iso`, for a stamp read back (the restart gate's clocks).
    static func parseISO(_ text: String) -> Date? { isoFormatter.date(from: text) }

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func send(kind: String,
                     text: String? = nil,
                     selection: String? = nil,
                     /// **Where in the dictation the frozen selection was read**,
                     /// in seconds, and the window it was read in — the two facts
                     /// the envelope started printing on 2026-09-13.
                     ///
                     /// Beside `selection` rather than inside it: that field is a
                     /// bare string, documented by name in the `relay` skill, and
                     /// a reader that wants the words must not have to learn a
                     /// shape to keep getting them. `selectionAt` is 0 for the
                     /// ordinary case — the highlight he already had when he
                     /// started talking — and only differs when the dictation
                     /// opened with nothing selected and the subject arrived a
                     /// few seconds late.
                     selectionAt: TimeInterval? = nil,
                     selectionIn: String? = nil,
                     selections: [[String: Any]] = [],
                     paths: [String] = [],
                     screen: String? = nil,
                     /// File name → what was in front when that frame was taken,
                     /// `Chrome — Gmail – Inbox` / `IntelliJ IDEA — OwnerController.java`.
                     /// Keyed by the **base name** rather than the full path: the
                     /// folder is already in `paths` and `screen`, and repeating
                     /// it as a JSON key would double the longest string in the
                     /// line to say nothing new.
                     sources: [String: String] = [:],
                     app: String? = nil,
                     elements: [[String: Any]] = [],
                     /// The assembled envelope exactly as it was delivered to the
                     /// terminal — `AppDelegate.terminalLine`. Carried since
                     /// 2026-09-04 so the Message Log's Copy button can put *the
                     /// same string* ⌘⇧P would paste on the clipboard, byte for
                     /// byte, rather than re-assembling it from the parts.
                     line: String? = nil,
                     /// **How these words got here and where they went** —
                     /// `{"via", "kind", "to", "at"}`, since 2026-09-13.
                     ///
                     /// It records, it never decides: `via` is which of the four
                     /// deliveries produced the text (Wispr's ⌘V, Wispr's own
                     /// `History` row, the pasteboard, the local model — or
                     /// `test` for a fabricated one), `kind` is the
                     /// `DictationDelivery` case, and `to` is the destination as
                     /// it was resolved at `commit`. Two failures on 2026-09-13
                     /// were both *the words landed somewhere else*, and nothing
                     /// written down could tell one route from another
                     /// afterwards.
                     delivery: [String: Any]? = nil,
                     /// **What the transcript lost** (`VoiceAffect.Report.json`,
                     /// 2026-09-27): `{pauses, fillers, restarts, rate, verdict, …}`,
                     /// filed for later study. The corpus row gets nothing.
                     affect: [String: Any]? = nil) {
        // The photo run files nothing in the real outbox: its quit wrote a
        // `session_end` ("user closed the relay") for an app still running.
        guard !RelayWindow.shooting else { return }
        var obj: [String: Any] = [
            "ts": ISO8601DateFormatter().string(from: Date()),
            "kind": kind,
            // Which session this belongs to — `folder@branch`, exactly what the
            // overlay is showing on screen and what the agent sees in its own
            // status line. One outbox is shared by whoever is watching it, and a
            // message with no return address is a message the wrong agent can act
            // on: this already happened once, a dictation about one project
            // arriving in a queue nobody was reading for it.
            "session": SessionLabel.value,
        ]
        if let text = text, !text.isEmpty { obj["text"] = text }
        if let selection = selection, !selection.isEmpty {
            obj["selection"] = selection
            if let at = selectionAt { obj["selectionAt"] = Int(at.rounded()) }
            if let source = selectionIn, !source.isEmpty { obj["selectionIn"] = source }
        }
        if !selections.isEmpty { obj["selections"] = selections }
        if !paths.isEmpty { obj["paths"] = paths }
        if let screen = screen { obj["screen"] = screen }
        if !sources.isEmpty { obj["sources"] = sources }
        if let app = app, !app.isEmpty { obj["app"] = app }
        if !elements.isEmpty { obj["elements"] = elements }
        if let line = line, !line.isEmpty { obj["line"] = line }
        if let delivery = delivery, !delivery.isEmpty { obj["delivery"] = delivery }
        if let affect = affect, !affect.isEmpty { obj["affect"] = affect }

        queue.async {
            var obj = obj
            stampTitle(&obj)
            // JSONSerialization (never string interpolation): dictated text and
            // screen selections are arbitrary and would otherwise forge JSON.
            guard var data = try? JSONSerialization.data(withJSONObject: obj, options: [.withoutEscapingSlashes]) else { return }
            data.append(0x0A)
            guard let handle = try? FileHandle(forWritingTo: outboxURL) else {
                Log.error("outbox unavailable at \(outboxURL.path)")
                return
            }
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
            Log.info("→ sent \(kind) (\(data.count) bytes)")
        }
    }

    /// **Which session it went to, by the name he knows it by** (2026-11-25,
    /// Victor: *"zi și cărei sesiune trimiteai (titlul sesiunii)"*). `to` says
    /// `terminal:ttys004`, which nobody recognises a day later, and the tty is
    /// reused by the next tab anyway. The tab's title at the moment of sending
    /// — `✳ workspace — Taste volum în share Zoom` — is what Prompt Log shows.
    ///
    /// Read here, on the outbox's own queue: `liveTitles` is one `osascript`
    /// (~0.5 s with twenty tabs), and nothing waits on this write. Not in tests:
    /// a test process has no business asking the real Terminal anything.
    static func stampTitle(_ obj: inout [String: Any]) {
        guard Log.testScratch == nil,
              var delivery = obj["delivery"] as? [String: Any], delivery["title"] == nil,
              let to = delivery["to"] as? String, to.hasPrefix("terminal:ttys") else { return }
        let tty = String(to.dropFirst("terminal:".count))
        let titles = TerminalBinding.liveTitles().merging(OrcaBridge.liveTitles()) { terminal, _ in terminal }
        guard let title = titles[tty], !title.isEmpty else { return }
        delivery["title"] = title
        obj["delivery"] = delivery
    }
}

/// Every line goes to stderr **and** to `~/.walkie-talkie/relay.log`.
///
/// **The file half was added on 2026-08-28, and it closed a hole that had been
/// open since the app started at login.** Logging was stderr only, and the file
/// existed only because whatever launched the relay redirected stderr into it —
/// true of the old per-session launcher, false of `open`, of Finder, and of the
/// login item the app now is. So the app that runs all day wrote nothing at all,
/// and `relay.log` sat there looking current while being hours stale: worse than
/// no log, because it answers questions about a session that ended long ago.
/// Every "why did that not work?" since has been unanswerable for want of two
/// lines the app was already producing.
///
/// Stamped, unlike the old lines: the file now spans days rather than one
/// session, so "when" is the first thing asked of any line in it.
enum Log {
    static func info(_ msg: String)  { write("[relay] \(msg)") }
    static func error(_ msg: String) { write("[relay] ⚠️ \(msg)") }

    private static let lock = NSLock()

    /// Opened once, appended to for the life of the process. Failing to open it
    /// is not worth reporting anywhere — the only place a complaint could go is
    /// the log that could not be opened.
    /// **Never the live app's log under `swift test`** (2026-11-25). `file` opens
    /// once, at the first line any test logs — long before the one test class
    /// that moved `Outbox.home` ran — so every test's lines went into the
    /// installed app's `relay.log`: 88 fake `mic lane: open 9 did not finish …
    /// abandoned` lines, word for word a real CoreAudio incident, read later as
    /// the app's behaviour. Decided here, at the open, for the whole bundle.
    static let fileURL: URL = (testScratch ?? Outbox.home).appendingPathComponent("relay.log")

    /// `$TMPDIR/walkie-tests` inside an XCTest bundle, nil in the app: where a
    /// test process puts what would otherwise land in the live home.
    static let testScratch: URL? = NSClassFromString("XCTestCase") != nil
        ? FileManager.default.temporaryDirectory.appendingPathComponent("walkie-tests")
        : nil

    private static let file: FileHandle? = {
        let url = fileURL
        let fm = FileManager.default
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // **`O_APPEND`, not a seek to the end** (2026-10-21). A handle that seeks
        // once writes at its own offset forever after, so a second process on the
        // same file — a photo run, a test build — wrote over the installed app's
        // lines and the app over its: the 17:07 shoot's first lines were
        // overwritten and the next one starts mid-stamp, `0-21 17:07:18`.
        // With `O_APPEND` every write lands at the end of the file as it is then.
        let fd = open(url.path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard fd >= 0 else { return nil }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }()

    private static let clock: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MM-dd HH:mm:ss"
        return f
    }()

    private static func write(_ line: String) {
        let stamped = "\(clock.string(from: Date())) \(line)\n"
        let data = Data(stamped.utf8)
        FileHandle.standardError.write(data)
        lock.lock()
        file?.write(data)
        lock.unlock()
    }
}
