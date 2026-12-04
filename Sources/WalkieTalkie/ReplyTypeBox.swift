import AppKit

/// **⌨️ A typed answer to the reply pop-up, in a field at its bottom** (2026-12-04).
///
/// Victor: *"in dialogul de reply, sa am un buton nou in bara ei cu emoji de tastatura care
/// sa-mi deschida un camp text mic la baza dialogului care sa se expandeze pe masura ce scriu.
/// nu voi scrie mult de obicei. autofocus pe acel input text, send la enter."* — then, over a
/// first cut that hung it under the pop-up as a window of its own: *"have the input text wrapped
/// inside the window borders, not as a second window"*.
///
/// The ⌨️ in the pop-up's header (`ReplyPanel.build`) opens it, focused. **Return sends**,
/// **⌥⏎ / ⇧⏎** is a new line, **Esc** (or the ⌨️ again) takes it away. One line to start; the
/// pop-up grows down as the words wrap (`ReplyPanel.typingResized`, top edge kept).
///
/// **One field for the pop-up's life, re-seated by every rebuild**: the pop-up is a new view at
/// every repaint (a ⚡ answer streaming, a wheel notch), so the field is kept here and `build`
/// moves it into the new root — what is typed, the caret and undo go along.
///
/// **The pop-up takes the keyboard only while the field is open** (`ReplyWindow.wantsKey`) —
/// a non-activating panel allowed to become key, as `TypeInBox`. *Nothing calls
/// `NSApp.activate`* still holds.
enum ReplyTypeBox {
    private(set) static var box: NSView?
    private(set) static var field: ReplyTypeField?
    private static var hint: NSTextField?
    private static var send: ((String) -> Void)?
    /// The text's height at the last layout — a change re-fits the pop-up.
    private static var laidHeight: CGFloat = 0
    /// The field's lines wrapped to another count: the pop-up is re-fitted.
    static var onResize: (() -> Void)?

    static let placeholder = "Reply…  ⏎ send · esc"

    static var isOpen: Bool { box != nil }
    /// What the field holds — the desk's `typeReply`.
    static var text: String? { field?.string }

    static func open(send done: @escaping (String) -> Void) {
        close()
        send = done
        let tv = ReplyTypeField(frame: NSRect(x: 0, y: 0, width: 100, height: 22))
        tv.textColor = .white
        tv.insertionPointColor = .white
        tv.drawsBackground = false
        tv.isRichText = false
        tv.allowsUndo = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.textContainerInset = NSSize(width: 0, height: 2)
        tv.textContainer?.lineFragmentPadding = 0
        tv.textContainer?.widthTracksTextView = true
        tv.onCommand = { handle($0) }
        tv.onChange = { changed() }
        field = tv
        let b = NSView()
        b.wantsLayer = true
        b.layer?.cornerRadius = 8
        // Black under the typed words (2026-12-04, Victor: *"make text bg color black"*).
        b.layer?.backgroundColor = NSColor.black.cgColor
        b.layer?.borderColor = NSColor.white.withAlphaComponent(0.2).cgColor
        b.layer?.borderWidth = 1
        let h = NSTextField(labelWithString: placeholder)
        h.textColor = NSColor.white.withAlphaComponent(0.35)
        b.addSubview(h)
        b.addSubview(tv)
        hint = h
        box = b
        laidHeight = 0
    }

    static func close() {
        box?.removeFromSuperview()
        box = nil
        field = nil
        hint = nil
        send = nil
    }

    private static func font(_ scale: CGFloat) -> NSFont { .systemFont(ofSize: 15 * scale) }
    private static func pad(_ scale: CGFloat) -> CGFloat { 8 * scale }

    /// The text's own height at this width — at least one line.
    private static func textHeight(width: CGFloat, scale: CGFloat) -> CGFloat {
        guard let tv = field, let lm = tv.layoutManager, let tc = tv.textContainer else { return 0 }
        let f = font(scale)
        if tv.font != f { tv.font = f }
        tc.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        lm.ensureLayout(for: tc)
        let line = ceil(f.ascender - f.descender + f.leading) + 4
        return max(ceil(lm.usedRect(for: tc).height) + 4, line)
    }

    /// The whole box's height for a box `width` wide; 0 when closed.
    static func height(width: CGFloat, scale: CGFloat) -> CGFloat {
        guard isOpen else { return 0 }
        let p = pad(scale)
        return textHeight(width: width - 2 * p, scale: scale) + 2 * p
    }

    /// Into `root` at `frame` (from `build`), its insides laid out.
    static func place(in root: NSView, frame: NSRect, scale: CGFloat) {
        guard let b = box, let tv = field else { return }
        let p = pad(scale)
        let inner = frame.width - 2 * p
        let th = textHeight(width: inner, scale: scale)
        laidHeight = th
        b.frame = frame
        b.layer?.cornerRadius = 8 * scale
        tv.frame = NSRect(x: p, y: p, width: inner, height: th)
        if let h = hint {
            h.font = font(scale)
            h.isHidden = !tv.string.isEmpty
            h.frame = NSRect(x: p, y: p + th - (h.intrinsicContentSize.height + 2), width: inner, height: h.intrinsicContentSize.height)
        }
        root.addSubview(b)
    }

    /// The caret into the field — the pop-up's window must be allowed to be key first.
    static func focus(_ window: NSWindow) {
        guard let tv = field else { return }
        window.makeKey()
        window.makeFirstResponder(tv)
    }

    /// Desk only: `text` in the field as if typed, then Return when `submit`.
    static func type(_ text: String, submit: Bool) {
        guard let tv = field else { return }
        tv.string = text
        changed()
        if submit { finish() }
    }

    private static func changed() {
        guard let tv = field else { return }
        hint?.isHidden = !tv.string.isEmpty
        let scale = (tv.font?.pointSize ?? 15) / 15
        if textHeight(width: tv.frame.width, scale: scale) != laidHeight { onResize?() }
    }

    private static func handle(_ command: Selector) -> Bool {
        switch command {
        case #selector(NSResponder.insertNewline(_:)):
            let flags = NSApp.currentEvent?.modifierFlags ?? []
            if flags.contains(.option) || flags.contains(.shift) {
                field?.insertNewlineIgnoringFieldEditor(nil)
            } else {
                finish()
            }
            return true
        case #selector(NSResponder.insertLineBreak(_:)),
             #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
            field?.insertNewlineIgnoringFieldEditor(nil)
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            Log.info("⌨️ the reply pop-up's field dropped (esc)")
            ReplyPanel.closeTyping()
            return true
        default:
            return false
        }
    }

    private static func finish() {
        let text = (field?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        // Return on an empty field does nothing — it stays open.
        guard !text.isEmpty, let done = send else { return }
        Log.info("⌨️ the reply pop-up's field sent — \(text.count) chars")
        done(text)
    }
}

final class ReplyTypeField: NSTextView {
    var onCommand: ((Selector) -> Bool)?
    var onChange: (() -> Void)?

    override func doCommand(by selector: Selector) {
        if onCommand?(selector) == true { return }
        super.doCommand(by: selector)
    }

    override func didChangeText() {
        super.didChangeText()
        onChange?()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
