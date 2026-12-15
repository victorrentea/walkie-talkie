import AppKit

/// **The muted microphone stays on screen** (2026-11-15, Victor: *"trebuie să
/// apară, să rămână persistent pe ecran, undeva jos, ca și cum ar fi volumul
/// de la Mac, cum am implementat pentru addons … cât e microfonul oprit"* — and
/// the 🔇 the first build flashed is a speaker, not a microphone; no emoji is a
/// crossed microphone, so it is drawn: `mic.slash.fill`).
///
/// Victor Mac' `VolumeHUD` look, reproduced here (this app may not depend on
/// it): a 200 pt square of dark frosted glass, 140 pt above the bottom edge,
/// centred on the screen the pointer is on. Up for as long as the device the
/// apps listen through is muted — by Link ×2 (`MicMute`) or by anything else
/// (the Wave XLR's own tap) — read every 2 s off the main thread; live again →
/// the plain microphone for 1.5 s, then gone. Click-through, in no screenshot.
final class MicMuteHUD {
    static let shared = MicMuteHUD()

    private static let side: CGFloat = 200
    private let queue = DispatchQueue(label: "mic-mute-hud", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var panel: NSPanel?
    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var shownMuted = false
    private var hideWork: DispatchWorkItem?

    var describe: [String: Any] {
        ["muted": shownMuted, "claude": claudeState, "visible": (panel?.isVisible ?? false) && (panel?.alphaValue ?? 0) > 0,
         "frame": panel.map { NSStringFromRect($0.frame) } ?? ""]
    }

    func start() {
        guard timer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 1, repeating: 2)
        t.setEventHandler { [weak self] in self?.read() }
        t.resume()
        timer = t
    }

    /// Now, not at the next tick — after a toggle.
    func sync() { queue.async { self.read() } }

    private func read() {
        let state = MicMute.describe
        let muted = state["muted"] as? Bool ?? false
        let name = state["device"] as? String ?? ""
        DispatchQueue.main.async { self.show(muted: muted, device: name) }
    }

    private func show(muted: Bool, device: String) {
        if muted {
            hideWork?.cancel()
            let p = panel ?? build()
            panel = p
            set(symbol: "mic.slash.fill", tint: .systemRed, text: "Muted — \(device)")
            place(p)
            p.alphaValue = 1
            p.orderFrontRegardless()
            shownMuted = true
        } else if shownMuted {
            shownMuted = false
            guard let p = panel else { return }
            set(symbol: "mic.fill", tint: NSColor.white.withAlphaComponent(0.8), text: "Live — \(device)")
            fadeOut(p, after: 1.5)
        }
    }

    /// The fade's completion never comes with the display asleep (seen
    /// 2026-11-15, the HUD stayed): the end is on a clock of its own.
    private func fadeOut(_ p: NSPanel, after delay: Double) {
        let work = DispatchWorkItem { [weak self, weak p] in
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.25
                p?.animator().alphaValue = 0
            }
            let gone = DispatchWorkItem { p?.alphaValue = 0; p?.orderOut(nil) }
            self?.hideWork = gone
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: gone)
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - ☎️ A Claude Desktop call paused from the DJI Link button (2026-12-14)

    /// **A pill in the Retina's bottom-left corner, quiet, up for as long as the call is paused**
    /// (2026-12-14, the same day, Victor: *"să nu stea prea vizibilă … overlay în stânga jos ca
    /// celelalte overlay-uri de Victor Mac … persistentă … fără buton de dismiss … dispare dacă l-am
    /// activat la loc"*; the first build used the 200 pt mute square, centred — too loud). Victor
    /// Mac' `BottomLeftBanner` placement (flush to the built-in display's corner, dark glass), at
    /// about half its 63 pt: Clawd crossed out + `Claude is not listening`. No button, no hover,
    /// click-through, out of screen shares; it goes when the call is unpaused or over. On main.
    private var claudePill: NSPanel?
    private static let pillHeight: CGFloat = 34

    func showClaude(muted: Bool) {
        guard muted else { clearClaude(); return }
        let p = claudePill ?? buildClaudePill()
        claudePill = p
        let screens = NSScreen.screens
        let screen = screens.first(where: SpawnTerminal.isBuiltIn) ?? NSScreen.main ?? screens.first
        if let f = screen?.frame { p.setFrameOrigin(NSPoint(x: f.minX, y: f.minY)) }
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            p.animator().alphaValue = Self.pillAlpha
        }
    }

    /// Unpaused, or the call is over: gone.
    func clearClaude() {
        guard let p = claudePill, p.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            p.animator().alphaValue = 0
        }, completionHandler: { [weak p] in
            if p?.alphaValue == 0 { p?.orderOut(nil) }
        })
    }

    /// Translucent: there, not loud.
    private static let pillAlpha: CGFloat = 0.8

    var claudeState: Any {
        guard let p = claudePill, p.isVisible, p.alphaValue > 0 else { return NSNull() }
        return ["frame": NSStringFromRect(p.frame), "alpha": p.alphaValue]
    }

    private func buildClaudePill() -> NSPanel {
        let h = Self.pillHeight
        let text = NSTextField(labelWithString: "Claude is not listening")
        text.font = .systemFont(ofSize: 14, weight: .semibold)
        text.textColor = NSColor.white.withAlphaComponent(0.9)
        text.sizeToFit()
        let art = Self.clawd(crossed: true, height: 20)
        let lead: CGFloat = 12, gap: CGFloat = 8, trail: CGFloat = 14
        let w = lead + art.size.width + gap + ceil(text.frame.width) + trail
        let rect = NSRect(x: 0, y: 0, width: w, height: h)
        let p = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.level = .statusBar
        p.sharingType = .none
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let glass = NSVisualEffectView(frame: rect)
        glass.material = .hudWindow
        glass.appearance = NSAppearance(named: .vibrantDark)
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.wantsLayer = true
        // Flush to the corner: only the top-right corner is rounded, like a tab out of it.
        glass.layer?.cornerRadius = 9
        glass.layer?.maskedCorners = [.layerMaxXMaxYCorner]
        glass.layer?.masksToBounds = true
        p.contentView = glass
        let icon = NSImageView(frame: NSRect(x: lead, y: (h - art.size.height) / 2, width: art.size.width, height: art.size.height))
        icon.image = art
        icon.imageScaling = .scaleNone
        glass.addSubview(icon)
        text.frame.origin = NSPoint(x: icon.frame.maxX + gap, y: (h - text.frame.height) / 2)
        glass.addSubview(text)
        return p
    }

    /// The pill as it is drawn, for a review (it is in no screenshot). On main.
    func writeClaudePNG(_ path: String) -> Bool {
        guard let view = claudePill?.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path))) != nil
    }

    /// Clawd, the ⌘⌃Q mascot's geometry (Victor Effects' `ClawdArt`: a 461×363 canvas, body
    /// 45,4 371×262, arm nubs to both edges at y 89…180, four legs to the bottom, `>` `<`
    /// eyes), drawn here because this app may not depend on that one. `crossed`: a red slash
    /// with a dark rim over him, the way `mic.slash` crosses the microphone.
    static func clawd(crossed: Bool, height: CGFloat) -> NSImage {
        let canvas = CGSize(width: 461, height: 363)
        let k = height / canvas.height
        let size = NSSize(width: canvas.width * k, height: height)
        return NSImage(size: size, flipped: true) { _ in
            guard let g = NSGraphicsContext.current?.cgContext else { return false }
            g.scaleBy(x: k, y: k)
            let clay = CGColor(srgbRed: 0xD9 / 255.0, green: 0x77 / 255.0, blue: 0x57 / 255.0, alpha: 1)
            let ink = CGColor(srgbRed: 0x2B / 255.0, green: 0x22 / 255.0, blue: 0x33 / 255.0, alpha: 1)
            g.setFillColor(clay)
            g.fill(CGRect(x: 45, y: 4, width: 371, height: 262))
            g.fill(CGRect(x: 0, y: 89, width: 461, height: 91))
            for (x0, x1) in [(45.0, 80.0), (127.0, 164.0), (296.0, 333.0), (381.0, 416.0)] {
                g.fill(CGRect(x: x0, y: 262, width: x1 - x0, height: 98))
            }
            // `>` and `<`, 94 px either side of the centre, at the eye line.
            g.setStrokeColor(ink)
            g.setLineWidth(24)
            g.setLineCap(.square)
            g.setLineJoin(.miter)
            let cx: CGFloat = 230.5, ey: CGFloat = 100, dx: CGFloat = 94, w: CGFloat = 26, h: CGFloat = 30
            g.move(to: CGPoint(x: cx - dx - w, y: ey - h)); g.addLine(to: CGPoint(x: cx - dx + w, y: ey)); g.addLine(to: CGPoint(x: cx - dx - w, y: ey + h))
            g.move(to: CGPoint(x: cx + dx + w, y: ey - h)); g.addLine(to: CGPoint(x: cx + dx - w, y: ey)); g.addLine(to: CGPoint(x: cx + dx + w, y: ey + h))
            g.strokePath()
            guard crossed else { return true }
            g.setLineCap(.round)
            let a = CGPoint(x: 40, y: 12), b = CGPoint(x: 421, y: 351)
            g.setStrokeColor(CGColor(gray: 0.08, alpha: 0.95))
            g.setLineWidth(58)
            g.move(to: a); g.addLine(to: b); g.strokePath()
            g.setStrokeColor(NSColor.systemRed.cgColor)
            g.setLineWidth(34)
            g.move(to: a); g.addLine(to: b); g.strokePath()
            return true
        }
    }

    private func set(symbol: String, tint: NSColor, text: String) {
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: text)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 80, weight: .medium))
        icon.contentTintColor = tint
        label.stringValue = text
    }

    private func place(_ p: NSPanel) {
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
        guard let f = screen?.frame else { return }
        p.setFrameOrigin(NSPoint(x: f.midX - Self.side / 2, y: f.minY + 140))
    }

    private func build() -> NSPanel {
        let rect = NSRect(x: 0, y: 0, width: Self.side, height: Self.side)
        let p = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.level = .screenSaver
        p.sharingType = .none
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let glass = NSVisualEffectView(frame: rect)
        glass.material = .hudWindow
        glass.appearance = NSAppearance(named: .vibrantDark)
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 18
        glass.layer?.masksToBounds = true
        p.contentView = glass
        icon.frame = NSRect(x: 0, y: 56, width: Self.side, height: 120)
        icon.imageScaling = .scaleNone
        glass.addSubview(icon)
        label.frame = NSRect(x: 10, y: 22, width: Self.side - 20, height: 18)
        label.alignment = .center
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = NSColor.white.withAlphaComponent(0.85)
        label.lineBreakMode = .byTruncatingTail
        glass.addSubview(label)
        return p
    }

    /// The panel as it is drawn, for a review (`sharingType = .none` keeps it
    /// out of every screenshot). On main.
    func writePNG(_ path: String) -> Bool {
        guard let view = panel?.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path))) != nil
    }
}
