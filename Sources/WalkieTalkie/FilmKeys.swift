import AppKit

/// **The keys he pressed while the screen was filmed** (2026-12-10).
///
/// Victor: *"când înregistrezi ecranul video, să preiei și orice tastă apăs … am
/// apăsat Control Spațiu de câteva ori și pe ecran nu apărea nimica. Agentul
/// trebuie să vadă că eu am încercat să apăs Control Spațiu."* A film shows what
/// the screen did; it cannot show a key that did nothing — and *nothing happened
/// when I pressed it* is exactly the bug report a film is made for.
///
/// The tap (`HotkeyTap.handle`) hands every key-down here while a film runs; the
/// film takes the list at its stop. It reaches the agent three ways, each a text
/// or a picture it already reads: a row in the envelope, the label strip of the
/// contact sheet, and `keys.txt` beside the frames (plus a subtitle track in
/// `video.mov`, for whoever plays it).
///
/// **What is not here:** this app's own posts (stamped), the side buttons'
/// ⌃⌥⌘F-keys (gestures, not keys), bare modifiers, and anything typed under
/// macOS Secure Input (a password field) — the tap is never handed those.
final class FilmKeys {

    struct Press: Equatable {
        /// Seconds from the film's first frame.
        var at: TimeInterval
        /// `⌃Space`, `⌘⇧P`, `Return` — or, for `text`, the characters typed.
        var label: String
        /// Plain typing (no ⌃, no ⌘): `label` is what the key produced.
        var text = false
        /// The key repeated while held down.
        var held = false
    }

    // MARK: - Recording

    private static let lock = NSLock()
    private static var current: FilmKeys?
    /// Read on the tap thread for every key-down; a plain load, no lock.
    private(set) static var recording = false

    private var raw: [(at: CFTimeInterval, press: Press)] = []

    /// A new list, and the tap starts filling it. One film at a time.
    static func begin() -> FilmKeys {
        let keys = FilmKeys()
        lock.lock(); current = keys; recording = true; lock.unlock()
        return keys
    }

    /// The tap stops filling `keys` — if it is still the one being filled.
    static func end(_ keys: FilmKeys?) {
        lock.lock()
        if current === keys { current = nil; recording = false }
        lock.unlock()
    }

    /// One key-down from the tap, any thread. `now` is `CACurrentMediaTime()`.
    static func note(code: CGKeyCode, flags: CGEventFlags, characters: String, autorepeat: Bool,
                     now: CFTimeInterval = CACurrentMediaTime()) {
        lock.lock(); defer { lock.unlock() }
        guard let keys = current else { return }
        if autorepeat {
            if let last = keys.raw.indices.last { keys.raw[last].press.held = true }
            return
        }
        guard let press = press(code: code, flags: flags, characters: characters) else { return }
        keys.raw.append((now, press))
    }

    /// The list, rebased on the film's first frame and cut at its length, with
    /// plain typing gathered into words.
    func presses(zero: CFTimeInterval, duration: TimeInterval) -> [Press] {
        Self.lock.lock()
        let taken = raw
        Self.lock.unlock()
        let rebased = taken.map { item -> Press in
            var p = item.press
            p.at = min(max(0, item.at - zero), duration)
            return p
        }
        return Self.gathered(rebased)
    }

    // MARK: - Naming a key (pure)

    private static let named: [CGKeyCode: String] = [
        0x31: "Space", 0x24: "Return", 0x4C: "Enter", 0x30: "Tab", 0x35: "Esc", 0x33: "Delete",
        0x75: "ForwardDelete", 0x7B: "←", 0x7C: "→", 0x7D: "↓", 0x7E: "↑",
        0x73: "Home", 0x77: "End", 0x74: "PageUp", 0x79: "PageDown",
        0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4", 0x60: "F5", 0x61: "F6", 0x62: "F7",
        0x64: "F8", 0x65: "F9", 0x6D: "F10", 0x67: "F11", 0x6F: "F12",
        0x69: "F13", 0x6B: "F14", 0x71: "F15", 0x6A: "F16", 0x40: "F17", 0x4F: "F18", 0x50: "F19",
    ]

    /// The US layout's key caps, for a chord: ⌃C is named by its key, never by
    /// the control character it produces.
    private static let caps: [CGKeyCode: String] = [
        0x00: "A", 0x0B: "B", 0x08: "C", 0x02: "D", 0x0E: "E", 0x03: "F", 0x05: "G", 0x04: "H",
        0x22: "I", 0x26: "J", 0x28: "K", 0x25: "L", 0x2E: "M", 0x2D: "N", 0x1F: "O", 0x23: "P",
        0x0C: "Q", 0x0F: "R", 0x01: "S", 0x11: "T", 0x20: "U", 0x09: "V", 0x0D: "W", 0x07: "X",
        0x10: "Y", 0x06: "Z",
        0x1D: "0", 0x12: "1", 0x13: "2", 0x14: "3", 0x15: "4", 0x17: "5", 0x16: "6", 0x1A: "7",
        0x1C: "8", 0x19: "9",
        0x1B: "-", 0x18: "=", 0x21: "[", 0x1E: "]", 0x2A: "\\", 0x29: ";", 0x27: "'", 0x2B: ",",
        0x2F: ".", 0x2C: "/", 0x32: "`",
    ]

    /// One key-down as a `Press` (its `at` is set by the caller), or nil for one
    /// that is not his: a side button's ⌃⌥⌘F-key.
    static func press(code: CGKeyCode, flags: CGEventFlags, characters: String) -> Press? {
        let chord = flags.contains(.maskControl) || flags.contains(.maskCommand)
        if flags.contains(.maskControl), flags.contains(.maskAlternate), flags.contains(.maskCommand),
           HotkeyTap.gestureNames[code] != nil { return nil }
        var mods = ""
        if flags.contains(.maskControl) { mods += "⌃" }
        if flags.contains(.maskAlternate) { mods += "⌥" }
        if flags.contains(.maskShift) { mods += "⇧" }
        if flags.contains(.maskCommand) { mods += "⌘" }
        if let name = named[code] {
            // A bare space is typing; every other named key is a key.
            if name == "Space", mods.isEmpty { return Press(at: 0, label: " ", text: true) }
            return Press(at: 0, label: mods + name)
        }
        if !chord {
            // Typing: what the key produced (⇧ and ⌥ already in it).
            let printable = characters.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7F }
            if !characters.isEmpty, printable { return Press(at: 0, label: characters, text: true) }
        }
        return Press(at: 0, label: mods + (caps[code] ?? "key\(code)"))
    }

    /// Typed characters less than `pause` apart become one entry, at the first
    /// one's time.
    static func gathered(_ presses: [Press], pause: TimeInterval = 1.0) -> [Press] {
        var out: [Press] = []
        var lastTextAt: TimeInterval = -.infinity
        for p in presses {
            if p.text, let last = out.last, last.text, p.at - lastTextAt < pause {
                out[out.count - 1].label += p.label
            } else {
                out.append(p)
            }
            lastTextAt = p.text ? p.at : -.infinity
        }
        return out
    }

    // MARK: - Saying it (pure)

    /// `0:01.2` — the contact sheet's own clock.
    static func clock(_ t: TimeInterval) -> String {
        let tenths = Int((t * 10).rounded(.down))
        return String(format: "%d:%02d.%d", tenths / 600, (tenths / 10) % 60, tenths % 10)
    }

    /// `⌃Space`, `⌃Space (held)`, `typed "hello"`.
    static func say(_ p: Press) -> String {
        let body = p.text ? "typed \"\(p.label)\"" : p.label
        return p.held ? body + " (held)" : body
    }

    /// `0:01.2 ⌃Space · 0:01.9 ⌃Space · 0:03.0 typed "ls"` — at most `limit`
    /// entries, then how many more `keys.txt` has.
    static func line(_ presses: [Press], limit: Int = 40) -> String {
        var parts = presses.prefix(limit).map { clock($0.at) + " " + say($0) }
        if presses.count > limit { parts.append("+\(presses.count - limit) more in keys.txt") }
        return parts.joined(separator: " · ")
    }

    /// `keys.txt`: one key a line, the whole list.
    static func file(_ presses: [Press]) -> String {
        "# keys pressed during the recording — m:ss.t from its first frame\n"
            + presses.map { clock($0.at) + "  " + say($0) }.joined(separator: "\n") + "\n"
    }

    /// The keys that belong under each cell of the sheet: those pressed after the
    /// cell before it and up to this one; what came after the last frame goes
    /// under the last cell.
    static func perCell(_ presses: [Press], cellTimes: [TimeInterval]) -> [[Press]] {
        var cells = [[Press]](repeating: [], count: cellTimes.count)
        guard !cellTimes.isEmpty else { return cells }
        for p in presses {
            let i = cellTimes.firstIndex { p.at <= $0 } ?? cellTimes.count - 1
            cells[i].append(p)
        }
        return cells
    }

    /// A cell's strip: `keys: ⌃Space ×3 · ⌘S`.
    static func cellLabel(_ presses: [Press]) -> String {
        var runs: [(String, Int)] = []
        for p in presses {
            let s = say(p)
            if let last = runs.last, last.0 == s { runs[runs.count - 1].1 += 1 } else { runs.append((s, 1)) }
        }
        return "keys: " + runs.map { $0.1 > 1 ? "\($0.0) ×\($0.1)" : $0.0 }.joined(separator: " · ")
    }

    /// The same list as subtitles, for the video: each key shown until the next
    /// one, 1.5 s at most. `offset` is how long after the film's first frame the
    /// video began.
    static func srt(_ presses: [Press], offset: TimeInterval) -> String {
        func stamp(_ t: TimeInterval) -> String {
            let ms = Int((max(0, t) * 1000).rounded())
            return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, (ms / 60_000) % 60, (ms / 1000) % 60, ms % 1000)
        }
        var out = ""
        for (i, p) in presses.enumerated() {
            let start = max(0, p.at - offset)
            var end = start + 1.5
            if i + 1 < presses.count { end = min(end, max(start + 0.15, presses[i + 1].at - offset)) }
            out += "\(i + 1)\n\(stamp(start)) --> \(stamp(end))\n\(say(p))\n\n"
        }
        return out
    }

    // MARK: - Into the video

    /// **A subtitle track in `video.mov`**, so the keys are in the file itself:
    /// a player shows them, `ffprobe` / `ffmpeg -i video.mov keys.srt` reads them
    /// back. A stream copy through ffmpeg into a temporary file, swapped in only
    /// when it succeeded; without ffmpeg, or on any failure, the video stays as
    /// recorded and `keys.txt` still says it all. Off the caller's thread.
    static func embed(srt: URL, into video: URL) {
        let candidates = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"]
        guard let ffmpeg = candidates.first(where: FileManager.default.isExecutableFile(atPath:)) else {
            Log.info("⌨️ no ffmpeg — the keys are in keys.txt and keys.srt, not in the video")
            return
        }
        DispatchQueue.global(qos: .utility).async {
            let tmp = video.deletingLastPathComponent().appendingPathComponent("video-keys.mov")
            let p = Process()
            p.executableURL = URL(fileURLWithPath: ffmpeg)
            p.arguments = ["-y", "-loglevel", "error", "-i", video.path, "-i", srt.path,
                           "-map", "0", "-map", "1", "-c", "copy", "-c:s", "mov_text",
                           "-metadata:s:s:0", "title=Keys pressed", "-metadata:s:s:0", "language=eng",
                           tmp.path]
            p.standardOutput = FileHandle.nullDevice
            let err = Pipe()
            p.standardError = err
            do { try p.run() } catch {
                Log.error("⌨️ ffmpeg did not start — the video has no key track: \(error)")
                return
            }
            let deadline = Date().addingTimeInterval(20)
            while p.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
            if p.isRunning { p.terminate() }
            p.waitUntilExit()
            guard p.terminationStatus == 0, FileManager.default.fileExists(atPath: video.path) else {
                let why = String(data: err.fileHandleForReading.availableData, encoding: .utf8) ?? ""
                try? FileManager.default.removeItem(at: tmp)
                Log.error("⌨️ the key track was not added to the video: \(why.prefix(200))")
                return
            }
            do {
                _ = try FileManager.default.replaceItemAt(video, withItemAt: tmp)
                Log.info("⌨️ the keys are a subtitle track in \(video.lastPathComponent)")
            } catch {
                try? FileManager.default.removeItem(at: tmp)
                Log.error("⌨️ the video with the key track could not replace the recording: \(error)")
            }
        }
    }
}
