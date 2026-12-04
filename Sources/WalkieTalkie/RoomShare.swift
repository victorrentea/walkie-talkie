import AppKit
import ObjectiveC

/// **Everything this app draws is in a Teams/Zoom share; nothing it draws is in
/// its own pictures** (2026-11-20, Victor: *"every thing that Walkie Talkie draws
/// should be visible in Zoom and Teams screen share"* — the folder menu of a new
/// session was *"too mysterious otherwise"*, and the edge dust *"we worked so hard
/// … and they don't see it"*).
///
/// Until that day almost every window was `sharingType = .none`, which hid it
/// from every capture — the room's included. Rewriting forty call sites would be
/// forty chances to miss one, so the rule is caught at the source, the way
/// `Offstage` catches frames:
///
/// - **`setSharingType:` is swizzled**: a `.none` asked for outside the
///   shutter's picture is written as `.readOnly`. Every existing `.none` /
///   `capturable ? … : .none` keeps compiling and means *out of my own shots*.
/// - **`ReplyPanel.outOfShot` takes every window of the process to `.none`** for
///   the length of the shutter's `screencapture` (and the film's frame grab, the
///   ripple's frame), then back to `.readOnly` — the reply pop-up's mechanism
///   since 2026-10-12, widened from one window to all of them. A viewer of the
///   share sees them gone for the ~0.2 s of a shot.
/// - `WT_SHARE_ALL=0` puts the old behaviour back (every `.none` honoured).
///
/// **Except over Victor Mac' ⌥⇧ zoom, where a window above the glass stays `.none`**
/// (2026-12-04, Victor: *"când sunt în zoom sintetic și fac o dictare, am impresia că
/// văd animația dublată. De exemplu cea de val care curăță ecranul"*). That zoom
/// (`ShareZoom`) is an opaque window at `maximumWindow + 3` showing a film of the
/// display. Three of this app's windows are put **above** it on purpose, to be drawn
/// unmagnified over the zoomed picture — the stop's wave and the shot's flight
/// (`CaptureFlash.flightLevel`) and an anchored halo (`CaretHalo.restLevel`) — and each
/// was written `sharingType = .none`, which is what kept it out of the film. The swizzle
/// above turned those into `.readOnly`, so the film had them too: once on top, once
/// magnified under it. `staysOut` puts the `.none` back for exactly that case — above
/// the glass, while the zoom is on — whatever is asked for; the room does not see those
/// three for the length of a zoom (as it never did before 2026-11-20). Everything under
/// the glass is filmed and shown once, magnified, as before.
enum RoomShare {
    static let on = ProcessInfo.processInfo.environment["WT_SHARE_ALL"] != "0"

    /// Victor Mac' `ShareZoom.windowLevel` — change one, change the other.
    static let glassLevel = Int(CGWindowLevelForKey(.maximumWindow)) + 3

    /// A window at `level` is drawn over the zoom's glass and must not be in its film.
    static func staysOut(level: Int, zoomOn: Bool) -> Bool { zoomOn && level > glassLevel }

    /// **After a level change, or the zoom going on or off**: write the window's sharing
    /// again, so the setter below decides it for where the window now stands.
    static func resync(_ window: NSWindow?) {
        guard on, let window, !ReplyPanel.inShot else { return }
        window.sharingType = .readOnly
    }

    /// The zoom went on or off: every window, after the others' own reactions to it
    /// (`CaretHalo` moves its panel across the glass on the same note).
    static func zoomChanged() {
        DispatchQueue.main.async { NSApp.windows.forEach(resync) }
    }

    /// From `main.swift`, before the first window.
    static func install() {
        guard on,
              let a = class_getInstanceMethod(NSWindow.self, #selector(setter: NSWindow.sharingType)),
              let b = class_getInstanceMethod(NSWindow.self, #selector(NSWindow.wt_setSharingType(_:)))
        else { return }
        method_exchangeImplementations(a, b)
        ReplyPanel.shareZoomChanged.append { _ in zoomChanged() }
    }

    /// Main thread, from `outOfShot`: every window out of the picture about to be
    /// taken (`taking`), or back in the share once it is.
    static func shot(_ taking: Bool) {
        guard on else { return }
        for w in NSApp.windows { w.sharingType = taking ? .none : .readOnly }
    }
}

extension NSWindow {
    // After the exchange `wt_setSharingType` calls the original setter.
    @objc fileprivate func wt_setSharingType(_ type: NSWindow.SharingType) {
        if RoomShare.staysOut(level: level.rawValue, zoomOn: ReplyPanel.shareZoomOn) { wt_setSharingType(.none); return }
        wt_setSharingType(type == .none && !ReplyPanel.inShot ? .readOnly : type)
    }
}
