import AppKit
import ApplicationServices

/// Reads whatever text is selected on screen right now, in the frontmost app.
///
/// Two strategies, in order:
///  1. **Accessibility** (`kAXSelectedTextAttribute` on the focused element) —
///     side-effect free, never touches the clipboard. Works in native apps and
///     most Electron/Chrome text fields.
///  2. **Simulated Cmd+C** — the fallback for apps that don't expose selected
///     text over AX (a lot of web content). The clipboard is snapshotted and
///     restored afterwards, so Victor's real clipboard survives the probe.
enum SelectionCapture {

    /// Runs on a background thread: strategy 2 blocks briefly polling the pasteboard.
    ///
    /// **The shutter uses this too, since 2026-08-31.** It used to call a
    /// `readQuiet()` that stopped after strategy 1, on the reasoning that a
    /// synthetic ⌘C posted into whatever app is under his hand, several times
    /// per sentence, is a side effect the gesture never promised. The reasoning
    /// was sound and the result was that the gesture did not work where he
    /// actually uses it: a highlight in a Chrome *page* is exactly the case AX
    /// does not see, so every shot taken over one recorded nothing, silently.
    /// A shutter press is a deliberate act with a deliberate subject; the ⌘C is
    /// a price Victor asked to pay, and with nothing selected the probe is a
    /// no-op the app never notices.
    ///
    /// **Not since 2026-10-16** — the shutter is back on `readQuiet()`. The
    /// *no-op* was false: with nothing selected the ⌘C still reaches the app,
    /// and a key event closes its tooltips, popovers and hover menus (Victor:
    /// *"îmi dispar dialogele, se închid tooltip-urile"*). The callers left are
    /// the probes behind his own selection gestures (`probeSelectionAfterDrag`).
    static func read() -> String? {
        if let ax = readViaAccessibility(), !ax.isEmpty { return ax }
        return readViaClipboardProbe()
    }

    /// **Strategy 1 alone — no keystroke, no clipboard, nothing the app can
    /// notice.** For the watcher that reads the selection *every second* while a
    /// dictation is running (`AppDelegate.pollSelection`).
    ///
    /// This is `readQuiet` back from the dead, and the argument that removed it
    /// on 2026-08-31 is the argument for it here. It was taken out because the
    /// **shutter** used it: a deliberate press with a deliberate subject, where
    /// stopping at AX meant a highlight in a Chrome page recorded nothing at
    /// all, silently, and the ⌘C was a price Victor asked to pay for it. Nothing
    /// about that transfers to a poll. A synthetic ⌘C posted into whatever app
    /// is under his hand *once per second, all sentence*, is not a price
    /// anybody would pay: it would fight his own copying, spend 400ms of a
    /// pasteboard wait per tick, and stamp on the clipboard restore if two
    /// probes ever overlapped. So the watcher sees what AX exposes and no more,
    /// and the shutter stays exactly what it was for everything AX cannot see.
    /// (Since 2026-10-16 the shutter reads through here too — see `read()`.)
    ///
    /// **The messaging timeout is the other half.** `AXUIElementCopyAttributeValue`
    /// blocks until the target app answers, and the default allowance is
    /// seconds — an app mid-beachball would otherwise stall this queue through
    /// tick after tick. Half a second is far longer than a healthy answer takes
    /// and short enough that a sick app costs one skipped read.
    static func readQuiet() -> String? {
        readViaAccessibility(timeout: 0.5)
    }

    /// **Where the highlight is drawn, in global Quartz points (top-left origin)**
    /// (2026-12-16) — the box the selection's flight into the chip leaves from.
    /// `AXSelectedTextRange` handed back to `AXBoundsForRange`; nil wherever the
    /// app does not answer (Chrome pages, IntelliJ's editor, an empty range).
    static func selectionBounds() -> CGRect? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.3)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let element = focused else { return nil }
        let field = element as! AXUIElement
        AXUIElementSetMessagingTimeout(field, 0.3)
        var range: CFTypeRef?
        guard AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &range) == .success,
              let range, CFGetTypeID(range) == AXValueGetTypeID() else { return nil }
        var cfRange = CFRange()
        guard AXValueGetValue(range as! AXValue, .cfRange, &cfRange), cfRange.length > 0 else { return nil }
        var bounds: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(field, kAXBoundsForRangeParameterizedAttribute as CFString,
                                                         range, &bounds) == .success,
              let bounds, CFGetTypeID(bounds) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(bounds as! AXValue, .cgRect, &rect),
              rect.width >= 2, rect.height >= 2 else { return nil }
        return rect
    }

    static func frontmostAppName() -> String? {
        NSWorkspace.shared.frontmostApplication?.localizedName
    }

    // MARK: - 1. Accessibility

    private static func readViaAccessibility(timeout: Float? = nil) -> String? {
        let system = AXUIElementCreateSystemWide()
        if let timeout = timeout { AXUIElementSetMessagingTimeout(system, timeout) }

        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let element = focused else { return nil }
        // CFTypeRef → AXUIElement: the API guarantees this type for the attribute.
        let focusedElement = element as! AXUIElement
        // Set on both: the timeout belongs to the element it is asked of, and
        // the focused element is a different one from the system-wide handle.
        if let timeout = timeout { AXUIElementSetMessagingTimeout(focusedElement, timeout) }

        var selected: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focusedElement, kAXSelectedTextAttribute as CFString, &selected) == .success,
              let text = selected as? String else { return nil }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - 2. Clipboard probe (Cmd+C, then restore)

    /// **The probe's own ⌘C is not his copy** (2026-10-15): the clipboard
    /// watcher (`AutoAttach.clipboard`) skips any move seen while a probe runs
    /// or within half a second of its restore.
    static var probedRecently: Bool {
        probeLock.lock(); defer { probeLock.unlock() }
        return probing > 0 || Date().timeIntervalSince(probeEnded) < 0.5
    }
    private static let probeLock = NSLock()
    private static var probing = 0
    private static var probeEnded = Date.distantPast

    private static func readViaClipboardProbe() -> String? {
        probeLock.lock(); probing += 1; probeLock.unlock()
        defer { probeLock.lock(); probing -= 1; probeEnded = Date(); probeLock.unlock() }
        // Each call takes `Clipboard`'s lock on its own — never across the
        // keystroke or the sleeps (`Clipboard`, the 2026-10-09 crash).
        let before = Clipboard.changeCount
        let saved = snapshotClipboard()

        KeySimulator.cmdC()

        // changeCount bumps on every pasteboard write, even of identical
        // content, so it reliably distinguishes "copied" from "nothing was
        // selected" (apps no-op Cmd+C with an empty selection).
        var waited: TimeInterval = 0
        let step: TimeInterval = 0.02
        while Clipboard.changeCount == before && waited < 0.4 {
            Thread.sleep(forTimeInterval: step)
            waited += step
        }
        guard Clipboard.changeCount != before else { return nil }

        let copied = Clipboard.read { $0.string(forType: .string) }?.trimmingCharacters(in: .whitespacesAndNewlines)
        Clipboard.with { restoreClipboard($0, saved) }
        return (copied?.isEmpty == false) ? copied : nil
    }

    /// Snapshot every representation of the current clipboard item so restoring
    /// doesn't silently downgrade a rich copy (an image, RTF, a file URL) to
    /// plain text. One hop to main per type, not one round the whole loop: a
    /// lazily provided type is a round trip to its owner, and main should
    /// breathe between two of them (`Clipboard.read` — why main at all).
    private static func snapshotClipboard() -> [NSPasteboard.PasteboardType: Data] {
        var saved: [NSPasteboard.PasteboardType: Data] = [:]
        for type in Clipboard.read({ $0.types }) ?? [] {
            if let data = Clipboard.read({ $0.data(forType: type) }) { saved[type] = data }
        }
        return saved
    }

    private static func restoreClipboard(_ pb: NSPasteboard, _ saved: [NSPasteboard.PasteboardType: Data]) {
        pb.clearContents()
        defer { PasteboardTimeline.noteOwnWrite("selection probe restore") }
        guard !saved.isEmpty else { return }
        pb.declareTypes(Array(saved.keys), owner: nil)
        for (type, data) in saved { pb.setData(data, forType: type) }
    }
}

enum KeySimulator {

    /// **A key with a modifier stamped on it, and the modifier put back down
    /// afterwards** — the second half of which was missing until 2026-09-14 and
    /// is the whole of this comment.
    ///
    /// The ⌘ is **flag-only**: there is no ⌘ `keyDown`/`keyUp` and no
    /// `flagsChanged` asserting it, so the session never believes a modifier is
    /// physically held while this runs. That half was always right.
    ///
    /// What was wrong is what it left behind. `CGEventSource.flagsState` reports
    /// **whatever the last event's flags said**, and the `keyUp` here carried
    /// `.maskCommand` — so after every probe the session believed ⌘ was held,
    /// indefinitely, until Victor's next real keystroke healed it. That is the
    /// stale-⌘ bug `area-crop.md` documents for `TerminalBinding.tap(key:command:)`
    /// and which was fixed there on 2026-09-10; this poster never got the fix,
    /// and the rule is the same one: **release the modifier with a `flagsChanged`
    /// carrying the state the keyboard is left in.**
    ///
    /// It matters more here than it did there, because of the other half of that
    /// same rule: **the window server merges live modifier state back into a
    /// posted key.** A letter arriving while the session believes ⌘ is down is
    /// delivered as **⌘ + that letter** — and the probe letters the loop types
    /// are `q z j k w y v`, which against TextEdit are *quit*, *close the
    /// document*, *undo* and four edits. A sentence's worth of keystrokes
    /// vanishing, and an empty victim document, are exactly what that would look
    /// like.
    ///
    /// **Stamped**, too: `keyboardEventSource: nil` gave the event pid 0 and no
    /// `userData`, so this app's own probe reached its own tap looking exactly
    /// like a key Victor had pressed. Every other poster in this repo carries
    /// `backButtonStamp` for that reason, and `WT_KEY_TRACE` now reads it.
    static func simulateKeyPress(keyCode: CGKeyCode, flags: CGEventFlags = []) {
        let source = CGEventSource(stateID: .hidSystemState)
        source?.userData = HotkeyTap.backButtonStamp
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up   = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else { return }
        down.flags = flags
        // **The release carries nothing** (2026-09-14, the fifth occurrence).
        // `CGEventSource.flagsState` reports whatever the **last** event's flags
        // said, so a key-up stamped with ⌘ *is* the session believing ⌘ is held.
        // The trailing `flagsChanged` below was supposed to undo that and did
        // not — it was announced on `keyCode`, the **C** of ⌘C, and a modifier
        // transition on a letter key is not one. Both halves are fixed: the
        // release is bare, and the clear is announced on the modifier's own key.
        up.flags = []
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        guard !flags.isEmpty else { return }
        for (mask, key) in Self.modifierKeys where flags.contains(mask) {
            guard let clear = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)
            else { continue }
            clear.type = .flagsChanged
            clear.flags = []
            clear.post(tap: .cghidEventTap)
        }
    }

    /// The modifier a flag is announced on. A `flagsChanged` carries a
    /// **modifier's** keycode; one carrying the letter being typed is ignored.
    private static let modifierKeys: [(CGEventFlags, CGKeyCode)] = [
        (.maskCommand, 55), (.maskControl, 59), (.maskAlternate, 58),
        (.maskShift, 56), (.maskSecondaryFn, 63),
    ]

    static func cmdC() { simulateKeyPress(keyCode: 0x08, flags: .maskCommand) }
}
