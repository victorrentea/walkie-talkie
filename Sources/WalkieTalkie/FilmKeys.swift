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
///
/// **And the clicks, with where they landed** (2026-12-16). Victor: *"not only
/// record the keystrokes, but the clicks on the mouse, and on what position did I
/// click, at what point in time … I was clicking right now in a screen and I wanted
/// to tell the agent that I've clicked here and there and nothing happened."* A
/// left or right press (double/triple folded in, a left press that travelled
/// ≥ 5 pt a drag) is an entry in the same list, its position in the pixels of the
/// frame it fell on (`frame-NNNN.jpg`, top-left origin) — the numbers an agent can
/// look up in the picture. The sheet rings the spot on the cell.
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
        /// A mouse press: `label` is `left click at 812,440`, `right click …`,
        /// `left drag 812,440→900,500`, `left click outside the filmed area`.
        var click = false
        /// Where it landed (a drag: where it began), in the frame's own pixels,
        /// top-left origin; nil outside the filmed area.
        var point: CGPoint? = nil
        /// A drag's end, in the same pixels; nil for a click or outside the area.
        var end: CGPoint? = nil
        /// `left click`, `⌘ right click`, `double-click`, `left drag` — `label` without
        /// its position, for the sheet's cell (the ring there shows where).
        var kind = ""
    }

    // MARK: - Recording

    private static let lock = NSLock()
    private static var current: FilmKeys?
    /// Read on the tap thread for every key-down; a plain load, no lock.
    private(set) static var recording = false

    private var raw: [(at: CFTimeInterval, press: Press)] = []
    /// **An area film's display and box** (its points, top-left origin) — a click
    /// is placed in that box's pixels. Nil films the display under the pointer.
    private var area: (display: CGDirectDisplayID, crop: CGRect)?
    /// The left press still down: its entry and where it went down (global points).
    private var leftDown: (index: Int, at: CGPoint)?

    /// A new list, and the tap starts filling it. One film at a time.
    static func begin(display: CGDirectDisplayID? = nil, crop: CGRect? = nil) -> FilmKeys {
        let keys = FilmKeys()
        if let display, let crop { keys.area = (display, crop) }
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

    enum Button { case left, right }

    /// One mouse press or left release from the tap, any thread. `location` is the
    /// event's (global points, top-left of the main display); `clicks` its
    /// `mouseEventClickState`.
    static func noteMouse(button: Button, down: Bool, location: CGPoint, flags: CGEventFlags,
                          clicks: Int, now: CFTimeInterval = CACurrentMediaTime()) {
        // The trackpad's chord (left ⌃⌥⌘) makes its clicks gestures, not clicks.
        if flags.contains(.maskControl), flags.contains(.maskAlternate), flags.contains(.maskCommand) { return }
        lock.lock(); defer { lock.unlock() }
        guard let keys = current else { return }
        let where_ = keys.place(location)
        if !down {
            // Only a left release, and only to tell a drag from a click.
            guard button == .left, let d = keys.leftDown else { return }
            keys.leftDown = nil
            guard d.index < keys.raw.count,
                  hypot(location.x - d.at.x, location.y - d.at.y) >= dragFloor else { return }
            var p = keys.raw[d.index].press
            p.kind = p.kind.replacingOccurrences(of: "click", with: "drag")
                .replacingOccurrences(of: "double-drag", with: "drag")
            p.end = where_.point
            p.label = Self.clickLabel(kind: p.kind, from: p.point, to: where_.point,
                                      outside: where_.outside && p.point == nil)
            keys.raw[d.index].press = p
            return
        }
        let mods = modifiers(flags)
        let side = button == .left ? "left" : "right"
        // A double or triple press folds into the press before it, same button.
        if clicks >= 2, let last = keys.raw.indices.last, keys.raw[last].press.click,
           keys.raw[last].press.kind.contains("right") == (button == .right),
           !keys.raw[last].press.kind.contains("drag"),
           now - keys.raw[last].at < 1.0 {
            var p = keys.raw[last].press
            let fold = (clicks == 2 ? "double" : clicks == 3 ? "triple" : "\(clicks)×") + "-click"
            p.kind = (mods.isEmpty ? "" : mods + " ") + (button == .left ? fold : "right " + fold)
            p.label = clickLabel(kind: p.kind, from: p.point, to: nil, outside: p.point == nil)
            keys.raw[last].press = p
            if button == .left { keys.leftDown = (last, location) }
            return
        }
        let kind = (mods.isEmpty ? "" : mods + " ") + side + " click"
        let p = Press(at: 0, label: clickLabel(kind: kind, from: where_.point, to: nil, outside: where_.outside),
                      click: true, point: where_.point, kind: kind)
        keys.raw.append((now, p))
        if button == .left { keys.leftDown = (keys.raw.count - 1, location) }
    }

    /// A left press that travelled this far (points) before its release is a drag.
    static let dragFloor: CGFloat = 5

    /// `location` (global points) in the pixels of the frame being filmed.
    private func place(_ location: CGPoint) -> (point: CGPoint?, outside: Bool) {
        var id: CGDirectDisplayID = 0
        var n: UInt32 = 0
        guard CGGetDisplaysWithPoint(location, 1, &id, &n) == .success, n > 0 else { return (nil, true) }
        if let area, area.display != id { return (nil, true) }
        let bounds = CGDisplayBounds(id)
        let scale = CGDisplayCopyDisplayMode(id).map { CGFloat($0.pixelWidth) / CGFloat(max(1, $0.width)) } ?? 1
        let p = Self.framePixel(location, display: bounds, scale: scale, crop: area?.crop)
        return (p, p == nil)
    }

    /// **Pure**: a global point as a pixel of the frame — the display's own pixels,
    /// or the area's (`crop`, the display's points from its top-left). Nil outside the area.
    static func framePixel(_ p: CGPoint, display: CGRect, scale: CGFloat, crop: CGRect?) -> CGPoint? {
        var local = CGPoint(x: p.x - display.minX, y: p.y - display.minY)
        if let crop {
            guard crop.contains(local) else { return nil }
            local = CGPoint(x: local.x - crop.minX, y: local.y - crop.minY)
        }
        return CGPoint(x: (local.x * scale).rounded(.down), y: (local.y * scale).rounded(.down))
    }

    /// `left click at 812,440`, `left drag 812,440→900,500`, `right click outside the filmed area`.
    static func clickLabel(kind: String, from: CGPoint?, to: CGPoint?, outside: Bool) -> String {
        func xy(_ p: CGPoint) -> String { "\(Int(p.x)),\(Int(p.y))" }
        guard let from else { return kind + (outside ? " outside the filmed area" : "") }
        if kind.contains("drag") {
            return kind + " " + xy(from) + "→" + (to.map(xy) ?? "outside the filmed area")
        }
        return kind + " at " + xy(from)
    }

    private static func modifiers(_ flags: CGEventFlags) -> String {
        var mods = ""
        if flags.contains(.maskControl) { mods += "⌃" }
        if flags.contains(.maskAlternate) { mods += "⌥" }
        if flags.contains(.maskShift) { mods += "⇧" }
        if flags.contains(.maskCommand) { mods += "⌘" }
        return mods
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
        let mods = modifiers(flags)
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

    /// Any mouse press in the list.
    static func hasClicks(_ presses: [Press]) -> Bool { presses.contains { $0.click } }

    /// `keys.txt`: one key or click a line, the whole list.
    static func file(_ presses: [Press]) -> String {
        (hasClicks(presses)
            ? "# keys pressed and mouse clicks made during the recording — m:ss.t from its first frame;\n"
              + "# a click's x,y are pixels of the frame-NNNN.jpg it fell on, top-left origin\n"
            : "# keys pressed during the recording — m:ss.t from its first frame\n")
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

    /// A cell's strip: `keys: ⌃Space ×3 · ⌘S`; a click by its kind alone
    /// (`left click ×2`), the cell's ring showing where.
    static func cellLabel(_ presses: [Press]) -> String {
        var runs: [(String, Int)] = []
        for p in presses {
            let s = p.click ? p.kind : say(p)
            if let last = runs.last, last.0 == s { runs[runs.count - 1].1 += 1 } else { runs.append((s, 1)) }
        }
        let head = presses.allSatisfy(\.click) ? "clicks: " : hasClicks(presses) ? "" : "keys: "
        return head + runs.map { $0.1 > 1 ? "\($0.0) ×\($0.1)" : $0.0 }.joined(separator: " · ")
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
