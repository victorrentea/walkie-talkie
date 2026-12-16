import AppKit

// `--home <dir>` relocates the outbox (one directory per agent session when
// several run at once). Defaults to ~/.walkie-talkie. Screenshots are not part of
// it — they go to Caches, under a folder per relay session.
var args = CommandLine.arguments.dropFirst().makeIterator()
while let arg = args.next() {
    switch arg {
    case "--home":
        if let path = args.next() {
            Outbox.home = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
            Outbox.outboxURL = Outbox.home.appendingPathComponent("outbox.jsonl")
            // Shots are deliberately **not** relocated with it. They live in
            // Caches so the system can reclaim them, and the per-session folder
            // there already does the separating that `--home` was doing for them.
        }
    case "--label":
        if let label = args.next() { SessionLabel.override(label) }
    case "--help", "-h":
        print("""
        Walkie Talkie — floating overlay that records what you dictate,
        transcribes it locally, and relays it with the text you had selected
        and your screenshots to a waiting agent.

          --home <dir>   outbox directory (default ~/.walkie-talkie). Screenshots
                         always go to ~/Library/Caches/ro.victorrentea.wispr-relay,
                         under a folder per relay session, so the system can
                         reclaim them.
          --label <s>    what the title calls this session (default: folder@branch
                         of the working directory it was launched in)

        Messages are appended as JSON lines to <dir>/outbox.jsonl.
        """)
        exit(0)
    default:
        break
    }
}

// **Launched by path from a shell? Start over through LaunchServices.** macOS
// attributes a privacy grant to a *bundle identifier* only for a process it
// launched itself; a process started by its executable path is attributed to
// the **path**, i.e. filed as a second, unrelated app. That is how a duplicate
// "Walkie Talkie" — same name, generic `exec` icon — came to sit in System
// Settings beside the real one, holding Screen Recording and Automation grants
// of its own (found 2026-09-08; the path rows dated 15:24 that day and
// 2026-08-28). Nothing in the repo launches it that way: it is what a person
// does to watch the log on stdout, which is a reasonable thing to want and a
// bad thing to leave working. So the direct launch is honoured by relaunching
// the bundle properly, before anything here has asked macOS for a single
// permission.
// `Permissions.probeScreenRecording`: this binary run as a child of the app, to
// ask what the app itself cannot see until it restarts. Before the relaunch below.
if CommandLine.arguments.contains(Permissions.screenProbeFlag) {
    print(CGPreflightScreenCaptureAccess() ? "granted" : "missing")
    exit(0)
}
relaunchThroughLaunchServicesIfNeeded()

// Draw the spawn folder menu into a PNG and quit — the only way to look at a
// panel that no screen capture can contain. See `SpawnFolderMenu.shoot`.
if let out = ProcessInfo.processInfo.environment["WT_SHOOT_MENU"] {
    NSApplication.shared.setActivationPolicy(.accessory)
    SpawnFolderMenu.shoot(to: out)
    exit(0)
}

// The bottom tab's lights at nine moments of their pass, and quit —
// `WT_SHOOT_TAB=/tmp/tab.png`. See `MicAnnouncer.shootTab`.
if let out = ProcessInfo.processInfo.environment["WT_SHOOT_TAB"] {
    NSApplication.shared.setActivationPolicy(.accessory)
    MicAnnouncer.shootTab(to: out)
    exit(0)
}

// Compose a contact sheet out of JPEGs already on disk and quit —
// `WT_SHOOT_SHEET=/tmp/sheet.png WT_SHEET_FRAMES=/path/to/dir`. The sheet is
// what the agent sees of a screen recording, so it has to be reviewable without
// making a recording first: this takes any folder of frames, in name order, and
// lays them out exactly as `FilmSheet.write` will. See `FilmSheet`.
if let out = ProcessInfo.processInfo.environment["WT_SHOOT_SHEET"] {
    NSApplication.shared.setActivationPolicy(.accessory)
    let dir = ProcessInfo.processInfo.environment["WT_SHEET_FRAMES"] ?? "."
    let urls = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [])
        .filter { $0.hasSuffix(".jpg") || $0.hasSuffix(".jpeg") || $0.hasSuffix(".png") }
        .sorted()
        .map { URL(fileURLWithPath: dir).appendingPathComponent($0) }
    let fps = Double(ProcessInfo.processInfo.environment["WT_SHEET_FPS"] ?? "") ?? 5
    let frames = urls.enumerated().map {
        FilmSheet.Frame(url: $1, at: Double($0) / fps, index: $0 + 1)
    }
    if FilmSheet.write(frames: frames, to: URL(fileURLWithPath: out)) == nil {
        FileHandle.standardError.write(Data("no sheet written — no readable frames in \(dir)\n".utf8))
        exit(1)
    }
    exit(0)
}

// Record the screen for N seconds and print what came out —
// `WT_SHOOT_FILM=3`. The capture path is the half of the recording feature that
// no gesture can exercise safely (a gesture needs a dictation, a dictation needs
// a microphone), and it is the half with the measurements in it: this is where
// the frame rate it actually achieves, the drop count and the sheet are checked.
// See `ScreenFilm`.
if let spec = ProcessInfo.processInfo.environment["WT_SHOOT_FILM"] {
    NSApplication.shared.setActivationPolicy(.accessory)
    let seconds = Double(spec) ?? 3
    // `WT_SHOOT_FILM_AREA=x,y,w,h` (AppKit global points) films only that box,
    // as 🔽 ↑ does after a wheel crop (2026-11-21).
    var area: NSRect?
    var areaScreen: NSScreen?
    if let box = ProcessInfo.processInfo.environment["WT_SHOOT_FILM_AREA"]?
        .split(separator: ",").compactMap({ Double($0) }), box.count == 4 {
        let r = NSRect(x: box[0], y: box[1], width: box[2], height: box[3])
        area = r
        areaScreen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: r.midX, y: r.midY)) }
    }
    guard let film = ScreenFilm.start(area: area, on: areaScreen) else { exit(1) }
    // `WT_SHOOT_FILM_KEYS=1`: ⌃⌥J at 0.6, 1.2 and 1.8 s, then `hi` typed, handed
    // to `FilmKeys` as the tap would — no key is posted (2026-12-10). A chord no
    // screen is likely to be showing: the eval's control must not read it off one.
    if ProcessInfo.processInfo.environment["WT_SHOOT_FILM_KEYS"] != nil {
        for t in [0.6, 1.2, 1.8] {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                FilmKeys.note(code: 0x26, flags: [.maskControl, .maskAlternate], characters: "", autorepeat: false)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.3) {
            FilmKeys.note(code: 0x04, flags: [], characters: "h", autorepeat: false)
            FilmKeys.note(code: 0x22, flags: [], characters: "i", autorepeat: false)
        }
        // …and clicks where the pointer is (2026-12-16): a left click at 1.0 s, a
        // right one at 1.4 s, a left drag 120 pt right at 2.0 s — handed to
        // `FilmKeys` as the tap would, nothing posted.
        let at = CGEvent(source: nil)?.location ?? .zero
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            FilmKeys.noteMouse(button: .left, down: true, location: at, flags: [], clicks: 1)
            FilmKeys.noteMouse(button: .left, down: false, location: at, flags: [], clicks: 1)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            FilmKeys.noteMouse(button: .right, down: true, location: at, flags: [], clicks: 1)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            FilmKeys.noteMouse(button: .left, down: true, location: at, flags: [], clicks: 1)
            FilmKeys.noteMouse(button: .left, down: false, location: CGPoint(x: at.x + 120, y: at.y),
                               flags: [], clicks: 1)
        }
    }
    // The run loop, not `Thread.sleep`: every frame's grab hops to main.
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    guard let out = film.stop() else { exit(1) }
    let achieved = Double(out.frames.count) / max(out.duration, 0.001)
    print(String(format: "%d frames over %.2fs = %.1f fps (asked %.0f), %d dropped",
                 out.frames.count, out.duration, achieved, ScreenFilm.fps, out.dropped))
    print("frames: \(out.dir.path)")
    print("sheet:  \(out.sheet?.path ?? "none")")
    if !out.keys.isEmpty {
        print("keys:   \(FilmKeys.line(out.keys))")
        // The key track is muxed into the video off this thread.
        RunLoop.main.run(until: Date().addingTimeInterval(3))
    }
    exit(0)
}

// Draw the caret halo on a dark ground and a light one, at both its opacities,
// and quit — the only way to judge a falloff on a panel no screen capture can
// contain. See `CaretHalo.shoot`.
if let out = ProcessInfo.processInfo.environment["WT_SHOOT_HALO"] {
    NSApplication.shared.setActivationPolicy(.accessory)
    CaretHalo.shoot(to: out)
    exit(0)
}

// The stop's wave at four moments, on a dark ground and a light one, and quit.
// No capture can contain it. See `StopWave.shoot`.
if let out = ProcessInfo.processInfo.environment["WT_SHOOT_WAVE"] {
    NSApplication.shared.setActivationPolicy(.accessory)
    StopWave.shoot(to: out)
    exit(0)
}

// The resting chip's walkie with a project's logo beside it, on a dark ground and
// a light one, and quit: `WT_SHOOT_PROJECT_LOGO=<dir>
// WT_SHOOT_PROJECT_LOGO_FOLDERS=~/workspace/petclinic:~/workspace/walkie-talkie`.
// See `ProjectLogo.shoot`.
if let out = ProcessInfo.processInfo.environment["WT_SHOOT_PROJECT_LOGO"] {
    NSApplication.shared.setActivationPolicy(.accessory)
    let folders = (ProcessInfo.processInfo.environment["WT_SHOOT_PROJECT_LOGO_FOLDERS"] ?? "")
        .split(separator: ":").map { (String($0) as NSString).expandingTildeInPath }
    ProjectLogo.shoot(into: out, folders: folders)
    exit(0)
}

// The chip's `📋 Re-paste ⌘⇧P` row on a dark ground and a light one — alone,
// and under `☠️ Kamikaze` for comparison — and quit. The chip cannot be
// captured, so this is the only way to see it. See `PasteHint.shoot`.
if let out = ProcessInfo.processInfo.environment["WT_SHOOT_HINT"] {
    NSApplication.shared.setActivationPolicy(.accessory)
    PasteHint.shoot(to: out)
    exit(0)
}

// The Permissions page as a PNG, with faked states, and quit — no window on any
// screen. `WT_SHOOT_PERMISSIONS=/tmp/p.png WT_PERMISSIONS_FAKE=accessibility:missing`.
// See `PermissionsPage.shoot`.
if let out = ProcessInfo.processInfo.environment["WT_SHOOT_PERMISSIONS"] {
    NSApplication.shared.setActivationPolicy(.accessory)
    PermissionsPage.shoot(to: out)
}

// The halo round the pointer for a fixed number of seconds, cycling its swell,
// and capturable — the only way to *watch* a panel that no screen recording can
// contain. See `CaretHalo.demo`.
if let spec = ProcessInfo.processInfo.environment["WT_HALO_DEMO"] {
    NSApplication.shared.setActivationPolicy(.accessory)
    CaretHalo.demo(seconds: Double(spec) ?? 20)
}

// The states catalogue is shot with every window off the displays — `Offstage`.
if ProcessInfo.processInfo.environment["RELAY_SHOOT"] != nil { Offstage.install() }
// Every window in a Teams/Zoom share, out of the shutter's own frames — `RoomShare`.
RoomShare.install()

let app = NSApplication.shared
// **`.regular`, so it is in the Dock with a running dot under it** (Victor,
// 2026-09-07). It was `.accessory` for two months on the argument that an
// overlay is not an app you switch to — true, and beside the point the day the
// app deadlocks: an `.accessory` app has no Dock tile, so there is no ⌥-click →
// **Force Quit**, and the only way out of a frozen relay is Activity Monitor or
// a terminal that may itself be the thing being typed into. The tile is the
// escape hatch, and it costs nothing the rest of the time: the overlay is a
// `.nonactivatingPanel`, so nothing here starts taking focus.
//
// What it does cost is a menu bar whenever the app *is* frontmost — a Dock click
// is enough — and an app with no main menu shows an empty one. Hence
// `installAppMenu` below: ⌘Q, and the About row the status item already has.
app.setActivationPolicy(.regular)
installAppMenu(app)
let delegate = AppDelegate()
app.delegate = delegate
app.run()

/// The minimum a `.regular` app owes its menu bar: the app menu, About, Hide and
/// Quit. Everything the relay actually does is in the status item — this is here
/// so the one moment the app is frontmost does not look broken.
private func installAppMenu(_ app: NSApplication) {
    let name = "Walkie Talkie"
    let appMenu = NSMenu()
    appMenu.addItem(withTitle: "About \(name)", action: #selector(AppMenuActions.about), keyEquivalent: "")
        .target = AppMenuActions.shared
    appMenu.addItem(.separator())
    appMenu.addItem(withTitle: "Hide \(name)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    appMenu.addItem(.separator())
    appMenu.addItem(withTitle: "Quit \(name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

    let appItem = NSMenuItem()
    appItem.submenu = appMenu
    let main = NSMenu()
    main.addItem(appItem)
    app.mainMenu = main
}

/// A target for the About row. `NSMenuItem` needs an object to send to, and the
/// status item's own controller does not exist yet at this point in launch.
private final class AppMenuActions: NSObject {
    static let shared = AppMenuActions()
    @objc func about() { GestureGuide.show(at: .about) }
}

/// Re-exec through `open` when this bundle's executable was started by path.
///
/// The test is the parent: `open`, the Dock and the `SMAppService` login item
/// all arrive from **launchd**, which is pid 1, while a shell that ran the
/// binary is still sitting there as the parent. A plain `swift build` binary is
/// left alone — it lives in `.build`, not inside a `.app`, so it has no bundle
/// identity to be mistaken for in the first place, which is what keeps
/// `RELAY_SHOOT` and every other development run working unchanged.
private func relaunchThroughLaunchServicesIfNeeded() {
    guard ProcessInfo.processInfo.environment["WT_ALLOW_DIRECT"] == nil else { return }
    guard getppid() != 1 else { return }

    let bundleURL = Bundle.main.bundleURL
    guard bundleURL.pathExtension == "app" else { return }

    let note = """
    walkie: started by path from a shell — macOS would file this as a SECOND privacy
    walkie: client keyed by the path, which is how a duplicate "Walkie Talkie" with a
    walkie: generic exec icon appears in System Settings. Relaunching \(bundleURL.path)
    walkie: through `open` instead. Set WT_ALLOW_DIRECT=1 to run it here anyway.

    """
    FileHandle.standardError.write(Data(note.utf8))

    let open = Process()
    open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    // `-n` keeps the meaning of the gesture: the person asked for an instance to
    // start, and SingleInstance stands any older one down exactly as it did when
    // the binary was run directly.
    open.arguments = ["-n", "-a", bundleURL.path, "--args"] + CommandLine.arguments.dropFirst()
    do {
        try open.run()
    } catch {
        // Better a duplicate privacy row than an app that refuses to start.
        FileHandle.standardError.write(Data("walkie: could not relaunch (\(error)) — carrying on here.\n".utf8))
        return
    }
    exit(0)
}
