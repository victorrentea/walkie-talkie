import AppKit
import ApplicationServices

/// The terminal a dictation is typed into, once Victor has pointed the relay at
/// one — and the machinery that puts the words there.
///
/// **Why this exists.** Without it, attaching a session costs a trip into the
/// terminal to type `/relay`, an agent turn to arm a watcher on `outbox.jsonl`,
/// and a label filter that has to match. That is three things to get right
/// before the first word, in a workflow whose entire premise is that Victor is
/// away from the keyboard. Bound, the same dictation is typed straight into the
/// session he was looking at when he pressed the key, and the outbox goes back
/// to being what it always was underneath: the log.
///
/// **The binding is a handle, never a window.** Windows get reordered, tabs get
/// dragged between them, Spaces move underneath all of it — a reference to the
/// front window at bind time is stale by the second dictation. Every case of
/// `Handle` is instead something the terminal itself can be asked to resolve:
/// a tty, a tmux pane id, a process id. Delivery re-finds the target every
/// time, and says so plainly when it cannot.
///
/// **Nothing here steals focus except the fallback that has no choice.**
/// `do script … in <tab>` writes into a Terminal.app tab that is behind other
/// windows, on another Space, or minimised, without activating anything —
/// verified against a raw-mode reader, which is the shape a TUI actually has.
/// tmux `send-keys` is the same story one level down. Only `.keystroke` has to
/// bring the app forward, and it puts the focus back afterwards.
final class TerminalBinding {

    /// How the bound terminal is addressed at delivery time.
    enum Handle: Equatable {
        /// A Terminal.app tab, found by the tty it is showing. The tty survives
        /// tab reordering, being dragged into another window, and everything
        /// else Victor might do to the window between binding and speaking —
        /// which a tab index or a window id does not.
        case terminalApp(tty: String)

        /// A tmux pane, by its `%id`. Bound in preference to the tty whenever
        /// the tty turns out to be running tmux, because a tty binding there is
        /// quietly wrong: tmux hands the input to whichever pane is *active*
        /// when it arrives, so splitting the window after binding sends the
        /// next sentence somewhere Victor never pointed at.
        case tmux(pane: String, tty: String)

        /// A terminal panel inside VS Code or IntelliJ, addressed **through the
        /// editor's own extension** (`IDEBridge`): the relay hands the line to a
        /// loopback listener and the extension calls `sendText` on that exact
        /// terminal. Like the first two, it does not touch the focus.
        ///
        /// This is what `.keystroke` should have been and could not be from
        /// outside a window. It is guarded, because the extension hands back the
        /// shell's pid and a tty follows from that.
        case ide(IDEBridge.Handle)

        /// The last resort: no scripting surface and no extension answering —
        /// addressed by process id and driven with a paste and a Return.
        ///
        /// **The line goes wherever the caret is**, which is the whole problem:
        /// measured on a bound IntelliJ, a delivery with the caret in the editor
        /// pasted into the source file and pressed Return, and one with the
        /// caret in a second terminal tab landed in the wrong terminal — both
        /// reported as `delivered`, because "⌘V was sent" is all this can see.
        case keystroke(pid: pid_t, app: String)

        /// **A pane of an Orca terminal tab, by its tty** (2026-11-19, experimental —
        /// `OrcaBridge`). Orca's panes are real local ttys under a `login` of their
        /// own, so this is `.terminalApp` with another transport: the guard, the
        /// owner, liveness and the folder are asked of the tty exactly as there; the
        /// typing, the raise and the title go through Orca's CLI. Device path, like
        /// `.terminalApp`.
        case orca(tty: String)

        /// **The tty this handle delivers to, when there is one to name.**
        /// Published to disk so the status line can put a microphone in front of
        /// its own row — see `Outbox.publishBound`. The tty is the only handle
        /// both sides hold, which is the argument `~/.claude/cwd/<ttysNNN>`
        /// already runs in the other direction.
        ///
        /// A tmux pane answers with the **client's** tty, which is the outer
        /// Terminal tab and not the pty the agent is on, so it simply fails to
        /// match rather than matching the wrong session. `.keystroke` has no tty
        /// at all — that is the case that could not be guarded either.
        /// **Bare `ttysNNN`, never `/dev/ttysNNN`.** The two spellings are both
        /// in this file — the handle keeps the device path because that is what
        /// AppleScript compares a tab's `tty` against, and `address` keeps the
        /// short form because that is what a human reads. The consumer here is
        /// the status line, which resolves its own with `ps -o tty=` and gets
        /// the short one; publishing the path meant a marker that could never
        /// match, and matched nothing silently.
        var tty: String? {
            let short: (String) -> String = { ($0 as NSString).lastPathComponent }
            return deviceTTY.map(short)
        }

        /// **The same tty in the other spelling — `/dev/ttysNNN`.**
        ///
        /// Both exist because both are load-bearing, and neither converts for
        /// free at the point of use: `tty` above is the short form the status
        /// line and `~/.claude/cwd` are written in, and this is the device path
        /// **AppleScript compares a tab's `tty` against**. Every script in this
        /// file — the title, the window frame, the delivery — tests
        /// `tty of t is …`, and Terminal.app answers those with the path. A
        /// short name handed to any of them matches nothing, silently.
        ///
        /// This is what `RebindHistory` stores, so a row can be handed straight
        /// back to `bind(tty:)`.
        /// **What a restore needs to find this terminal again** — the published
        /// `bound-tty` line and the Dock tile's handoff (2026-09-26, TD13). The
        /// tty alone, except for tmux: `ttys006 %1`, the client's tty and **the
        /// pane that was bound**. Given the tty alone, `bind(tty:)` re-resolves to
        /// whichever pane is *active* at the restore, which is the pane he was
        /// last in, not the one the relay was pointed at. The first word is still
        /// the tty, so every reader that takes `$1` is unchanged.
        var restoreKey: String? {
            guard let tty = tty else { return nil }
            if case .tmux(let pane, _) = self { return "\(tty) \(pane)" }
            return tty
        }

        var deviceTTY: String? {
            switch self {
            case .terminalApp(let tty):   return tty
            case .orca(let tty):          return tty
            case .tmux(_, let tty):       return tty
            case .ide(let h):             return h.shellPID.flatMap { TerminalBinding.tty(ofPID: $0) }
            case .keystroke:              return nil
            }
        }
    }

    struct Target {
        let handle: Handle
        /// `petclinic@main` when a Claude Code was found on the bound tty and
        /// its working directory is a git repo — the same `folder@branch` the
        /// status line shows. Falls back to the app's own name.
        let label: String
        /// The address, spelled out: `ttys004`, `%3`, `IntelliJ IDEA`. Two
        /// sessions in one repo produce the same label and nothing else tells
        /// them apart.
        let address: String
        /// The **destination app**: `Terminal`, `Visual Code`, `IntelliJ IDEA`.
        ///
        /// It is what the overlay draws the icon of, and the icon is the half of
        /// the chip Victor reads without reading: three destinations that behave
        /// differently (a tty he can be refused at, an editor extension, a blind
        /// paste) and are otherwise told apart only by a folder name that is
        /// often the same in all three.
        let appName: String
        /// …and where to get that icon from. Kept as the bundle id rather than an
        /// `NSImage` because this type is built on a background queue, several
        /// subprocesses deep, and `NSWorkspace.icon` is a main-thread errand.
        let bundleID: String
        /// `petclinic@main` — the working directory of whatever is running on the
        /// bound tty, plus its git branch. **nil when there is no tty to ask**:
        /// a terminal panel inside VS Code or IntelliJ has none, and nothing
        /// outside those apps can even say which panel owns the caret, so there
        /// is no honest answer rather than a guessed one. The chip shows its
        /// folder row only when this is present.
        var folder: String?
        /// **What the terminal is currently calling itself** — the title the
        /// agent sets and keeps updating as it works (`✳ fixing the tax bug`),
        /// read from Terminal.app's `custom title` or tmux's `pane_title`.
        ///
        /// `folder@branch` says which *repo* the words are going to, and with
        /// two sessions open on the same branch that is not an answer. The title
        /// is the only thing that distinguishes them, and unlike everything else
        /// in the binding it moves — which is exactly why it is worth showing:
        /// a title that is still changing is a session that is still working.
        var title: String?
        /// Where that window sat on screen **at the instant of binding**, in
        /// Cocoa coordinates — the starting rectangle for the flight the overlay
        /// draws to say which window was captured.
        ///
        /// Deliberately not refreshed with the title: it is read once, used once,
        /// within a frame or two of the bind, and a window frame goes stale the
        /// moment Victor drags anything. Nothing downstream may treat it as the
        /// current position of the target.
        let sourceFrame: CGRect?
        let boundAt: Date
        /// **Which tab this is, beyond the tty number** (2026-09-27, TD21) — the
        /// `login` process Terminal.app started for the tab, by pid and start
        /// time. A tty is a number the kernel hands out again: a tab closed and a
        /// new one opened within seconds gets the same `ttysNNN`, and a check
        /// that asks only *is anyone on this tty* keeps the binding pointed at
        /// the stranger. nil for every other kind of target, and for a tab whose
        /// owner could not be read (the check then degrades to the old one).
        var owner: TTYOwner? = nil

        /// `bound-tty` and the Dock-restart handoff: `Handle.restoreKey`, plus
        /// the owner **on a second line** for a Terminal.app tab. Not beside the
        /// tty on the first line: the status line reads the whole first line
        /// (`read -r _bt`) and compares it with its own tty, so a second word
        /// there would take the microphone off every bound row. Every reader of
        /// the first word (`awk '{print $1; exit}'`, `.split()[:1]`) is unchanged.
        var restoreRecord: String? {
            guard let key = handle.restoreKey else { return nil }
            switch handle { case .terminalApp, .orca: break; default: return key }
            guard let owner = owner else { return key }
            return key + "\n" + owner.token
        }

        /// Whether delivery to this target can be checked before it happens.
        /// `.keystroke` cannot — see `foregroundIsShell`.
        var isGuarded: Bool {
            switch handle {
            case .keystroke: return false
            // Guarded exactly when the extension could tell us which process
            // owns the panel. It normally can; if it could not, saying so is
            // better than implying a check that will not happen.
            case .ide(let h): return h.isChat || h.shellPID != nil
            case .terminalApp, .tmux, .orca: return true
            }
        }
    }

    /// **The identity of the Terminal.app tab on a tty** (2026-09-27, TD21): the
    /// root of the tty's process tree — the `login` Terminal.app starts for every
    /// tab, which lives exactly as long as the tab — by pid **and** start time
    /// (a pid alone is reused too). Survives the tab being dragged to another
    /// window, which a window id or a tab index would not.
    struct TTYOwner: Equatable {
        let pid: Int32
        /// Epoch seconds, from `ps -o lstart` (one-second resolution).
        let started: Int

        /// `owner=12345@1758852383` — one whitespace-free word, for `bound-tty`,
        /// `.rebind` and `POST /bind {"owner"}`.
        var token: String { "owner=\(pid)@\(started)" }

        init(pid: Int32, started: Int) { self.pid = pid; self.started = started }

        /// Parses `token`, with or without the `owner=` prefix; nil on anything else.
        init?(token: String) {
            var t = token.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("owner=") { t.removeFirst("owner=".count) }
            let parts = t.split(separator: "@")
            guard parts.count == 2, let pid = Int32(parts[0]), let started = Int(parts[1]),
                  pid > 0, started > 0 else { return nil }
            self.init(pid: pid, started: started)
        }
    }

    /// What a delivery did, for the flash that reports it.
    enum Outcome {
        case delivered
        case noTarget
        /// The tab, pane or process is gone. The binding is dropped: a target
        /// that cannot be found again will not come back, and a stale one is
        /// worse than none — it makes every later dictation look delivered.
        case targetGone(String)
        /// The foreground process is a shell, or a program that hands the line
        /// to one (`shellCarriers`: `ssh`, `sudo`, `script`, a pager…), so the
        /// words would have been **executed** rather than typed at an agent.
        /// Nothing is sent, and nothing is written to the outbox.
        case wouldRunAsShell(String)
        case failed(String)
        /// **A dialog stayed open for `DialogGate.holdLimit`** (2026-11-25): the
        /// sentence waited for it and was never typed (or its Return never pressed).
        /// The caller keeps it undelivered.
        case heldTooLong(String)
    }

    /// **The sentence is waiting for a dialog in this tty to close** (2026-11-25) —
    /// `true` when the hold starts, `false` when it ends (delivered or given up).
    /// Called on the delivery thread; `AppDelegate` flashes `DialogGate.held`.
    static var onDialogHold: ((_ tty: String, _ held: Bool) -> Void)?

    private var current: Target?
    private let lock = NSLock()

    var target: Target? {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    private var bindFailure: String?

    /// Why the last `bind(app:)` bound nothing, in a few words — the hint the
    /// chip's *nothing bindable in front* carries (2026-09-28). Nil after a bind
    /// that succeeded or before any.
    var lastBindFailure: String? {
        lock.lock(); defer { lock.unlock() }
        return bindFailure
    }

    private func noteBindFailure(_ why: String?) {
        lock.lock(); bindFailure = why; lock.unlock()
    }

    // MARK: - Binding

    /// Bind the terminal Victor is looking at.
    ///
    /// The app is passed in rather than read here because this runs on the
    /// listener queue, several `osascript` and `ps` subprocesses deep, while
    /// "which app is in front" is a main-thread question whose answer has to be
    /// taken at the keypress — before any of that work has had a chance to move
    /// the focus.
    @discardableResult
    /// Whether `bind` would even try — Terminal.app or an editor `IDEBridge`
    /// recognises. A pure bundle-id test, so it can be asked from an event tap
    /// on every app switch without touching the main thread; `bind` still does
    /// the real work and can still refuse (an editor with no terminal open).
    static func isBindable(bundleID: String) -> Bool {
        bundleID == "com.apple.Terminal" || IDEBridge.kind(bundleID: bundleID) != nil
            || (bundleID == OrcaBridge.bundleID && OrcaBridge.enabled)
    }

    func bind(app: NSRunningApplication) -> Target? {
        let bundleID = app.bundleIdentifier ?? ""
        let name = app.localizedName ?? bundleID

        noteBindFailure(nil)
        let bound: Target?
        if bundleID == "com.apple.Terminal" {
            bound = bindTerminalApp(fallbackName: name, bundleID: bundleID, pid: app.processIdentifier)
        } else if bundleID == OrcaBridge.bundleID, OrcaBridge.enabled {
            // **The pane Orca shows** (2026-11-19, experimental): its active
            // workspace's active tab's active leaf, by Orca's own answer.
            if let pane = OrcaBridge.frontPane(), let tty = pane.tty {
                Log.info("bind: Orca's front pane \(pane.handle.prefix(13))… on \((tty as NSString).lastPathComponent) «\(pane.title ?? "")»")
                bound = orcaTarget(tty: tty, title: pane.title)
            } else {
                noteBindFailure("Orca shows no terminal pane")
                bound = nil
            }
        } else if let editor = IDEBridge.kind(bundleID: bundleID) {
            let window = Self.focusedWindow(pid: app.processIdentifier)
            // **Ask the editor.** Its extension knows which terminal is active,
            // can name it, and can hand back the shell's pid — three things
            // nothing outside the window has ever been able to answer.
            switch IDEBridge.bind(bundleID: bundleID, frontTitle: window.title) {
            case .noTerminal:
                // The extension answered and said there is no terminal in this
                // window. Nothing to type into, so nothing is bound — a paste
                // here would land in whatever the window *does* hold, which is a
                // source file. Refusing sends the same message the banner
                // already knows how to say: click into a terminal first.
                Log.error("⌘⌃B on \(name) — that window has no terminal open, not binding")
                noteBindFailure("no terminal open in \(Self.display(name))")
                bound = nil
            case .bound(let handle):
                bound = Target(handle: .ide(handle),
                               label: Self.display(name), address: "\(Self.display(name)) · \(handle.name)",
                               appName: Self.display(name), bundleID: bundleID,
                               // `folder@branch`, like every other target. It used
                               // to be the raw published path, which is why the row
                               // could read `/Users/victorrentea/workspace` — or,
                               // for a shell sitting at the root, just `/`.
                               folder: Self.folder(ofIDE: handle),
                               title: window.title,
                               sourceFrame: window.frame, boundAt: Date())
            case .noExtension:
                // Nobody answered at all: the extension is not installed, or the
                // window has not loaded it yet. Paste is what is left — it is
                // that or nothing — and it is announced as such.
                Log.error("no \(editor) extension answering — falling back to paste, which lands wherever the caret is")
                bound = Target(handle: .keystroke(pid: app.processIdentifier, app: name),
                               label: Self.display(name), address: Self.display(name),
                               appName: Self.display(name), bundleID: bundleID,
                               folder: nil, title: window.title,
                               sourceFrame: window.frame, boundAt: Date())
            }
        } else if bundleID == Self.claudeDesktop {
            // **Claude Desktop binds too** (2026-12-09, Victor: *"să poți să te binduiești la Claude
            // Code Desktop … să mă leg la Claude Desktop. Pentru ideea de a putea lansa sesiuni în
            // Cloud-ul lor"*): its Code tab's composer holds the caret when the app comes forward, so
            // the sentence is pasted there with its Return (`paste(_:into:)`). No tty: no read-back,
            // no ⌃X ⌃S, no model switch — and a cloud session cannot open the 📁 pictures.
            let window = Self.focusedWindow(pid: app.processIdentifier)
            Log.info("bind: Claude Desktop «\(window.title ?? "")» — pasted into its composer")
            bound = Target(handle: .keystroke(pid: app.processIdentifier, app: name),
                           label: "Claude Desktop", address: "Claude Desktop",
                           appName: "Claude Desktop", bundleID: bundleID,
                           folder: nil, title: window.title,
                           sourceFrame: window.frame, boundAt: Date())
        } else {
            // **Not a terminal, and no longer bound as if it were.** Every
            // non-Terminal app used to fall through to the paste path, so ⌘⌃B
            // pressed while looking at Chrome bound Chrome and typed the next
            // dictation into whatever field held the caret. Proven, with the
            // screen locked, by binding `loginwindow`. A refusal is the only
            // correct answer: there is no terminal here to deliver to.
            Log.error("⌘⌃B on \(name) — not a terminal, not binding")
            noteBindFailure("\(Self.display(name)) is not a terminal")
            bound = nil
        }

        guard let bound = bound else { return nil }
        // Pointed at a window that was already on screen — never a ✨ row.
        adopt(bound, spawned: false)
        return bound
    }

    /// **Bind a Terminal.app session by its tty**, for the one destination that
    /// was never pointed at: `SpawnTerminal` has just opened the window and
    /// `do script` handed back the device it landed on, so there is nothing to
    /// ask about "the tab in front" — the answer is already in hand, and asking
    /// again would be guessing at a window Victor's focus may already have left.
    ///
    /// Runs subprocesses — call it off the main thread, like every other bind.
    @discardableResult
    /// `spawned` says which of the two it was, and travels no further than
    /// `RebindHistory`: a window this app opened is marked ✨ in *Rebind to*, and
    /// nothing about the binding itself differs.
    ///
    /// **The tty is normalised first, and that fixes a live bug.** Callers hand
    /// this both spellings — `SpawnTerminal` returns `/dev/ttys014`, while
    /// `POST /bind` carries the short `ttys014` that `relay-restart.sh` reads out
    /// of `bound-tty` — and every AppleScript below compares against the path
    /// Terminal.app reports, which is the long one. A short name therefore built
    /// a `Target` that looked bound, answered the restart script with success,
    /// and could never find its tab again: no title, no window frame, and a first
    /// delivery that came back `targetGone`. Normalising here rather than in each
    /// script keeps the fix at the one door a caller-supplied tty comes through.
    ///
    /// **It fails when nothing hosts the tty** (2026-09-26, the test plan's §3.4:
    /// TD1, TD14). It used to always return a `Target`, so `POST /bind` bound
    /// `ttys999`, a restore bound a pty no Terminal tab owns (an IDE's), every
    /// failure path above it was dead code, and the first sentence released
    /// into it ended `targetGone` — with the outbox row already written. Now a
    /// tty is bindable only when a Terminal.app tab shows it (`liveTitles`, one
    /// `osascript` — the same one the *Rebind to* list uses for liveness) or a
    /// tmux client is attached to it; otherwise nil, which the route answers
    /// with 409 and the restore with its own retry and flash.
    ///
    /// `pane`: the tmux pane a restore names (`Handle.restoreKey`, TD13) — bound
    /// when it still exists, instead of whichever pane is active now.
    ///
    /// `owner`: the tab identity a restore remembers (`Target.owner`, TD21). When
    /// given and the tty is now hosted by a different tab — the bound one was
    /// closed during the restart and the number handed to a new tab — nothing is
    /// bound: a restore must not point the relay at a stranger. An old
    /// `bound-tty` without the second line passes nil and binds as before.
    func bind(tty: String, pane: String? = nil, owner expected: TTYOwner? = nil,
              spawned: Bool = false) -> Target? {
        guard let bound = resolve(tty: tty, pane: pane, owner: expected) else { return nil }
        adopt(bound, spawned: spawned)
        return bound
    }

    /// `bind(tty:)` without the binding: the `Target` a delivery to that tab
    /// needs, the bound one left as it is — the answer panel's ☠️ sends there.
    func resolve(tty: String, pane: String? = nil, owner expected: TTYOwner? = nil) -> Target? {
        let device = Self.devicePath(tty)
        let short = (device as NSString).lastPathComponent
        let tabs = Self.liveTitles()
        guard tabs[short] != nil || Self.tmuxPane(clientTTY: device) != nil else {
            // **An Orca pane** (2026-11-19, experimental) — asked only once
            // Terminal.app and tmux have both said no, and only of a running Orca.
            if let pane = OrcaBridge.pane(tty: device) {
                guard let bound = orcaTarget(tty: device, title: pane.title) else { return nil }
                if let expected = expected, let now = bound.owner, now != expected {
                    Log.error("bind: \(short) now belongs to another Orca pane (login \(now.pid), was \(expected.pid)) — not restored")
                    return nil
                }
                return bound
            }
            Log.error("bind: no Terminal.app tab, tmux client or Orca pane on \(short) — not bound")
            return nil
        }
        let title = tabs[short].flatMap { $0.isEmpty ? nil : $0 }
        guard let bound = terminalTarget(tty: device, title: title,
                                         fallbackName: "Terminal", bundleID: "com.apple.Terminal",
                                         pane: pane)
        else { return nil }
        if let expected = expected, case .terminalApp = bound.handle,
           let now = bound.owner, now != expected {
            Log.error("bind: \(short) now belongs to another tab (login \(now.pid), was \(expected.pid)) — the bound tab was closed, not restored")
            return nil
        }
        return bound
    }

    /// `ttys014` → `/dev/ttys014`; anything already a path is left alone.
    private static func devicePath(_ tty: String) -> String {
        tty.hasPrefix("/") ? tty : "/dev/" + (tty as NSString).lastPathComponent
    }

    /// **The one place the binding changes**, and so the one place the history is
    /// told about it.
    ///
    /// Both halves of the move are recorded: the target being let go of gets its
    /// `unboundAt` stamped, and the new one goes to the top of the list. Doing it
    /// here rather than at each call site is what makes the elapsed time in the
    /// menu true — a bind that *displaces* another never passes through
    /// `unbind()`, and stamping only there would leave every terminal Victor
    /// moved away from claiming it was let go of hours later, when the app
    /// finally quit.
    private func adopt(_ bound: Target, spawned: Bool) {
        lock.lock()
        let previous = current
        current = bound
        lock.unlock()
        if let previous = previous, previous.address != bound.address {
            RebindHistory.shared.released(previous)
        }
        RebindHistory.shared.adopted(bound, spawned: spawned)
        let where_ = bound.sourceFrame.map { "\(Int($0.minX)),\(Int($0.minY)) \(Int($0.width))×\(Int($0.height))" } ?? "frame unknown"
        Log.info("📍 bound to \(bound.label) (\(bound.address)) — window at \(where_)")
    }

    /// Terminal.app: ask it for the tty of the tab in front, then find out what
    /// is actually running there.
    private func bindTerminalApp(fallbackName: String, bundleID: String, pid: pid_t) -> Target? {
        let answer = Self.frontTerminalTab(pid: pid, verbose: true)
        guard let front = answer.tab else {
            let replaced = Self.bundleReplacedNote()
            let why = (answer.failure ?? "no answer") + (replaced.map { " — \($0)" } ?? "")
            Log.error("bind: Terminal.app would not name its front tab's tty — \(why)")
            noteBindFailure(replaced == nil ? answer.failure : "bundle replaced on disk — restart pending")
            return nil
        }
        return terminalTarget(tty: front.tty, title: front.title,
                              fallbackName: fallbackName, bundleID: bundleID)
    }

    /// Everything a Terminal.app binding is, once the tty is known — shared by
    /// the two ways of arriving at one: the tab in front, and the session this
    /// app just spawned.
    private func terminalTarget(tty: String, title: String?,
                                fallbackName: String, bundleID: String,
                                pane preferred: String? = nil) -> Target? {
        // tmux first: the tty is the *client's*, and everything typed at it goes
        // to whichever pane happens to be active. Pinning the pane at bind time
        // is the only way the binding means what Victor pointed at.
        // Both terminal cases live in a Terminal.app window, so the rectangle
        // the overlay flies from is found the same way for either.
        let frame = Self.terminalWindowFrame(tty: tty)

        // A named pane wins over the active one only if the tty is a tmux client
        // at all and the pane is still there — a stale id falls back to the
        // active pane rather than to nothing.
        let active = Self.tmuxPane(clientTTY: tty)
        let named = preferred.flatMap { p -> String? in
            guard active != nil, p.hasPrefix("%"), Self.tmuxPaneCommand(p) != nil else { return nil }
            return p
        }
        if let pane = named ?? active {
            let folder = Self.tmuxPaneLabel(pane)
            return Target(handle: .tmux(pane: pane, tty: tty), label: folder ?? fallbackName,
                          address: pane, appName: Self.display(fallbackName), bundleID: bundleID,
                          folder: folder, title: Self.tmuxPaneTitle(pane),
                          sourceFrame: frame, boundAt: Date())
        }

        let short = (tty as NSString).lastPathComponent
        let folder = Self.sessionLabel(onTTY: tty)
        let owner = Self.tabOwner(onTTY: tty)
        if owner == nil { Log.error("bind: could not read the owner of \(short) — tty reuse will not be caught for this binding") }
        return Target(handle: .terminalApp(tty: tty), label: folder ?? fallbackName,
                      address: short, appName: Self.display(fallbackName), bundleID: bundleID,
                      folder: folder, title: title,
                      sourceFrame: frame, boundAt: Date(), owner: owner)
    }

    /// An Orca pane on `tty` (device path) as a `Target` — `terminalTarget`'s
    /// Terminal.app half with Orca's names: the folder and the owner from the tty,
    /// the frame Orca's window.
    private func orcaTarget(tty: String, title: String?) -> Target? {
        let device = Self.devicePath(tty)
        let short = (device as NSString).lastPathComponent
        let folder = Self.sessionLabel(onTTY: device)
        let owner = Self.tabOwner(onTTY: device)
        if owner == nil { Log.error("bind: could not read the owner of Orca's \(short) — tty reuse will not be caught") }
        return Target(handle: .orca(tty: device), label: folder ?? OrcaBridge.appName,
                      address: short, appName: OrcaBridge.appName, bundleID: OrcaBridge.bundleID,
                      folder: folder, title: title, sourceFrame: OrcaBridge.windowFrame(),
                      boundAt: Date(), owner: owner)
    }

    /// Re-read the two parts of a binding that move under it: what the terminal
    /// calls itself, and **which directory it is in**.
    ///
    /// The directory used to be read once, at bind. That was true for as long as
    /// the chip showed `folder@branch` as a second line beside the agent's title —
    /// a caption on a binding. It is now the *only* line, so it has to be the
    /// current answer: Victor `cd`s between repos and switches branches inside one
    /// session all day, and a chip still naming the folder he bound in an hour ago
    /// says the words are going somewhere they are not.
    ///
    /// Returns the updated target only when something actually moved, so a caller
    /// can skip a relayout it does not need.
    func refreshBinding() -> Target? {
        guard let existing = target else { return nil }
        let fresh: String?
        switch existing.handle {
        case .terminalApp(let tty): fresh = Self.title(forTTY: tty)
        case .tmux(let pane, _): fresh = Self.tmuxPaneTitle(pane)
        case .orca(let tty): fresh = OrcaBridge.pane(tty: tty)?.title
        // An IDE retitles its window as the open file changes, which is the same
        // kind of movement an agent's terminal title has — and this one costs an
        // AX read rather than a subprocess.
        case .keystroke(let pid, _): fresh = Self.focusedWindow(pid: pid).title
        // The window's own title, exactly as for a paste target: the panel has
        // no title of its own that means anything to Victor, and both IDEs put
        // the project first in the window title. Kept as read at bind: `nil`
        // here wiped it on the first poll.
        case .ide: fresh = existing.title
        }
        let folder = currentFolder(for: existing)
        guard fresh != existing.title || folder != existing.folder else { return nil }

        lock.lock()
        // Another bind may have landed while the subprocesses above were running.
        guard current?.handle == existing.handle else { lock.unlock(); return nil }
        current?.title = fresh
        current?.folder = folder
        let updated = current
        lock.unlock()
        return updated
    }

    /// Where the bound session is **now**, by the same route the bind used.
    ///
    /// A target with no tty to ask (a blind-paste app) has no honest answer and
    /// keeps the `nil` it was born with, rather than being handed the folder of
    /// whatever happens to be running elsewhere.
    private func currentFolder(for target: Target) -> String? {
        switch target.handle {
        case .terminalApp(let tty), .orca(let tty): return Self.sessionLabel(onTTY: tty)
        case .tmux(let pane, _):        return Self.tmuxPaneLabel(pane)
        case .ide(let handle):          return handle.shellPID.flatMap { Self.folderLabel(shellPID: $0) }
                                            ?? IDEBridge.currentDirectory(of: handle).map { Self.label(forDirectory: $0) }
        case .keystroke:                return nil
        }
    }


    /// Whether the bound session still exists — the question the 10s poll asks
    /// so that a terminal Victor simply **closed** lets go of the binding by
    /// itself, instead of waiting for the next dictation to discover it.
    ///
    /// The check already existed and ran in exactly the wrong place: `deliver`
    /// finds the target gone, drops the binding and flashes a warning — i.e.
    /// after a sentence has been spoken at a window that stopped existing
    /// minutes ago. Everything up to that point behaved as though there were
    /// still somewhere for words to go: the chip named the dead session, the
    /// wheel and the shutter stayed borrowed, and the status line kept its
    /// microphone.
    ///
    /// **Three answers, and the third is the reason this is not a `Bool`.**
    /// Unbinding is not free — it is the thing Victor pointed at something to
    /// get — so "I could not ask" must never be spelled the same way as "it is
    /// not there". Every case below reports `.gone` only on a definite answer
    /// and `.unknown` on silence.
    enum Liveness {
        case alive
        /// Definitely gone, with the sentence for the log.
        case gone(String)
        /// The question could not be answered, which is not the same as *no*.
        case unknown
        /// **The tty is alive but hosts a different tab** (2026-09-27, TD21):
        /// the bound tab was closed and its number handed to a new one. Gone
        /// for the binding's purposes — but said out loud, because nothing on
        /// screen shows it: the chip's `ttysNNN` still names a live tab.
        case replaced(String)
    }

    func checkAlive() -> Liveness {
        guard let target = target else { return .unknown }
        switch target.handle {
        case .terminalApp(let tty), .orca(let tty):
            // **Any process on the tty, not the *foreground* one** — which is
            // the weaker test on purpose, and the difference between this and
            // the delivery guard. `foregroundCommand` answers nil for a live tab
            // whose every process happens to be backgrounded, and there it costs
            // one refused delivery that says so out loud; here it would cost the
            // binding, silently, while Victor is not looking. A tab that is
            // still open has a shell in it, so this is the fact worth asking for.
            guard Self.hasProcesses(onTTY: tty) else { return .gone("\(target.address) is gone") }
            // **…and the same tab still hosts it** (2026-09-27, TD21). Processes
            // on the tty used to be the whole answer, and a tty is reused: a tab
            // closed and another opened inside the 10 s poll put the binding on
            // the stranger, silently. The owner is read at bind; a binding
            // without one (unreadable then) keeps the old, weaker test.
            guard let owner = target.owner else { return .alive }
            guard let now = Self.tabOwner(onTTY: tty) else { return .unknown }
            return now == owner ? .alive
                : .replaced("\(target.address) now belongs to another tab (login \(now.pid), bound to login \(owner.pid))")

        case .tmux(let pane, _):
            // The pane, never the tty: the tty is the outer Terminal tab, which
            // outlives a pane closed inside it.
            return Self.tmuxPaneCommand(pane) == nil
                ? .gone("tmux pane \(pane) is gone") : .alive

        case .ide(let handle):
            // The editor quitting is the definite half, and it is free to ask.
            guard Self.isRunning(bundleID: target.bundleID) else {
                return .gone("\(target.appName) is gone")
            }
            // The panel itself: only a listener that **answered** may take the
            // binding away. An extension host reloading, or a window busy enough
            // to miss a 3s timeout, is silence — and silence here is `.unknown`.
            switch IDEBridge.alive(handle) {
            case .some(true):  return .alive
            case .some(false): return .gone("\(handle.name) is gone")
            case .none:        return .unknown
            }

        case .keystroke(let pid, let app):
            guard let running = NSRunningApplication(processIdentifier: pid),
                  !running.isTerminated else { return .gone("\(app) is gone") }
            return .alive
        }
    }

    /// Is anything at all attached to that tty? A closed Terminal.app tab has
    /// no processes on it and, usually, no device node either — `ps` answers
    /// with an error in that case, which `run` and `clean` fold into the same
    /// nil as an empty listing.
    private static func hasProcesses(onTTY tty: String) -> Bool {
        let device = (tty as NSString).lastPathComponent
        return clean(run("/bin/ps", ["-t", device, "-o", "pid="])) != nil
    }

    /// **The tab on a tty, as its `TTYOwner`** — the root of the tty's process
    /// tree: the processes whose parent is not on the tty. For a Terminal.app tab
    /// that is its `login` (parent: Terminal); preferred by name, because a
    /// process disowned by an earlier tab on the same number can linger as a
    /// second root. Among several `login`s (or none), the newest — the tab
    /// showing the tty now. nil when nothing is on the tty or `ps` cannot say.
    static func tabOwner(onTTY tty: String) -> TTYOwner? {
        let device = (tty as NSString).lastPathComponent
        // `LC_ALL=C`: `lstart` is spelled in the locale (`Dum 27 Sep 2026 09:06:37`
        // under ro_RO, measured), and a GUI app's locale is whatever launchd gave it.
        guard let out = run("/bin/ps", ["-t", device, "-o", "pid=,ppid=,lstart=,comm="],
                            environment: ["LC_ALL": "C", "PATH": "/usr/bin:/bin"]) else { return nil }
        struct Row { let pid: Int32; let ppid: Int32; let started: Int; let comm: String }
        var rows: [Row] = []
        for line in out.components(separatedBy: "\n") {
            let f = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            // pid ppid Dow Mon DD HH:MM:SS YYYY comm…
            guard f.count >= 8, let pid = Int32(f[0]), let ppid = Int32(f[1]),
                  let started = lstartFormatter.date(from: f[3...6].joined(separator: " "))
            else { continue }
            rows.append(Row(pid: pid, ppid: ppid, started: Int(started.timeIntervalSince1970),
                            comm: f[7...].joined(separator: " ")))
        }
        let onTTY = Set(rows.map(\.pid))
        let roots = rows.filter { !onTTY.contains($0.ppid) }
        let logins = roots.filter { ($0.comm as NSString).lastPathComponent == "login" }
        let pick = (logins.isEmpty ? roots : logins).max { ($0.started, $0.pid) < ($1.started, $1.pid) }
        return pick.map { TTYOwner(pid: $0.pid, started: $0.started) }
    }

    /// **The Claude session on a tty, as a `TTYOwner`** (2026-11-25, `ModelSwitch`) — the oldest
    /// `claude` process on it (a `claude -p` the session starts is newer), by pid and start time.
    /// Neither a tab closed and its tty reused nor a `claude` restarted in the same tab is the
    /// session Walkie switched: both have another process here. nil when no `claude` runs on the tty or `ps` cannot say. Runs `ps`.
    static func agentProcess(onTTY tty: String) -> TTYOwner? {
        let device = (tty as NSString).lastPathComponent
        guard let out = run("/bin/ps", ["-t", device, "-o", "pid=,lstart=,comm="],
                            environment: ["LC_ALL": "C", "PATH": "/usr/bin:/bin"]) else { return nil }
        var oldest: TTYOwner?
        for line in out.components(separatedBy: "\n") {
            let f = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            // pid Dow Mon DD HH:MM:SS YYYY comm…
            guard f.count >= 7, let pid = Int32(f[0]),
                  let started = lstartFormatter.date(from: f[2...5].joined(separator: " ")),
                  (f[6...].joined(separator: " ") as NSString).lastPathComponent == "claude"
            else { continue }
            let owner = TTYOwner(pid: pid, started: Int(started.timeIntervalSince1970))
            if oldest.map({ (owner.started, owner.pid) < ($0.started, $0.pid) }) ?? true { oldest = owner }
        }
        return oldest
    }

    /// `ps -o lstart`'s `Sep 26 01:26:23 2026` (the weekday dropped by the caller),
    /// in the Mac's own zone — the only thing that matters is that bind and poll
    /// parse it the same way.
    private static let lstartFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM d HH:mm:ss yyyy"
        return f
    }()

    private static func isRunning(bundleID: String) -> Bool {
        guard !bundleID.isEmpty else { return true }
        return NSRunningApplication
            .runningApplications(withBundleIdentifier: bundleID)
            .contains { !$0.isTerminated }
    }

    /// Let go only if the binding is still `address` — see `deliver(_:to:)`.
    func unbind(ifAddress address: String) {
        lock.lock()
        let same = current?.address == address
        lock.unlock()
        if same { unbind() }
    }

    func unbind() {
        lock.lock()
        let had = current
        current = nil
        lock.unlock()
        if let had = had {
            Log.info("📍 unbound from \(had.label) (\(had.address))")
            RebindHistory.shared.released(had)
        }
        // Let the editor drop its end too, so a window that is never bound again
        // is not holding a reference to a terminal for the rest of its life.
        if case .ide(let handle) = had?.handle { IDEBridge.release(handle) }
    }

    // MARK: - Delivery

    /// Type one dictation into the bound terminal and press Return.
    ///
    /// **The shell guard is the load-bearing part of this method.** If the
    /// foreground process on the target is a shell, the dictation is not typed
    /// at an agent — it is *run*. "Șterge tot ce e în folderul de build" said
    /// out loud becomes a real `rm` against a real directory. So the check runs
    /// on **every delivery**, not once at bind: Victor hits Escape, quits, or
    /// the session crashes, and the tab goes back to being a prompt with the
    /// binding still pointing at it. It fails **closed** — a target we cannot
    /// interrogate is treated as a shell.
    ///
    /// **`to`: the target latched when the microphone closed** (2026-09-26,
    /// Victor's Q2: *the recipient is the terminal that was bound while he
    /// spoke*). A bind, rebind or unbind since then does not move the sentence;
    /// it goes to the terminal named here, which need not be the one bound now.
    /// A target found gone lets go of the binding only when it **is** the
    /// binding — a latched A that died must not unbind the B bound since.
    ///
    /// **`interrupt`** (2026-11-22, the 🛑 tag — 🔽 ← over a bound prompt): the sentence
    /// must not wait in Claude Code's queue — see `sendsNow`. Only a Terminal.app tab and
    /// an Orca pane can honour it (they read the screen back); `sentNow` is called when
    /// ⌃X ⌃S was pressed. Everywhere else the words go as ever.
    /// **`onHold`** (2026-11-25): called once, on this thread, when the sentence starts
    /// waiting for a dialog (`holdingForDialogs`) — the caller keeps it on record then.
    func deliver(_ text: String, to latched: Target? = nil,
                 interrupt: Bool = false, sentNow: (() -> Void)? = nil,
                 onHold: (() -> Void)? = nil) -> Outcome {
        let outcome = typeIn(text, to: latched, interrupt: interrupt, sentNow: sentNow, onHold: onHold)
        // **A session told `kamikaze` is dead already** (2026-10-13): its next
        // answer's ☠️ shows it, before the window has had time to close.
        if case .delivered = outcome, Self.saysKamikaze(text), let tty = (latched ?? target)?.handle.tty {
            ReplyPanel.doom(tty)
        }
        return outcome
    }

    /// The words — before the envelope's bracketed clauses — end with the
    /// word `kamikaze`, or a line of their own is just that word.
    static func saysKamikaze(_ text: String) -> Bool {
        let words = text.components(separatedBy: "\n\n[").first ?? text
        let bare = { (s: Substring) in s.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)).lowercased() }
        if words.split(separator: "\n").contains(where: { bare($0) == "kamikaze" }) { return true }
        return words.split(whereSeparator: { $0.isWhitespace }).last.map(bare) == "kamikaze"
    }

    /// **Is an agent still running on this tty?** (2026-10-13, the reply pop-up's
    /// ☠️) — something other than a shell in front. A closed tab has nothing on
    /// it, an ended session leaves its shell at the prompt; a carrier or a pager
    /// counts as alive, so the doubt falls on the side of a ☠️ still offered.
    /// Runs `ps` — off the main thread.
    static func agentRunning(onTTY tty: String) -> Bool {
        guard let command = foregroundCommand(onTTY: tty) else { return false }
        return !isShell(command)
    }

    private func typeIn(_ text: String, to latched: Target?,
                        interrupt: Bool = false, sentNow: (() -> Void)? = nil,
                        onHold: (() -> Void)? = nil) -> Outcome {
        guard let target = latched ?? target else { return .noTarget }
        let unbind: () -> Void = { [weak self] in self?.unbind(ifAddress: target.address) }
        let line = Self.singleLine(text)
        guard !line.isEmpty else { return .failed("nothing to send") }

        switch target.handle {
        case .terminalApp(let tty):
            // **The tab, not the number** (TD21): a latched or bound tab that was
            // closed and whose tty a new tab took is gone — the words go to the
            // caret (Q4), never into the stranger.
            if let owner = target.owner, let now = Self.tabOwner(onTTY: tty), now != owner {
                Log.error("⌨️ \(target.address) now belongs to another tab (login \(now.pid), bound to login \(owner.pid)) — not typing into it")
                unbind()
                return .targetGone("the bound tab was closed (\(target.address) is another tab now)")
            }
            let foreground = Self.foregroundCommand(onTTY: tty)
            Log.info("⌨️ \(target.address) foreground=\(foreground ?? "nothing") — \(line.count) chars")
            switch foreground {
            case .none:
                unbind()
                return .targetGone("\(target.address) is gone")
            case .some(let command) where Self.refusesDelivery(command):
                return .wouldRunAsShell(command)
            case .some:
                break
            }
            if Self.deliverToInbox(line, tty: tty) { return .delivered }
            // **Never into an open dialog** (2026-11-25, `DialogGate`): held, and the
            // guard asked again before a try that follows a hold.
            let outcome = Self.holdingForDialogs(tty: tty, chars: line.count, onHold: onHold,
                                                 recheck: { Self.recheck(tty: tty, target: target) }) { resume in
                switch Self.writeToTerminalApp(line, tty: tty, interrupt: interrupt, sentNow: sentNow, resume: resume) {
                case .delivered: return .done(.delivered)
                case .gone: return .done(.targetGone("no Terminal.app tab on \(target.address)"))
                case .dialog(let typed): return .dialog(typed: typed)
                }
            }
            if case .targetGone = outcome { unbind() }
            return outcome

        case .orca(let tty):
            // Exactly the Terminal.app tab's checks — the pane is a tty under a
            // `login` of its own — and Orca's CLI for the keystrokes.
            if let owner = target.owner, let now = Self.tabOwner(onTTY: tty), now != owner {
                Log.error("⌨️ \(target.address) now belongs to another Orca pane (login \(now.pid), bound to login \(owner.pid)) — not typing into it")
                unbind()
                return .targetGone("the bound Orca pane was closed (\(target.address) is another pane now)")
            }
            let foreground = Self.foregroundCommand(onTTY: tty)
            Log.info("⌨️ 🐋 \(target.address) foreground=\(foreground ?? "nothing") — \(line.count) chars")
            switch foreground {
            case .none:
                unbind()
                return .targetGone("\(target.address) is gone")
            case .some(let command) where Self.refusesDelivery(command):
                return .wouldRunAsShell(command)
            case .some:
                break
            }
            if Self.deliverToInbox(line, tty: tty) { return .delivered }
            let outcome = Self.holdingForDialogs(tty: tty, chars: line.count, onHold: onHold,
                                                 recheck: { Self.recheck(tty: tty, target: target) }) { resume in
                switch OrcaBridge.deliver(line, tty: tty, interrupt: interrupt, sentNow: sentNow, resume: resume) {
                case .delivered: return .done(.delivered)
                case .refused: return .done(.failed("Orca would not take the line"))
                case .noPane: return .done(.targetGone("no Orca pane on \(target.address)"))
                case .dialog(let typed): return .dialog(typed: typed)
                }
            }
            if case .targetGone = outcome { unbind() }
            return outcome

        case .tmux(let pane, _):
            switch Self.tmuxPaneCommand(pane) {
            case .none:
                unbind()
                return .targetGone("tmux pane \(pane) is gone")
            case .some(let command) where Self.refusesDelivery(command):
                return .wouldRunAsShell(command)
            case .some:
                break
            }
            // The flag sits under the pane's own pty (where `claude` runs), not the
            // client's tty the handle carries.
            let tty = Self.tmux(["display-message", "-p", "-t", pane, "#{pane_tty}"]) ?? ""
            if tty.isEmpty { Log.error("⏸ tmux pane \(pane) named no pty — no dialog flag can be asked") }
            let outcome = Self.holdingForDialogs(tty: tty, chars: line.count, onHold: onHold, recheck: {
                switch Self.tmuxPaneCommand(pane) {
                case .none: return .targetGone("tmux pane \(pane) is gone")
                case .some(let command) where Self.refusesDelivery(command): return .wouldRunAsShell(command)
                case .some: return nil
                }
            }) { resume in
                Self.writeToTmux(line, pane: pane, tty: tty, resume: resume)
            }
            if case .targetGone = outcome { unbind() }
            return outcome

        case .ide(let handle):
            // **The same guard the tty paths get**, and the reason the shell pid
            // was worth asking the extension for. A dictation typed at a prompt
            // is not a prompt, it is a command; IDE targets were the one place
            // that could never be checked, and now they can. Fails closed, like
            // the others: a panel we cannot interrogate counts as a shell.
            // **No pid means unguarded, not refused.** Fail-closed is right for
            // a tty target, where the alternative is running a sentence as a
            // command in a shell we *could* have identified. It is wrong here:
            // an IDE panel whose process we cannot name is exactly what every
            // IDE target was before this existed, and they delivered. Refusing
            // would trade a known, announced weakness for a feature that does
            // nothing. `isGuarded` is false in this case and the bind flash says
            // `— no shell guard`, which is where the fact belongs.
            guard let shell = handle.shellPID, let tty = Self.tty(ofPID: shell) else {
                guard IDEBridge.send(line, to: handle) else {
                    return .failed("\(handle.name) did not take the line")
                }
                return .delivered
            }
            switch Self.foregroundCommand(onTTY: tty) {
            case .none:
                unbind()
                return .targetGone("\(handle.name) is gone")
            case .some(let command) where Self.refusesDelivery(command):
                return .wouldRunAsShell(command)
            case .some:
                break
            }
            // The extension types the text and its Return itself, 120 ms apart: the
            // flag is asked once, before (2026-11-25).
            let outcome = Self.holdingForDialogs(tty: tty, chars: line.count, onHold: onHold, recheck: {
                switch Self.foregroundCommand(onTTY: tty) {
                case .none: return .targetGone("\(handle.name) is gone")
                case .some(let command) where Self.refusesDelivery(command): return .wouldRunAsShell(command)
                case .some: return nil
                }
            }) { _ in
                if DialogGate.flagUp(tty: tty) { return .dialog(typed: false) }
                return .done(IDEBridge.send(line, to: handle) ? .delivered : .failed("\(handle.name) did not take the line"))
            }
            if case .targetGone = outcome { unbind() }
            return outcome

        case .keystroke(let pid, let app):
            guard let running = NSRunningApplication(processIdentifier: pid), !running.isTerminated else {
                unbind()
                return .targetGone("\(app) is gone")
            }
            // No guard is possible here and none is pretended: nothing outside
            // VS Code or IntelliJ can say which pane inside them owns the caret,
            // let alone what is running in it. The overlay marks these targets
            // differently for exactly that reason.
            return Self.paste(line, into: running) ? .delivered : .failed("paste into \(app) failed")
        }
    }

    // MARK: - An open dialog holds the sentence (2026-11-25)

    /// The tab's owner and the shell guard, asked again before a try that follows a
    /// hold: in the minutes a question stood open he may have quit the session.
    private static func recheck(tty: String, target: Target) -> Outcome? {
        if let owner = target.owner, let now = tabOwner(onTTY: tty), now != owner {
            return .targetGone("the bound tab was closed (\(target.address) is another tab now)")
        }
        switch foregroundCommand(onTTY: tty) {
        case .none: return .targetGone("\(target.address) is gone")
        case .some(let command) where refusesDelivery(command): return .wouldRunAsShell(command)
        case .some: return nil
        }
    }

    /// What one try at typing into a tty did.
    enum Attempt {
        case done(Outcome)
        /// A dialog was open — by the mod's flag or on the screen — and nothing more
        /// was sent. `typed`: the text had gone in already, its Return had not (it
        /// most likely sits in the box under the dialog, or was dropped).
        case dialog(typed: Bool)
    }

    /// **Type into `tty` only while no dialog holds its keys** (2026-11-25, `DialogGate`).
    /// `attempt(resume)` checks before each keystroke and answers `.dialog` instead of
    /// sending; this waits — on the mod's flag every 150 ms, or, when only the screen
    /// saw the dialog, a fresh try every second — and tries again. `resume` is true once
    /// a try was stopped after its text: the next one reads the box first and only
    /// presses the Return when the sentence is still there. After `holdLimit`: nothing
    /// more is sent, `.heldTooLong`.
    ///
    /// **`recheck` before every try that follows a wait** (the Fable review, H1): the
    /// shell guard and the tab's owner, asked again — in the minutes a question stood open
    /// he may have killed the session (its `session.end` deletes the flag), and the
    /// sentence would then be typed at the shell's prompt and **run**. A first try with no
    /// wait before it was checked by the caller.
    ///
    /// **One tab, one sentence at a time** (M6): a per-tty lock, so a caret prompt and a
    /// bound sentence held for the same tab do not interleave when the question goes.
    /// **A tab that just gave up gives up at once** (H2): while the same flag (or, seen on
    /// the screen alone, for `holdLimit`) still stands, a later sentence is kept at once
    /// instead of taking five minutes more of the queue.
    static func holdingForDialogs(tty: String, chars: Int,
                                  limit: TimeInterval = DialogGate.holdLimit,
                                  screenPoll: TimeInterval = DialogGate.screenPoll,
                                  onHold: (() -> Void)? = nil,
                                  recheck: (() -> Outcome?)? = nil,
                                  _ attempt: (_ resume: Bool) -> Attempt) -> Outcome {
        let short = (tty as NSString).lastPathComponent
        let lock = DialogGate.lock(short)
        lock?.lock()
        defer { lock?.unlock() }
        let gaveUpBefore = DialogGate.stillGivenUp(tty: tty, limit: limit)
        let deadline = Date().addingTimeInterval(gaveUpBefore ? 0 : limit)
        let started = Date()
        var resume = false
        var held = false
        var lastWhy = ""
        func hold(_ why: String) {
            if why != lastWhy {
                Log.info("⏸ \(short): \(why) — the sentence (\(chars) chars) waits\(DialogGate.modFlags(tty: tty) ? "" : " (no dialog-flagging mod on this tty: the screen alone tells)")")
                lastWhy = why
            }
            if !held { held = true; onDialogHold?(short, true); onHold?() }
        }
        func release() { if held { onDialogHold?(short, false) } }
        while true {
            if DialogGate.flagUp(tty: tty) {
                hold("a dialog is open (the session's flag)")
                if DialogGate.waitWhileFlagged(tty: tty, until: deadline) == .gaveUp { break }
                // **The flag went with its session** (the H1 lab, 2026-11-26): killed while
                // the question stood, its `session.end` deletes `.alive` and `.dialog` while
                // the process is still dying — the guard then still reads `claude` in front,
                // and the sentence reached the shell's prompt a moment later. A flag that
                // cleared with no beat left is never a cue to type.
                if !DialogGate.beatFresh(tty: tty) {
                    Thread.sleep(forTimeInterval: 1)
                    let refused = recheck?() ?? .failed("the session on \(short) ended while its question was open")
                    Log.error("⏸ \(short): the session ended while its question stood — \(refused), not typed")
                    release()
                    return refused
                }
            }
            if held, let refused = recheck?() {
                Log.error("⏸ \(short): after the wait, \(refused) — not typed")
                release()
                return refused
            }
            switch attempt(resume) {
            case .done(let outcome):
                if held { Log.info("▶️ \(short): the dialog closed — sent after \(Int(Date().timeIntervalSince(started))) s on hold") }
                if case .delivered = outcome { DialogGate.forgetGiveUp(tty: tty) }
                release()
                return outcome
            case .dialog(let typed):
                if typed && !resume {
                    Log.error("⏸ \(short): a dialog opened between the text and its Return — Return not pressed; the text sits under the dialog or was dropped")
                }
                resume = resume || typed
                hold(typed ? "a dialog stopped the Return" : "a dialog is open")
            }
            if Date() >= deadline { break }
            if !DialogGate.flagUp(tty: tty) { Thread.sleep(forTimeInterval: screenPoll) }
        }
        release()
        DialogGate.noteGiveUp(tty: tty)
        let left = resume ? " (its text sits in the box under the dialog, unsent)" : ""
        Log.error("⏸ \(short): \(gaveUpBefore ? "the dialog it gave up on is still open" : "the dialog stayed open \(Int(limit)) s") — nothing more sent, the sentence is kept\(left)")
        return .heldTooLong("a question stayed open in \(short)\(left)")
    }

    // MARK: - The session's inbox (2026-10-08)

    /// **Into a Claude Code session without typing** (Victor, 2026-10-08: *"nu
    /// vreau niciun dialog de confirmare și sunt ok să rămână în coadă până când
    /// termină tura … poți să folosești moduri"*). A session running the
    /// `walkie-inbox` mod keeps `~/.walkie-talkie/inbox/<tty>/.alive` fresh (every
    /// 2 s); the sentence is written there as `<stamp>.msg` and the mod submits it
    /// with `$.prompt.submit({ asUser: true })` — read as his own words, queued
    /// behind a running turn, never folded into it. No keystrokes, so none of the
    /// paste folding, lost Returns or *review and press Enter* the typed path
    /// fights, and no channel's `--dangerously-load-development-channels` dialog.
    ///
    /// **The rename is the lock.** The mod claims a message by renaming it to
    /// `.taken`; a message not claimed within `inboxTakeWait` is withdrawn the
    /// same way, and whichever rename lands first owns it — so a slow mod and the
    /// typed fallback can never both deliver one sentence. Withdrawn → nil, and
    /// the caller types it as before.
    ///
    /// **Off unless `WT_INBOX=1`** (2026-10-12, Victor: *"pe mine mă doare acum
    /// să nu aștept să termine tura … hai să ne întoarcem la … introducerea de
    /// taste direct acolo"*). `$.prompt.submit` runs a plugin's prompt only once
    /// the session is idle — no mod API folds one into a running turn — so a
    /// sentence spoken during a five-minute turn waited five minutes. Typed, it
    /// is read after the next tool result. The mod stays installed: it now hides
    /// the envelope of every prompt that carries one, typed or argv.
    static let inboxRoot = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".walkie-talkie/inbox")
    private static let inboxFresh: TimeInterval = 6
    private static let inboxTakeWait: TimeInterval = 3
    private static let inboxOff = ProcessInfo.processInfo.environment["WT_INBOX"] != "1"

    /// Whether a live `walkie-inbox` listens on this tty — `GET /test/state`.
    static func inboxListening(tty: String) -> Bool {
        let alive = inboxRoot.appendingPathComponent((tty as NSString).lastPathComponent)
            .appendingPathComponent(".alive")
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: alive.path),
              let at = attrs[.modificationDate] as? Date else { return false }
        return Date().timeIntervalSince(at) < inboxFresh
    }

    private static func deliverToInbox(_ line: String, tty: String) -> Bool {
        guard !inboxOff, inboxListening(tty: tty) else { return false }
        let fm = FileManager.default
        let short = (tty as NSString).lastPathComponent
        let dir = inboxRoot.appendingPathComponent(short)
        let stamp = String(format: "%013.0f", Date().timeIntervalSince1970 * 1000)
            + "-" + UUID().uuidString.prefix(8)
        let tmp = dir.appendingPathComponent("\(stamp).tmp")
        let msg = dir.appendingPathComponent("\(stamp).msg")
        do {
            try line.write(to: tmp, atomically: false, encoding: .utf8)
            try fm.moveItem(at: tmp, to: msg)
        } catch {
            try? fm.removeItem(at: tmp)
            Log.error("📥 inbox on \(short) not written (\(error.localizedDescription)) — typing it")
            return false
        }
        let started = Date()
        while Date().timeIntervalSince(started) < inboxTakeWait {
            if !fm.fileExists(atPath: msg.path) {
                Log.info("📥 \(short): taken by the session's walkie-inbox in \(Int(Date().timeIntervalSince(started) * 1000)) ms — \(line.count) chars, no keystrokes")
                return true
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        let withdrawn = dir.appendingPathComponent("\(stamp).withdrawn")
        guard (try? fm.moveItem(at: msg, to: withdrawn)) != nil else {
            Log.info("📥 \(short): taken by walkie-inbox at the last moment — \(line.count) chars")
            return true
        }
        try? fm.removeItem(at: withdrawn)
        Log.error("📥 \(short): walkie-inbox did not take it in \(Int(inboxTakeWait)) s — withdrawn, typing it")
        return false
    }

    // MARK: - Terminal.app

    /// One Terminal.app window as `frontTerminalTab`'s script saw it.
    struct FrontTabCandidate: Equatable {
        /// 1-based, front to back — Terminal's own `window i` order.
        let index: Int
        /// `/dev/ttysNNN`.
        let tty: String
        /// Terminal's `frontmost` property of the window.
        let frontmost: Bool
        /// AppleScript `bounds`: left, top, right, bottom, y measured downward.
        let bounds: [Double]?
        let name: String?
        let title: String?
    }

    /// Every window the script walked: the ones with a tab that has a tty, and
    /// why each other one was passed over.
    struct FrontTabScan: Equatable {
        var windows = 0
        var candidates: [FrontTabCandidate] = []
        var skipped: [String] = []
    }

    /// The script's output, line by line — tab-separated, see `frontTerminalTab`.
    /// Anything unrecognised is ignored; a `tab` line whose tty is not a device
    /// (a tab whose process has completed answers `""`) is a skip, not a candidate.
    static func parseFrontTabScan(_ out: String) -> FrontTabScan {
        var scan = FrontTabScan()
        for line in out.components(separatedBy: "\n") {
            let f = line.components(separatedBy: "\t")
            switch f.first {
            case "windows":
                scan.windows = f.count > 1 ? Int(f[1].trimmingCharacters(in: .whitespaces)) ?? 0 : 0
            case "skip":
                let index = f.count > 1 ? f[1] : "?"
                let why = f.count > 2 ? f[2] : "?"
                scan.skipped.append("window \(index) \(why)")
            case "tab" where f.count >= 4:
                let index = Int(f[1]) ?? 0
                guard f[2].hasPrefix("/dev/") else {
                    scan.skipped.append("window \(index) has no tty")
                    continue
                }
                let bounds = f.count > 4 ? f[4].split(separator: " ").compactMap { Double($0) } : []
                scan.candidates.append(FrontTabCandidate(
                    index: index, tty: f[2], frontmost: f[3] == "true",
                    bounds: bounds.count == 4 ? bounds : nil,
                    name: clean(f.count > 5 ? f[5] : nil),
                    // A custom title may itself hold a tab: it is the rest of the line.
                    title: clean(f.count > 6 ? f[6...].joined(separator: "\t") : nil)))
            default:
                continue
            }
        }
        return scan
    }

    /// Which candidate is *the tab in front*: the one holding keyboard focus when
    /// Accessibility can say (`hasFocus`), else the one Terminal calls
    /// `frontmost`, else the first in Terminal's front-to-back order. Returns the
    /// choice and how it was made, or nil when there is nothing to choose.
    static func pickFrontTab(_ scan: FrontTabScan,
                             hasFocus: (FrontTabCandidate) -> Bool) -> (FrontTabCandidate, String)? {
        let focused = scan.candidates.filter(hasFocus)
        if focused.count == 1 { return (focused[0], "keyboard focus") }
        if let front = scan.candidates.first(where: { $0.frontmost }) { return (front, "frontmost") }
        return scan.candidates.first.map { ($0, "front-to-back order") }
    }

    /// The tty and title of the frontmost Terminal.app tab — or, when there is
    /// none, the reason in a few words for the log and the chip.
    ///
    /// Both in one round trip: they are read at the same instant for the same
    /// tab, and asking twice leaves room for the answer to be about two
    /// different tabs. The title comes from `custom title`, which is where
    /// Terminal.app files what a program sets with the OSC escape — i.e. exactly
    /// what an agent writes there while it works.
    ///
    /// **Front to back, skipping what cannot answer** (2026-09-28). It used to
    /// read `selected tab of front window` and nothing else, so one bad window at
    /// index 1 — a harness witness whose `cat` had been killed (`shellExitAction`
    /// 1 keeps a window open after an unclean exit, its tab with no tty), a
    /// window mid-teardown, one hidden or in the Dock — made every bind fail,
    /// seven gestures in a row at 19:55, while Victor's own window sat right
    /// behind it. Now each window is asked inside its own `try`, the hidden and
    /// miniaturised ones are passed over, and among those left the one holding
    /// keyboard focus (Accessibility, matched by frame or title) wins, then
    /// Terminal's `frontmost`, then order.
    private static func frontTerminalTab(pid: pid_t? = nil, verbose: Bool = false)
        -> (tab: (tty: String, title: String?)?, failure: String?) {
        let loopScript = """
        tell application "Terminal"
            set n to count of windows
            set out to "windows\t" & n & linefeed
            repeat with i from 1 to n
                try
                    set w to window i
                    if not (visible of w) then
                        set out to out & "skip\t" & i & "\tis hidden" & linefeed
                    else if miniaturized of w then
                        set out to out & "skip\t" & i & "\tis miniaturized" & linefeed
                    else
                        set t to selected tab of w
                        set theTTY to tty of t
                        set isFront to (frontmost of w) as text
                        set b to ""
                        try
                            set bb to bounds of w
                            set b to ((item 1 of bb) as string) & " " & ((item 2 of bb) as string) & ¬
                                " " & ((item 3 of bb) as string) & " " & ((item 4 of bb) as string)
                        end try
                        set theName to ""
                        try
                            set theName to name of w
                        end try
                        set theTitle to ""
                        try
                            set theTitle to custom title of t
                        end try
                        set out to out & "tab\t" & i & "\t" & theTTY & "\t" & isFront & "\t" & b & ¬
                            "\t" & theName & "\t" & theTitle & linefeed
                    end if
                on error errMsg number errNum
                    set out to out & "skip\t" & i & "\tthrew " & errNum & linefeed
                end try
            end repeat
            return out
        end tell
        """
        // **One Apple Event per property, not seven per window** (2026-12-09): the loop above sent
        // ~126 events with 18 windows, 2.5 s whenever Terminal was in front — `/reply` asks this
        // (`focusedTTY`), so `walkie-reply` timed out on answers that were then shown, and an agent
        // sent them twice. The bulk read answers the same lines in ~0.2 s (diffed identical on 18
        // windows); a window opening or closing between its events makes the lists disagree, and
        // then it throws and the loop answers, as before.
        let bulkScript = """
        tell application "Terminal"
            set n to count of windows
            set vis to visible of every window
            set mini to miniaturized of every window
            set ttys to tty of selected tab of every window
            set fr to frontmost of every window
            set bs to bounds of every window
            set nm to name of every window
            set ct to custom title of selected tab of every window
        end tell
        if (count of vis) is not n or (count of mini) is not n or (count of ttys) is not n or (count of fr) is not n or (count of bs) is not n or (count of nm) is not n or (count of ct) is not n then error "the lists do not line up" number -2700
        set out to "windows\t" & n & linefeed
        repeat with i from 1 to n
            if not (item i of vis) then
                set out to out & "skip\t" & i & "\tis hidden" & linefeed
            else if item i of mini then
                set out to out & "skip\t" & i & "\tis miniaturized" & linefeed
            else
                set b to ""
                try
                    set bb to item i of bs
                    set b to ((item 1 of bb) as string) & " " & ((item 2 of bb) as string) & " " & ((item 3 of bb) as string) & " " & ((item 4 of bb) as string)
                end try
                set theName to ""
                try
                    set theName to (item i of nm) as text
                end try
                set theTitle to ""
                try
                    set theTitle to (item i of ct) as text
                end try
                set out to out & "tab\t" & i & "\t" & (item i of ttys) & "\t" & ((item i of fr) as text) & "\t" & b & "\t" & theName & "\t" & theTitle & linefeed
            end if
        end repeat
        return out
        """
        var outcome = osascriptOutcome(bulkScript)
        if outcome.output == nil, case .failed = outcome {
            outcome = osascriptOutcome(loopScript)
        }
        guard let out = outcome.output else {
            switch outcome {
            case .timedOut: return (nil, "Terminal did not answer in \(Int(osascriptTimeout)) s")
            case .failed(_, let stderr):
                // `…: execution error: Not authorised … (-1743)` → the number.
                let code = stderr.range(of: #"\(-?\d+\)\s*$"#, options: .regularExpression)
                    .map { String(stderr[$0]).trimmingCharacters(in: .whitespaces) } ?? ""
                return (nil, "Terminal's AppleScript failed \(code)".trimmingCharacters(in: .whitespaces))
            default: return (nil, "osascript would not start")
            }
        }
        let scan = parseFrontTabScan(out)
        if scan.windows == 0 && scan.candidates.isEmpty { return (nil, "no Terminal window") }

        // Keyboard focus, as Accessibility has it: the focused window's frame
        // (both in AppleScript's top-left space here, within 2 pt), or its
        // title when the frame is unknown.
        let terminalPID = pid ?? NSRunningApplication
            .runningApplications(withBundleIdentifier: "com.apple.Terminal").first?.processIdentifier
        let focus = terminalPID.map { axFocusedWindowRaw(pid: $0) } ?? (bounds: nil, title: nil)
        let pick = pickFrontTab(scan) { c in
            if let fb = focus.bounds, let cb = c.bounds {
                return zip(fb, cb).allSatisfy { abs($0 - $1) <= 2 }
            }
            if let ft = focus.title, let name = c.name { return ft == name }
            return false
        }
        let skipped = scan.skipped.isEmpty ? "" : "; skipped \(scan.skipped.joined(separator: ", "))"
        guard let (chosen, how) = pick else {
            let why = "none of \(scan.windows) Terminal windows has a tab with a tty"
            Log.error("bind: \(why)\(skipped)")
            return (nil, why)
        }
        // Every bind says which window it took; the caret questions only when
        // the answer was not simply window 1.
        if verbose || chosen.index != 1 || !scan.skipped.isEmpty {
            Log.info("\(verbose ? "bind: front tab" : "front tab:") \((chosen.tty as NSString).lastPathComponent) «\(chosen.title ?? chosen.name ?? "")» — window \(chosen.index) of \(scan.windows), by \(how)\(skipped)")
        }
        return ((chosen.tty, chosen.title), nil)
    }

    /// **Every open Terminal.app tab, as `ttysNNN` → the title it is showing.**
    ///
    /// One round trip for the whole machine, which is the difference between a
    /// submenu that opens and one that stalls: `title(forTTY:)` beside this costs
    /// an `osascript` launch *each*, and the *Rebind to* list asks about a dozen
    /// ttys at once. Measured on this Mac with sixteen windows open, the script
    /// below answers in about 30 ms — roughly what a single one of the others
    /// costs.
    ///
    /// **It doubles as the liveness check, and that is why the menu needs no
    /// second question.** A tty the history remembers and this map does not is a
    /// window that has been closed; its row stays, greyed, rather than being
    /// deleted behind Victor's back.
    ///
    /// **Keyed short**, because that is what a row is matched by — and the `try`
    /// is per window: a window being torn down while the script walks it throws,
    /// and without the guard one closing tab would cost the whole list.
    static func liveTitles() -> [String: String] {
        // **Two Apple Events for every tab, not two per tab** (2026-11-20): the loop
        // costs ~60 ms a tab — 1.55 s for 25 tabs, most of the folder menu's look —
        // where asking every tab's tty and title at once took 0.47 s for the same
        // answer. The lists are checked to line up (a tab opened between the two
        // events throws); a throw falls back to the loop, which also survives one
        // window that will not answer.
        let bulk = """
        tell application "Terminal"
            set ttys to tty of every tab of every window
            set titles to custom title of every tab of every window
        end tell
        set out to ""
        if (count of ttys) is not (count of titles) then error "windows changed"
        repeat with i from 1 to count of ttys
            set wt to item i of ttys
            set wn to item i of titles
            if (count of wt) is not (count of wn) then error "tabs changed"
            repeat with j from 1 to count of wt
                set out to out & (item j of wt) & tab & (item j of wn) & linefeed
            end repeat
        end repeat
        return out
        """
        let loop = """
        tell application "Terminal"
            set out to ""
            repeat with w in windows
                try
                    repeat with t in tabs of w
                        set theTitle to ""
                        try
                            set theTitle to custom title of t
                        end try
                        set out to out & (tty of t) & "\t" & theTitle & linefeed
                    end repeat
                end try
            end repeat
            return out
        end tell
        """
        guard let out = osascript(bulk) ?? osascript(loop) else { return [:] }
        var titles: [String: String] = [:]
        for line in out.components(separatedBy: "\n") {
            let parts = line.components(separatedBy: "\t")
            guard parts.count >= 2, parts[0].hasPrefix("/dev/") else { continue }
            titles[(parts[0] as NSString).lastPathComponent] = clean(parts[1]) ?? ""
        }
        return titles
    }

    /// **Every Terminal.app tab with a Claude Code session in it** — the spawn
    /// menu's *Active Terminals* submenu (2026-09-23, `ActiveTerminals`).
    ///
    /// Three reads for the whole machine, never one per tab: `liveTitles()` (one
    /// `osascript`, ~30 ms with sixteen windows), one `ps -ax` for which pids sit
    /// on which tty, and a `stat` per pid on those ttys. A tab is kept when one of
    /// its processes owns a fresh `~/.claude/cwd/.last-<pid>` —
    /// `publishedDirectory(ownedBy:)`, the same two guards the chip's folder
    /// label runs on (the file postdates the process, the path is a directory),
    /// so a recycled pid or a session that has since quit is not offered. A plain
    /// shell, `ssh` or `vim` owns no such file and is left out: this list is
    /// *where an agent is waiting*, not *every tab*.
    ///
    /// Off the main thread — it is an `osascript` and a `ps`.
    static func activeAgentSessions() -> [ActiveTerminals.Session] {
        // Orca's panes join Terminal.app's tabs while the switch is on (2026-11-19).
        let orca = OrcaBridge.liveTitles()
        let titles = liveTitles().merging(orca) { terminal, _ in terminal }
        guard !titles.isEmpty, let out = run("/bin/ps", ["-ax", "-o", "pid=,tty="]) else { return [] }
        var pids: [String: [Int32]] = [:]
        for line in out.components(separatedBy: "\n") {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count == 2, let pid = Int32(parts[0]) else { continue }
            let tty = String(parts[1])
            guard titles[tty] != nil else { continue }
            pids[tty, default: []].append(pid)
        }
        return titles.keys.sorted().compactMap { tty in
            guard let (pid, dir) = pids[tty]?.lazy
                    .compactMap({ pid in publishedDirectory(ownedBy: pid).map { (pid, $0) } }).first
            else {
                if orca[tty] != nil, agentRunning(onTTY: tty) { Log.info("🐋 sessions: Orca's \(tty) — pids \(pids[tty] ?? []), none published a folder — an agent runs there, not listed") }
                return nil
            }
            let state = agentState(pid: pid)
            // **Told to close when done: offered with a 💀** (2026-11-19, Victor:
            // *"it should show a death skull instead of the hourglass … It's about
            // to die"*) — hidden from 2026-10-07 until then. See
            // `ActiveTerminals.isKamikaze`.
            let title = titles[tty].flatMap { $0.isEmpty ? nil : $0 }
            let stats = turnStats(pid: pid)
            return ActiveTerminals.Session(tty: tty, directory: dir, title: title, busy: state.busy,
                                           kamikazed: state.kamikazed,
                                           idleSince: state.busy ? nil : stats.idleSince,
                                           contextTokens: stats.contextTokens)
        }
    }

    /// **When the session's last turn ended, and how much context it holds now**
    /// (2026-12-18, the dim `3m · 142k` on the spawn menu's session lines).
    /// `statusUpdatedAt` (ms) is when Claude Code last changed `status` — for an idle
    /// session, the end of its turn. The tokens are the last main-chain assistant
    /// record's `usage` (input + cache read + cache write = the prompt it was sent),
    /// read from the transcript's last 512 KB only; a record with no usage (a
    /// `<synthetic>` one) is skipped. Either answer is nil when it cannot be read.
    static func turnStats(pid: Int32) -> (idleSince: Date?, contextTokens: Int?) {
        guard let (json, transcript) = sessionRecord(pid: pid) else { return (nil, nil) }
        let idle = (json["statusUpdatedAt"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) }
        return (idle, transcript.flatMap(contextTokens(transcript:)))
    }

    static func contextTokens(transcript: URL) -> Int? {
        guard let handle = try? FileHandle(forReadingFrom: transcript) else { return nil }
        defer { try? handle.close() }
        let window: UInt64 = 512 * 1024
        guard let end = try? handle.seekToEnd() else { return nil }
        try? handle.seek(toOffset: end > window ? end - window : 0)
        guard let data = try? handle.readToEnd() else { return nil }
        let marker = Data(#""usage""#.utf8), assistant = Data(#""type":"assistant""#.utf8)
        for line in data.split(separator: UInt8(ascii: "\n")).reversed()
        where line.range(of: marker) != nil && line.range(of: assistant) != nil {
            guard let record = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any],
                  record["isSidechain"] as? Bool != true,
                  let usage = (record["message"] as? [String: Any])?["usage"] as? [String: Any] else { continue }
            let total = ["input_tokens", "cache_read_input_tokens", "cache_creation_input_tokens"]
                .reduce(0) { $0 + ((usage[$1] as? Int) ?? 0) }
            if total > 0 { return total }
        }
        return nil
    }

    /// `~/.claude/sessions/<pid>.json`, parsed, and the transcript it names.
    private static func sessionRecord(pid: Int32) -> (json: [String: Any], transcript: URL?)? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let file = home.appendingPathComponent(".claude/sessions/\(pid).json")
        guard let data = try? Data(contentsOf: file),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        guard let id = json["sessionId"] as? String, let cwd = json["cwd"] as? String else { return (json, nil) }
        let folder = String((cwd as NSString).standardizingPath.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
        return (json, home.appendingPathComponent(".claude/projects")
            .appendingPathComponent(folder).appendingPathComponent("\(id).jsonl"))
    }

    /// **What Claude Code itself says about the session on `pid`** — from
    /// `~/.claude/sessions/<pid>.json`, which it keeps for every interactive
    /// session (`sessionId`, `cwd`, `status` of `busy` / `idle` / …): whether it
    /// is working right now, and whether any of its prompts was a kamikaze (its
    /// transcript, `~/.claude/projects/<cwd>/<sessionId>.jsonl`). A file that is
    /// missing or unreadable answers *idle, never kamikazed* — the session is
    /// still offered, as it was before either question was asked.
    static func agentState(pid: Int32) -> (busy: Bool, kamikazed: Bool) {
        guard let (json, transcript) = sessionRecord(pid: pid) else { return (false, false) }
        let busy = (json["status"] as? String) == "busy"
        return (busy, transcript.map(sentKamikaze(transcript:)) ?? false)
    }

    /// **Whether a transcript holds a user prompt with `kamikaze` on a line of
    /// its own.** A raw byte scan first — most transcripts never say the word —
    /// and only the lines carrying both it and a user record reach the JSON
    /// parser; a tool result is a user record too, so only `text` is read
    /// (a string `content`, or the `text` blocks of an array).
    ///
    /// **Read once, then only what was appended** (2026-11-20): a transcript only
    /// grows, and once kamikazed it stays so — so `kamikazeScan` keeps, per file,
    /// the offset past the last whole line read and the answer. Reading every
    /// live transcript whole each time the folder menu opened took the look to
    /// 2.9 s with a dozen sessions (the walkie-talkie ones all *say* kamikaze, so
    /// the byte test never short-cut them), past the ghost's cap.
    static func sentKamikaze(transcript: URL) -> Bool {
        let key = transcript.path
        kamikazeLock.lock(); let known = kamikazeScan[key]; kamikazeLock.unlock()
        if known?.yes == true { return true }
        guard let data = try? Data(contentsOf: transcript, options: .mappedIfSafe) else { return false }
        // A file shorter than what was read is another file (rewritten): start over.
        let start = known.map { $0.offset <= data.count ? $0.offset : 0 } ?? 0
        guard start < data.count,
              let lastNewline = data[start...].lastIndex(of: UInt8(ascii: "\n")) else { return false }
        let end = lastNewline + 1
        let yes = kamikazeIn(data[start..<end])
        kamikazeLock.lock(); kamikazeScan[key] = (end, yes); kamikazeLock.unlock()
        return yes
    }

    private static let kamikazeLock = NSLock()
    private static var kamikazeScan: [String: (offset: Int, yes: Bool)] = [:]

    private static func kamikazeIn(_ data: Data) -> Bool {
        // **The word or the skull** (2026-11-19): since 2026-11-12 the mod leaves
        // only `· 💀` in the prompt and moves `kamikaze` into the hook's context,
        // a record of its own — a scan for the word alone never saw a 🔼 ↓ again.
        let marks = [Data("kamikaze".utf8), Data("💀".utf8)], user = Data(#""type":"user""#.utf8)
        func marked(_ bytes: Data) -> Bool { marks.contains { bytes.range(of: $0) != nil } }
        guard marked(data) else { return false }
        for line in data.split(separator: UInt8(ascii: "\n"))
        where marked(line) && line.range(of: user) != nil {
            guard let record = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any],
                  let message = record["message"] as? [String: Any] else { continue }
            let texts: [String]
            if let s = message["content"] as? String { texts = [s] }
            else if let blocks = message["content"] as? [[String: Any]] {
                texts = blocks.compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }
            } else { texts = [] }
            if texts.contains(where: ActiveTerminals.isKamikaze(prompt:)) { return true }
        }
        return false
    }

    /// The title of whichever tab is showing this tty — the refresh counterpart
    /// of `frontTerminalTab`, which cannot be reused because by then the tab is
    /// very often not the one in front.
    private static func title(forTTY tty: String) -> String? {
        let script = """
        tell application "Terminal"
            repeat with w in windows
                repeat with t in tabs of w
                    try
                        if tty of t is "\(escape(tty))" then return custom title of t
                    end try
                end repeat
            end repeat
            return ""
        end tell
        """
        return clean(osascript(script))
    }

    // MARK: - Bringing a rebound terminal forward

    /// **Put the terminal a menu rebind just pointed at in front of him, focused**
    /// (Victor, 2026-09-23: *"când fac rebind la un terminal, din meniu mă refer,
    /// trebuie să-mi vină din nou în față, focusat, ca să văd dacă am trimis cui
    /// trebuie"*).
    ///
    /// A rebind from the menu is a choice made from a *list* — a title, a folder,
    /// a tty — and the list is exactly the place the question *nu mai știu în ce
    /// terminal am făcut ce task* was asked. The chip naming the destination
    /// answers it in words; the window itself coming forward answers it with the
    /// thing he actually recognises. ⌘⌃B and the left-plus-wheel chord do not
    /// come through here: they bind the window he is already looking at.
    ///
    /// **One window, never the application.** `activate` on Terminal lifts every
    /// Terminal window on every display (*"toate terminalele sar în față"*, the
    /// reason `SpawnTerminal` lost its `activate`), so the tab is selected and its
    /// window put at index 1 *inside* Terminal first, and only then is the app
    /// brought forward — `activate(options: [])` without `.activateAllWindows`
    /// brings the key window alone, and that window is now the one he picked.
    /// `AXFrontmost` rides beside it for the reason `WisprFlowSource.putTheFrontBack`
    /// measured: a background app asking for someone else to be frontmost is
    /// declined, and the Accessibility request is the one that is granted.
    ///
    /// Off the main thread — it is an `osascript` round trip. Returns whether the
    /// window was found; a failure costs nothing but the raise, the binding holds.
    @discardableResult
    static func bringToFront(_ target: Target) -> Bool {
        let pid: pid_t?
        var windowAt: CGPoint?
        switch target.handle {
        case .terminalApp(let tty), .tmux(_, let tty):
            if case .tmux(let pane, _) = target.handle {
                // The pane he picked, not whichever one the window last had
                // active — otherwise the window in front shows the wrong pane.
                _ = tmux(["select-window", "-t", pane])
                _ = tmux(["select-pane", "-t", pane])
            }
            let script = """
            tell application "Terminal"
                repeat with w in windows
                    try
                        repeat with t in tabs of w
                            if tty of t is "\(escape(tty))" then
                                try
                                    set miniaturized of w to false
                                end try
                                set selected of t to true
                                set index of w to 1
                                set b to bounds of w
                                return "ok " & (item 1 of b) & " " & (item 2 of b)
                            end if
                        end repeat
                    end try
                end repeat
                return ""
            end tell
            """
            guard let answer = osascript(script), answer.hasPrefix("ok") else {
                Log.error("🪟 no Terminal window is showing \(target.address) — nothing brought forward")
                return false
            }
            windowAt = Self.topLeft(answer)
            pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Terminal")
                .first?.processIdentifier
        case .orca(let tty):
            // Orca's view switched to the pane, then Orca's window raised.
            if !OrcaBridge.show(tty: tty) { Log.error("🪟 🐋 Orca would not switch to \(target.address)") }
            pid = OrcaBridge.app?.processIdentifier
        case .ide:
            pid = NSRunningApplication.runningApplications(withBundleIdentifier: target.bundleID)
                .first?.processIdentifier
        case .keystroke(let p, _):
            pid = p
        }
        guard let pid, let raised = raise(pid: pid, windowAt: windowAt) else { return false }
        let (activated, axFront) = raised
        Log.info("🪟 \(target.address) brought forward (activate=\(activated), AXFrontmost=\(axFront.rawValue))")
        return true
    }

    /// **The app in front, and its focused window raised** — the half of
    /// `bringToFront` after the window was put at index 1 inside its own app.
    ///
    /// **The window at `windowAt`, not the focused one** (2026-10-08, Victor, of
    /// the reply pop-up's name: *"it brings in front the wrong terminal"*). Read
    /// right after AppleScript put the tab's window at index 1, AX's
    /// `kAXFocusedWindow` can still be the window that was key before — and
    /// raising *that* is the wrong terminal coming forward. So the window is
    /// picked by its top-left (AppleScript's `bounds`, the same top-left, y-down
    /// space as `kAXPosition`); the focused window only when none matches.
    private static func raise(pid: pid_t, windowAt: CGPoint? = nil) -> (Bool, AXError)? {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return nil }
        let activated = app.activate(options: [])
        let element = AXUIElementCreateApplication(pid)
        let axFront = AXUIElementSetAttributeValue(element, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        // The window as well as the app: an application that comes forward with
        // no main window leaves him looking at a front with no caret in it.
        var chosen: AXUIElement?
        if let at = windowAt {
            chosen = axWindow(of: element, at: at)
            if chosen == nil { Log.info("🪟 no window of pid \(pid) at (\(Int(at.x)), \(Int(at.y))) — raising the focused one") }
        }
        if chosen == nil {
            var window: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &window) == .success,
               let window, CFGetTypeID(window) == AXUIElementGetTypeID() {
                chosen = (window as! AXUIElement)
            }
        }
        if let w = chosen {
            AXUIElementPerformAction(w, kAXRaiseAction as CFString)
            AXUIElementSetAttributeValue(w, kAXMainAttribute as CFString, kCFBooleanTrue)
        }
        return (activated, axFront)
    }

    /// The AX window of an application whose top-left is `at` (AppleScript's
    /// `bounds` space: top-left of the primary, y down — the same as `kAXPosition`).
    private static func axWindow(of app: AXUIElement, at: CGPoint) -> AXUIElement? {
        var list: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &list) == .success,
              let windows = list as? [AXUIElement] else { return nil }
        return windows.first { w in
            var value: CFTypeRef?
            var p = CGPoint.zero
            guard AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &value) == .success,
                  let value, CFGetTypeID(value) == AXValueGetTypeID(),
                  AXValueGetValue(value as! AXValue, .cgPoint, &p) else { return false }
            return abs(p.x - at.x) <= 2 && abs(p.y - at.y) <= 2
        }
    }

    /// **Slides a window to `to`, linearly, over `seconds`** (2026-12-16, Victor:
    /// *"slide over fast in less than a second from whatever it is on the other
    /// monitor into the screen without any acceleration, just linear, half a
    /// second, get under my mouse"*). The real window, moved through AX at ~60 Hz
    /// on the caller's (background) thread; each frame's place is read off the
    /// clock, so a slow AX call drops frames, never stretches the half second.
    /// The last step is the exact target. Answers false when AX refused a move.
    private static func slide(_ window: AXUIElement, from: CGPoint, to: CGPoint, seconds: Double) -> Bool {
        func place(_ p: CGPoint) -> Bool {
            var p = p
            guard let v = AXValueCreate(.cgPoint, &p) else { return false }
            return AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, v) == .success
        }
        let start = CFAbsoluteTimeGetCurrent()
        let frame = 1.0 / 60
        while true {
            let u = (CFAbsoluteTimeGetCurrent() - start) / seconds
            if u >= 1 { break }
            let p = CGPoint(x: (from.x + (to.x - from.x) * u).rounded(), y: (from.y + (to.y - from.y) * u).rounded())
            guard place(p) else { return false }
            let next = start + (floor(u * seconds / frame) + 1) * frame
            let wait = next - CFAbsoluteTimeGetCurrent()
            if wait > 0 { Thread.sleep(forTimeInterval: wait) }
        }
        return place(to)
    }

    /// `"ok <x> <y>"` from a script that answered a window's top-left.
    private static func topLeft(_ answer: String) -> CGPoint? {
        let parts = answer.split(separator: " ")
        guard parts.count >= 3, let x = Double(parts[1]), let y = Double(parts[2]) else { return nil }
        return CGPoint(x: x, y: y)
    }

    /// `"ok <ox> <oy> <x> <y>"`: the place a sliding window is going to.
    private static func slideTarget(_ answer: String) -> CGPoint? {
        let parts = answer.split(separator: " ")
        guard parts.count >= 5, let x = Double(parts[3]), let y = Double(parts[4]) else { return nil }
        return CGPoint(x: x, y: y)
    }

    /// How long the reply pop-up's terminal takes to slide under the pointer.
    static let slideSeconds = 0.5

    /// **The Terminal window showing this tty, in front and centred on the
    /// pointer — at once, no flight** (2026-10-29, Victor, of the reply
    /// pop-up's walkie and name: *"mi-aduce terminalul fix unde e mouse-ul,
    /// brusc … topmost și exact unde este mouse-ul meu"*). Centred on the
    /// Retina until then (2026-10-08, the walkie only; the name raised it where
    /// it was). For reading more of an answer, so the window comes to where he
    /// is looking rather than him going to find it; nothing is bound. Its size
    /// is kept, shrunk only to fit the pointer's screen, and slid back inside
    /// that screen's visible frame when the pointer is near an edge.
    ///
    /// Off the main thread — `osascript`. Returns whether the window was found.
    ///
    /// **`slide`: from where it is, linearly, in `slideSeconds`** (2026-12-16, the
    /// reply pop-up's name and walkie): the window is raised first, at its old
    /// place (shrunk there if it had to be), then slid under the pointer — from the
    /// other monitor too. Without it, it jumps there, as since 2026-10-29.
    @discardableResult
    static func presentAtPointer(tty: String, slide sliding: Bool = false) -> Bool {
        let (mouse, screen, primary) = DispatchQueue.main.sync { () -> (NSPoint, NSScreen?, NSScreen?) in
            let m = NSEvent.mouseLocation
            return (m, NSScreen.screens.first { NSMouseInRect(m, $0.frame, false) } ?? NSScreen.main, NSScreen.screens.first)
        }
        guard let screen, let primary else { return false }
        // AppleScript's bounds: origin top-left of the primary, y downwards.
        let v = screen.visibleFrame
        let left = Int(v.minX), top = Int(primary.frame.maxY - v.maxY)
        let right = Int(v.maxX), bottom = Int(primary.frame.maxY - v.minY)
        let px = Int(mouse.x), py = Int(primary.frame.maxY - mouse.y)
        let script = """
        tell application "Terminal"
            repeat with w in windows
                try
                    repeat with t in tabs of w
                        if tty of t is "\(escape(devicePath(tty)))" then
                            try
                                set miniaturized of w to false
                            end try
                            set b to bounds of w
                            set ww to (item 3 of b) - (item 1 of b)
                            set hh to (item 4 of b) - (item 2 of b)
                            if ww > \(right - left) then set ww to \(right - left)
                            if hh > \(bottom - top) then set hh to \(bottom - top)
                            set x to \(px) - (ww div 2)
                            set y to \(py) - (hh div 2)
                            if x + ww > \(right) then set x to \(right) - ww
                            if y + hh > \(bottom) then set y to \(bottom) - hh
                            if x < \(left) then set x to \(left)
                            if y < \(top) then set y to \(top)
                            \(sliding ? """
                            set ox to item 1 of b
                            set oy to item 2 of b
                            set bounds of w to {ox, oy, ox + ww, oy + hh}
                            set selected of t to true
                            set index of w to 1
                            return "ok " & ox & " " & oy & " " & x & " " & y
                            """ : """
                            set bounds of w to {x, y, x + ww, y + hh}
                            set selected of t to true
                            set index of w to 1
                            return "ok " & x & " " & y
                            """)
                        end if
                    end repeat
                end try
            end repeat
            return ""
        end tell
        """
        guard let answer = osascript(script), answer.hasPrefix("ok") else {
            Log.error("🪟 no Terminal window is showing \(tty) — nothing centred")
            return false
        }
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Terminal")
                .first?.processIdentifier,
              let raised = raise(pid: pid, windowAt: topLeft(answer)) else { return false }
        let (activated, axFront) = raised
        var how = "at once"
        if sliding, let from = topLeft(answer), let to = slideTarget(answer) {
            if hypot(to.x - from.x, to.y - from.y) < 2 {
                how = "already there"
            } else if let window = axWindow(of: AXUIElementCreateApplication(pid), at: from),
                      slide(window, from: from, to: to, seconds: slideSeconds) {
                how = "slid from (\(Int(from.x)), \(Int(from.y))) in \(slideSeconds) s"
            } else {
                // AX would not move it: put it there the old way.
                _ = osascript("""
                tell application "Terminal"
                    repeat with w in windows
                        try
                            repeat with t in tabs of w
                                if tty of t is "\(escape(devicePath(tty)))" then
                                    set b to bounds of w
                                    set bounds of w to {\(Int(to.x)), \(Int(to.y)), \(Int(to.x)) + (item 3 of b) - (item 1 of b), \(Int(to.y)) + (item 4 of b) - (item 2 of b)}
                                    return "ok"
                                end if
                            end repeat
                        end try
                    end repeat
                end tell
                """)
                how = "jumped — AX would not slide it"
            }
        }
        Log.info("🪟 \(tty) centred on the pointer (\(px), \(py)) on \(screen.localizedName), \(how), brought forward (activate=\(activated), AXFrontmost=\(axFront.rawValue))")
        return true
    }

    // MARK: - Where the bound window is

    /// The frame of the Terminal.app window showing this tty.
    ///
    /// The **window**, not the tab: a tab has no geometry of its own, and the
    /// window is what Victor can actually recognise on screen — which is the
    /// whole job of the rectangle drawn from it.
    ///
    /// Not private since 2026-09-01: a spawned session flies the same rectangle
    /// without going through a bind, and it knows its window only by the tty
    /// `do script` handed back.
    static func terminalWindowFrame(tty: String) -> CGRect? {
        let script = """
        tell application "Terminal"
            repeat with w in windows
                try
                    repeat with t in tabs of w
                        if tty of t is "\(escape(tty))" then
                            set b to bounds of w
                            return ((item 1 of b) as string) & " " & ((item 2 of b) as string) & ¬
                                   " " & ((item 3 of b) as string) & " " & ((item 4 of b) as string)
                        end if
                    end repeat
                end try
            end repeat
            return ""
        end tell
        """
        guard let out = osascript(script) else { return nil }
        let n = out.split(separator: " ").compactMap { Double($0) }
        guard n.count == 4 else { return nil }
        // AppleScript gives {left, top, right, bottom}.
        return cocoaRect(topLeft: CGPoint(x: n[0], y: n[1]),
                         size: CGSize(width: n[2] - n[0], height: n[3] - n[1]))
    }

    /// **The window a sentence is about to land in, where it is now** (2026-09-30)
    /// — the bound target's window, or with no target the frontmost app's focused
    /// one (the caret's). What the rewind converges on (`CaretHalo.rewindAim`).
    ///
    /// A Terminal tab or tmux pane by its tty (AppleScript — **off the main
    /// thread**); an IDE or a keystroke target by its app's focused window, the
    /// closest to *which panel* anything outside the app can answer.
    static func receivingWindowFrame(_ target: Target?) -> CGRect? {
        guard let target else {
            return NSWorkspace.shared.frontmostApplication.flatMap { focusedWindow(pid: $0.processIdentifier).frame }
        }
        switch target.handle {
        case .terminalApp(let tty), .tmux(_, let tty):
            return terminalWindowFrame(tty: tty)
        case .orca:
            return OrcaBridge.windowFrame()
        case .ide:
            return NSRunningApplication.runningApplications(withBundleIdentifier: target.bundleID).first
                .flatMap { focusedWindow(pid: $0.processIdentifier).frame }
        case .keystroke(let pid, _):
            return focusedWindow(pid: pid).frame
        }
    }

    /// **Where the next typed character would appear in the receiving app**
    /// (2026-10-10) — the caret's centre, in Cocoa global space, or nil.
    ///
    /// Victor: *"if we can locate a cursor into the window"* the dust circles it
    /// instead of the window's middle. Read through Accessibility: the app's
    /// focused element, its selected range, the bounds of the character at that
    /// range. Terminal.app answers with its real cursor (measured: just after
    /// `❯ ` in a Claude Code prompt); a zero-length range answers a 0×0 rect
    /// there, so the character *at* the caret is asked for and only its left
    /// edge kept (a `\n` comes back as the whole rest of the line). VS Code
    /// answers with a 0×0 rect for every range, but its focused element *is*
    /// the caret: xterm.js and Monaco read keys through a hidden textarea parked
    /// on the cursor cell (measured 2026-10-16: a 10×22 `AXTextField` at the
    /// `❯ █` of a Claude Code prompt in the terminal panel) — so a caret-sized
    /// focused element stands in when no range has bounds (`caretSized`). A
    /// caret outside `window` is someone else's (another tab, another window)
    /// and is dropped.
    static func receivingCaret(_ target: Target?, in window: CGRect) -> NSPoint? {
        let pid: pid_t?
        switch target?.handle {
        case nil: pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        case .keystroke(let p, _): pid = p
        default: pid = NSRunningApplication.runningApplications(withBundleIdentifier: target!.bundleID).first?.processIdentifier
        }
        guard let pid else { return nil }
        return caret(pid: pid, in: window)
    }

    /// `receivingCaret` for an app already named — `FocusFrame` asks it ~5 times
    /// a second for the frontmost one, read on the main thread and handed in.
    static func caret(pid: pid_t, in window: CGRect) -> NSPoint? {
        caretReading(pid: pid, in: window).point
    }

    /// The largest focused element taken for the caret itself when no range
    /// has bounds — VS Code's helper textarea is one cell (10×22 measured);
    /// anything the size of a document is not a caret.
    static let caretSized = CGSize(width: 60, height: 60)

    /// The tallest focused text field whose last line is taken for the caret's
    /// when nothing finer answers — a chat input of up to ~5 lines; an editor
    /// pane is hundreds of points tall and keeps no pin.
    static let caretLineField: CGFloat = 120

    /// Roles that take typed text — a small focused button or Finder icon is
    /// not a caret, and must still reach `focusTakesNoText`'s crossed pin.
    static let textRoles: Set<String> = [kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole,
                                         "AXSearchField", "AXSecureTextField"]

    /// `caret`, and when there is none, **why** — for the `🟧 … no caret found`
    /// line, so the next app that hides its caret says how (2026-10-16).
    static func caretReading(pid: pid_t, in window: CGRect) -> (point: NSPoint?, miss: String?) {
        guard let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
              IDEBridge.kind(bundleID: bundle) == "intellij" else { return axCaretReading(pid: pid, in: window) }
        // **In a JetBrains app the plugin is asked first** (2026-10-28, Victor:
        // *"și în IntelliJ, când scriu un fișier text … pad-ul roșu stă exact
        // unde este cursorul"*). Its editor answer is `visualPositionToXY` of the
        // caret — exact by construction, where Accessibility's is the Java
        // bridge's reading of a character's bounds. Since 2026-10-19 it was asked
        // only when Accessibility found nothing: IntelliJ's terminal has no caret
        // there (`focused no role, no bounds for its caret`), and the plugin
        // reads JediTerm's cursor cell. Accessibility stays the fallback — an
        // old plugin, a focus owner it does not know (404).
        let ide = IDEBridge.caret(pid: pid)
        if let r = ide.rect, let primary = NSScreen.screens.first {
            // Its line's middle, like a range's `midY` below.
            let point = NSPoint(x: r.minX, y: primary.frame.maxY - r.midY)
            if window.insetBy(dx: -4, dy: -4).contains(point) { return (point, nil) }
            let ax = axCaretReading(pid: pid, in: window)
            return ax.point != nil ? ax : (nil, String(format: "its caret (%.0f, %.0f) from live-coding is outside the window", point.x, point.y))
        }
        let ax = axCaretReading(pid: pid, in: window)
        return ax.point != nil ? ax : (nil, [ax.miss, ide.miss].compactMap { $0 }.joined(separator: "; "))
    }

    /// Claude Desktop launches whose tree `axCaretReading` has built.
    private static var treeBuilt: Set<pid_t> = []
    private static let treeLock = NSLock()

    private static func axCaretReading(pid: pid_t, in window: CGRect) -> (point: NSPoint?, miss: String?) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        var focused: CFTypeRef?
        var got = AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused)
        // **Claude Desktop builds its tree only when asked** (2026-12-18, Victor: *"the
        // caret doesn't show up in Claude desktop chat window"* — every reading since
        // 2026-11-22 was `no focused element (-25212)`). `AXManualAccessibility`, as
        // `ClaudeVoice` sets it on the same app, once a launch; then ask again.
        // **Never VS Code** (screen-reader mode — `terminal-binding.md`).
        if got == .noValue,
           NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == claudeDesktop,
           treeLock.withLock({ treeBuilt.insert(pid).inserted }) {
            let set = AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            Log.info("🟧 Claude Desktop: AXManualAccessibility for its caret — AXError \(set.rawValue)")
            Thread.sleep(forTimeInterval: 0.3)
            got = AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused)
        }
        guard got == .success, let f = focused, CFGetTypeID(f) == AXUIElementGetTypeID() else {
            return (nil, "no focused element (\(got.rawValue))")
        }
        let element = unsafeBitCast(f, to: AXUIElement.self)
        var roleRef: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleRef)
        let role = roleRef as? String ?? "no role"
        // Top-left, y downward — Accessibility's space.
        func ownFrame() -> CGRect? {
            var p: CFTypeRef?, s: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &p) == .success,
                  AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &s) == .success,
                  let pv = p, let sv = s, CFGetTypeID(pv) == AXValueGetTypeID(), CFGetTypeID(sv) == AXValueGetTypeID()
            else { return nil }
            var origin = CGPoint.zero, size = CGSize.zero
            guard AXValueGetValue(unsafeBitCast(pv, to: AXValue.self), .cgPoint, &origin),
                  AXValueGetValue(unsafeBitCast(sv, to: AXValue.self), .cgSize, &size) else { return nil }
            return CGRect(origin: origin, size: size)
        }
        func bounds(_ location: Int, _ length: Int) -> CGRect? {
            guard location >= 0 else { return nil }
            var r = CFRange(location: location, length: length)
            guard let arg = AXValueCreate(.cfRange, &r) else { return nil }
            var out: CFTypeRef?
            guard AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString,
                                                             arg, &out) == .success,
                  let o = out, CFGetTypeID(o) == AXValueGetTypeID() else { return nil }
            var rect = CGRect.zero
            guard AXValueGetValue(unsafeBitCast(o, to: AXValue.self), .cgRect, &rect), rect.height > 0 else { return nil }
            return rect
        }
        /// **Chromium's own caret: the selection's text-marker range, bounded**
        /// (2026-12-18). Claude Desktop's composer answers `AXBoundsForRange` with
        /// an empty rect at the origin, and its `AXBoundsForTextMarkerRange` with
        /// the caret itself — zero wide, a line tall (measured 0×29 inside a
        /// 1175×99 field). A box taller than a line is a whole field (Monaco's
        /// answer, 2026-10-22), not a caret.
        func markerCaret() -> CGRect? {
            var marker: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, "AXSelectedTextMarkerRange" as CFString, &marker) == .success,
                  let m = marker else { return nil }
            var out: CFTypeRef?
            guard AXUIElementCopyParameterizedAttributeValue(element, "AXBoundsForTextMarkerRange" as CFString,
                                                             m, &out) == .success,
                  let o = out, CFGetTypeID(o) == AXValueGetTypeID() else { return nil }
            var rect = CGRect.zero
            guard AXValueGetValue(unsafeBitCast(o, to: AXValue.self), .cgRect, &rect),
                  rect.height > 0, rect.height <= caretSized.height, rect.width <= caretSized.width else { return nil }
            return rect
        }
        func text(_ location: Int, _ length: Int) -> String? {
            guard location >= 0 else { return nil }
            var r = CFRange(location: location, length: length)
            guard let arg = AXValueCreate(.cfRange, &r) else { return nil }
            var out: CFTypeRef?
            guard AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString,
                                                             arg, &out) == .success else { return nil }
            return out as? String
        }
        var caret: CGPoint?
        var rangeRef: CFTypeRef?
        var range = CFRange()
        if AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeRef) == .success,
           let rv = rangeRef, CFGetTypeID(rv) == AXValueGetTypeID(),
           AXValueGetValue(unsafeBitCast(rv, to: AXValue.self), .cfRange, &range) {
            // **The character before the caret, not the one under it** (2026-10-26,
            // Victor: *"pinul de caret nu stă pe cursor în terminal … ci stă la
            // stânga liniei"*). At the end of a terminal's text the character at
            // the caret's location is the row break, whose bounds Terminal.app
            // answers as the **start of the next row** — measured in the log:
            // the caret read at x 1740 in a window starting at 1730, one row
            // under the prompt, while the real caret sat 494 pt in. The character
            // before the caret is the last one typed (or the `❯ ` of an empty
            // prompt), and its right edge is where the next one goes. Only when
            // that character is itself a line break — the caret at the head of a
            // line — is the one under it the right answer.
            let previous = range.location > 0 ? text(range.location - 1, 1) : nil
            let afterBreak = previous.map { $0.isEmpty || $0.unicodeScalars.allSatisfy { CharacterSet.newlines.contains($0) } } ?? true
            if !afterBreak, let before = bounds(range.location - 1, 1) {
                caret = CGPoint(x: before.maxX, y: before.midY)
            } else if let at = bounds(range.location, 1) {
                caret = CGPoint(x: at.minX, y: at.midY)
            } else if let before = bounds(range.location - 1, 1) {
                caret = CGPoint(x: before.maxX, y: before.midY)
            } else if let empty = bounds(range.location, 0) {
                caret = CGPoint(x: empty.minX, y: empty.midY)
            }
        }
        if caret == nil, textRoles.contains(role), let m = markerCaret() {
            caret = CGPoint(x: m.minX, y: m.midY)
        }
        let own = ownFrame()
        if caret == nil, textRoles.contains(role), let own, own.height > 0,
           own.width <= caretSized.width, own.height <= caretSized.height {
            caret = CGPoint(x: own.minX, y: own.midY)
        }
        // **A field a few lines tall is the caret's line** (2026-10-22, Victor:
        // *"când dictez în Visual Studio Code în chat … același simbol de Google
        // Maps pin … în Visual Code în general"*). Copilot's chat input is a
        // Monaco editor on `native-edit-context`: a 584×30 `AXTextArea` (378×35,
        // 598×51 as it grows) with no value, and `AXBoundsForTextMarkerRange` on
        // its selection answers the whole field (measured) — the column is known
        // to nobody outside the app. The pin stands at the start of its last
        // line, where an empty input's caret is and where dictation appends.
        if caret == nil, textRoles.contains(role), let own, own.height > 0, own.height <= caretLineField {
            caret = CGPoint(x: own.minX, y: own.maxY - min(own.height / 2, 15))
        }
        guard let caret else {
            let size = own.map { String(format: " %.0f×%.0f", $0.width, $0.height) } ?? ""
            return (nil, "focused \(role)\(size), no bounds for its caret")
        }
        guard let primary = NSScreen.screens.first else { return (nil, "no screen") }
        let point = NSPoint(x: caret.x, y: primary.frame.maxY - caret.y)
        return window.insetBy(dx: -4, dy: -4).contains(point)
            ? (point, nil)
            : (nil, String(format: "its caret (%.0f, %.0f) is outside the window", point.x, point.y))
    }

    /// **Is it known that a keystroke would land nowhere?** (2026-10-14). `true`
    /// only where Accessibility says so outright: a web page with no field
    /// focused (`AXWebArea` with no `AXEditableAncestor` — Chrome, Safari,
    /// Electron), or Finder outside a rename. **Not "no text role"**: Word
    /// reports its document as an `AXSplitGroup` while the caret blinks in it
    /// (measured 2026-10-14), so an unknown role is *cannot tell*, never
    /// *nowhere* — and neither is VS Code's missing focus (`-25212`) or
    /// IntelliJ's missing role. Off main.
    static func focusTakesNoText(pid: pid_t, bundle: String?) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let f = focused, CFGetTypeID(f) == AXUIElementGetTypeID() else { return false }
        let element = unsafeBitCast(f, to: AXUIElement.self)
        var roleRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleRef) == .success,
              let role = roleRef as? String else { return false }
        if textRoles.contains(role) { return false }
        var ancestor: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, "AXEditableAncestor" as CFString, &ancestor) == .success,
           ancestor != nil { return false }
        return role == "AXWebArea" || bundle == "com.apple.finder"
    }

    /// The focused window of an app with no scripting surface — VS Code,
    /// IntelliJ — read through Accessibility, which the relay already holds a
    /// grant for.
    ///
    /// **The title is the closest thing to a working directory these targets
    /// have.** A Terminal tab has a tty, and from a tty the foreground process's
    /// cwd and its git branch follow; a terminal panel inside an IDE has
    /// neither, and nothing outside the app can even say which of its panels
    /// owns the caret. Guessing — picking the app's most recent child shell —
    /// would put a confidently wrong repo on the chip, which is worse than a
    /// vaguer true one. The window title is what the app itself says it is
    /// showing, and for both IDEs that begins with the project.
    static func focusedWindow(pid: pid_t) -> (frame: CGRect?, title: String?) {
        let ax = axFocusedWindow(pid: pid)
        guard ax.frame == nil else { return ax }
        // **The window server is the fallback, and VS Code is why.** Electron
        // builds its Accessibility tree lazily — it is simply not there until an
        // assistive client asks for it — so `kAXFocusedWindow` answers
        // `cannotComplete` (-25204, measured) for every VS Code window, while
        // IntelliJ answers it fine. The visible consequence was that binding a VS
        // Code terminal skipped the bind flight entirely: no source rectangle, no
        // frame, nothing to fly from, and the one gesture that says *that window
        // is now this chip* silently did not happen there.
        //
        // The documented way to wake that tree is to set `AXManualAccessibility`
        // on the application, and it is deliberately not used: VS Code answers it
        // by switching the editor into screen-reader mode, which changes how
        // Victor's editor renders. Asking the window server instead costs one call,
        // changes nothing about the app, and answers the only question the flight
        // has — where is that window.
        let server = windowServerWindow(pid: pid)
        return (server.frame, ax.title ?? server.title)
    }

    /// The frontmost on-screen window of a pid, as the window server has it.
    ///
    /// The list comes back front-to-back, so the first ordinary window (layer 0)
    /// belonging to that pid is the one in front. Panels, tooltips and the
    /// autocomplete popovers Electron scatters around sit on other layers and are
    /// skipped by that test alone.
    private static func windowServerWindow(pid: pid_t) -> (frame: CGRect?, title: String?) {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return (nil, nil) }
        for info in list {
            guard (info[kCGWindowOwnerPID as String] as? pid_t) == pid,
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = bounds["X"], let y = bounds["Y"],
                  let w = bounds["Width"], let h = bounds["Height"],
                  w > 1, h > 1 else { continue }
            return (cocoaRect(topLeft: CGPoint(x: x, y: y), size: CGSize(width: w, height: h)),
                    clean(info[kCGWindowName as String] as? String))
        }
        return (nil, nil)
    }

    private static func axFocusedWindow(pid: pid_t) -> (frame: CGRect?, title: String?) {
        let app = AXUIElementCreateApplication(pid)
        var windowRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &windowRef) == .success,
              let window = windowRef, CFGetTypeID(window) == AXUIElementGetTypeID()
        else { return (nil, nil) }
        let element = unsafeBitCast(window, to: AXUIElement.self)

        var titleRef: CFTypeRef?
        let title = AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &titleRef) == .success
            ? clean(titleRef as? String) : nil

        var positionRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let positionValue = positionRef, let sizeValue = sizeRef,
              CFGetTypeID(positionValue) == AXValueGetTypeID(), CFGetTypeID(sizeValue) == AXValueGetTypeID()
        else { return (nil, title) }

        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(unsafeBitCast(positionValue, to: AXValue.self), .cgPoint, &origin),
              AXValueGetValue(unsafeBitCast(sizeValue, to: AXValue.self), .cgSize, &size)
        else { return (nil, title) }
        return (cocoaRect(topLeft: origin, size: size), title)
    }

    /// The focused window of `pid` in AppleScript's own terms — `bounds` as
    /// left, top, right, bottom with y downward, which is also how Accessibility
    /// reports position — so the two can be compared without converting either.
    private static func axFocusedWindowRaw(pid: pid_t) -> (bounds: [Double]?, title: String?) {
        let app = AXUIElementCreateApplication(pid)
        var windowRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &windowRef) == .success,
              let window = windowRef, CFGetTypeID(window) == AXUIElementGetTypeID()
        else { return (nil, nil) }
        let element = unsafeBitCast(window, to: AXUIElement.self)
        var titleRef: CFTypeRef?
        let title = AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &titleRef) == .success
            ? clean(titleRef as? String) : nil
        var positionRef: CFTypeRef?, sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let positionValue = positionRef, let sizeValue = sizeRef,
              CFGetTypeID(positionValue) == AXValueGetTypeID(), CFGetTypeID(sizeValue) == AXValueGetTypeID()
        else { return (nil, title) }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(unsafeBitCast(positionValue, to: AXValue.self), .cgPoint, &origin),
              AXValueGetValue(unsafeBitCast(sizeValue, to: AXValue.self), .cgSize, &size)
        else { return (nil, title) }
        return ([Double(origin.x), Double(origin.y), Double(origin.x + size.width), Double(origin.y + size.height)], title)
    }

    /// **AppleScript and Accessibility both measure y downward from the top of
    /// the primary display; Cocoa measures it upward from that display's
    /// bottom.** They agree only on the primary screen, which is exactly why
    /// getting this wrong stays invisible until a second monitor is plugged in.
    private static func cocoaRect(topLeft: CGPoint, size: CGSize) -> CGRect? {
        guard size.width > 0, size.height > 0,
              let primary = NSScreen.screens.first else { return nil }
        return CGRect(x: topLeft.x,
                      y: primary.frame.maxY - topLeft.y - size.height,
                      width: size.width, height: size.height)
    }

    /// An empty or whitespace-only title is not a title, and it must not push a
    /// bare separator onto the chip.
    private static func clean(_ s: String?) -> String? {
        guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }

    /// `do script … in <that tab>` — which, despite the name, types the string
    /// into the tab and presses Return rather than starting anything. That is
    /// exactly the gesture wanted here, and it reaches a tab that is not in
    /// front, not on this Space, and not in the active window.
    ///
    /// **The Return is a second `do script`, with an empty string.** `do script`
    /// writes the text and the `\r` in **one write** — measured with a raw-mode
    /// reader logging read boundaries: `109 b'…like]\r'`, one chunk — and a TUI
    /// in raw mode reads a chunk that ends in `\r` as a **paste**, keeping the
    /// return as a newline in its prompt instead of submitting. So the dictation
    /// sat there unsent, which is exactly what Victor reported for a terminal on
    /// 2026-08-26, and exactly the bug the IDE bridges were fixed for a few
    /// hours earlier. `do script ""` sends a bare `\r` in a read of its own,
    /// which is a keypress: `17 b'hello-from-split\r'` then `1 b'\r'`.
    ///
    /// It costs an empty line in the two cases the paste reading does not apply
    /// to — a TUI that submitted on the first chunk gets an empty submit, a
    /// shell gets an empty command — and both are nothing. The shell case is
    /// mostly unreachable anyway: the guard refuses to deliver at a prompt.
    ///
    /// **Since Claude Code 2.1.278 (2026-09-19) a paste can need a third
    /// Return.** A chunk short enough to be read as keystrokes (`54 b'…\r'`)
    /// still submits on its own `\r`. A chunk long enough to be read as a
    /// paste keeps its trailing `\r` *inside* the paste, and on the next Return
    /// Claude Code strips it — `Removed 1 invisible character · review and
    /// press Enter to send` — and waits for one more. Every envelope with a
    /// screenshot footer is long enough, so the whole dictation sat in the
    /// prompt unsent, which is what Victor reported on 2026-09-22 (he saw it
    /// with Wispr Flow as the engine, but the engine is not the variable — the
    /// length is; measured against a Haiku session on `ttys004`: 54 chars
    /// submit, 203+ chars stall, at every delay from 120 ms to 4 s).
    ///
    /// Bracketed paste (`ESC[200~ … ESC[201~` around the text) would make the
    /// `\r` a keypress and submit in one write — but Claude Code then wraps the
    /// text in `<pasted_content>` and the model treats it as data, not as what
    /// Victor said ("I need you to explicitly ask me…"). Tried and rejected the
    /// same morning.
    ///
    /// So the Return is **adaptive**: after the bare `\r`, the tab's contents
    /// are read back, and if the review hint is on its last lines, one more
    /// `\r` goes. Read-back rather than a flat third Return, because an Enter
    /// on an empty Claude Code prompt is not provably nothing (prompt
    /// suggestions sit there as ghost text), and because a tab that did not
    /// ask must not be pressed again.
    /// What `writeToTerminalApp` did: `dialog` — a dialog was open and nothing more
    /// was sent (`typed`: after the text, before its Return).
    enum Typed: Equatable { case delivered, gone, dialog(typed: Bool) }

    private static func writeToTerminalApp(_ text: String, tty: String,
                                           typed: (() -> Void)? = nil,
                                           interrupt: Bool = false,
                                           sentNow: (() -> Void)? = nil,
                                           resume: Bool = false) -> Typed {
        // **Never a keystroke into an open dialog** (2026-11-25, `DialogGate`): every
        // script below reads the tab first and answers `dialog` instead of typing or
        // pressing when what follows the last `❯` is one — inside the same `osascript`,
        // so it costs no launch. `DialogGate.flagUp` (the mod's flag, a `stat`) is asked
        // before each script too: it stands ~130 ms before the dialog is drawn.
        let handler = DialogGate.appleScript
        // 4000 characters (the Fable review, M4): an AskUserQuestion with long
        // descriptions puts more than 1500 after its highlighted `❯`. The flag file is
        // tested in the script too (L2), only while the session's beat is fresh.
        func look(_ opening: String) -> String {
            let flag = DialogGate.flagUp(tty: tty) || DialogGate.beat(tty: tty).map {
                DialogGate.flagCounts(flagExists: true, beatAt: $0.at, now: Date().timeIntervalSince1970 * 1000)
            } == true ? DialogGate.flagPath(tty: tty) : ""
            return """
                            if my flagged("\(escape(flag))") then return "dialog"
                            try
                                set c to (history of t) as text
                                if (count c) > 4000 then set c to text -4000 thru -1 of c
                                if my dialogShown(c, "\(escape(opening))") then return "dialog"
                            end try
            """
        }
        let opening = DialogGate.opening(text)
        // **The text and the Return are two scripts since 2026-11-20**, so the
        // caller hears *the words are in the box* the moment they are
        // (`typed`) — the caret pin went only when the whole Return watch below
        // had finished, ~1–1.5 s after the words were plainly on screen (Victor:
        // *"mai rămâne o secundă … chiar dacă deja textul a fost trimis și
        // injectat"*). The 0.5 s from the text to the Return is kept, counted
        // from the first script's return (an `osascript` launch is ~0.1 s).
        let type = """
        tell application "Terminal"
            repeat with w in windows
                repeat with t in tabs of w
                    try
                        if tty of t is "\(escape(tty))" then
        \(look(""))
                            do script "\(escape(text))" in t
                            return "ok"
                        end if
                    end try
                end repeat
            end repeat
            return "gone"
        end tell
        \(handler)
        """
        // The `history` read, for a try after one a dialog stopped between the text
        // and its Return: the sentence still in the box gets only its Return.
        let read = """
        tell application "Terminal"
            repeat with w in windows
                repeat with t in tabs of w
                    try
                        if tty of t is "\(escape(tty))" then
                            set c to (history of t) as text
                            if (count c) > 1500 then set c to text -1500 thru -1 of c
                            return "ok" & linefeed & c
                        end if
                    end try
                end repeat
            end repeat
            return "gone"
        end tell
        """
        let inBox = resume && (osascript(read).map { $0.hasPrefix("ok\n") && stillInPrompt(tail: String($0.dropFirst(3)), sent: text) } ?? false)
        if inBox {
            Log.info("▶️ \(tty): the sentence is still in the box — only its Return")
        } else {
            if DialogGate.flagUp(tty: tty) { return .dialog(typed: false) }
            switch osascript(type) {
            case "ok"?: break
            case "dialog"?: return .dialog(typed: false)
            default: return .gone
            }
        }
        let typedAt = Date()
        if !inBox { typed?() }
        // 0.5 s, not 0.12 (2026-09-28): Claude Code folds a key that arrives
        // within ~150 ms of a large chunk into the paste, and a Return inside a
        // paste is a newline. Both Returns became blank lines under the
        // sentence, which sat unsent (Victor's screenshot).
        let gap = 0.5 - Date().timeIntervalSince(typedAt)
        if gap > 0 { usleep(UInt32(gap * 1_000_000)) }
        let script = """
        tell application "Terminal"
            repeat with w in windows
                repeat with t in tabs of w
                    try
                        if tty of t is "\(escape(tty))" then
        \(look(opening))
                            do script "" in t
                            delay 0.35
                            -- Its own try: the text is already in the tab, and a
                            -- read-back that fails must not turn a delivery into
                            -- "gone" and drop the binding (it did, once, on
                            -- `length of` resolving against Terminal instead
                            -- of the string). `history`, not `contents`: on a
                            -- loop variable `contents of t` is AppleScript's
                            -- dereference, and hands back the tab itself.
                            try
                                set c to (history of t) as text
                                if (count c) > 1500 then set c to text -1500 thru -1 of c
                                return "ok" & linefeed & c
                            end try
                            return "ok"
                        end if
                    end try
                end repeat
            end repeat
            return "gone"
        end tell
        \(handler)
        """
        // **The words are already in the box**: only a tab that is really gone
        // makes this a failed delivery. A Return script that timed out or failed
        // (a stalled Terminal, a huge `history`) must not be reported as a closed
        // tab — that unbound a live session, flashed `Terminal closed`, and the
        // caret prompt pasted the sentence a second time into the same box.
        // **A dialog that opened in these 0.5 s gets no Return** (2026-11-25): it would
        // pick option 1. The text sits in the box under it (or was dropped).
        if DialogGate.flagUp(tty: tty) { return .dialog(typed: true) }
        let returned = osascript(script)
        if returned == "gone" { return .gone }
        if returned == "dialog" { return .dialog(typed: true) }
        guard let answer = returned, answer == "ok" || answer.hasPrefix("ok\n") else {
            Log.error("⌨️ \(tty): typed, Return unconfirmed — its script did not answer")
            return .delivered
        }
        var tail = answer == "ok" ? "" : String(answer.dropFirst(3))
        // The tab's last 600 characters, decided here rather than in the script
        // so the echo can be told from the hint (`asksForReview`). **Read up to
        // three times** (2026-09-28: the hint is a notification Claude Code
        // draws a beat after the Return, and one read at 0.35 s missed it —
        // Victor: *"tot nu dă Enter după dictare bound"*); the last read that
        // showed nothing is logged, squashed, so a stalled sentence leaves
        // the screen it stalled on in `relay.log`.
        let again = """
        tell application "Terminal"
            repeat with w in windows
                repeat with t in tabs of w
                    try
                        if tty of t is "\(escape(tty))" then
        \(look(opening))
                            do script "" in t
                            return "ok"
                        end if
                    end try
                end repeat
            end repeat
            return "gone"
        end tell
        \(handler)
        """
        // Claude Code's `chat:sendNow`. `do script` adds its `\r`, in the same write:
        // measured on a busy Haiku session, the chord still lands, and on an idle
        // one with an empty box the whole of it does nothing.
        let sendNow = """
        tell application "Terminal"
            repeat with w in windows
                repeat with t in tabs of w
                    try
                        if tty of t is "\(escape(tty))" then
        \(look(opening))
                            do script ((ASCII character 24) & (ASCII character 19)) in t
                            return "ok"
                        end if
                    end try
                end repeat
            end repeat
            return "gone"
        end tell
        \(handler)
        """
        // **Press again while the sentence is still in the prompt box** (2026-09-28):
        // the hint (`asksForReview`) is one reason, the sentence sitting under `❯`
        // with no submit is the other (`stillInPrompt`). A submitted sentence is
        // echoed above the box and the box is empty, so a Return is never pressed
        // on an empty prompt — nor on a permission question, where it would
        // answer *Yes*.
        //
        // **Watched for 4 s, looked at about once a second** (2026-09-29, Victor:
        // *"bounded dictation does not hit enter in the bound terminal reliably …
        // hit repeatedly enter 1/s for 3-4 seconds"*). It used to be one read at
        // 0.35 s: a Claude Code busy redrawing showed only its status line then,
        // the loop saw nothing to press and never looked again. Now nothing seen
        // is a reason to look again, not to stop — until the sentence is seen
        // submitted (`submitted`), or 4 s, or 4 extra Returns.
        var presses = 0
        var reads = 1
        var lookedAgain = false
        let deadline = Date().addingTimeInterval(4)
        while true {
            // The review hint is read in the last 600 (a collapsed paste has no
            // echo to anchor on, and an older hint further up must not count);
            // the box in 1500, since a long envelope fills more than 600.
            let shown = String(tail.suffix(600))
            // **A sentence that landed in a running turn does not wait for it**
            // (2026-11-05, Victor: *"să poată trimite cu Control X, Control S, să
            // injecteze … în conversație mai repede, să n-aștepte"*). The chord is
            // pressed only on Claude Code's own `to send now` under this sentence,
            // so an idle session never gets it. Before the Returns: the review
            // notice outlives the queueing, and they would land on an empty box.
            //
            // **A 🛑 interrupt sentence presses it on the queue itself** (2026-11-22,
            // `sendsNow`): the hint is not always in the 600 read, the box's own
            // `Press up to edit queued messages` is.
            if sendsNow(tail: tail, sent: text, interrupt: interrupt) {
                // A dialog now: the sentence is queued already — it goes when the
                // turn reads it; ⌃X ⌃S is not worth a keystroke into the dialog.
                if DialogGate.flagUp(tty: tty) { Log.info("⏸ \(tty): ⌃X ⌃S not pressed — a dialog is open; the sentence stays queued"); break }
                let pressed = osascript(sendNow)
                if pressed == "dialog" { Log.info("⏸ \(tty): ⌃X ⌃S not pressed — the tab shows a dialog; the sentence stays queued"); break }
                guard pressed == "ok" else { break }
                Log.info("⌨️ ⌃X ⌃S — the sentence was queued behind a running turn, sent now\(interrupt ? " (🛑 interrupt)" : "")")
                sentNow?()
                break
            }
            var why: String?
            if asksForReview(tail: shown, sent: text) { why = "Claude Code read the block as a paste and asked to review it" }
            else if stillInPrompt(tail: tail, sent: text) { why = "the sentence was still in the prompt box" }
            if let why, presses < 4 {
                if DialogGate.flagUp(tty: tty) { return .dialog(typed: true) }
                let pressed = osascript(again)
                if pressed == "dialog" { return .dialog(typed: true) }
                guard pressed == "ok" else { break }
                presses += 1
                Log.info("⌨️ Return #\(presses + 2) — \(why)")
                usleep(500_000)
            } else {
                if why == nil, submitted(tail: shown, sent: text) {
                    // One more look: the hint is drawn a beat after the echo.
                    if lookedAgain { break }
                    lookedAgain = true
                    usleep(400_000)
                    reads += 1
                    guard let more = osascript(read), more.hasPrefix("ok\n") else { break }
                    tail = String(more.dropFirst(3))
                    continue
                }
                guard Date() < deadline else { break }
                usleep(why == nil ? 900_000 : 500_000)
            }
            reads += 1
            guard let more = osascript(read), more.hasPrefix("ok\n") else { break }
            tail = String(more.dropFirst(3))
        }
        if presses == 0 || stillInPrompt(tail: tail, sent: text) {
            // From the last `❯` on, not the last 160 characters: those were
            // always the status line, which never said what the box held.
            let shown = tail
            let box = shown.range(of: "❯", options: .backwards).map { String(shown[$0.lowerBound...]) } ?? shown
            let seen = box.filter { !$0.isWhitespace }.prefix(200)
            Log.info("⌨️ \(presses) extra Return(s), \(reads) read-back(s) — tail: …\(seen)")
        }
        return .delivered
    }

    /// The sentence's opening is on screen **above** the last `❯` and not after
    /// it: echoed as submitted, the box empty. The one sight that ends the watch
    /// early.
    static func submitted(tail: String, sent: String) -> Bool {
        func squash(_ s: String) -> String { s.filter { !$0.isWhitespace } }
        let screen = squash(tail)
        guard let prompt = screen.range(of: "❯", options: .backwards) else { return false }
        let firstLine = sent.split(whereSeparator: { $0 == "\n" || $0 == "\r" }).first.map(String.init) ?? sent
        let opening = String(squash(firstLine).prefix(20))
        return !opening.isEmpty && screen[..<prompt.lowerBound].contains(opening)
            && !screen[prompt.upperBound...].contains(opening)
    }

    /// The tab's prompt line — after its last `❯` — still carries the
    /// sentence's opening: typed, not submitted. Whitespace dropped on both
    /// sides, since the box wraps where its width says.
    ///
    /// **Or a collapsed paste** (2026-09-29, Victor: *"a 3a oara raportez
    /// bugul asta"*): Claude Code shows a long block — a seven-line envelope
    /// with a ✂️ clause — as `[Pasted text #1 +6 lines]`, so the opening is
    /// never on screen. The 15:19 sentence to `ttys024` got `0 extra
    /// Return(s), 5 read-back(s)` and sat unsent, the review hint never came.
    /// A collapsed paste in the box right after this delivery is this
    /// delivery.
    ///
    /// **Any line of the sentence, not only its first** (2026-09-29 15:30,
    /// *"iarăși a ratat"*): the box of a long envelope read `❯ [Dictated in RO
    /// or EN] [📁=…/15-29-57] …` — its first lines were not where the prompt
    /// mark is. The `📁` line is unique to each delivery. And **`paste again
    /// to expand`** under the box (15:26, box drawn empty) is Claude Code
    /// saying a paste is still being held.
    static func stillInPrompt(tail: String, sent: String) -> Bool {
        func squash(_ s: String) -> String { s.filter { !$0.isWhitespace } }
        let screen = squash(tail)
        guard let prompt = screen.range(of: "❯", options: .backwards) else { return false }
        let box = screen[prompt.upperBound...]
        if box.range(of: "[Pastedtext#", options: .caseInsensitive) != nil { return true }
        if box.range(of: "pasteagaintoexpand", options: .caseInsensitive) != nil { return true }
        // 16 non-blank characters at least, so a short line cannot match the
        // status line by accident.
        return sent.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { String(squash(String($0)).prefix(20)) }
            .filter { $0.count >= 16 }
            .contains { box.contains($0) }
    }

    // MARK: - tmux

    /// The pane a tmux client on this tty is looking at — or nil, which is the
    /// answer for every ordinary terminal tab.
    ///
    /// **`display-message -c` is asked only after the tty is known to be a
    /// client, because on its own it does not refuse.** Handed a tty attached to
    /// nothing it silently falls back to tmux's own current client and answers
    /// with *that* pane, so a plain Terminal tab binds to whichever pane some
    /// unrelated background session happens to have focused — which is exactly
    /// what happened the first time this ran on a Mac with a detached `claude-rc`
    /// session alive. A wrong pane is the worst possible failure here: it is
    /// indistinguishable from a correct bind until a sentence lands in somebody
    /// else's window.
    private static func tmuxPane(clientTTY tty: String) -> String? {
        guard let clients = tmux(["list-clients", "-F", "#{client_tty}"]) else { return nil }
        let attached = clients.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard attached.contains(tty) else { return nil }

        guard let out = tmux(["display-message", "-p", "-c", tty, "#{pane_id}"]),
              out.hasPrefix("%") else { return nil }
        return out
    }

    private static func tmuxPaneCommand(_ pane: String) -> String? {
        guard let out = tmux(["display-message", "-p", "-t", pane, "#{pane_current_command}"]),
              !out.isEmpty else { return nil }
        return out
    }

    /// tmux's own record of what the pane called itself — the same OSC title,
    /// caught one layer down.
    private static func tmuxPaneTitle(_ pane: String) -> String? {
        clean(tmux(["display-message", "-p", "-t", pane, "#{pane_title}"]))
    }

    private static func tmuxPaneLabel(_ pane: String) -> String? {
        guard let dir = tmux(["display-message", "-p", "-t", pane, "#{pane_current_path}"]),
              !dir.isEmpty else { return nil }
        return label(forDirectory: dir)
    }

    /// `-l` sends the text **literally**, so a dictation containing the word
    /// "Enter" or a `;` cannot turn into a key name or a command separator.
    /// The Return is a second call for the same reason.
    ///
    /// **The mod's flag is asked before each of the two** (2026-11-25, `DialogGate`):
    /// a dialog between them gets no Enter. `resume` (a try after one that typed and
    /// was stopped): the pane is captured first, and a sentence still in its box gets
    /// only the Enter.
    private static func writeToTmux(_ text: String, pane: String, tty: String, resume: Bool = false) -> Attempt {
        let inBox = resume && (tmux(["capture-pane", "-p", "-t", pane]).map { stillInPrompt(tail: $0, sent: text) } ?? false)
        if inBox {
            Log.info("▶️ \(pane): the sentence is still in the box — only its Enter")
        } else {
            if DialogGate.flagUp(tty: tty) { return .dialog(typed: false) }
            guard tmux(["send-keys", "-t", pane, "-l", "--", text]) != nil else { return .done(.failed("tmux send-keys failed")) }
        }
        if DialogGate.flagUp(tty: tty) { return .dialog(typed: true) }
        return .done(tmux(["send-keys", "-t", pane, "Enter"]) != nil ? .delivered : .failed("tmux send-keys failed"))
    }

    private static func tmux(_ args: [String]) -> String? {
        for path in ["/opt/homebrew/bin/tmux", "/usr/local/bin/tmux", "/usr/bin/tmux"]
        where FileManager.default.isExecutableFile(atPath: path) {
            return run(path, args)
        }
        return nil
    }

    // MARK: - The fallback: clipboard, ⌘V, Return

    /// Bring the app forward, paste, submit, and put the focus back.
    ///
    /// Every part of this is a compromise the other two paths do not have to
    /// make, and it exists only because VS Code and IntelliJ host their
    /// terminals inside windows nothing outside the app can address. The focus
    /// does move — for about a fifth of a second — which is survivable because
    /// by the time this runs the dictation is long over and nothing else is
    /// competing for the caret.
    ///
    /// The clipboard is restored, because the relay must not cost Victor
    /// whatever he was carrying on it.
    /// The Claude desktop app (its Code tab) — bound by paste (2026-12-09).
    static let claudeDesktop = "com.anthropic.claudefordesktop"

    private static func paste(_ text: String, into app: NSRunningApplication) -> Bool {
        let saved = Clipboard.read { $0.string(forType: .string) }

        Clipboard.write(text)
        PasteboardTimeline.noteOwnWrite("terminal paste")

        let previous = NSWorkspace.shared.frontmostApplication
        guard app.activate(options: []) else { return false }

        // Activation is asynchronous and a paste into the app that *was* in
        // front is the one outcome worth spending 200ms to avoid.
        var waited = 0
        while !app.isActive && waited < 40 { usleep(5_000); waited += 1 }
        guard app.isActive else {
            if let saved = saved { restore(saved) }
            return false
        }

        tap(key: 0x09, command: true)     // ⌘V
        usleep(60_000)
        tap(key: 0x24, command: false)    // Return
        usleep(80_000)

        // Back where he was, so the relay is not also a window manager.
        if previous?.processIdentifier != app.processIdentifier { previous?.activate(options: []) }
        if let saved = saved {
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.4) { restore(saved) }
        }
        return true
    }

    private static func restore(_ text: String) {
        Clipboard.write(text)
        PasteboardTimeline.noteOwnWrite("terminal paste restore")
    }

    /// ⌘V into whatever has the caret right now — no activation, no Return.
    ///
    /// Internal because ⌘⇧P makes the same press for a different reason (*the
    /// last dictation, again, at the caret*), and one implementation of "press a
    /// key at the frontmost app" is enough.
    static func pressPaste() { tap(key: 0x09, command: true) }

    /// **⌘V addressed to one process**, for the case where what has the keyboard
    /// is not what he was looking at.
    ///
    /// `postToPid` delivers straight into an application's own event queue: it
    /// bypasses the session, so it reaches the app whether or not that app is
    /// frontmost and whether or not some other window has taken the key focus.
    /// That is the whole point — measured 2026-09-13, Wispr's Scratchpad becomes
    /// key without becoming frontmost, and a paste posted at the session lands in
    /// its note.
    ///
    /// **No modifier cleanup here, unlike `tap`.** The stale-⌘ bug that one is
    /// written around is about `CGEventSource.flagsState`, which is *session*
    /// state; events posted to a pid never enter it, so there is nothing left
    /// behind to clear. The `flagsChanged` pair still goes out to the same pid,
    /// because a Cocoa app builds ⌘V from a modifier it believes is down.
    static func pressPaste(to pid: pid_t) {
        let source = CGEventSource(stateID: .privateState)
        func modifier(leaving state: CGEventFlags) {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: VK_COMMAND, keyDown: true)
            else { return }
            e.type = .flagsChanged
            e.flags = state
            e.postToPid(pid)
        }
        modifier(leaving: .maskCommand)
        if let down = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true),
           let up = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false) {
            down.flags = .maskCommand
            up.flags = .maskCommand
            down.postToPid(pid)
            up.postToPid(pid)
        }
        modifier(leaving: [])
    }

    /// **The ⌘ is pressed and released as a key, not only stamped on the V.**
    ///
    /// Stamping was all this did until 2026-09-10, and it left the session's
    /// modifier state carrying ⌘ after every paste: `CGEventSource.flagsState`
    /// reports whatever the last event's flags said, so a ⌘V whose last event is
    /// a key-up *with ⌘ on it* is a keyboard the window server believes is still
    /// holding ⌘. Measured after one Replace Wispr paste: `0x00100000`, and it
    /// stayed there.
    ///
    /// It self-heals the moment Victor touches a real key, which is why nothing
    /// ever reported it — but two things in this app read that state and are
    /// wrong until he does. `postWisprHandsFree` waits for the watched
    /// modifiers to clear before it sends Wispr's chord, i.e. it spins its full
    /// 200ms allowance after every paste; and every gesture gated on `bare`
    /// refuses while it stands — which is how this was found, with a wheel drag
    /// declining to select an area straight after a caret dictation had pasted.
    ///
    /// The shape is `postWisprHandsFree`'s, and the comment there is the rule: a
    /// modifier going down or coming up is a `flagsChanged` carrying the state
    /// the keyboard is *left in*, not the key's own bit.
    private static func tap(key: CGKeyCode, command: Bool) {
        let source = CGEventSource(stateID: .combinedSessionState)
        // **Stamped** (W1, 2026-09-28): the tap's right ⌘⌥ reader read this
        // paste's ⌘-up as his release when a caret sentence landed under the
        // next held pair. The stamp tells the tap it is ours; the trailing
        // event leaves whatever his hands still hold (`heldModifierFlags`).
        source?.userData = HotkeyTap.backButtonStamp
        let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)

        func modifier(_ key: CGKeyCode, leaving state: CGEventFlags) {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true) else { return }
            e.type = .flagsChanged
            e.flags = state
            e.post(tap: .cghidEventTap)
        }

        if command {
            down?.flags = .maskCommand
            up?.flags = .maskCommand
            modifier(VK_COMMAND, leaving: .maskCommand)
        }
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
        if command { modifier(VK_COMMAND, leaving: HotkeyTap.heldModifierFlags()) }
    }

    private static let VK_COMMAND: CGKeyCode = 0x37

    // MARK: - What is running there

    /// Every command in the tty's **foreground process group** — the whole job
    /// that would receive what we type, in pid order. BSD `ps` marks the group
    /// with `+` in `STAT`; an interactive shell leaves that group the moment it
    /// starts a job, which is why a prompt is exactly the case where the only
    /// `+` line *is* that shell.
    ///
    /// Full paths, not basenames: telling an app-bundle helper from a program
    /// needs the path, and `foregroundCommand` is the one that shortens.
    private static func foregroundJob(onTTY tty: String) -> [String] {
        let device = (tty as NSString).lastPathComponent
        guard let out = run("/bin/ps", ["-t", device, "-o", "stat=,comm="]), !out.isEmpty else { return [] }
        return out.components(separatedBy: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count == 2, parts[0].contains("+") else { return nil }
            return String(parts[1]).trimmingCharacters(in: .whitespaces)
        }
    }

    /// **What is actually running in front on this tty** — the fact the shell
    /// guard judges, and the name the delivery log prints.
    ///
    /// Returns nil when the tty has no processes left at all, which is how a
    /// closed tab announces itself.
    ///
    /// **Not simply the first `+` process**, which is what this was, and what
    /// made a Copilot CLI in a VS Code terminal impossible to talk to. VS Code's
    /// Copilot Chat starts the CLI through a shim of its own —
    /// `…/globalStorage/github.copilot-chat/copilotCli/copilot`, a `#!/bin/sh`
    /// script that does **not** `exec` — so the foreground group is
    /// `sh` → `Code Helper (Plugin)` → `copilot` → its MCP servers, and the
    /// first line of it is a shell. Measured on ttys014, 2026-09-08: the guard
    /// read `sh`, called it a prompt, and refused every dictation, while what
    /// was on screen was an agent waiting for one. The same pane took `text` +
    /// `Return` through tmux and submitted normally — delivery was never the
    /// problem, the verdict about it was.
    ///
    /// A prompt is a foreground job that is **only** a shell: a waiting zsh is
    /// alone in the group, and a zsh running something is not in the group at
    /// all (`Ss`, no `+`). So a job with any non-shell in it is a program
    /// running, whatever launched it. A nested interactive shell — Victor types
    /// `bash` — is still one shell alone in the group and is still refused,
    /// which is the case the old rule was right about and this one keeps.
    ///
    /// Of the non-shells it names the first that is not an **app-bundle
    /// helper**: `Code Helper (Plugin)` is the runtime the shim exec'd, not the
    /// thing running in the terminal, and a log line naming it answers nothing.
    /// Skipping it makes that same job report `copilot`.
    ///
    /// **A carrier anywhere in the job wins the name** (2026-09-26, Victor's Q5):
    /// `git log` is `git` + `less`, `sudo -s` without a pty is `sudo` + `zsh`, and
    /// the verdict must be about the process that would hand the words on — so the
    /// job reports `less` / `sudo`, which `refusesDelivery` then refuses.
    /// **Which agent CLI holds the tty's foreground job** — `claude`, `codex` or
    /// `copilot`, nil for anything else (2026-11-12, `AgentRules.known`). Any
    /// process of the job counts, since `caffeinate` or an MCP server can be
    /// listed ahead of the agent itself.
    static func agentCLI(onTTY tty: String) -> String? {
        let names = foregroundJob(onTTY: tty).map { path -> String in
            let first = path.split(separator: " ").first.map(String.init) ?? path
            return (first as NSString).lastPathComponent
        }
        return ["claude", "codex", "copilot"].first { names.contains($0) }
    }

    private static func foregroundCommand(onTTY tty: String) -> String? {
        let job = foregroundJob(onTTY: tty)
        guard !job.isEmpty else { return nil }
        let name = { (path: String) in (path as NSString).lastPathComponent }
        if let carrier = job.lazy.map(name).first(where: { shellCarriers.contains($0) }) { return carrier }
        let running = job.filter { !isShell(name($0)) }
        return name(running.first { !$0.contains("/Contents/MacOS/") } ?? running.first ?? job[0])
    }

    /// The tty a process is attached to, `/dev/ttys004` style.
    ///
    /// The editor extensions hand back the **shell's pid** rather than a tty,
    /// because a pid is what their API has. Everything the relay already knows
    /// how to ask — what is in the foreground, which directory a Claude Code
    /// published — is keyed on the tty, so this is the one hop between them.
    static func tty(ofPID pid: pid_t) -> String? {
        guard let out = run("/bin/ps", ["-o", "tty=", "-p", String(pid)])?
            .trimmingCharacters(in: .whitespacesAndNewlines), !out.isEmpty, out != "??"
        else { return nil }
        return out.hasPrefix("/dev/") ? out : "/dev/" + out
    }

    /// **Is the caret in a Claude Code prompt?** (2026-09-23) — the tty of the
    /// front Terminal.app tab when it is, nil otherwise.
    ///
    /// Victor: *"if I am putting my [caret] into a Claude Code terminal prompt,
    /// it should already submit the prompt as it's actually a prompt."* So a
    /// forward-click sentence goes in *and is submitted* here, and anywhere else
    /// it is only pasted. Built from the three questions this file already
    /// answers, no new heuristic:
    ///
    /// 1. **Terminal.app is the app in front** — the one terminal whose caret is
    ///    unambiguous: the selected tab of the front window (`frontTerminalTab`).
    ///    An editor cannot say whether the caret is in its terminal pane or in a
    ///    source file (see `deliver`'s `.keystroke` case), and an Enter in a
    ///    source file is an edit — except VS Code, which Accessibility can ask:
    ///    `frontVSCodeClaudePromptTTY`.
    /// 2. **What runs in front on that tty is not a shell** — the shell guard's
    ///    own verdict (`foregroundCommand`, `isShell`).
    /// 3. **A process on that tty owns a fresh `~/.claude/cwd/.last-<pid>`** —
    ///    the status line's per-session file, newer than the process itself
    ///    (`publishedDirectory(onTTY:)`), which is how the chip already knows a
    ///    Claude Code session is sitting there. This is what keeps `ssh`, `vim`
    ///    or a tmux client — non-shells all — from being handed an Enter.
    ///
    /// Runs `osascript` and `ps` — call it off the main thread.
    static func frontClaudePromptTTY(bundleID: String?) -> String? {
        guard bundleID == "com.apple.Terminal", let tab = frontTerminalTab().tab else { return nil }
        return claudePromptOn(tty: tab.tty) ? tab.tty : nil
    }

    /// **The terminal he is looking at, as `ttysNNN`** (2026-10-13): Terminal.app's
    /// focused tab when it is the app in front, or VS Code's terminal holding the
    /// caret; nil for anything else. The reply pop-up asks it — an answer from the
    /// terminal in front is already on screen there.
    ///
    /// Runs `osascript` — call it off the main thread.
    static func focusedTTY() -> String? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let bundleID = app.bundleIdentifier
        var tty: String?
        if bundleID == "com.apple.Terminal" {
            tty = frontTerminalTab().tab?.tty
        } else if let bundleID, IDEBridge.kind(bundleID: bundleID) == "vscode",
                  caretInVSCodeTerminal(pid: app.processIdentifier),
                  let shell = IDEBridge.focusedTerminalShellPID(bundleID: bundleID) {
            tty = self.tty(ofPID: shell)
        }
        return tty.map { ($0 as NSString).lastPathComponent }
    }

    /// **Questions 2 and 3 alone, of any tty**: a non-shell in front on it and a
    /// live Claude Code published there. The late kamikaze asks it again before
    /// typing the word into a tab whose session may have ended since its prompt
    /// (2026-10-08) — `submitPrompt` has no shell guard of its own.
    static func claudePromptOn(tty: String) -> Bool {
        guard let command = foregroundCommand(onTTY: tty), !refusesDelivery(command) else { return false }
        return publishedDirectory(onTTY: (tty as NSString).lastPathComponent) != nil
    }

    /// **The same question, asked of a VS Code window** (2026-10-06) — the tty
    /// of the terminal holding the caret when it is a Claude Code prompt, nil
    /// otherwise.
    ///
    /// Victor: *"walkie-talkie doesn't seem to fire Enter after the prompt that
    /// I've given in the terminal … it will only fill the text but not hit the
    /// enter."* Question 1 above ruled every IDE out, so a forward-click sentence
    /// in VS Code's terminal was ⌘V'd and left in the box. VS Code is the one
    /// editor whose caret *can* be located from outside: xterm.js reads keys
    /// through a hidden `<textarea class="xterm-helper-textarea">`, Electron
    /// publishes the DOM class list as `AXDOMClassList` on the focused element,
    /// and Monaco's own textarea is `inputarea` — so an editor caret is never
    /// mistaken for a terminal one. The terminal holding focus is its window's
    /// `activeTerminal`, whose shell pid victor-vsc hands over on `/bind`; from
    /// there questions 2 and 3 are asked exactly as for Terminal.app.
    ///
    /// Runs `ps` and a loopback request — call it off the main thread.
    static func frontVSCodeClaudePromptTTY(bundleID: String?, pid: pid_t?) -> String? {
        guard let bundleID, IDEBridge.kind(bundleID: bundleID) == "vscode",
              let pid, caretInVSCodeTerminal(pid: pid),
              let shell = IDEBridge.focusedTerminalShellPID(bundleID: bundleID),
              let tty = tty(ofPID: shell),
              let command = foregroundCommand(onTTY: tty), !refusesDelivery(command),
              publishedDirectory(onTTY: (tty as NSString).lastPathComponent) != nil
        else { return nil }
        return tty
    }

    /// Whether VS Code's keyboard focus is a terminal's input (see above).
    ///
    /// **Accessibility first, the window's own report when it is silent**
    /// (2026-11-19). Victor: *"the dictation at caret doesn't hit the enter in
    /// the Visual Studio Code terminal anymore"*. Since VS Code 1.146 (installed
    /// 11-12) its AX tree names no focused element (`-25212`, every caret
    /// sentence in the log from then on), so this answered false and every
    /// forward-click prompt into Claude Code there was pasted and left in the
    /// box — the last Return pressed was 11-10 17:44. `setAXManualAccessibility`
    /// would build the tree back and put the editor in screen-reader mode, so
    /// the window says it instead: `IDEBridge.terminalFocused`, reported by the
    /// workbench patch. Unpatched and silent → false, as before.
    static func caretInVSCodeTerminal(pid: pid_t) -> Bool {
        if let ax = axCaretInVSCodeTerminal(pid: pid) { return ax }
        guard let bundleID = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
              let reported = IDEBridge.terminalFocused(bundleID: bundleID)
        else {
            Log.info("⌨️ VS Code's caret: Accessibility names no focused element and the window reported nothing — not a terminal")
            return false
        }
        Log.info("⌨️ VS Code's caret: Accessibility names no focused element; the window says \(reported ? "a terminal" : "not a terminal")")
        return reported
    }

    /// The AX half: nil when the app names no focused element at all.
    private static func axCaretInVSCodeTerminal(pid: pid_t) -> Bool? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString,
                                            &focused) == .success,
              let element = focused, CFGetTypeID(element) == AXUIElementGetTypeID()
        else { return nil }
        var classes: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element as! AXUIElement, "AXDOMClassList" as CFString,
                                            &classes) == .success,
              let list = classes as? [String]
        else { return false }
        return list.contains("xterm-helper-textarea")
    }

    /// **The Terminal tab in front is at a shell prompt** (Q18, 2026-09-28) —
    /// the foreground command's name when Terminal.app is frontmost and its
    /// selected tab's foreground job is a shell or passes the line to one
    /// (`refusesDelivery`), else nil. A Return there runs what was just pasted.
    /// **VS Code's terminal holding the caret too** (2026-11-25), located as
    /// `focusedTTY` does (`caretInVSCodeTerminal` + the window's shell pid);
    /// other terminals still have no caret to read.
    /// Runs `osascript` and `ps` — off the main thread.
    static func frontTerminalShell(bundleID: String?, pid: pid_t? = nil) -> String? {
        var tty: String?
        if bundleID == "com.apple.Terminal" {
            tty = frontTerminalTab().tab?.tty
        } else if let bundleID, IDEBridge.kind(bundleID: bundleID) == "vscode",
                  let pid, caretInVSCodeTerminal(pid: pid),
                  let shell = IDEBridge.focusedTerminalShellPID(bundleID: bundleID) {
            tty = self.tty(ofPID: shell)
        }
        guard let tty, let command = foregroundCommand(onTTY: tty), refusesDelivery(command) else { return nil }
        return command
    }

    /// Type a prompt into that tab and submit it — the bound terminal's own
    /// delivery (`writeToTerminalApp`: text, a bare Return, and the third Return
    /// when Claude Code asks to review a paste), aimed at a tty instead of the
    /// binding.
    /// `typed` runs (on this thread) once the words are in the box, before
    /// the Return — the caret pin's cue (2026-11-20).
    ///
    /// **Held while a dialog is open** (2026-11-25, `DialogGate`), like a bound
    /// delivery; `heldTooLong` runs when it never closed (nothing sent, false).
    static func submitPrompt(_ text: String, toTTY tty: String, typed: (() -> Void)? = nil,
                             onHold: (() -> Void)? = nil,
                             heldTooLong: (() -> Void)? = nil) -> Bool {
        let line = singleLine(text)
        guard !line.isEmpty else { return false }
        let outcome = holdingForDialogs(tty: tty, chars: line.count, onHold: onHold, recheck: {
            claudePromptOn(tty: tty) ? nil : .wouldRunAsShell(foregroundCommand(onTTY: tty) ?? "nothing")
        }) { resume in
            switch writeToTerminalApp(line, tty: tty, typed: typed, resume: resume) {
            case .delivered: return .done(.delivered)
            case .gone: return .done(.targetGone(tty))
            case .dialog(let typed): return .dialog(typed: typed)
            }
        }
        if case .heldTooLong = outcome { heldTooLong?() }
        if case .delivered = outcome { return true }
        return false
    }

    /// Would typing here run a command rather than talk to a program?
    ///
    /// Deliberately a **shell** test and not a "is this Claude Code" test. What
    /// makes a delivery dangerous is precisely and only that a shell is reading
    /// the line; everything else — `claude`, `node`, an editor, a REPL — merely
    /// receives text on stdin, which is the intended behaviour and is not the
    /// relay's business to police. Naming the agent instead would also have to
    /// guess how it appears in `ps`, and guess again on every release.
    static func isShell(_ command: String) -> Bool {
        let shells: Set<String> = ["sh", "bash", "zsh", "dash", "ksh", "fish", "csh", "tcsh", "-zsh", "-bash", "login"]
        return shells.contains(command) || shells.contains(command.replacingOccurrences(of: "-", with: ""))
    }

    /// **Programs that are not a shell at a prompt but hand the line to one**
    /// (2026-09-26, Victor's Q5: *refuse* `ssh` / `sudo -s` / `script` / a pager,
    /// like a shell at its prompt). The guard used to be a local snapshot: the
    /// shell behind `ssh`, `sudo -s`, `script`, `docker exec`, `screen` or a tmux
    /// client is on another host or another pty, so the tab's foreground job
    /// never contained one and every sentence went through — measured TD15,
    /// `touch` ran behind `script -q /dev/null zsh`. A **pager** is worse: `less`
    /// takes the sentence's first `q` as *quit* and the zsh underneath runs the
    /// rest (TD16, `quick check; touch …` ran). `docker` is refused whole — the
    /// only reason to dictate into a foreground `docker` is `exec`/`run -it`/
    /// `attach`, which are all a shell in a container.
    ///
    /// Still not an "is this Claude Code" list: `claude`, `node`, `codex`, `cat`
    /// (the evals' witness), an editor or a REPL are none of these and receive
    /// the words as before.
    static let shellCarriers: Set<String> = [
        "ssh", "mosh", "mosh-client", "telnet", "sudo", "su", "doas", "script",
        "docker", "screen", "tmux", "less", "more", "most", "man", "pager",
    ]

    /// The whole refusal: a shell reading the line, or a program that passes
    /// the line to one. `.wouldRunAsShell` carries the name either way.
    static func refusesDelivery(_ command: String) -> Bool {
        isShell(command) || shellCarriers.contains(command)
    }

    /// What the app is called **on screen**, which is not always what macOS calls
    /// it. VS Code's bundle name is the single word `Code`, and a chip that says
    /// `Code` beside a folder name reads as a noun, not as an application. Victor
    /// calls it Visual Code, so that is what the overlay calls it.
    static func display(_ appName: String) -> String {
        appName == "Code" || appName == "Code - OSS" ? "Visual Code" : appName
    }

    /// `folder@branch` for whatever Claude Code is running on this tty — the
    /// directory it is **working in**, which is not the same thing as the
    /// directory its process is in.
    ///
    /// **Claude Code keeps two.** The process is launched somewhere and stays
    /// there forever; the *session* moves, and that move is what its status line
    /// shows and what Victor means by "which folder". Measured on a live session
    /// working in `walkie-talkie`: `lsof -d cwd` on the pid still answered
    /// `~/workspace`, which is also why the branch went missing — `~/workspace`
    /// is not a repo, so there was nothing to put after the `@`.
    ///
    /// Neither is the agent's own shell any help: it has **no controlling
    /// terminal** (so `ps -t` cannot see it) and it is spawned per command, so
    /// most of the time — including the moment ⌘⌃B is pressed — it does not
    /// exist at all.
    ///
    /// So the session directory is *published* rather than inferred, and keyed by
    /// **the tty** — the one handle both sides hold. Victor's status line already
    /// receives the directory from Claude Code and now writes it to
    /// `~/.claude/cwd/<ttysNNN>` (under its *parent's* tty: Claude Code spawns it
    /// without a controlling terminal of its own, but keeps one itself).
    ///
    /// `TERM_SESSION_ID` looked like the better key — free, already in the
    /// environment — and is not usable: macOS shows a process's environment only
    /// to its own descendants, so an app launched separately reads nothing back
    /// (measured: 2926 bytes of environment for a process in the caller's
    /// ancestry, 4 for an unrelated terminal's).
    ///
    /// The process directory remains the fallback. It is right whenever the
    /// session never moved, and it is all there is for a terminal running
    /// something other than Claude Code — or one whose status line is somebody
    /// else's.
    /// `folder@branch` for an IDE panel, by whichever of the two routes answers.
    ///
    /// The pid is preferred where it exists: it is the process actually reading
    /// the keystrokes, and it keeps IDE targets on the same footing as a
    /// Terminal.app tab — the published session directory included. The editor's
    /// own answer is behind it because a pid is not always on offer: IntelliJ
    /// 2026.2 runs its terminal in a backend process and hands out a connector
    /// with no `Process` at all, which is why the chip beside the cursor sat
    /// there saying `IntelliJ IDEA` while the panel was plainly in `petclinic`.
    private static func folder(ofIDE handle: IDEBridge.Handle) -> String? {
        if let pid = handle.shellPID, let label = folderLabel(shellPID: pid) { return label }
        return handle.cwd.map { label(forDirectory: $0) }
    }

    /// `folder@branch` for an IDE panel, from the shell pid its extension named.
    ///
    /// **The same route a Terminal.app tab takes**, and it has to be: this used
    /// to call `publishedDirectory` directly with what `tty(ofPID:)` returns —
    /// `/dev/ttys004` — while that function guards on `hasPrefix("ttys")` and
    /// `!contains("/")` because it is naming a file in `~/.claude/cwd`. It
    /// therefore answered nil for *every* IDE binding, the chip fell back to the
    /// app name, and VS Code sat next to the cursor saying `Visual Code` for as
    /// long as the feature existed. `sessionLabel` takes the device name off the
    /// path itself, which is why the tty paths never had the bug.
    ///
    /// **And a second answer behind it.** `sessionLabel` asks the published file
    /// first and the tty's foreground process second — both are about a *tty*,
    /// and an IDE panel is the one target that can be freshly opened, at a
    /// prompt, with nothing published for it yet. The shell's own working
    /// directory is the honest fallback: it is the folder the panel is in, which
    /// is exactly what the chip claims to be showing.
    private static func folderLabel(shellPID pid: pid_t) -> String? {
        if let tty = tty(ofPID: pid), let label = sessionLabel(onTTY: tty) { return label }
        return workingDirectory(ofPID: pid).map { label(forDirectory: $0) }
    }

    private static func sessionLabel(onTTY tty: String) -> String? {
        let device = (tty as NSString).lastPathComponent

        // **The session's directory first, and only from a file that provably
        // belongs to the process sitting on this tty.**
        //
        // The order here has now been wrong in both directions, for opposite
        // reasons, and this is the version that answers both.
        //
        // Reading the published file blindly was wrong because `ttysNNN` is a
        // number macOS hands to the next tab that opens, so a tab on a recycled
        // number read back the folder of a session that ended hours ago
        // (measured: a fresh zsh in `petclinic` bound as `victor-mac`).
        //
        // Preferring the live process's `cwd` was wrong because of the claim it
        // rested on — that the two are equal, "because Claude Code's own
        // directory is where it was started". They are not. Claude Code keeps a
        // *session* directory that follows the agent as it works, and a
        // *process* directory that never leaves the launch folder. Measured on
        // this Mac: **9 of the 20 live ttys disagreed**, every one of them a
        // session whose agent had moved — `~/.claude/cwd/ttys003` said
        // `victor-mac` while `lsof` on its pid still said `~/workspace`.
        // That is exactly the chip saying `workspace` beside a terminal whose
        // status line reads `victor-mac`.
        //
        // So: ask for the published value **keyed by the pid**, not by the tty.
        // The status line writes `~/.claude/cwd/.last-<its parent pid>` beside
        // the tty file, and that parent is the very process `foreground` finds
        // here. A pid can be recycled too, so the file must also postdate the
        // process — `ps -o lstart=` is the one process timestamp macOS does
        // offer, now that `etimes` is known not to exist here. A file that
        // survives both checks was written by *this* session.
        //
        // The rest stays as a fallback, in the order it was already in: the live
        // `cwd` (right for a plain shell, and for any terminal not running Claude
        // Code) and then the tty-keyed file (all there is when the foreground
        // process cannot be read at all).
        let live = foreground(onTTY: device)
        // Every process on the tty, not just the foreground one: Claude Code is
        // not always what `ps` calls foreground here — measured on ttys005, where
        // the foreground pid had no published file at all while the session
        // sitting behind it did. Whichever pid on this tty owns a `.last-` file
        // *is* the agent, and its answer is the session directory.
        if let dir = publishedDirectory(onTTY: device) {
            return label(forDirectory: dir)
        }
        if let (pid, _) = live, let dir = workingDirectory(ofPID: pid) {
            return label(forDirectory: dir)
        }
        return publishedDirectory(forTTY: device).map { label(forDirectory: $0) }
    }

    /// The session directory the status line last published *for this process*,
    /// from `~/.claude/cwd/.last-<pid>`.
    ///
    /// Two guards, and both are needed. The **modification date must postdate
    /// the process**, or a pid the kernel has recycled inherits the folder of
    /// whatever held it before. And the path must still be a directory — the
    /// same defence `publishedDirectory(forTTY:)` takes, since nothing ever
    /// cleans these files up.
    /// The session directory published by whichever process on this tty owns
    /// one. Nothing on the tty owning one means no agent is running there, which
    /// is when the process's own `cwd` becomes the honest answer.
    private static func publishedDirectory(onTTY device: String) -> String? {
        guard let out = run("/bin/ps", ["-t", device, "-o", "pid="]) else { return nil }
        for line in out.components(separatedBy: "\n") {
            guard let pid = Int32(line.trimmingCharacters(in: .whitespaces)) else { continue }
            if let dir = publishedDirectory(ownedBy: pid) { return dir }
        }
        return nil
    }

    private static func publishedDirectory(ownedBy pid: Int32) -> String? {
        let file = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/cwd").appendingPathComponent(".last-\(pid)")
        guard let written = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date,
              let started = processStart(pid), written > started,
              let raw = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var isDirectory: ObjCBool = false
        guard !trimmed.isEmpty,
              FileManager.default.fileExists(atPath: trimmed, isDirectory: &isDirectory),
              isDirectory.boolValue else { return nil }
        return trimmed
    }

    /// When a process started. `ps -o lstart=` prints `Fri Aug 28 02:55:03 2026`
    /// — and pads a single-digit day with a *second* space, which is why the run
    /// of spaces is collapsed before parsing rather than trusted to a format
    /// string.
    ///
    /// **Asked of the kernel, not of `ps`** (2026-11-20): the folder menu's look
    /// ran one `ps` per session's pid — 22 subprocesses on a busy machine.
    /// `sysctl(KERN_PROC_PID)`'s `p_starttime` is the same instant, to the
    /// microsecond; `ps` stays only as the fallback.
    private static func processStart(_ pid: Int32) -> Date? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        if sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 {
            let t = info.kp_proc.p_un.__p_starttime
            if t.tv_sec > 0 { return Date(timeIntervalSince1970: Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000) }
        }
        guard let out = run("/bin/ps", ["-o", "lstart=", "-p", String(pid)]) else { return nil }
        let normalized = out.split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return nil }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return fmt.date(from: normalized)
    }

    /// The foreground process on a tty: its pid and its command, in one `ps`.
    private static func foreground(onTTY device: String) -> (pid: Int32, command: String)? {
        guard let out = run("/bin/ps", ["-t", device, "-o", "pid=,stat=,comm="]) else { return nil }
        for line in out.components(separatedBy: "\n") {
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, parts[1].contains("+"), let pid = Int32(parts[0]) else { continue }
            let command = (String(parts[2]).trimmingCharacters(in: .whitespaces) as NSString).lastPathComponent
            return (pid, command)
        }
        return nil
    }


    /// The session directory last published for this tty, if any.
    ///
    /// Checked defensively at every step: the file is written by a shell script
    /// on a schedule of its own, so a missing directory, a stale entry from a tab
    /// that has since closed, or a path that no longer exists all mean the same
    /// thing here — fall back to the process. The **existence check is what makes
    /// a stale file harmless**, since a tty number is reused by the next tab to
    /// open.
    private static func publishedDirectory(forTTY device: String) -> String? {
        guard device.hasPrefix("ttys"), !device.contains("/") else { return nil }
        let file = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/cwd").appendingPathComponent(device)
        guard let dir = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        let trimmed = dir.trimmingCharacters(in: .whitespacesAndNewlines)
        var isDirectory: ObjCBool = false
        guard !trimmed.isEmpty,
              FileManager.default.fileExists(atPath: trimmed, isDirectory: &isDirectory),
              isDirectory.boolValue else { return nil }
        return trimmed
    }

    /// `lsof -p <pid> -a -d cwd` is the only way to read another process's
    /// working directory without being it.
    private static func workingDirectory(ofPID pid: Int32) -> String? {
        guard let out = run("/usr/sbin/lsof", ["-a", "-p", String(pid), "-d", "cwd", "-Fn"]) else { return nil }
        for line in out.components(separatedBy: "\n") where line.hasPrefix("n/") {
            return String(line.dropFirst())
        }
        return nil
    }

    /// `folder`, or `folder@branch` when the branch is worth saying.
    ///
    /// **`main` and `master` are not worth saying.** They are where most of these
    /// sessions are most of the time, so `@main` was on the chip permanently —
    /// the same six characters on every bind, carrying no information and costing
    /// width on a label that rides over Victor's work. A branch that is *not* the
    /// default is the one fact worth interrupting for: it says this session is
    /// somewhere other than where he usually is.
    static func label(forDirectory dir: String) -> String {
        let label = branchLabel(forDirectory: dir)
        // The chip's project logo is found in the directory this label was read
        // from (`ProjectLogo`, 2026-11-22) — noted here, the one door every label
        // comes through, rather than asked of the terminal a second time.
        ProjectLogo.note(label: label, directory: dir)
        return label
    }

    private static func branchLabel(forDirectory dir: String) -> String {
        let folder = (dir as NSString).lastPathComponent
        guard let branch = run("/usr/bin/git", ["-C", dir, "rev-parse", "--abbrev-ref", "HEAD"]),
              !branch.isEmpty, branch != "HEAD",
              branch != "main", branch != "master" else { return folder }
        // Spaces around the `@`: `petclinic @ fix/tax-bug` reads as two facts,
        // where `petclinic@fix/tax-bug` reads as one long token — an email
        // address, or a package name — and the eye stops to parse it.
        return "\(folder) @ \(branch)"
    }

    // MARK: - Text

    /// **One line, always.** Whatever carries this to the terminal ends with a
    /// Return, so an embedded newline is not formatting — it is an early submit
    /// that cuts the sentence in half and sends the rest as a second prompt.
    /// Tabs go for a related reason: in a TUI they are a completion key.
    /// Normalise the whitespace **inside** each line, and keep the lines.
    ///
    /// It flattened everything into one line until 2026-09-07, under the rule
    /// *One line, always*: whatever carries the text ends with a Return, so an
    /// embedded newline was treated as an early submit that would send half the
    /// sentence. That is true of `\r` and false of `\n` — in a TUI in raw mode
    /// `\n` inserts a newline, which is exactly how Claude Code takes a
    /// multi-line prompt, and the submitting Return is written separately by
    /// every path here. The same distinction is what both IDE extensions were
    /// fixed for, one commit apart, when they appended `\n` where a Return was
    /// meant.
    ///
    /// So the structure `AppDelegate.terminalLine` builds — the words, a blank
    /// line, then one clause per line — survives, while a transcript that
    /// arrives with line breaks of its own is still collapsed before it gets
    /// here. What this guarantees is narrower than before and is the part that
    /// mattered: no run of spaces, no tabs, and nothing that submits.
    ///
    /// **And no control bytes** (2026-09-26, batch 5 — the test plan's R18,
    /// TD20): a `^C` and an `ESC[201~` inside a dictation reached the raw-mode
    /// reader as the bytes themselves — an interrupt and a bracketed-paste end
    /// typed into Claude Code by a sentence. Every C0 control but the tab (which
    /// becomes a space just below), DEL, the C1 range and whole escape sequences
    /// (CSI, OSC, DCS/SOS/PM/APC, and two-byte `ESC x`) are taken out **of the
    /// line that is typed only** — the outbox keeps the text as it was said.
    static func singleLine(_ text: String) -> String {
        let clean = stripControls(text)
        if clean.count != text.count {
            Log.info("⌨️ \(text.count - clean.count) character(s) of terminal control stripped from the typed line (the outbox keeps them)")
        }
        return clean.components(separatedBy: .newlines)
            .map { line in
                line.replacingOccurrences(of: "\t", with: " ")
                    .components(separatedBy: " ")
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The text with terminal control removed — see `singleLine`. Line breaks
    /// (`\n`, `\r`) and tabs stay: `singleLine` owns what they become.
    static func stripControls(_ text: String) -> String {
        let u = Array(text.unicodeScalars)
        var out = String.UnicodeScalarView()
        var i = 0
        func skipCSI(from j: Int) -> Int {          // parameters and intermediates, then one final byte
            var k = j
            while k < u.count, (0x20...0x3F).contains(u[k].value) { k += 1 }
            return k < u.count && (0x40...0x7E).contains(u[k].value) ? k + 1 : k
        }
        func skipString(from j: Int, belEnds: Bool) -> Int {   // up to ST (ESC \), or BEL for OSC
            var k = j
            while k < u.count {
                if belEnds, u[k].value == 0x07 { return k + 1 }
                if u[k].value == 0x9C { return k + 1 }
                if u[k].value == 0x1B, k + 1 < u.count, u[k + 1] == "\\" { return k + 2 }
                k += 1
            }
            return k
        }
        while i < u.count {
            let v = u[i].value
            switch v {
            case 0x1B:
                guard i + 1 < u.count else { i += 1; continue }
                switch u[i + 1] {
                case "[": i = skipCSI(from: i + 2)
                case "]": i = skipString(from: i + 2, belEnds: true)
                case "P", "X", "^", "_": i = skipString(from: i + 2, belEnds: false)
                default: i += (0x20...0x7E).contains(u[i + 1].value) ? 2 : 1
                }
            case 0x9B: i = skipCSI(from: i + 1)
            case 0x9D: i = skipString(from: i + 1, belEnds: true)
            case 0x90, 0x98, 0x9E, 0x9F: i = skipString(from: i + 1, belEnds: false)
            case 0x09, 0x0A, 0x0D: out.append(u[i]); i += 1
            case 0x00...0x1F, 0x7F, 0x80...0x9F: i += 1
            default: out.append(u[i]); i += 1
            }
        }
        return String(out)
    }

    /// **⌃X ⌃S, Claude Code's `chat:sendNow`, as bytes** — what goes down the tty.
    static let sendNowChord = "\u{18}\u{13}"

    /// **Whether ⌃X ⌃S is due on this read of the tab** (`tail`: its last 1500 characters).
    /// Any sentence: Claude Code's own hint under it, in the last 600 (2026-11-05,
    /// `waitsToSendNow`). **A 🛑 interrupt sentence** (2026-11-22, Victor: *"să-ți injecteze
    /// repede ceea ce am spus eu, să nu stea în coadă. Uneori se întâmplă să aștept minute
    /// grele"*): also on the queue itself — the empty box saying `Press up to edit queued
    /// messages` (`queueShown`), which that day's log showed on deliveries that waited with
    /// no chord pressed. Never blind: an idle session shows neither, and gets nothing.
    static func sendsNow(tail: String, sent: String, interrupt: Bool) -> Bool {
        if waitsToSendNow(tail: String(tail.suffix(600)), sent: sent) { return true }
        return interrupt && queueShown(tail: tail)
    }

    /// Claude Code's prompt box is empty and says there are queued messages — read after
    /// the last `❯`, so it is the box now, not a line a sentence said.
    static func queueShown(tail: String) -> Bool {
        guard let box = tail.range(of: "❯", options: .backwards) else { return false }
        let after = tail[box.upperBound...].filter { !$0.isWhitespace }.lowercased()
        return after.hasPrefix("pressuptoeditqueuedmessages")
    }

    /// **Whether this sentence sits queued under Claude Code's `ctrl+x ctrl+s to
    /// send now`** — read only after its own echo, like `asksForReview`, so a
    /// sentence that *says* those words does not press the chord.
    static func waitsToSendNow(tail: String, sent: String) -> Bool {
        func squash(_ s: String) -> String {
            String(String.UnicodeScalarView(s.unicodeScalars.filter {
                !CharacterSet.whitespacesAndNewlines.contains($0) && !(0x2500...0x257F).contains($0.value)
            }))
        }
        let screen = squash(tail)
        let lastLine = sent.split(whereSeparator: { $0 == "\n" || $0 == "\r" }).last.map(String.init) ?? sent
        let echo = String(squash(lastLine).suffix(24))
        var after = Substring(screen)
        if !echo.isEmpty, let r = screen.range(of: echo, options: .backwards) { after = screen[r.upperBound...] }
        return after.range(of: "tosendnow", options: .caseInsensitive) != nil
    }

    /// **Whether the tab asks for the review Return** — read only *after* the
    /// echo of the sentence itself (2026-09-26, batch 5 — R18, TD19). The whole
    /// last 600 characters were searched, so a sentence that *says* "press
    /// Enter to send" matched its own echo and a plain reader got a third
    /// Return it never asked for. Claude Code prints the hint under its input
    /// box, below the text; so the tail is taken from the last place the
    /// sentence's own last characters appear (whitespace and box-drawing
    /// removed, so a wrapped or boxed echo still matches). When the echo is not
    /// there at all — Claude Code shows a long paste as `[Pasted text #1 …]` —
    /// the sentence's words are not on screen to be matched, and the whole tail
    /// is read as before.
    static func asksForReview(tail: String, sent: String) -> Bool {
        func squash(_ s: String) -> String {
            String(String.UnicodeScalarView(s.unicodeScalars.filter {
                !CharacterSet.whitespacesAndNewlines.contains($0) && !(0x2500...0x257F).contains($0.value)
            }))
        }
        let screen = squash(tail)
        let lastLine = sent.split(whereSeparator: { $0 == "\n" || $0 == "\r" }).last.map(String.init) ?? sent
        let echo = String(squash(lastLine).suffix(24))
        var after = Substring(screen)
        if !echo.isEmpty, let r = screen.range(of: echo, options: .backwards) { after = screen[r.upperBound...] }
        // Either half of `Removed N invisible character(s) · review and press
        // Enter to send` — the key's name in the second half is Claude Code's
        // to change, the first half is what the strip always says.
        return after.range(of: "pressEntertosend", options: .caseInsensitive) != nil
            || after.range(of: "invisiblecharacter", options: .caseInsensitive) != nil
    }

    /// AppleScript string literals understand exactly two escapes, and a
    /// dictation is arbitrary text: without this a spoken quotation mark ends
    /// the string and the rest of the sentence is parsed as code.
    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
         .replacingOccurrences(of: "\"", with: "\\\"")
        // **A raw newline is a syntax error inside an AppleScript string
        // literal**, not merely a formatting choice — the script would fail to
        // compile and the delivery would vanish with it. AppleScript spells it
        // `\n`, which `do script` then writes to the tty as the byte itself,
        // which is what the multi-line envelope needs. Added the day
        // `terminalLine` stopped being one line.
         .replacingOccurrences(of: "\r\n", with: "\\n")
         .replacingOccurrences(of: "\n", with: "\\n")
         .replacingOccurrences(of: "\r", with: "\\n")
    }

    // MARK: - Subprocesses

    /// How long any `osascript` may take before it is killed. Terminal answers in
    /// ~30–200 ms (sixteen windows, `liveTitles`); five seconds is a Terminal that
    /// is hung, and the bind path must not hang with it.
    static let osascriptTimeout: TimeInterval = 5

    /// What a subprocess did — kept whole so a failure can say *why*.
    enum RunOutcome: Equatable {
        /// Exit 0: trimmed stdout.
        case ok(String)
        /// Non-zero exit: the status and the first 200 characters of stderr.
        case failed(status: Int32, stderr: String)
        /// Killed after `timeout` seconds.
        case timedOut(TimeInterval)
        /// The executable could not be started at all.
        case couldNotRun(String)

        var output: String? {
            if case .ok(let out) = self { return out }
            return nil
        }

        /// A few words for the chip and the log: what went wrong, not how.
        var reason: String {
            switch self {
            case .ok: return "ok"
            case .failed(let status, let stderr):
                return stderr.isEmpty ? "exit \(status)" : "exit \(status): \(stderr)"
            case .timedOut(let t): return "timed out after \(Int(t)) s"
            case .couldNotRun(let why): return "could not run: \(why)"
            }
        }
    }

    /// `osascript`, bounded by `osascriptTimeout`, **and every failure logged
    /// with its reason** (2026-09-28). It used to return nil on any non-zero
    /// exit with stderr thrown away: seven bind gestures failed in a row that
    /// evening with nothing in the log but *would not name its front tab's
    /// tty*, and the same script answered fine from a shell three minutes later
    /// — the one piece of evidence that could have told the cases apart
    /// (-1743 not authorised, -1728 no such object, -600 not running, a hang)
    /// was the one this dropped.
    static func osascriptOutcome(_ script: String,
                                 timeout: TimeInterval = osascriptTimeout) -> RunOutcome {
        let started = Date()
        let outcome = runOutcome("/usr/bin/osascript", ["-e", script], timeout: timeout)
        let ms = Int(Date().timeIntervalSince(started) * 1000)
        switch outcome {
        case .ok: break
        case .timedOut:
            Log.error("osascript timed out after \(ms) ms — killed (Terminal hung?): \(firstLine(of: script))"
                      + (bundleReplacedNote().map { " — \($0)" } ?? ""))
        default:
            Log.error("osascript failed after \(ms) ms — \(outcome.reason) — script: \(firstLine(of: script))"
                      + (bundleReplacedNote().map { " — \($0)" } ?? ""))
            // Not authorised to script Terminal: the Automation switch is off.
            if outcome.reason.contains("-1743") { Permissions.automationRefused() }
        }
        return outcome
    }

    /// **The bundle on disk was replaced under this process** (2026-09-28): its
    /// executable is newer than the process. That was the whole 19:55 incident —
    /// `relay-restart.sh --build` swapped the bundle at 19:54:13 under a process
    /// launched at 18:39, and macOS then refused it AppleEvents to Terminal *and*
    /// the microphone until the relaunch at 20:01:04. A failure in that state says
    /// so, since no fix inside the app can help it. Nil when not the case.
    static func bundleReplacedNote() -> String? {
        guard let started = processStartDate(),
              let exe = Bundle.main.executableURL,
              let modified = (try? FileManager.default.attributesOfItem(atPath: exe.path))?[.modificationDate] as? Date,
              modified > started.addingTimeInterval(1) else { return nil }
        return "the bundle on disk was replaced under this process — restart pending"
    }

    /// When this process started, from the kernel (`kp_proc.p_starttime`).
    static func processStartDate(pid: pid_t = getpid()) -> Date? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
        let tv = info.kp_proc.p_starttime
        guard tv.tv_sec > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(tv.tv_sec) + TimeInterval(tv.tv_usec) / 1_000_000)
    }

    private static func osascript(_ script: String) -> String? {
        osascriptOutcome(script).output
    }

    /// Which script failed, in a log line: its first line that says something
    /// beyond `tell application`.
    private static func firstLine(of script: String) -> String {
        let lines = script.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let telling = lines.first { !$0.hasPrefix("tell application") } ?? lines.first ?? ""
        return String(telling.prefix(80))
    }

    /// Trimmed stdout, or nil on a non-zero exit — so every caller can treat
    /// "it failed" and "it said nothing" as the same thing, which for all of
    /// them it is.
    private static func run(_ path: String, _ args: [String],
                            environment: [String: String]? = nil) -> String? {
        runOutcome(path, args, environment: environment).output
    }

    /// The subprocess, with stdout and stderr read concurrently (a full stderr
    /// pipe must never block the child) and, when `timeout` is given, a kill
    /// once it passes: SIGTERM, then SIGKILL 0.5 s later if it is still there.
    static func runOutcome(_ path: String, _ args: [String],
                           environment: [String: String]? = nil,
                           timeout: TimeInterval? = nil) -> RunOutcome {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        if let environment = environment { process.environment = environment }
        let outPipe = Pipe(), errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        do { try process.run() } catch {
            Log.error("\(path) would not run: \(error)")
            return .couldNotRun("\(error)")
        }

        var outData = Data(), errData = Data()
        let reads = DispatchGroup()
        let queue = DispatchQueue.global(qos: .userInitiated)
        queue.async(group: reads) { outData = outPipe.fileHandleForReading.readDataToEndOfFile() }
        queue.async(group: reads) { errData = errPipe.fileHandleForReading.readDataToEndOfFile() }

        var timedOut = false
        if let timeout = timeout {
            if exited.wait(timeout: .now() + timeout) == .timedOut {
                timedOut = true
                process.terminate()
                if exited.wait(timeout: .now() + 0.5) == .timedOut {
                    kill(process.processIdentifier, SIGKILL)
                    exited.wait()
                }
            }
        } else {
            exited.wait()
        }
        // The pipes reach EOF once the child is gone; the bound is only a guard
        // against a grandchild that inherited them and outlives it.
        // Unread (never raced) when the drain did not finish.
        let drained = reads.wait(timeout: .now() + 1) == .success
        let stdout = drained ? outData : Data()
        let stderr = drained ? errData : Data()

        if timedOut { return .timedOut(timeout ?? 0) }
        guard process.terminationStatus == 0 else {
            let err = (String(data: stderr, encoding: .utf8) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\n", with: " ")
            return .failed(status: process.terminationStatus, stderr: String(err.prefix(200)))
        }
        return .ok((String(data: stdout, encoding: .utf8) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
