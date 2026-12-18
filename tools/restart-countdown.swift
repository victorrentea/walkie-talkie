// The restart gate's own countdown, drawn on the Retina (2026-12-18).
//
// Victor: *"display yourself on Retina countdown timer … whenever you start the gate, the gate itself
// outside of the actual code should warn. Don't pollute the code of the application."* So it is
// not Walkie Talkie's: `tools/restart_gate.py wait --countdown N` runs this once the gate is open,
// kills it if he starts dictating (the restart then waits again), and lets it end on its own when the
// restart goes ahead. `relay-restart.sh` compiles it once into `~/.walkie-talkie/bin/`.
//
//   restart-countdown <seconds> [what]     e.g. restart-countdown 10 "Walkie Talkie"
//
// The pill: bottom centre of the built-in display (the main one with the lid closed), click-through,
// over everything, never activating. `in 10 s` at the start, then every five seconds, and every
// second through the last five: `5`, `4`, `3`, `2`, `1`.
import AppKit

let args = CommandLine.arguments
let total = max(1, Int(args.count > 1 ? args[1] : "10") ?? 10)
let what = args.count > 2 ? args[2] : "Walkie Talkie"

func builtIn() -> NSScreen {
    NSScreen.screens.first { screen in
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        else { return false }
        return CGDisplayIsBuiltin(id) != 0
    } ?? NSScreen.main ?? NSScreen.screens[0]
}

/// What the pill says `left` seconds before the restart — the same text until it should change.
func label(_ left: Int) -> String {
    if left <= 5 { return "🔄 \(what) restarting in \(left)" }
    return "🔄 \(what) restarting in \((left + 4) / 5 * 5) s"
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let field = NSTextField(labelWithString: label(total))
field.font = .systemFont(ofSize: 28, weight: .semibold)
field.textColor = .white
field.alignment = .center

let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                    backing: .buffered, defer: false)
panel.isOpaque = false
panel.backgroundColor = .clear
panel.hasShadow = true
panel.ignoresMouseEvents = true
panel.level = .screenSaver
panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

let pill = NSView()
pill.wantsLayer = true
pill.layer?.backgroundColor = NSColor(calibratedRed: 0.10, green: 0.10, blue: 0.12, alpha: 0.88).cgColor
pill.layer?.cornerRadius = 18
pill.layer?.borderWidth = 2
pill.layer?.borderColor = NSColor.systemOrange.cgColor
pill.addSubview(field)
panel.contentView = pill

func place() {
    field.sizeToFit()
    let size = NSSize(width: field.frame.width + 56, height: field.frame.height + 28)
    let screen = builtIn().visibleFrame
    panel.setFrame(NSRect(x: screen.midX - size.width / 2, y: screen.minY + 90,
                          width: size.width, height: size.height), display: true)
    field.frame.origin = NSPoint(x: 28, y: 14)
}

place()
panel.orderFrontRegardless()

var left = total
Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { timer in
    left -= 1
    if left <= 0 { timer.invalidate(); app.terminate(nil); return }
    let text = label(left)
    if text != field.stringValue { field.stringValue = text; place() }
}
signal(SIGTERM) { _ in exit(0) }
app.run()
