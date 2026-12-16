import AppKit

/// **A caught highlight flies into the chip's `“`, the way a crop flies into
/// its `📸`** (2026-12-16, Victor: *"când selectez text și textul ajunge în
/// tooltip … să se vadă o animație cum se vede când tai o poză … iei bucata
/// aia de ecran unde este selecția … și mi-l tragi ca pătrat … să fie un gest
/// că se duce în tooltip … să se vadă clar că l-ai luat"*).
///
/// Where it leaves from, first hit wins:
/// 1. the app's own answer — `SelectionCapture.selectionBounds()` (AX);
/// 2. the box his hand swept, made in the last `dragWindow` seconds
///    (`HotkeyTap.recentSelectionArea`) — Chrome pages and IntelliJ say nothing;
/// 3. a line-sized box at the pointer, so a highlight never lands unannounced.
/// The pixels of that box are taken once (`CGDisplayCreateImage`, this app's
/// windows out of it) and shrink into the row through `CaptureFlash.flyIntoChip`.
enum SelectionFlight {
    static let dragWindow: TimeInterval = 10
    /// Air round the ink, so the first frame reads as *this piece of the screen*.
    static let pad: CGFloat = 4
    /// The pointer's stand-in when nothing says where the highlight is.
    static let pointerBox = CGSize(width: 160, height: 28)

    /// Global Quartz points (top-left origin, primary display) → Cocoa
    /// (bottom-left). `primaryHeight` is the height of the screen at (0, 0).
    static func cocoa(_ quartz: CGRect, primaryHeight: CGFloat) -> NSRect {
        NSRect(x: quartz.minX, y: primaryHeight - quartz.maxY, width: quartz.width, height: quartz.height)
    }

    /// The box the flight leaves from, in Cocoa global points, cut to the screen
    /// it is on. Pure, so the order is tested (`SelectionFlightTests`).
    static func source(ax: CGRect?, drag: CGRect?, pointer: NSPoint,
                       screens: [NSRect], primaryHeight: CGFloat) -> NSRect? {
        let fallback = NSRect(x: pointer.x - pointerBox.width / 2, y: pointer.y - pointerBox.height / 2,
                              width: pointerBox.width, height: pointerBox.height)
        for candidate in [ax, drag].compactMap({ $0 }).map({ cocoa($0, primaryHeight: primaryHeight) }) + [fallback] {
            let box = candidate.insetBy(dx: -pad, dy: -pad)
            let middle = NSPoint(x: box.midX, y: box.midY)
            guard let screen = screens.first(where: { NSMouseInRect(middle, $0, false) })
                    ?? screens.max(by: { $0.intersection(box).area < $1.intersection(box).area }) else { continue }
            let cut = box.intersection(screen)
            if !cut.isNull, cut.width >= 8, cut.height >= 8 { return cut.integral }
        }
        return nil
    }

    /// Which display `box` (Cocoa global points) is on, and the box in that
    /// display's own points — what `CGDisplayCreateImage(_:rect:)` takes. Main.
    static func display(for box: NSRect) -> (CGDirectDisplayID, CGRect)? {
        let middle = NSPoint(x: box.midX, y: box.midY)
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(middle, $0.frame, false) }),
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let local = ScreenFilm.displayRect(box, on: screen) else { return nil }
        return (CGDirectDisplayID(number.uint32Value), local)
    }

    /// The pixels there, this app's windows out of the picture. Off main:
    /// `outOfShot` hops there for the sharing flip.
    static func grab(_ display: CGDirectDisplayID, _ local: CGRect) -> CGImage? {
        ReplyPanel.outOfShot { CGDisplayCreateImage(display, rect: local) }
    }
}

private extension NSRect {
    var area: CGFloat { isNull ? 0 : width * height }
}
