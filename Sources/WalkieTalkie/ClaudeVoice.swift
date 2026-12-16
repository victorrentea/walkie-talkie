import AppKit
import ApplicationServices
import CoreAudio
import Foundation
import ImageIO

/// **2026-12-10, Victor: on the Retina, maximized, not full screen; the screen he was looking
/// at pasted into the chat; the radio when its microphone opens.** Step 4 below is now
/// `maximizeOnRetina` (a window in full screen is taken out of it), a step 0 grabs the screen
/// under the pointer before Claude Desktop covers it, a step 5b pastes it into the composer,
/// and `StartChime.playCallOpen` sounds when the call's microphone opens.
///
/// **"Hey Claude" opens Claude Desktop in voice mode** (2026-12-09, Victor: the wake
/// word should bring up Claude Desktop full screen, on a new chat, with voice mode —
/// voice in, voice out — already running, so he talks to Claude and can still read
/// what it writes and ask it for diagrams).
///
/// The app's own global voice shortcut (`hushedHeron`) is feature-flagged off for
/// his account, so this goes through Accessibility, chosen knowingly:
///
/// 1. `claude://claude.ai/new?surface=chat` — a new chat (no URL starts voice);
/// 2. Claude Desktop frontmost with a window (≤ `frontWait`);
/// 3. `AXManualAccessibility` on its application element — Electron builds the
///    tree lazily, and without it there is no button to find. **Never done to VS
///    Code** (`terminal-binding.md`); fine for Claude Desktop;
/// 4. `AXFullScreen` true on its main window, unless it is already;
/// 5. the button labelled `Use voice mode`, found by walking the window's tree
///    (bounded; retried while the page loads), pressed with `AXPress`.
///
/// Any step that fails flashes what failed and touches nothing else. From the
/// start of the flow to the call's end the app is **busy**: the wake word paused,
/// Walkie's own sounds silent (`StartChime`, `SentSound`), every Walkie dictation
/// refused with a flash (both apps would hear him). The call's end is read off
/// CoreAudio: Claude Desktop's processes hold an input (`kAudioProcessPropertyIsRunningInput`
/// on every audio process object whose bundle id starts with `bundleID`, as
/// `WisprWatch` does for Wispr) — on while it runs, over when it has been off for
/// `CallWatch.quietEnds`, or when Claude Desktop quits.
final class ClaudeVoice {

    static let shared = ClaudeVoice()

    // MARK: - The switch

    /// **`WT_CLAUDE_VOICE`** (environment, then `elevenlabs.env`). **On** unless one says off.
    /// **No menu row since 2026-12-16** (Victor: *"I don't need two entries … merge"*): the wake
    /// row alone, `Wake on "Hey Claude / Santa" → Claude Desktop voice`. The row's old default
    /// (`wakeOpensClaudeVoice`) is no longer read — a stale *off* there had the wake word
    /// open a Claude Code session behind a menu that no longer says so.
    static var enabled: Bool {
        if let raw = ProcessInfo.processInfo.environment["WT_CLAUDE_VOICE"] ?? ElevenLabsSource.fileValue("WT_CLAUDE_VOICE") {
            return !["0", "false", "off", "no"].contains(raw.lowercased())
        }
        return true
    }

    static let bundleID = "com.anthropic.claudefordesktop"
    static let newChatURL = URL(string: "claude://claude.ai/new?surface=chat")!
    static let appPath = "/Applications/Claude.app"

    // MARK: - Pure: which button, which page

    static func normalized(_ s: String) -> String {
        s.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// The composer's voice button: `Use voice mode` in its description, title or help.
    static func isStartButton(labels: [String]) -> Bool {
        labels.contains { normalized($0) == "use voice mode" }
    }

    /// The buttons that end a running voice mode. Their labels were not known when
    /// this was written; the desk route lists every voice-ish label after a press
    /// (`voiceLabels`) so this list can be held to what the app really says.
    /// **`Stop` is the one measured** (2026-12-09, the first live trial: voice mode
    /// shows `Turn off microphone` and `Stop`; `Stop` ended it and the composer came
    /// back) — generic, so only the desk's `end` presses anything from this list.
    static let endLabels: Set<String> = ["stop", "end voice mode", "stop voice mode", "exit voice mode",
                                         "end voice", "end call", "end voice chat", "leave voice mode",
                                         "close voice mode", "end conversation"]
    static func isEndButton(labels: [String]) -> Bool {
        labels.contains { endLabels.contains(normalized($0)) }
    }

    /// **Voice mode's microphone switch** (2026-12-14, the DJI Link button's mute). `Turn off
    /// microphone` is the one measured (2026-12-09); the label it turns into is not, so its
    /// likely spellings are here and each press logs the page's voice labels to hold the list
    /// to what the app says. The label says the state: the button found is the truth even when
    /// he clicked it by hand in between.
    enum MicButton: Equatable { case mutes, unmutes }
    static let muteLabels: Set<String> = ["turn off microphone", "turn off mic", "mute microphone", "mute mic", "mute"]
    static let unmuteLabels: Set<String> = ["turn on microphone", "turn on mic", "unmute microphone", "unmute mic", "unmute"]
    static func micButton(labels: [String]) -> MicButton? {
        for l in labels.map(normalized) {
            if muteLabels.contains(l) { return .mutes }
            if unmuteLabels.contains(l) { return .unmutes }
        }
        return nil
    }

    /// Worth listing in a report: any label that speaks of voice.
    static func isVoiceish(_ label: String) -> Bool {
        let n = normalized(label)
        return n.contains("voice") || n.contains("microphone") || n.contains("mute")
    }

    /// The web area holding the button is the new chat (`…/new…`). A page with no
    /// URL Accessibility can read is taken on trust; one that is another chat is not
    /// — its voice button would start voice in the wrong conversation.
    static func pageIsNewChat(url: String?) -> Bool {
        guard let url, !url.isEmpty else { return true }
        guard let path = URL(string: url)?.path else { return true }
        return path == "/new" || path.hasPrefix("/new/") || path == "/"
    }

    // MARK: - Pure: the call, read off the microphone

    /// One tick at a time: is Claude Desktop's input running, is it still alive.
    /// The clock is the caller's (`now`), so the tests drive it.
    struct CallWatch {
        enum Event: Equatable {
            case micOpened(after: Double)
            case ended(String)
        }
        let startedAt: Double
        /// The press to the microphone opening.
        var openWithin: Double = 15
        /// Off this long = the call is over.
        var quietEnds: Double = 2
        private(set) var micSeenAt: Double?
        private(set) var quietSince: Double?
        private(set) var over = false

        init(startedAt: Double, openWithin: Double = 15, quietEnds: Double = 2) {
            self.startedAt = startedAt
            self.openWithin = openWithin
            self.quietEnds = quietEnds
        }

        var onCall: Bool { micSeenAt != nil && !over }
        private(set) var wasMuted = false
        /// After an unmute the microphone gets this much more than `quietEnds` to come back.
        static let unmuteGrace: Double = 3

        /// `muted`: he turned Claude's microphone off with the DJI Link button (2026-12-14) —
        /// a microphone off then is the pause he asked for, not the call's end. `voiceGone`
        /// (read only while muted): voice mode's own buttons are no longer on the page, so
        /// the call was ended in Claude Desktop while it was paused.
        mutating func tick(now: Double, mic: Bool, appRunning: Bool,
                           muted: Bool = false, voiceGone: Bool = false) -> Event? {
            guard !over else { return nil }
            guard appRunning else { over = true; return .ended("Claude Desktop quit") }
            if muted, micSeenAt != nil {
                wasMuted = true
                quietSince = nil
                if voiceGone { over = true; return .ended("voice mode closed while its microphone was off") }
                return nil
            }
            if wasMuted {
                wasMuted = false
                quietSince = now + Self.unmuteGrace
            }
            guard micSeenAt != nil else {
                if mic { micSeenAt = now; return .micOpened(after: now - startedAt) }
                if now - startedAt >= openWithin {
                    over = true
                    return .ended(String(format: "its microphone did not open in %.0f s", openWithin))
                }
                return nil
            }
            if mic { quietSince = nil; return nil }
            let since = quietSince ?? now
            quietSince = since
            if since <= now, now - since >= quietEnds {
                over = true
                return .ended(String(format: "its microphone has been off for %.1f s", quietEnds))
            }
            return nil
        }
    }

    // MARK: - State

    private let queue = DispatchQueue(label: "ro.victorrentea.wispr-relay.claude-voice")
    private let lock = NSLock()
    private var _busy = false
    private var _phase = "idle"
    private var _last: [String: Any] = [:]
    private var watchTimer: DispatchSourceTimer?
    private var _muted = false
    private var _callPid: pid_t = 0
    /// 🔼 ← before the call's microphone opened (2026-12-16): the opening is dropped.
    /// Each opening (a wake, a DJI Link resume) is a generation; a cancel names the one it ends,
    /// so a flow still finishing on the queue never takes the next opening's cancel or misses its own.
    private var _gen = 0
    private var _cancelledGen = -1
    private func cancelled(_ gen: Int) -> Bool { lock.lock(); defer { lock.unlock() }; return _cancelledGen == gen }
    private func nextGen() -> Int { lock.lock(); defer { lock.unlock() }; _gen += 1; return _gen }

    /// From the flow's start to the call's end. Read from any thread.
    var isBusy: Bool { lock.lock(); defer { lock.unlock() }; return _busy }
    /// The call is on — its microphone opened (muted or not since).
    var inCall: Bool { lock.lock(); defer { lock.unlock() }; return _busy && _phase == "call" }
    /// He paused the call with the DJI Link button: Claude does not hear him.
    var isMuted: Bool { lock.lock(); defer { lock.unlock() }; return _muted }

    private func setMuted(_ on: Bool) {
        lock.lock(); let was = _muted; _muted = on; lock.unlock()
        guard was != on else { return }
        DispatchQueue.main.async { MicMuteHUD.shared.showClaude(muted: on) }
    }
    /// Walkie's own sounds stay quiet while this is on.
    static var silencing: Bool { shared.isBusy }

    var describe: [String: Any] {
        lock.lock(); defer { lock.unlock() }
        return ["enabled": Self.enabled, "busy": _busy, "phase": _phase, "muted": _muted, "last": _last]
    }

    /// On main: the chip's flash.
    var onFlash: ((String) -> Void)?

    private func setPhase(_ p: String) { lock.lock(); _phase = p; lock.unlock() }

    private func setBusy(_ on: Bool) {
        lock.lock()
        let was = _busy
        _busy = on
        lock.unlock()
        guard was != on else { return }
        if !on {
            // The call is over: no pause left to show.
            lock.lock(); let wasMuted = _muted; _muted = false; _callPid = 0; lock.unlock()
            if wasMuted { DispatchQueue.main.async { MicMuteHUD.shared.clearClaude() } }
        }
        if on { WakeWord.shared.pause() } else { WakeWord.shared.resume() }
        Log.info(on ? "🎙️☎️ busy — the wake word is paused, Walkie's sounds and dictations wait for the call"
                    : "🎙️☎️ free again — the wake word listens, Walkie dictates")
    }

    private func flash(_ text: String) {
        DispatchQueue.main.async { [weak self] in self?.onFlash?(text) }
    }

    // MARK: - The flow

    struct Step { let name: String; let ok: Bool; let ms: Int; let detail: String }

    /// Off main. `done` (on the flow's queue) gets the report, steps and timings.
    func start(why: String, done: (([String: Any]) -> Void)? = nil) {
        lock.lock()
        if _busy {
            lock.unlock()
            Log.info("🎙️☎️ \(why) — a Claude Desktop voice call is already on; nothing opened")
            done?(["ok": false, "error": "busy"])
            return
        }
        lock.unlock()
        let gen = nextGen()
        forgetPause()   // a new call: the paused one is not coming back
        setBusy(true)
        setPhase("opening")
        StartChime.startConnecting()   // static until its microphone opens (2026-12-11)
        // Where he was looking when he said it: the screen the picture is taken of.
        let mouse = NSEvent.mouseLocation
        queue.async { [weak self] in
            guard let self else { return }
            let report = self.run(why: why, mouse: mouse, gen: gen)
            self.lock.lock(); self._last = report; self.lock.unlock()
            done?(report)
        }
    }

    private func run(why: String, mouse: NSPoint, gen: Int) -> [String: Any] {
        let t0 = CFAbsoluteTimeGetCurrent()
        var steps: [Step] = []
        func ms() -> Int { Int((CFAbsoluteTimeGetCurrent() - t0) * 1000) }
        func step(_ name: String, _ ok: Bool, _ detail: String = "") {
            steps.append(Step(name: name, ok: ok, ms: ms(), detail: detail))
            Log.info("🎙️☎️ \(ok ? "✓" : "✗") \(name) at \(ms()) ms\(detail.isEmpty ? "" : " — \(detail)")")
        }
        func report(ok: Bool, error: String? = nil, extra: [String: Any] = [:]) -> [String: Any] {
            var r: [String: Any] = ["ok": ok, "why": why, "totalMs": ms(),
                                    "steps": steps.map { ["step": $0.name, "ok": $0.ok, "ms": $0.ms, "detail": $0.detail] }]
            if let error { r["error"] = error }
            return r.merging(extra) { _, new in new }
        }
        func fail(_ what: String, flash text: String) -> [String: Any] {
            step(what, false)
            StartChime.stopConnecting()
            flash("☎️ Claude voice: \(text)")
            setPhase("idle")
            setBusy(false)
            return report(ok: false, error: what)
        }

        Log.info("🎙️☎️ \(why) — opening Claude Desktop's voice mode")
        guard FileManager.default.fileExists(atPath: Self.appPath) else {
            return fail("Claude Desktop is not installed", flash: "Claude Desktop is not installed")
        }

        // 0. The screen under the pointer, before Claude Desktop covers it (2026-12-10).
        var shot: String?
        if let frame = ScreenCapture.grab(cursor: mouse) {
            shot = frame.path
            step("screenshot of the screen under the pointer", true, frame.path)
        } else {
            step("screenshot of the screen under the pointer", false, "no picture (Screen Recording?) — the chat opens without one")
        }

        // 0b. **The text highlighted at the start** (2026-12-10, Victor: *"also pick any selected
        // text at the time of start"*). Accessibility, then the ⌘C probe: the app under his hand is
        // about to lose the front anyway, so the keystroke's closing a tooltip costs nothing here.
        let window0 = WindowContext.describe()
        let selected = SelectionCapture.read()?.trimmingCharacters(in: .whitespacesAndNewlines)
        let selection = (selected?.isEmpty == false) ? selected : nil
        step("selected text", true, selection.map { "\($0.count) chars in \(window0 ?? "?")" } ?? "none")

        // 1. The new chat.
        var opened = false
        DispatchQueue.main.sync { opened = NSWorkspace.shared.open(Self.newChatURL) }
        guard opened else { return fail("the claude:// URL did not open", flash: "could not open a new chat") }
        step("new chat URL opened", true, Self.newChatURL.absoluteString)

        // 2. Frontmost, with a window.
        var pid: pid_t = 0
        var window: AXUIElement?
        let frontBy = CFAbsoluteTimeGetCurrent() + Self.frontWait
        while CFAbsoluteTimeGetCurrent() < frontBy {
            var front: String?
            var frontPid: pid_t = 0
            DispatchQueue.main.sync {
                front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
                frontPid = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
            }
            if front == Self.bundleID {
                pid = frontPid
                let app = AXUIElementCreateApplication(pid)
                AXUIElementSetMessagingTimeout(app, 1.0)
                if let w = Self.mainWindow(of: app) { window = w; break }
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        guard pid != 0, let window else {
            return fail("Claude Desktop did not come to the front with a window in \(Int(Self.frontWait)) s",
                        flash: "Claude Desktop did not come up")
        }
        step("Claude Desktop in front", true, "pid \(pid)")
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1.0)

        // 3. The lazy tree, built.
        let manual = AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        step("AXManualAccessibility", manual == .success, "AXError \(manual.rawValue)")
        guard manual == .success else { return fail("AXManualAccessibility refused", flash: "Accessibility refused") }

        // 4. Maximized on the Retina, never full screen (2026-12-10).
        let placed = Self.maximizeOnRetina(window: window, app: app)
        step("maximized on the Retina", placed.ok, placed.detail)

        // 4b. No sidebar, a standard zoom (2026-12-11) — whatever he left it at.
        let view = Self.prepareView(app: app)
        step("sidebar hidden, zoom set", view.ok, view.detail)

        // 5. The voice button, on the new chat.
        var found: AXUIElement?
        var lastWhy = "not found"
        let findBy = CFAbsoluteTimeGetCurrent() + Self.findWait
        var walks = 0
        while CFAbsoluteTimeGetCurrent() < findBy {
            walks += 1
            // The window may be replaced by the full-screen move: ask again each time.
            let w = Self.mainWindow(of: app) ?? window
            let hit = Self.find(in: w, matching: Self.isStartButton)
            if let hit {
                if Self.pageIsNewChat(url: hit.page) { found = hit.element; break }
                lastWhy = "only on another page (\(hit.page ?? "?"))"
            } else {
                lastWhy = "not in the tree yet"
            }
            Thread.sleep(forTimeInterval: 0.3)
        }
        guard let button = found else {
            return fail("no \"Use voice mode\" button — \(lastWhy) after \(walks) look(s)",
                        flash: "no voice button on the new chat")
        }
        step("voice button found", true, "\(walks) look(s)")

        // 5b. The screen he was looking at, pasted into the new chat's composer.
        if let shot {
            let pasted = Self.pasteImage(at: shot, into: app, pid: pid)
            step("screenshot pasted", pasted.ok, pasted.detail)
        }
        if let selection {
            let pasted = Self.pasteText(Self.selectionBlock(selection, in: window0), pid: pid)
            step("selected text pasted", pasted.ok, pasted.detail)
        }

        // 🔼 ← while it opened: nothing is pressed (`abortOpening` already freed Walkie).
        if cancelled(gen) {
            step("voice button pressed", false, "cancelled by 🔼 ← before the press")
            return report(ok: false, error: "cancelled")
        }

        // 6. Pressed — **found again after the paste** (2026-12-10, the first live run: the
        // attachment re-rendered the composer and the button found before it answered
        // AXError -25202, invalid element). Re-found until it presses, ≤ `findWait`.
        var press = AXUIElementPerformAction(button, kAXPressAction as CFString)
        var presses = 1
        let pressBy = CFAbsoluteTimeGetCurrent() + Self.findWait
        while press != .success, CFAbsoluteTimeGetCurrent() < pressBy {
            Thread.sleep(forTimeInterval: 0.2)
            let w = Self.mainWindow(of: app) ?? window
            guard let hit = Self.find(in: w, matching: Self.isStartButton), Self.pageIsNewChat(url: hit.page) else { continue }
            presses += 1
            press = AXUIElementPerformAction(hit.element, kAXPressAction as CFString)
        }
        guard press == .success else {
            let labels = Self.labels(in: Self.mainWindow(of: app) ?? window, where: Self.isVoiceish)
            return fail("AXPress refused (AXError \(press.rawValue)) after \(presses) tries; voice labels: \(labels.joined(separator: " | "))",
                        flash: "the voice button did not press")
        }
        step("voice button pressed", true, "\(presses) tr\(presses == 1 ? "y" : "ies")")
        setPhase("waiting for the call's microphone")

        // The call's watch; the report waits for its first verdict (≤ openWithin).
        let micGate = DispatchSemaphore(value: 0)
        var micAfter: Double?
        var endedEarly: String?
        watch(from: CFAbsoluteTimeGetCurrent(), pid: pid, gen: gen) { event in
            switch event {
            case .micOpened(let after): micAfter = after
            case .ended(let why): endedEarly = why
            }
            micGate.signal()
        }
        // **Pressed again when nothing came of it** (2026-12-16, the 10:14 misfire: one press
        // answered success — Claude Desktop had just left full screen — yet voice mode never
        // started, and the ticks ran until Victor quit Walkie). The microphone opens 0.25–0.75 s
        // after a press that took (27 calls, 2026-12-09…16); at `repressAfter` with the start
        // button still on the new chat, it is pressed once more.
        if micGate.wait(timeout: .now() + Self.repressAfter) == .timedOut, !cancelled(gen) {
            let w = Self.mainWindow(of: app) ?? window
            if let hit = Self.find(in: w, matching: Self.isStartButton), Self.pageIsNewChat(url: hit.page) {
                let again = AXUIElementPerformAction(hit.element, kAXPressAction as CFString)
                step("voice button pressed again", again == .success,
                     String(format: "no microphone %.1f s after the first press, the button still there — AXError %d",
                            Self.repressAfter, again.rawValue))
            }
            _ = micGate.wait(timeout: .now() + 16 - Self.repressAfter)
        }
        if let micAfter {
            step("the call's microphone opened", true, String(format: "%.2f s after the press", micAfter))
        } else {
            step("the call's microphone opened", false, endedEarly ?? "no verdict")
        }
        // What the page offers now (the end-call button's label, for `endLabels`).
        let labels = Self.labels(in: Self.mainWindow(of: app) ?? window, where: Self.isVoiceish)
        Log.info("🎙️☎️ voice labels on the page now: \(labels.joined(separator: " | "))")
        return report(ok: micAfter != nil, error: micAfter == nil ? (endedEarly ?? "no microphone") : nil,
                      extra: ["voiceLabels": labels, "micOpenedAfter": micAfter ?? NSNull()])
    }

    static let frontWait: TimeInterval = 8
    /// No microphone this long after the press = the press did not take (2026-12-16).
    static let repressAfter: TimeInterval = 2.5
    static let findWait: TimeInterval = 8

    // MARK: - The call's watch

    /// Polls Claude Desktop's input at 4 Hz. `first` hears the first event; the end
    /// frees the app either way.
    private func watch(from start: CFAbsoluteTime, pid: pid_t, gen: Int, first: @escaping (CallWatch.Event) -> Void) {
        var w = CallWatch(startedAt: start, quietEnds: Self.quietEnds)
        var told = false
        var objects: [AudioObjectID] = []
        var listedAt: CFAbsoluteTime = 0
        // While muted: is voice mode still on the page (every 2 s; two misses in a row = gone).
        var lookedAt: CFAbsoluteTime = 0
        var misses = 0
        lock.lock(); _callPid = pid; lock.unlock()
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "ro.victorrentea.wispr-relay.claude-voice.watch"))
        timer.schedule(deadline: .now() + 0.25, repeating: 0.25)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let now = CFAbsoluteTimeGetCurrent()
            if now - listedAt > 2 { objects = Self.claudeAudioObjects(); listedAt = now }
            let mic = objects.contains { Self.isRunningInput($0) }
            // **The kernel's table, not `NSRunningApplication`** (2026-12-09, the first live
            // trial): asked from this queue, its list came back empty 12 s into a running
            // call and the watch ended it as *Claude Desktop quit*.
            let alive = ProcessClock.isAlive(pid)
            let muted = self.isMuted
            // 🔼 ← before the microphone opened: the watch ends here, as if the call had.
            if self.cancelled(gen), !w.onCall {
                timer.cancel()
                self.lock.lock(); if self.watchTimer === timer { self.watchTimer = nil }; self.lock.unlock()
                if !told { told = true; first(.ended("cancelled by 🔼 ←")) }
                return
            }
            var voiceGone = false
            if muted, alive, now - lookedAt >= 2 {
                lookedAt = now
                misses = Self.voiceModeOnPage(pid: pid) ? 0 : misses + 1
                voiceGone = misses >= 2
            } else if !muted { misses = 0 }
            guard let event = w.tick(now: now, mic: mic, appRunning: alive, muted: muted, voiceGone: voiceGone) else { return }
            switch event {
            case .micOpened(let after):
                Log.info(String(format: "🎙️☎️ the call is on — Claude Desktop's microphone opened %.2f s after the press", after))
                self.setPhase("call")
                StartChime.stopConnecting()
                // **The radio says when Claude listens** (2026-12-10, Victor: he started talking
                // before its microphone opened) — the squelch and two rising tones of every
                // sentence's start, through the call's silencing.
                StartChime.playCallOpen()
            case .ended(let why):
                Log.info(String(format: "🎙️☎️ the call is over — %@ (%.0f s from the press)", why, now - start))
                timer.cancel()
                StartChime.stopConnecting()
                self.lock.lock(); if self.watchTimer === timer { self.watchTimer = nil }; self.lock.unlock()
                self.setPhase("idle")
                self.setBusy(false)
            }
            if !told { told = true; first(event) }
        }
        lock.lock(); watchTimer?.cancel(); watchTimer = timer; lock.unlock()
        timer.resume()
    }

    /// `WT_CLAUDE_VOICE_QUIET` seconds of no input end the call (2).
    static var quietEnds: Double {
        let raw = ProcessInfo.processInfo.environment["WT_CLAUDE_VOICE_QUIET"] ?? ElevenLabsSource.fileValue("WT_CLAUDE_VOICE_QUIET")
        return raw.flatMap(Double.init).map { min(max($0, 0.5), 30) } ?? 2
    }

    // MARK: - Desk: end the call, leave full screen

    /// Presses the end button when one is labelled (`endLabels`), and/or takes the
    /// window out of full screen. Answers the voice-ish labels on the page. Off main.
    func end(pressEnd: Bool, exitFullScreen: Bool) -> [String: Any] {
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first else {
            return ["ok": false, "error": "Claude Desktop is not running"]
        }
        let app = AXUIElementCreateApplication(running.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 1.0)
        guard let window = Self.mainWindow(of: app) else { return ["ok": false, "error": "no window"] }
        var out: [String: Any] = ["ok": true]
        out["voiceLabels"] = Self.labels(in: window, where: Self.isVoiceish)
        if !pressEnd {
            // Leave the call alone.
        } else if let hit = Self.find(in: window, matching: Self.isEndButton) {
            out["pressed"] = hit.label
            out["press"] = AXUIElementPerformAction(hit.element, kAXPressAction as CFString).rawValue
        } else {
            out["pressed"] = NSNull()
        }
        if exitFullScreen {
            out["exitFullScreen"] = AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanFalse).rawValue
        }
        Log.info("🎙️☎️ desk end: \(out)")
        return out
    }

    // MARK: - 🔼 ← in a call: Claude stops talking (2026-12-11)

    /// **🔼 ← while a call is on ends the voice, not the chat** (2026-12-11, Victor: *"un gest
    /// din mouse. Tot Cancel … Să opresc vocea doar … lasă să meargă mai departe, să lucreze
    /// dacă dau taskuri, dar să nu mai vorbească"*). Presses voice mode's own end button
    /// (`endLabels`, `Stop` measured 2026-12-09): voice mode closes, the chat stays with its
    /// composer, and the watch sees the microphone off and frees Walkie. False when no end
    /// button is on the page (the flash says so). Off main.
    @discardableResult
    func silence() -> Bool {
        if isBusy, !inCall { abortOpening(); return true }
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first else {
            flash("☎️ Claude Desktop is not running"); return false
        }
        let app = AXUIElementCreateApplication(running.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 1.0)
        guard let window = Self.mainWindow(of: app),
              let hit = Self.find(in: window, matching: Self.isEndButton) else {
            Log.info("🎙️☎️ 🔼 ← — no end button on Claude Desktop's page; nothing pressed")
            flash("☎️ No voice to stop in Claude Desktop")
            return false
        }
        let r = AXUIElementPerformAction(hit.element, kAXPressAction as CFString)
        Log.info("🎙️☎️ 🔼 ← — \"\(hit.label)\" pressed (AXError \(r.rawValue)): Claude stops talking, the chat goes on")
        guard r == .success else { flash("☎️ Claude's voice did not stop"); return false }
        // Voice mode is gone: the quiet ends the call, not the pause's page check.
        setMuted(false)
        StartChime.stopConnecting()
        VoiceDialog.chime(on: false)
        flash("🤫 Claude's voice stopped — the chat goes on")
        return true
    }

    /// **🔼 ← while voice mode is still opening** (2026-12-16, Victor: a misheard *Hey Santa*
    /// left the ticks running with nothing to stop them but Quit). Before the call's microphone
    /// opens there is no end button to press: the opening is dropped instead — the ticks stop,
    /// the flow presses nothing more, its watch ends, Walkie hears again. Claude Desktop stays
    /// where it is, on the new chat. Any thread.
    func abortOpening() {
        lock.lock()
        guard _busy, _phase != "call" else { lock.unlock(); return }
        _cancelledGen = _gen
        lock.unlock()
        Log.info("🎙️☎️ 🔼 ← — voice mode was still opening; dropped, nothing more is pressed")
        StartChime.stopConnecting()
        setPhase("idle")
        setBusy(false)
        flash("🗑️ Claude voice cancelled")
    }

    // MARK: - DJI Link in a call: Claude stops listening, the call stays (2026-12-14)

    /// **The DJI Link button pauses the call** (2026-12-14, Victor: *"doar atunci să funcționeze
    /// butonul de link de pe DJI pe post de mut … doar pe Claude Desktop să nu ne asculte … ca să
    /// pot să port o conversație cu oamenii … să-l pauzez cumva"*). Presses voice mode's own
    /// microphone switch (`micButton`) — only Claude Desktop goes deaf, the device and every other
    /// app keep hearing him. The button's label says which way it went; the HUD shows Clawd
    /// crossed out until the next press. Off main. False when there is no switch to press.
    @discardableResult
    func toggleMute() -> Bool {
        guard inCall else {
            Log.info("🎙️☎️ DJI Link — no Claude Desktop call is on yet; nothing pressed")
            return false
        }
        lock.lock(); var pid = _callPid; lock.unlock()
        if pid == 0 { pid = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first?.processIdentifier ?? 0 }
        guard pid != 0 else { flash("☎️ Claude Desktop is not running"); return false }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1.0)
        guard let window = Self.mainWindow(of: app) else { flash("☎️ No Claude Desktop window"); return false }
        guard let hit = Self.find(in: window, matching: { Self.micButton(labels: $0) != nil }),
              let kind = Self.micButton(labels: Self.labelsOf(hit.element)) else {
            let labels = Self.labels(in: window, where: Self.isVoiceish)
            Log.info("🎙️☎️ DJI Link — no microphone switch on Claude Desktop's page; voice labels: \(labels.joined(separator: " | "))")
            flash("☎️ No microphone switch in Claude's voice mode")
            return false
        }
        let r = AXUIElementPerformAction(hit.element, kAXPressAction as CFString)
        Log.info("🎙️☎️ DJI Link — \"\(hit.label)\" pressed (AXError \(r.rawValue))")
        guard r == .success else { flash("☎️ Claude's microphone did not switch"); return false }
        let nowMuted = kind == .mutes
        setMuted(nowMuted)
        VoiceDialog.chime(on: !nowMuted)
        // The label it turned into — the unmeasured half of `unmuteLabels`.
        queue.asyncAfter(deadline: .now() + 0.6) {
            let labels = Self.labels(in: Self.mainWindow(of: app) ?? window, where: Self.isVoiceish)
            Log.info("🎙️☎️ voice labels after the switch: \(labels.joined(separator: " | "))")
        }
        return true
    }

    // MARK: - DJI Link: voice mode paused, then resumed in the same chat (2026-12-15)

    /// **Link = leave voice-to-voice, Link again = back into it, where he was** (2026-12-15,
    /// Victor: *"vreau să îmi faci doar pe Claude modul de voice-to-voice să se oprească … să iasă
    /// din modul de voice to voice … și dacă-l apăs din nou să-l reia de unde eram … nu e de niciun
    /// interes să opresc transcrierea … microfonul către Zoom"*). Supersedes 2026-12-14's microphone
    /// switch: the pause presses voice mode's end button (`silence`, measured), which also stops
    /// Claude mid-sentence; the call then ends as any call does and Walkie is free. The chat is
    /// remembered (`pausedPid`), Clawd crossed out sits bottom-left, and the next press presses
    /// `Use voice mode` on the page Claude Desktop shows — that same chat. No device is muted.
    /// Forgotten after `pauseLasts`. Off main.
    private var pausedPid: pid_t = 0
    private var pausedAt: CFAbsoluteTime = 0
    static let pauseLasts: CFAbsoluteTime = 30 * 60

    var isPaused: Bool {
        lock.lock(); let pid = pausedPid, at = pausedAt; lock.unlock()
        return pid != 0 && CFAbsoluteTimeGetCurrent() - at < Self.pauseLasts && ProcessClock.isAlive(pid)
    }

    private func forgetPause() {
        lock.lock(); let was = pausedPid; pausedPid = 0; lock.unlock()
        if was != 0 { DispatchQueue.main.async { MicMuteHUD.shared.clearClaude() } }
    }

    /// The Link button's single press. True when it was Claude's (a call paused or resumed);
    /// false leaves the press to the caller (the voice panel).
    @discardableResult
    func linkPress() -> Bool {
        if inCall {
            lock.lock(); var pid = _callPid; lock.unlock()
            if pid == 0 { pid = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first?.processIdentifier ?? 0 }
            Log.info("🎙️☎️ DJI Link in a call — voice mode paused")
            guard silence() else { return true }
            lock.lock(); pausedPid = pid; pausedAt = CFAbsoluteTimeGetCurrent(); lock.unlock()
            DispatchQueue.main.async { MicMuteHUD.shared.showClaude(muted: true) }
            flash("⏸ Claude paused — press Link to go on")
            return true
        }
        if isBusy { Log.info("🎙️☎️ DJI Link — Claude's voice mode is still opening; nothing done"); return true }
        guard isPaused else { forgetPause(); return false }
        resume()
        return true
    }

    private func resume() {
        lock.lock(); let pid = pausedPid; lock.unlock()
        forgetPause()
        let gen = nextGen()
        setBusy(true)
        setPhase("opening")
        StartChime.startConnecting()
        Log.info("🎙️☎️ DJI Link — resuming voice mode in the paused chat")
        queue.async { [weak self] in
            guard let self else { return }
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 1.0)
            var press: AXError = .failure
            var tries = 0
            let by = CFAbsoluteTimeGetCurrent() + Self.findWait
            while press != .success, !self.cancelled(gen), CFAbsoluteTimeGetCurrent() < by {
                tries += 1
                if let w = Self.mainWindow(of: app), let hit = Self.find(in: w, matching: Self.isStartButton) {
                    press = AXUIElementPerformAction(hit.element, kAXPressAction as CFString)
                    if press == .success { break }
                }
                Thread.sleep(forTimeInterval: 0.3)
            }
            if self.cancelled(gen) { Log.info("🎙️☎️ resume dropped by 🔼 ← — nothing pressed"); return }
            guard press == .success else {
                Log.info("🎙️☎️ ✗ resume — no \"Use voice mode\" to press after \(tries) look(s) (AXError \(press.rawValue))")
                StartChime.stopConnecting()
                self.flash("☎️ Claude voice: no voice button to resume")
                self.setPhase("idle")
                self.setBusy(false)
                return
            }
            Log.info("🎙️☎️ ✓ resume — \"Use voice mode\" pressed (\(tries) look(s))")
            self.setPhase("waiting for the call's microphone")
            self.watch(from: CFAbsoluteTimeGetCurrent(), pid: pid, gen: gen) { event in
                if case .ended(let why) = event { self.flash("☎️ Claude voice did not resume: \(why)") }
            }
        }
    }

    /// Voice mode is still on the page: its microphone switch or its end button.
    static func voiceModeOnPage(pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1.0)
        // No window to read is not proof it is gone.
        guard let window = mainWindow(of: app) else { return true }
        return find(in: window, matching: { micButton(labels: $0) != nil || isEndButton(labels: $0) }) != nil
    }

    // MARK: - No sidebar, a standard zoom (2026-12-11)

    /// **The conversation list hidden and the page at one zoom** (2026-12-11, Victor: *"să nu se
    /// vadă bara de … conversații trecute din stânga … un puțin mai mare fontul … zoom-uit la o
    /// dimensiune standard, indiferent cum las eu Claude Desktop-ul înainte"*). Claude Desktop's
    /// own **View** menu, pressed through Accessibility (no keystroke): `Hide Sidebar` when that is
    /// its title (it reads `Show Sidebar` once hidden), then `Actual Size`, then `Zoom In` ×
    /// `zoomSteps`. Off main.
    static func prepareView(app: AXUIElement) -> (ok: Bool, detail: String) {
        guard let bar = attr(app, kAXMenuBarAttribute) else { return (false, "no menu bar") }
        let tops = (attr(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement]) ?? []
        guard let viewMenu = tops.first(where: { (attr($0, kAXTitleAttribute) as? String) == "View" }) else {
            return (false, "no View menu")
        }
        var items: [String: AXUIElement] = [:]
        for menu in (attr(viewMenu, kAXChildrenAttribute) as? [AXUIElement]) ?? [] {
            for item in (attr(menu, kAXChildrenAttribute) as? [AXUIElement]) ?? [] {
                if let t = attr(item, kAXTitleAttribute) as? String, !t.isEmpty { items[t] = item }
            }
        }
        var notes: [String] = []
        var ok = true
        func press(_ title: String) -> Bool {
            guard let item = items[title] else { notes.append("no \(title)"); return false }
            let r = AXUIElementPerformAction(item, kAXPressAction as CFString)
            if r != .success { notes.append("\(title) AXError \(r.rawValue)") }
            return r == .success
        }
        if items["Hide Sidebar"] != nil {
            ok = press("Hide Sidebar") && ok
            if ok { notes.append("sidebar hidden") }
        } else if items["Show Sidebar"] != nil {
            notes.append("sidebar already hidden")
        } else {
            ok = false; notes.append("no sidebar item")
        }
        if press("Actual Size") {
            var zoomed = 0
            for _ in 0..<zoomSteps where press("Zoom In") { zoomed += 1 }
            notes.append("zoom: actual size + \(zoomed) step(s)")
            ok = ok && zoomed == zoomSteps
        } else { ok = false }
        return (ok, notes.joined(separator: "; "))
    }

    /// `WT_CLAUDE_VOICE_ZOOM` Zoom In steps after Actual Size, 0…8. Each step is half an
    /// Electron zoom level (×1.2^0.5): 1 ≈ 110 %, 3 ≈ 131 %, **5 = 158 % (the default since
    /// 2026-12-15**, Victor, three shots at 189 / 173 / 158 %: *"fix pe mărimea asta"*), 6 ≈ 173 %.
    static var zoomSteps: Int {
        let raw = ProcessInfo.processInfo.environment["WT_CLAUDE_VOICE_ZOOM"] ?? ElevenLabsSource.fileValue("WT_CLAUDE_VOICE_ZOOM")
        return raw.flatMap(Int.init).map { min(max($0, 0), 8) } ?? 5
    }

    // MARK: - Maximized on the Retina (2026-12-10)

    /// AppKit's bottom-left rectangle as Accessibility's top-left one (the primary
    /// screen's height is the flip).
    static func axFrame(of visible: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: visible.minX, y: primaryHeight - visible.maxY, width: visible.width, height: visible.height)
    }

    /// The built-in display's visible frame (under the menu bar, beside the Dock) in
    /// Accessibility's coordinates; the primary screen's when the lid is closed.
    static func retinaFrame() -> (frame: CGRect, builtIn: Bool)? {
        var out: (CGRect, Bool)?
        let read = {
            let screens = NSScreen.screens
            guard let primary = screens.first else { return }
            let retina = screens.first(where: SpawnTerminal.isBuiltIn)
            out = (axFrame(of: (retina ?? primary).visibleFrame, primaryHeight: primary.frame.height), retina != nil)
        }
        if Thread.isMainThread { read() } else { DispatchQueue.main.sync(execute: read) }
        return out
    }

    /// **Claude Desktop on the Retina, its window as big as the screen — never macOS
    /// full screen** (2026-12-10, Victor: *"on Retina always … with the window maximized
    /// to the screen but without clicking the green button"*). A window left in full
    /// screen by the 2026-12-09 flow is taken out first (and its animation waited out:
    /// a move asked during it is dropped). Off main.
    static func maximizeOnRetina(window: AXUIElement, app: AXUIElement) -> (ok: Bool, detail: String) {
        var window = window
        var notes: [String] = []
        if (attr(window, "AXFullScreen") as? Bool) == true {
            let r = AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanFalse)
            let until = CFAbsoluteTimeGetCurrent() + 3
            while CFAbsoluteTimeGetCurrent() < until {
                if let w = mainWindow(of: app), (attr(w, "AXFullScreen") as? Bool) != true { window = w; break }
                Thread.sleep(forTimeInterval: 0.1)
            }
            Thread.sleep(forTimeInterval: 0.8)
            window = mainWindow(of: app) ?? window
            notes.append("left full screen (AXError \(r.rawValue))")
        }
        guard let (target, builtIn) = retinaFrame() else { return (false, "no screen") }
        var origin = target.origin, size = target.size
        guard let p = AXValueCreate(.cgPoint, &origin), let s = AXValueCreate(.cgSize, &size) else { return (false, "AXValue") }
        // Position, size, position: the size is clamped against the screen the window is on.
        _ = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, p)
        _ = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, s)
        let r = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, p)
        var got = CGRect.null
        if let pv = attr(window, kAXPositionAttribute), let sv = attr(window, kAXSizeAttribute) {
            var gp = CGPoint.zero, gs = CGSize.zero
            AXValueGetValue(pv as! AXValue, .cgPoint, &gp)
            AXValueGetValue(sv as! AXValue, .cgSize, &gs)
            got = CGRect(origin: gp, size: gs)
        }
        let ok = r == .success && abs(got.minX - target.minX) < 4 && abs(got.minY - target.minY) < 4
            && abs(got.width - target.width) < 8 && abs(got.height - target.height) < 8
        notes.append(String(format: "%@ %.0f,%.0f %.0f×%.0f → got %.0f,%.0f %.0f×%.0f",
                            builtIn ? "Retina" : "primary (no built-in display)",
                            target.minX, target.minY, target.width, target.height,
                            got.minX, got.minY, got.width, got.height))
        return (ok, notes.joined(separator: "; "))
    }

    // MARK: - The picture, pasted (2026-12-10)

    /// **The screen he was looking at goes into the new chat** (2026-12-10, Victor: *"pass to
    /// that new conversation a screenshot of the current screen, where my mouse was"*): a PNG
    /// (≤ `pasteEdge` px) on the board, the composer focused, ⌘V to Claude Desktop's pid.
    /// **The board's sentence comes back** after (Q17: it holds the last sentence). Off main.
    static func pasteImage(at path: String, into app: AXUIElement, pid: pid_t) -> (ok: Bool, detail: String) {
        guard let png = pngData(of: path, maxEdge: pasteEdge) else { return (false, "could not read \(path)") }
        let saved = Clipboard.with { $0.string(forType: .string) }
        Clipboard.with { pb in
            pb.clearContents()
            pb.setData(png, forType: .png)
        }
        PasteboardTimeline.noteOwnWrite("claude voice screenshot")
        let focused = focusComposer(in: app)
        TerminalBinding.pressPaste(to: pid)
        // Claude Desktop reads the board on the paste; give it that before the board changes.
        Thread.sleep(forTimeInterval: 0.6)
        if let saved {
            DispatchQueue.global().asyncAfter(deadline: .now() + 1.0) {
                Clipboard.write(saved)
                PasteboardTimeline.noteOwnWrite("claude voice screenshot — the sentence back")
            }
        }
        return (true, "\(png.count / 1024) KB PNG, composer \(focused ? "focused" : "not found — pasted at its own focus")")
    }

    static let pasteEdge = 2000

    /// The highlight as the composer gets it: where it came from, then the text quoted.
    static func selectionBlock(_ text: String, in window: String?) -> String {
        let quoted = text.split(separator: "\n", omittingEmptySubsequences: false).map { "> \($0)" }.joined(separator: "\n")
        return "Text I had selected\(window.map { " in '\($0)'" } ?? ""):\n\(quoted)\n"
    }

    /// A string pasted at the composer's focus (left there by `pasteImage`, or focused
    /// here), the board's sentence back after (Q17). Off main.
    static func pasteText(_ text: String, pid: pid_t) -> (ok: Bool, detail: String) {
        let saved = Clipboard.with { $0.string(forType: .string) }
        Clipboard.write(text)
        PasteboardTimeline.noteOwnWrite("claude voice selection")
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1.0)
        let focused = focusComposer(in: app)
        TerminalBinding.pressPaste(to: pid)
        Thread.sleep(forTimeInterval: 0.3)
        if let saved {
            DispatchQueue.global().asyncAfter(deadline: .now() + 1.0) {
                Clipboard.write(saved)
                PasteboardTimeline.noteOwnWrite("claude voice selection — the sentence back")
            }
        }
        return (true, "\(text.count) chars, composer \(focused ? "focused" : "not found")")
    }

    static func pngData(of path: String, maxEdge: Int) -> Data? {
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxEdge,
                kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
        else { return nil }
        let out = NSMutableData()
        guard let dst = CGImageDestinationCreateWithData(out, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dst, image, nil)
        return CGImageDestinationFinalize(dst) ? out as Data : nil
    }

    /// The new chat's composer — the first editable text area — focused. False when none.
    static func focusComposer(in app: AXUIElement) -> Bool {
        guard let window = mainWindow(of: app) else { return false }
        let until = CFAbsoluteTimeGetCurrent() + 1.0
        var nodes = 0
        var hit: AXUIElement?
        func walk(_ e: AXUIElement, _ depth: Int) {
            guard hit == nil, nodes < 6000, CFAbsoluteTimeGetCurrent() < until else { return }
            nodes += 1
            if (attr(e, "AXRole") as? String) == "AXTextArea" { hit = e; return }
            guard depth < 80 else { return }
            for c in (attr(e, "AXChildren") as? [AXUIElement]) ?? [] { walk(c, depth + 1) }
        }
        walk(window, 0)
        guard let hit else { return false }
        return AXUIElementSetAttributeValue(hit, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success
    }

    // MARK: - Accessibility

    static func attr(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
    }

    static func mainWindow(of app: AXUIElement) -> AXUIElement? {
        for name in ["AXMainWindow", "AXFocusedWindow"] {
            if let v = attr(app, name), CFGetTypeID(v) == AXUIElementGetTypeID() { return (v as! AXUIElement) }
        }
        return (attr(app, "AXWindows") as? [AXUIElement])?.first
    }

    static func labelsOf(_ e: AXUIElement) -> [String] {
        ["AXDescription", "AXTitle", "AXHelp"].compactMap { attr(e, $0) as? String }.filter { !$0.isEmpty }
    }

    /// Depth-first, ≤ `maxDepth` levels, ≤ `maxNodes` elements, ≤ `budget` seconds.
    static func find(in root: AXUIElement, matching: ([String]) -> Bool,
                     maxDepth: Int = 80, maxNodes: Int = 6000, budget: TimeInterval = 1.5)
        -> (element: AXUIElement, label: String, page: String?)? {
        let until = CFAbsoluteTimeGetCurrent() + budget
        var nodes = 0
        var hit: (AXUIElement, String, String?)?
        func walk(_ e: AXUIElement, _ depth: Int, _ page: String?) {
            guard hit == nil, nodes < maxNodes, CFAbsoluteTimeGetCurrent() < until else { return }
            nodes += 1
            var page = page
            if (attr(e, "AXRole") as? String) == "AXWebArea" {
                if let u = attr(e, "AXURL") { page = (u as? URL)?.absoluteString ?? (u as? String) ?? page }
            }
            let labels = labelsOf(e)
            if !labels.isEmpty, matching(labels) { hit = (e, labels.first ?? "", page); return }
            guard depth < maxDepth else { return }
            for c in (attr(e, "AXChildren") as? [AXUIElement]) ?? [] { walk(c, depth + 1, page) }
        }
        walk(root, 0, nil)
        return hit.map { (element: $0.0, label: $0.1, page: $0.2) }
    }

    static func labels(in root: AXUIElement, where keep: (String) -> Bool) -> [String] {
        let until = CFAbsoluteTimeGetCurrent() + 1.5
        var nodes = 0
        var out: [String] = []
        func walk(_ e: AXUIElement, _ depth: Int) {
            guard nodes < 6000, CFAbsoluteTimeGetCurrent() < until else { return }
            nodes += 1
            for l in labelsOf(e) where keep(l) && !out.contains(l) { out.append(l) }
            guard depth < 80 else { return }
            for c in (attr(e, "AXChildren") as? [AXUIElement]) ?? [] { walk(c, depth + 1) }
        }
        walk(root, 0)
        return out
    }

    // MARK: - CoreAudio

    private static var listAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyProcessObjectList,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    private static var runningAddress = AudioObjectPropertyAddress(
        mSelector: kAudioProcessPropertyIsRunningInput,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)

    /// Every audio process object of Claude Desktop (the app and its helpers).
    static func claudeAudioObjects() -> [AudioObjectID] {
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &listAddress, 0, nil, &size) == noErr
        else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &listAddress, 0, nil, &size, &ids) == noErr
        else { return [] }
        return ids.filter { bundleID(of: $0)?.hasPrefix(Self.bundleID) == true }
    }

    private static func bundleID(of object: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var value: Unmanaged<CFString>?
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
        }
        guard status == noErr, let cf = value?.takeRetainedValue() else { return nil }
        return cf as String
    }

    private static func isRunningInput(_ object: AudioObjectID) -> Bool {
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(object, &runningAddress, 0, nil, &size, &value) == noErr else { return false }
        return value != 0
    }
}
