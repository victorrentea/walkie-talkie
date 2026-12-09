import AppKit
import ApplicationServices
import CoreAudio
import Foundation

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

    static let defaultsKey = "wakeOpensClaudeVoice"
    static let menuTitle = "Hey Claude opens Claude Desktop voice"

    /// **`WT_CLAUDE_VOICE`** (environment, then `elevenlabs.env`), then the menu's
    /// default. **On** unless one says off.
    static var enabled: Bool {
        get {
            if let raw = ProcessInfo.processInfo.environment["WT_CLAUDE_VOICE"] ?? ElevenLabsSource.fileValue("WT_CLAUDE_VOICE") {
                return !["0", "false", "off", "no"].contains(raw.lowercased())
            }
            return UserDefaults.standard.object(forKey: defaultsKey) as? Bool ?? true
        }
        set { UserDefaults.standard.set(newValue, forKey: defaultsKey) }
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

        mutating func tick(now: Double, mic: Bool, appRunning: Bool) -> Event? {
            guard !over else { return nil }
            guard appRunning else { over = true; return .ended("Claude Desktop quit") }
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
            if now - since >= quietEnds {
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

    /// From the flow's start to the call's end. Read from any thread.
    var isBusy: Bool { lock.lock(); defer { lock.unlock() }; return _busy }
    /// Walkie's own sounds stay quiet while this is on.
    static var silencing: Bool { shared.isBusy }

    var describe: [String: Any] {
        lock.lock(); defer { lock.unlock() }
        return ["enabled": Self.enabled, "busy": _busy, "phase": _phase, "last": _last]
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
        setBusy(true)
        setPhase("opening")
        queue.async { [weak self] in
            guard let self else { return }
            let report = self.run(why: why)
            self.lock.lock(); self._last = report; self.lock.unlock()
            done?(report)
        }
    }

    private func run(why: String) -> [String: Any] {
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
            flash("☎️ Claude voice: \(text)")
            setPhase("idle")
            setBusy(false)
            return report(ok: false, error: what)
        }

        Log.info("🎙️☎️ \(why) — opening Claude Desktop's voice mode")
        guard FileManager.default.fileExists(atPath: Self.appPath) else {
            return fail("Claude Desktop is not installed", flash: "Claude Desktop is not installed")
        }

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

        // 4. Full screen.
        var wasFull = false
        if let v = Self.attr(window, "AXFullScreen") as? Bool { wasFull = v }
        if wasFull {
            step("full screen", true, "already")
        } else {
            let r = AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanTrue)
            guard r == .success else { return fail("AXFullScreen refused (AXError \(r.rawValue))", flash: "could not go full screen") }
            step("full screen", true, "set")
        }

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

        // 6. Pressed.
        let press = AXUIElementPerformAction(button, kAXPressAction as CFString)
        guard press == .success else { return fail("AXPress refused (AXError \(press.rawValue))", flash: "the voice button did not press") }
        step("voice button pressed", true)
        setPhase("waiting for the call's microphone")

        // The call's watch; the report waits for its first verdict (≤ openWithin).
        let micGate = DispatchSemaphore(value: 0)
        var micAfter: Double?
        var endedEarly: String?
        watch(from: CFAbsoluteTimeGetCurrent(), pid: pid) { event in
            switch event {
            case .micOpened(let after): micAfter = after
            case .ended(let why): endedEarly = why
            }
            micGate.signal()
        }
        _ = micGate.wait(timeout: .now() + 16)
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
    static let findWait: TimeInterval = 8

    // MARK: - The call's watch

    /// Polls Claude Desktop's input at 4 Hz. `first` hears the first event; the end
    /// frees the app either way.
    private func watch(from start: CFAbsoluteTime, pid: pid_t, first: @escaping (CallWatch.Event) -> Void) {
        var w = CallWatch(startedAt: start, quietEnds: Self.quietEnds)
        var told = false
        var objects: [AudioObjectID] = []
        var listedAt: CFAbsoluteTime = 0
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
            guard let event = w.tick(now: now, mic: mic, appRunning: alive) else { return }
            switch event {
            case .micOpened(let after):
                Log.info(String(format: "🎙️☎️ the call is on — Claude Desktop's microphone opened %.2f s after the press", after))
                self.setPhase("call")
            case .ended(let why):
                Log.info(String(format: "🎙️☎️ the call is over — %@ (%.0f s from the press)", why, now - start))
                timer.cancel()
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

    private static func labelsOf(_ e: AXUIElement) -> [String] {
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
