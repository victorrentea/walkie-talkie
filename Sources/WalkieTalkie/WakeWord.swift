import Foundation

/// **"Hey Claude" — the wake word** (2026-11-12, Victor: *"să facem Hey Claude
/// și apoi … I have a question … modul de întrebare … Dacă nu auzi, I have a
/// question, … să faci direct treaba într-un terminal nou"*).
///
/// This class only keeps `helpers/wake_word.py` alive and turns its stdout into
/// events; what a wake *means* is `AppDelegate`'s (`onWake`): a new session in
/// `~/workspace`, or a ⚡ quick question when the words open with *I have a
/// question*. The helper is a child of the app, so the microphone grant is the
/// app's; it runs in its own venv (`~/.walkie-talkie/wake/venv`) so its
/// openWakeWord + onnxruntime never move the whisper helper's numpy.
///
/// Set up once:
///
///     uv venv --python 3.12 ~/.walkie-talkie/wake/venv
///     uv pip install --python ~/.walkie-talkie/wake/venv/bin/python3 openwakeword sounddevice soundfile
///     curl -L -o ~/.walkie-talkie/wake/hey_claude.onnx \
///          https://huggingface.co/gdiamos/hey-claude/resolve/main/hey_claude.onnx
///
/// Missing any of those, `start()` logs which and does nothing — the app is
/// unchanged without it.
final class WakeWord {

    static let shared = WakeWord()

    enum Event {
        case ready(device: String)
        /// A detector's hit, before the decode's verdict (2026-11-27): `wake`
        /// (same `id`) or `rejected` follows within ~2 s.
        case candidate(score: Double, word: String, id: String?)
        /// `id`: the helper's name for this wake — its audio in `santa/triggers/`.
        case wake(score: Double, word: String, id: String?)
        /// A detector fired and the decode of its audio did not end in the
        /// phrase (`confirm`): no wake. `heard` = what the decoder wrote.
        case rejected(score: Double, word: String, id: String?, heard: String)
        case speech
        /// `head`: the first seconds from the wake on, gapless — what decides
        /// question or task (the app's own take opens later). `voiced`: seconds.
        case silence(head: String?, voiced: Double)
        case timeout
        case error(String)
    }

    /// On main.
    var onEvent: ((Event) -> Void)?

    // MARK: - The switch

    /// **`WT_WAKE_WORD`** (environment, then `elevenlabs.env`), then the menu's
    /// `wakeWord` default. **On** unless one says off.
    static var enabled: Bool {
        get {
            if let raw = ProcessInfo.processInfo.environment["WT_WAKE_WORD"] ?? ElevenLabsSource.fileValue("WT_WAKE_WORD") {
                return !["0", "false", "off", "no"].contains(raw.lowercased())
            }
            return UserDefaults.standard.object(forKey: "wakeWord") as? Bool ?? true
        }
        set { UserDefaults.standard.set(newValue, forKey: "wakeWord") }
    }

    /// **Never on battery** (2026-11-13, Victor: *"nu e nevoie de wake word pe
    /// baterie. Disabled by default și gri în meniu (ne-enablabil)"*): the
    /// helper holds the microphone open and runs two models all the time.
    /// The switch keeps its value; on battery it is simply not obeyed, the
    /// menu row is grey, and the helper comes back with the charger
    /// (`AppDelegate.syncWakeWordToPower`). No override — not the menu, not
    /// `WT_WAKE_WORD`.
    static var listens: Bool {
        listens(enabled: enabled, onBattery: BatteryFx.onBattery, override: batteryOverride)
    }
    static func listens(enabled: Bool, onBattery: Bool, override: Bool = false) -> Bool {
        enabled && (!onBattery || override)
    }

    /// **On battery anyway, until the next unplug** (2026-11-27, Victor: *"For
    /// testing, please make sure that I can enable the wake word on battery as
    /// well, resetting … this flag once I go from power to battery next time"*).
    /// Clicking a wake row on battery sets it (the `wakeOnBattery` default, so a
    /// restart keeps it); it holds through the charger and is cleared by the
    /// next AC → battery flip the app sees (`AppDelegate.syncWakeWordToPower`).
    static var batteryOverride: Bool {
        get { UserDefaults.standard.bool(forKey: "wakeOnBattery") }
        set { UserDefaults.standard.set(newValue, forKey: "wakeOnBattery") }
    }

    /// One row since 2026-12-16 (Victor: *"merge these two menu entries … Wake on Hey Claude,
    /// and Hey Claude opens Claude Desktop voice"*) — the `Hey Claude opens Claude Desktop voice`
    /// row is gone. `WT_CLAUDE_VOICE=0` still sends the wake to a new Claude Code session; the
    /// title says so then. No 👂 (Victor 2026-12-04). Both phrases named again the same evening
    /// (Victor: *"trebuie în continuare să ai ca wake word Hey Santa … pun în meniu Hey Claude
    /// slash Santa"*): the one-row title had dropped Santa, and with the wake held on battery
    /// it read as if Santa had stopped working.
    static var menuTitle: String {
        ClaudeVoice.enabled ? "Wake on \"Hey Claude / Santa\" → Claude Desktop voice"
                            : "Wake on \"Hey Claude / Santa\" → new Claude Code session"
    }

    /// `WT_WAKE_THRESHOLD`, 0…1. 0.5 is the model card's; fitted to his voice
    /// in `evals/wake-word/`.
    static var threshold: Double {
        let raw = ProcessInfo.processInfo.environment["WT_WAKE_THRESHOLD"] ?? ElevenLabsSource.fileValue("WT_WAKE_THRESHOLD")
        return raw.flatMap(Double.init).map { min(max($0, 0.05), 0.99) } ?? 0.5
    }

    static var home: URL { URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".walkie-talkie/wake") }
    static var python: String { ProcessInfo.processInfo.environment["WT_WAKE_PYTHON"] ?? home.appendingPathComponent("venv/bin/python3").path }
    static var model: String { ProcessInfo.processInfo.environment["WT_WAKE_MODEL"] ?? home.appendingPathComponent("hey_claude.onnx").path }
    /// **"Hey Santa"** (2026-11-12, Victor: *"I think it's more sound, easy to
    /// hear"*) — a Whisper-encoder detector trained on his corpus
    /// (`evals/wake-word/train_whisper_wake.py`), beside the openWakeWord one.
    static var santaModel: String { ProcessInfo.processInfo.environment["WT_SANTA_MODEL"] ?? home.appendingPathComponent("hey_santa_whisper.npz").path }
    /// `WT_SANTA_THRESHOLD` — fitted in `evals/wake-word/README.md`.
    static var santaThreshold: Double {
        let raw = ProcessInfo.processInfo.environment["WT_SANTA_THRESHOLD"] ?? ElevenLabsSource.fileValue("WT_SANTA_THRESHOLD")
        return raw.flatMap(Double.init).map { min(max($0, 0.05), 0.999) } ?? 0.6
    }

    /// **A wake is a transcript, not a score** (2026-11-16, Victor: *"s-a mai
    /// activat astăzi aiurea wake word"* — eight wakes that day, none said; 37
    /// of the 41 kept were talk scoring 0.60–1.00, after two retrains). The
    /// helper decodes the 3 s around a detector's hit with this faster-whisper
    /// size and wakes only when the text ends in *hey <word>*
    /// (`helpers/wake_word.py --confirm`; numbers in `evals/wake-word/README.md`).
    /// `WT_WAKE_CONFIRM`: a size (`base`, the default), or `off` for the
    /// detectors alone.
    static var confirm: String? {
        confirm(raw: ProcessInfo.processInfo.environment["WT_WAKE_CONFIRM"] ?? ElevenLabsSource.fileValue("WT_WAKE_CONFIRM"))
    }
    static func confirm(raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespaces).lowercased(), !raw.isEmpty else { return "base" }
        return ["0", "false", "off", "no"].contains(raw) ? nil : raw
    }

    // MARK: - The helper

    private let queue = DispatchQueue(label: "wake-word")
    private var process: Process?
    private var stdin: FileHandle?
    private var device = ""
    private var wanted = false
    private var restarts = 0
    private var deviceWatch: DispatchSourceTimer?

    var isRunning: Bool { queue.sync { process?.isRunning == true } }

    /// Idempotent; off main (it resolves the microphone, a `coreaudiod` round trip).
    func start() {
        queue.async { [self] in
            wanted = true
            launch()
            watchDevice()
        }
    }

    func stop() {
        queue.async { [self] in
            wanted = false
            deviceWatch?.cancel()
            deviceWatch = nil
            terminate()
        }
    }

    /// The app is dictating: no wake fires, the end-of-speech watch keeps going.
    func pause() { send("pause") }
    func resume() { send("resume") }

    /// The last `pause`/`resume`, on `queue`: the state lives in the helper, and
    /// a relaunched one (a new microphone, a crash) starts unpaused — `launch`
    /// replays it.
    private var paused = false

    private func send(_ word: String) {
        queue.async { [self] in
            if word == "pause" { paused = true } else if word == "resume" { paused = false }
            try? stdin?.write(contentsOf: Data((word + "\n").utf8))
        }
    }

    private static var script: String? {
        var candidates: [String] = []
        if let res = Bundle.main.resourcePath { candidates.append(res + "/wake_word.py") }
        var dir = URL(fileURLWithPath: CommandLine.arguments[0],
                      relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
            .standardizedFileURL.resolvingSymlinksInPath().deletingLastPathComponent()
        for _ in 0..<4 {
            candidates.append(dir.appendingPathComponent("helpers/wake_word.py").path)
            dir = dir.deletingLastPathComponent()
        }
        return candidates.first { FileManager.default.fileExists(atPath: $0) }
    }

    /// The input the relay would record through, by name — the helper opens it
    /// by a substring of that name.
    private static func resolvedDevice() -> String {
        InputDevice.resolve().device?.name ?? ""
    }

    private func launch() {
        guard wanted, process?.isRunning != true else { return }
        let fm = FileManager.default
        guard let script = Self.script else { Log.error("👂 wake word: wake_word.py not found beside the binary"); return }
        guard fm.isExecutableFile(atPath: Self.python) else {
            Log.info("👂 wake word off — no venv at \(Self.python) (see WakeWord.swift for the setup)")
            return
        }
        let claude = fm.fileExists(atPath: Self.model), santa = fm.fileExists(atPath: Self.santaModel)
        guard claude || santa else {
            Log.info("👂 wake word off — no model (\(Self.model), \(Self.santaModel))")
            return
        }
        device = Self.resolvedDevice()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: Self.python)
        var args = ["-I", script, "--device", device]
        if claude { args += ["--model", Self.model, "--threshold", String(Self.threshold)] }
        if santa { args += ["--whisper-wake", Self.santaModel, "--whisper-threshold", String(Self.santaThreshold)] }
        let confirm = Self.confirm
        if let confirm { args += ["--confirm", confirm] }
        p.arguments = args
        let input = Pipe(), output = Pipe(), errors = Pipe()
        p.standardInput = input
        p.standardOutput = output
        p.standardError = errors
        var buffer = Data()
        output.fileHandleForReading.readabilityHandler = { [weak self] h in
            let chunk = h.availableData
            guard !chunk.isEmpty else { h.readabilityHandler = nil; return }
            buffer.append(chunk)
            while let nl = buffer.firstIndex(of: 0x0A) {
                let line = buffer.subdata(in: buffer.startIndex..<nl)
                buffer.removeSubrange(buffer.startIndex...nl)
                self?.handle(line)
            }
        }
        // onnxruntime and openWakeWord warn on stderr; only the last lines matter
        // if it dies.
        var tail = ""
        errors.fileHandleForReading.readabilityHandler = { h in
            let chunk = h.availableData
            guard !chunk.isEmpty else { h.readabilityHandler = nil; return }
            tail = String((tail + (String(data: chunk, encoding: .utf8) ?? "")).suffix(600))
        }
        p.terminationHandler = { [weak self] proc in
            guard let self else { return }
            self.queue.async {
                guard self.process === proc else { return }
                self.process = nil
                self.stdin = nil
                guard self.wanted else { return }
                self.restarts += 1
                let wait = min(60.0, 2.0 * Double(self.restarts))
                Log.error("👂 wake word helper exited (\(proc.terminationStatus)) — again in \(Int(wait)) s; stderr: \(tail.suffix(200))")
                self.queue.asyncAfter(deadline: .now() + wait) { self.launch() }
            }
        }
        do {
            try p.run()
        } catch {
            Log.error("👂 wake word helper did not start: \(error)")
            return
        }
        process = p
        stdin = input.fileHandleForWriting
        if paused { try? stdin?.write(contentsOf: Data("pause\n".utf8)) }
        Log.info("👂 wake word helper up (pid \(p.processIdentifier)) on \(device.isEmpty ? "the default input" : device)"
                 + (claude ? " — hey claude ≥ \(Self.threshold)" : "") + (santa ? " — hey santa ≥ \(Self.santaThreshold)" : "")
                 + (confirm.map { " — each confirmed by a \($0) decode" } ?? " — unconfirmed"))
    }

    private func terminate() {
        guard let p = process else { return }
        process = nil
        try? stdin?.write(contentsOf: Data("quit\n".utf8))
        stdin = nil
        let pid = p.processIdentifier
        queue.asyncAfter(deadline: .now() + 1) { if p.isRunning { kill(pid, SIGTERM) } }
    }

    /// The microphone can change under it (a receiver plugged in, a pick in
    /// either app's menu); every 10 s the resolver is asked again and a
    /// different answer restarts the helper on it.
    private func watchDevice() {
        guard deviceWatch == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 10, repeating: 10)
        t.setEventHandler { [weak self] in
            guard let self, self.wanted, self.process != nil else { return }
            let now = Self.resolvedDevice()
            if now != self.device {
                Log.info("👂 wake word: microphone \(self.device) → \(now) — restarting the helper")
                self.terminate()
                self.queue.asyncAfter(deadline: .now() + 1.2) { self.launch() }
            }
        }
        t.resume()
        deviceWatch = t
    }

    private func handle(_ line: Data) {
        guard let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let name = obj["event"] as? String else { return }
        let event: Event
        switch name {
        case "ready":
            queue.async { self.restarts = 0 }
            event = .ready(device: obj["device"] as? String ?? "")
        case "wake":
            if let heard = obj["heard"] as? String {
                Log.info(String(format: "👂 the decode confirms it — heard \"%@\" (%.2f s)", heard, obj["took"] as? Double ?? 0))
            }
            event = .wake(score: obj["score"] as? Double ?? 0, word: obj["word"] as? String ?? "hey claude", id: obj["id"] as? String)
        case "candidate":
            event = .candidate(score: obj["score"] as? Double ?? 0, word: obj["word"] as? String ?? "", id: obj["id"] as? String)
        case "rejected":
            event = .rejected(score: obj["score"] as? Double ?? 0, word: obj["word"] as? String ?? "", id: obj["id"] as? String,
                              heard: obj["heard"] as? String ?? "")
        case "speech": event = .speech
        case "silence": event = .silence(head: obj["head"] as? String, voiced: obj["voiced"] as? Double ?? 0)
        case "timeout": event = .timeout
        default: event = .error(obj["error"] as? String ?? name)
        }
        DispatchQueue.main.async { self.onEvent?(event) }
    }

    // MARK: - What became of each wake

    /// **Every wake's outcome, kept beside its audio** (2026-11-13, Victor:
    /// *"dacă se aude wake word și apoi nu mai se aude nimic … sau să întrerupă
    /// repede acea sesiune … ăla e clar semnal că nu a fost wake word-ul"*).
    /// One JSON line per wake in `santa/outcomes.jsonl`, `id` = the trigger's
    /// file name in `santa/triggers/`: `silent` (nothing said after it),
    /// `cancelled` (by hand, `after` seconds later), `session` / `question`
    /// (the words went somewhere), `busy` / `refused` (never opened a sentence),
    /// `rejected` (the decode did not hear the phrase — no wake, `text` = what it heard),
    /// `lost` (the take ended some other way). The trainer reads it
    /// (`evals/wake-word/train_whisper_wake.py`): silent and cancelled are the
    /// false wakes.
    static var outcomes: URL { home.appendingPathComponent("santa/outcomes.jsonl") }

    static func note(id: String?, word: String, score: Double, outcome: String, after: Double = 0,
                     why: String? = nil, text: String? = nil, to file: URL = outcomes) {
        var line: [String: Any] = ["at": ISO8601DateFormatter().string(from: Date()), "word": word,
                                   "score": score, "outcome": outcome, "after": (after * 10).rounded() / 10]
        if let id { line["id"] = id }
        if let why { line["why"] = why }
        if let text { line["text"] = String(text.prefix(300)) }
        guard let data = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys]) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: file.path) { FileManager.default.createFile(atPath: file.path, contents: nil) }
        guard let h = try? FileHandle(forWritingTo: file) else { return }
        defer { try? h.close() }
        _ = try? h.seekToEnd()
        try? h.write(contentsOf: data + Data("\n".utf8))
    }

    // MARK: - How long the decode takes to say yes or no

    /// **The phrase the detector heard, as the chip says it** — `hey santa` →
    /// `Hey Santa` (2026-12-05).
    static func phrase(_ word: String) -> String {
        word.isEmpty ? "Hey Claude" : word.capitalized
    }

    /// **The `Hey Santa...` row's bar fills over the time the decode usually
    /// takes** (2026-12-05, Victor: *"un fel de progress bar … care să se umple
    /// într-un timp suficient de mare ca să știm dacă într-adevăr a fost wake
    /// word-ul … estimează cam cât durează de obicei"*). From `candidate` to
    /// `wake`/`rejected` is the helper's `--confirm-after-s` (0.4 s of audio
    /// after the hit) plus the `base` decode: 0.21–0.38 s warm on AC
    /// (relay.log, 6 confirms 11-21…12-04), 1.71–2.10 s on battery beside the
    /// local model (11-27) — so ~0.6–0.8 s on AC, ~2.1–2.5 s on battery. The
    /// defaults are those p90s with a little air; once `minimumSamples`
    /// verdicts have been timed on that power source, their p90 decides.
    enum ConfirmClock {
        static let defaultAC: TimeInterval = 1.0
        static let defaultBattery: TimeInterval = 2.6
        static let keep = 30
        static let minimumSamples = 5
        static let floor: TimeInterval = 0.6
        static let ceiling: TimeInterval = 4.0

        static func key(onBattery: Bool) -> String {
            onBattery ? "wakeConfirmSecondsBattery" : "wakeConfirmSecondsAC"
        }

        /// p90 of the timed verdicts, inside `floor…ceiling`; the default until
        /// there are `minimumSamples` of them.
        static func span(samples: [Double], onBattery: Bool) -> TimeInterval {
            guard samples.count >= minimumSamples else { return onBattery ? defaultBattery : defaultAC }
            let sorted = samples.sorted()
            let index = min(sorted.count - 1, max(0, Int((Double(sorted.count) * 0.9).rounded(.up)) - 1))
            return min(max(sorted[index], floor), ceiling)
        }

        static func span(onBattery: Bool = BatteryFx.onBattery, defaults: UserDefaults = .standard) -> TimeInterval {
            span(samples: samples(onBattery: onBattery, defaults: defaults), onBattery: onBattery)
        }

        static func samples(onBattery: Bool, defaults: UserDefaults = .standard) -> [Double] {
            defaults.array(forKey: key(onBattery: onBattery)) as? [Double] ?? []
        }

        /// One candidate → verdict, timed in the app. Over 10 s is not a decode
        /// (a stalled helper) and is not kept.
        static func record(_ seconds: Double, onBattery: Bool = BatteryFx.onBattery, defaults: UserDefaults = .standard) {
            guard seconds > 0, seconds < 10 else { return }
            let kept = (samples(onBattery: onBattery, defaults: defaults) + [(seconds * 100).rounded() / 100]).suffix(keep)
            defaults.set(Array(kept), forKey: key(onBattery: onBattery))
        }
    }

    // MARK: - What the words mean

    /// **"I have a question" / "question:" opens a ⚡ question; anything else is
    /// a task for a new session** (2026-11-12; *"add another variant for ask
    /// mode: hey claude, question:"*). The opening as he says it in either
    /// language, before any other word, punctuation and case aside. Returns the
    /// words after it, or nil when the sentence does not open with it.
    static func question(in text: String) -> String? {
        // Longest first: "question" is the tail of the others.
        let openings = ["i have a question", "i've got a question", "i got a question",
                        "am o întrebare", "am o intrebare", "a question", "question", "întrebare", "intrebare"]
        let trimmed = withoutWakeWord(text)
        let folded = trimmed.folding(options: [.caseInsensitive], locale: nil)
        for opening in openings where folded.hasPrefix(opening) {
            var rest = String(trimmed.dropFirst(opening.count))
            // A whole word: "Questionable…" is a task.
            if let c = rest.first, c.isLetter { continue }
            while let c = rest.first, c == "," || c == "." || c == ":" || c == "!" || c == "?" || c == "-" || c == "—" || c.isWhitespace {
                rest.removeFirst()
            }
            return rest
        }
        return nil
    }

    /// **What is left of the opening in the app's own take**, which opens a
    /// beat after the wake and can start mid-phrase (*"…question, what time…"*,
    /// *"have a question …"*): the remnant taken off when the gapless head
    /// already said it was a question. Nothing left of it → the text as is.
    static func withoutQuestionRemnant(_ text: String) -> String {
        if let rest = question(in: text) { return rest }
        var rest = withoutWakeWord(text)
        for lead in ["have a question", "got a question", "o întrebare", "o intrebare"] {
            if rest.folding(options: [.caseInsensitive], locale: nil).hasPrefix(lead) {
                rest = String(rest.dropFirst(lead.count))
                while let c = rest.first, c == "," || c == "." || c == ":" || c == "!" || c == "?" || c == "-" || c == "—" || c.isWhitespace {
                    rest.removeFirst()
                }
                break
            }
        }
        return rest
    }

    /// The take opens after the wake fired, but the recogniser can still catch
    /// its tail — *"Claude, fix the build"*. A leading *hey claude* / *claude*
    /// (and its comma) is taken off; nothing later in the sentence is touched.
    static func withoutWakeWord(_ text: String) -> String {
        var rest = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for lead in ["hey claude", "hei claude", "hey, claude", "hey santa", "hey, santa", "hei santa", "claude", "santa"] {
            if rest.folding(options: [.caseInsensitive], locale: nil).hasPrefix(lead) {
                let after = rest.dropFirst(lead.count)
                // A whole word only: "Claudette" stays.
                if let c = after.first, c.isLetter { continue }
                rest = String(after)
                while let c = rest.first, c == "," || c == "." || c == "!" || c.isWhitespace { rest.removeFirst() }
                break
            }
        }
        return rest
    }
}
