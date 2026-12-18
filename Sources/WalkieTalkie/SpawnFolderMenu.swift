import AppKit

/// **The one thing a spawn could never say: *which* folder.**
///
/// ⌘ + the wheel (and the two chords that mean the same thing) opens a session
/// that does not exist yet, and it has always opened it in `~/workspace` — see
/// `AppDelegate.spawnDirectory` for why that was fixed rather than inferred. The
/// cost of a fixed answer is that the first sentence of every new session is
/// spent saying which repo it is about, out loud, to an agent that then has to
/// `cd` into it. Victor's ask, 2026-09-04: *"vreau să-mi arăt un modal în care
/// să pot să aleg în ce folder pornesc dictarea"*.
///
/// So: the instant a spawn dictation opens, a small menu appears **below and to
/// the left of where the mouse was when he started talking**, naming the five
/// folders he actually starts sessions in. A click picks one and is remembered
/// for that dictation; **no click means `~/workspace`**, exactly as before. It
/// stays solid for three and a half seconds and then fades out over one, because
/// a dictation is already running behind it and a menu that waits to be
/// dismissed is a menu in the way of the sentence being spoken — **unless the
/// hand is on it**: the pointer arriving suspends the clock, mid-fade included,
/// and leaving lets the fade run (2026-09-04).
///
/// **It is a menu, not a tooltip, so it draws a surface.** *Nothing beside the
/// pointer draws a window* is about the chip and the flashes — things that are
/// read and never touched. This one has to be **aimed at**: rows need edges to
/// tell them apart, and a target needs a ground to sit on. It is also the one
/// thing this app puts near the cursor that does not follow it — it stays where
/// the sentence started, so the hand can travel to it.
///
/// **It is not an `NSMenu`.** `popUp` runs a nested tracking run loop, which
/// would freeze the pulsing 🔴 and the chip's own cursor-following for as long as
/// it is up, and it offers neither a timed dismissal nor a fade.
///
/// # Two halves, and a line between them (2026-09-08)
///
/// The list was six names hardcoded here — the projects Victor happened to be
/// working on the afternoon it was written. He asked for the other half:
/// *"determin care sunt proiectele în care am lucrat … să le adaugi sub o linie
/// separatoare … pe lângă cele fixate de sus"*. So:
///
/// ```
///   Start Claude in…
///   petclinic                    ★     ← pinned, alphabetical
///   walkie-talkie                ★
///   ─────────────────────────────
///   petclinic-pr                 ☆     ← measured, alphabetical
///   victor-skills-private        ☆
/// ```
///
/// Above the line is `PinnedProjects`, which is his own decision and survives
/// everything. Below it was `RecentProjects` (until 2026-10-15) — the five repos he has burned the
/// most tokens in over the last fortnight, read off Claude Code's own
/// transcripts by `helpers/recent_projects.py`. **The star moves a row between
/// the two**, and clicking one does *not* close the menu: it is a change to what
/// the menu is, not an answer to what it asks.
///
/// **Chosen by rank, shown alphabetically**, both on his instruction — *"în
/// ordine descrescătoare după… nu, alfabetic"*. The measurement decides which
/// five; the eye gets a list it can find a name in. A leaderboard that reorders
/// itself between two openings puts the row he reached for last time somewhere
/// else.
///
/// **Unpinning is not a delete.** A row taken off the pinned half falls into the
/// recent half if it qualifies, and disappears if it does not — *"acel proiect
/// să apară în lista de proiecte recente, doar dacă am deschis recent în acel
/// folder vreo muncă"*. That was `RecentProjects.offered` with the pin removed,
/// and it needs no code of its own here: the qualification is already what the
/// bottom half means.
///
/// # Active Terminals, first (2026-09-23)
///
/// ```
///   Active Terminals              ›  ┌──────────────────────────────┐
///   ─────────────────────────────    │ ✓ human-review — Pe CodeCity │
///   Start Claude in…                 │   human-review · ttys013     │
///   petclinic                    ★   │   petclinic                  │
/// ```
///
/// The first row is not a folder: hovering it opens a submenu of the terminals
/// where a Claude Code session is running right now (`ActiveTerminals`), and a
/// click there sends this sentence to that session instead of opening a new one
/// — *"a submenu opens that lets me bind this prompt to that terminal"*. It
/// replaces the morning's third half (*Or send to an open terminal*, five
/// recently bound terminals under the folders): the same idea, moved to where
/// Victor asked for it, filled from the machine rather than from the bind log,
/// and no longer growing the menu under his hand when it arrives.
///
/// # Sessions under their folders (2026-10-07)
///
/// ```
///   Active Terminals              ›     ← only what no folder row claims
///   ─────────────────────────────
///   Start Claude in…                    ┌────────────────────────────┐
///   ✨ petclinic               ›  ★     │ ✓ [T] ⏳ Spring Security    │
///   ✨ walkie-talkie              ★     │   [T] owners grid paging   │
/// ```
///
/// Victor: *"to have the active session grouped under [the projects] … only
/// if you've never sent Kamikaze to that session yet … Clicking the parent,
/// not just hovering, but clicking should start a new one, even if it has
/// children"*, and *"an emoji with the three yellow stars just in front of [each]
/// project to suggest that if I click there, a new session would open … [the
/// children] should have in front of them an icon of the terminal"*. So a
/// folder row with live sessions in it grows a chevron and a submenu on hover —
/// **its click still opens a new session**, unlike an `NSMenu` parent — and
/// the sessions it claims leave *Active Terminals*. A session told `kamikaze`
/// is offered with a ☠️ (hidden until 2026-11-19); one working right now wears a ⏳ — both, if both.
///
/// # …on lines of their own, not in a submenu (2026-10-09)
///
/// ```
///   ✨ petclinic                     ★
///    ✓ [T] ⏳ Spring Security            ← indented, the ✓ in the indent
///      [T] owners grid paging
///   ✨ walkie-talkie                 ★
/// ```
///
/// Victor: *"there are submenus right now which take time and look awkward when
/// they paint … display the terminal which is already working in that project
/// below the entry for that project having the yellow stars on a line below them
/// and a bit indented to the right. So there are no more sub menus … leave
/// Active Terminals … this extra space in front allows you also space to put the
/// checkbox if it's already connected."* The folder rows' submenus are gone;
/// *Active Terminals* keeps its own. The sessions found at the last opening are
/// drawn at once (`lastSessions`) and the menu is relaid out only if the fresh
/// look finds them changed — rows appearing under the hand is the price, paid
/// once, on the opening after a session starts or ends.
///
/// # *Active terminals* is gone; *✨ Workspace* takes the rest (2026-11-20)
///
/// ```
///   ✨ walkie-talkie                 ★
///    ✓ [T] ⏳ owners grid paging   🤲     ← 🤲 brings that terminal to the front
///   ✨ Workspace                     ›
///      [T] victor-net              🤲     ← a session no pinned row claims
///      [T] workspace — invoice run 🤲
/// ```
///
/// Victor: *"vreau să se distrugă aia cu Active Terminals sub meniu. N-are sens.
/// Totul ar trebui să fie sub workspace … Tot ce mai rămâne pui în workspace"*,
/// and on every session line, where a folder row has its star, *"un simbol … ca
/// un pătrat cu colțuri rotunjite, care să mi-l aducă în față dacă apăs pe el"*.
/// The line's own click still binds (`redirectSpawn`, not raised); the 🤲 raises
/// the terminal where it is and binds nothing, and the menu stays up.
///
/// # Workspace, instead of the recent half (2026-10-15)
///
/// ```
///   ✨ walkie-talkie                 ★
///   ─────────────────────────────       ┌──────────────────────────┐
///   Workspace                     ›     │ Last day                 │
///                                       │ ✨ kafka-playground    ☆ │
///                                       │ Last week                │
///                                       │ ✨ agentic.how         ☆ │
/// ```
///
/// Victor: *"I never used the last section of projects under the last line …
/// instead, put a menu called Workspace, in which then you present all the
/// projects … except those already present in the list … group them in
/// sections … the last day, then … the last week, and the last month … inside
/// each section … ascending by name … And again with a star to get them onto the
/// main list"*. The five transcript-ranked recents are gone; the last row opens
/// `WorkspaceFolders`' sections. A click there opens a session in that folder;
/// its star pins it, which moves it onto the menu and leaves the submenu open.
enum SpawnFolderMenu {

    /// One row: the folder it opens, where that is, and which side of the line
    /// it is on.
    struct Choice: Equatable {
        let name: String
        let path: String
        var pinned: Bool = false
        /// **Set on the *Active Terminals* rows only** — a session already
        /// running, not a folder to open one in. A click on such a row binds
        /// that tty and the sentence goes there, not to a spawn; `path` is empty.
        var tty: String? = nil
        /// The terminal the relay is bound to now — ticked in the submenu.
        var bound: Bool = false
        /// The session is working right now — a ⏳ in front of its name.
        var busy: Bool = false
        /// The session was told `kamikaze` — a ☠️, beside the ⏳ if busy (2026-11-28).
        var kamikazed: Bool = false
        /// **Set on the *Recently closed* rows only** (2026-12-05) — a session
        /// whose window is gone, to be resumed (`claude --resume`) and given the
        /// sentence; `path` is its folder.
        var closed: RecentlyClosed.Session? = nil
        /// **A session line's `3m`** (2026-12-18) — idle since, left of the terminal
        /// icon; nil while busy (the rocking ball is drawn there) or unknown.
        var idleSince: Date? = nil
        /// **…and its context, `142k`**, right-aligned against the 🤲, orange past
        /// 200k, red past 500k (`ActiveTerminals.heat`).
        var contextTokens: Int? = nil
    }

    /// **The folder rows, in the order they are drawn**: the pinned ones,
    /// alphabetically. Everything else is under *Workspace ›* (`workspaceSections`).
    ///
    /// A folder that no longer exists is dropped rather than offered: the
    /// launcher falls back to `$HOME` on a failed `cd`, which is the one
    /// destination nobody meant.
    static func rows() -> [Choice] {
        PinnedProjects.paths()
            .map { Choice(name: ($0 as NSString).lastPathComponent, path: $0, pinned: true) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// *Workspace ›*'s sections from the last scan, the pinned left out; nil
    /// while no scan has landed yet.
    static func workspaceSections() -> [(title: String, rows: [Choice])]? {
        guard let found = WorkspaceFolders.last else { return nil }
        return WorkspaceFolders.sections(found, excluding: Set(PinnedProjects.paths())).map { group in
            (group.section.title, group.folders.map { Choice(name: $0.name, path: $0.path) })
        }
    }

    /// **Three and a half seconds solid, then a second of fade — unless the
    /// hand is on it.** Victor's numbers for the clock, and Victor's exception
    /// for the hover (2026-09-04): *"the modal to pick the folder should not
    /// fade out while I hover it"*. The fade exists to say the menu was
    /// optional; a pointer resting on a row is the answer being made, and a
    /// target that dims as the hand arrives punishes the one gesture it exists
    /// for. So the mouse arriving stops the clock — mid-fade included, a click
    /// lands during the fade so the menu is still answering — and leaving it
    /// lets the fade run from wherever the clock had got to.
    ///
    /// **A click still lands during the fade**, so the window to answer is four
    /// and a half seconds. Nothing turns hit-testing off; the panel is ordered
    /// out only once the animation has run to the end.
    static let solidSeconds: TimeInterval = 3.5
    static let fadeSeconds: TimeInterval = 1

    // MARK: - Geometry

    /// The chip's face, for the chip's reason — this is the same hand talking,
    /// an inch from the same pointer.
    static let rowFont = NSFont.systemFont(ofSize: 17)
    static let headerFont = NSFont.systemFont(ofSize: 12)
    static let rowHeight: CGFloat = 28
    static let headerHeight: CGFloat = 20
    static let pad: CGFloat = 8
    /// The inset of a row's text inside its own highlight.
    static let rowInset: CGFloat = 10
    /// The star's box, at the trailing edge of every row.
    ///
    /// **On the right, which is where a favourite toggle lives** — mail, IDE
    /// bookmarks, everything that has ever had one. It is also what keeps the
    /// folder names in one flush-left column: the names are what he is aiming
    /// at, and a glyph in front of them would push each one in by the width of
    /// something he is not reading.
    static let starSize: CGFloat = 16
    /// The gap between the longest name and the star column, so a row that fills
    /// its width does not run into the glyph.
    static let starGap: CGFloat = 12
    /// The line itself: a hairline, inset to the rows' own edges so it reads as
    /// dividing the list rather than crossing the panel.
    private static let separatorHeight: CGFloat = 9
    /// *Workspace ›*'s section titles: centred between two 2 pt lines, in a
    /// band taller than a row so the sections stand apart at a glance.
    private static let sectionFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
    private static let sectionHeight: CGFloat = 30
    private static let sectionLineWeight: CGFloat = 2
    private static let sectionLineGap: CGFloat = 8
    /// The shortest a line beside the title may get, so a narrow column still
    /// draws both.
    private static let sectionLineMin: CGFloat = 24
    private static let radius: CGFloat = 10
    /// How far off the pointer the corner sits — `RelayWindow.anchorGap`'s width,
    /// mirrored, since this hangs off the other side of the cursor.
    static let gap: CGFloat = 10
    /// The strip at the top and bottom of a menu taller than the screen, where
    /// the ▲ / ▼ sit (`ScrollArrow`).
    static let arrowHeight: CGFloat = 18

    /// The last row, which opens `WorkspaceFolders`' sections.
    /// **✨ like the folders above it** (2026-11-03): since that day it is the
    /// last of them, and a click opens a session in `~/workspace` itself; the
    /// hover still opens the list of every other folder.
    static let workspaceLabel = sparkle + "Workspace"
    static let workspaceEmptyLabel = sparkle + "Workspace — none"
    /// The last row, under *✨ Workspace* and its sessions (2026-12-05 — the first
    /// row for its first hour; Victor: *"pune intrarea ta ultima, pune-i în față un
    /// cap de mort, în loc de ceas"*): the sessions closed in the last day, in a submenu.
    static let closedLabel = "💀 Recently closed"
    static let closedEmptyLabel = "💀 Recently closed — none"

    /// It says what the rows are for. Every one of them is a bare folder name,
    /// which is unmistakable once you know what the menu is and says nothing at
    /// all the first three times it appears.
    private static let header = "Start Claude in…"

    /// A terminal title is the agent's own sentence and runs as long as it
    /// likes; past this the row truncates rather than widening the menu across
    /// the screen.
    private static let maxNameWidth: CGFloat = 460
    /// The tick column in front of every submenu row, drawn or not, so the
    /// names stay in one flush-left column — `NSMenu`'s own state column.
    static let checkGutter: CGFloat = 18
    /// How long a hand crossing another row on its way down-right into the
    /// submenu has before the submenu is taken away — the diagonal every
    /// cascading menu has to forgive.
    private static let submenuGrace: TimeInterval = 0.3
    /// Terminal's own icon in front of a session row — *an existing running
    /// session* — and the gap after it.
    static let iconSize: CGFloat = 18
    /// A session line's `3m` and `142k` (2026-12-18): small, digits of one width.
    static let statsFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    /// The gap between the name and the `142k` that follows it.
    static let statsGap: CGFloat = 10
    static func contextWidth(_ tokens: Int?) -> CGFloat {
        guard let tokens else { return 0 }
        return ceil((ActiveTerminals.tokens(tokens) as NSString).size(withAttributes: [.font: statsFont]).width) + statsGap
    }
    /// The idle column left of the terminal icon — as wide as its widest label
    /// (`now`, `59m`, `23h`, in the semibold of a fresh one), the `3m` right-aligned
    /// in it, the rocking ball centred — then a gap.
    static let idleColumn: CGFloat = ["now", "59m", "23h"]
        .map { ceil(($0 as NSString).size(withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)]).width) }
        .max() ?? 24
    static let idleGap: CGFloat = 5
    static let iconGap: CGFloat = 6
    /// In front of every folder name: *a click here opens a new session*.
    static let sparkle = "✨ "
    /// A project's own mark in the ✨'s slot (`ProjectIcons`).
    static let markSize: CGFloat = 20
    /// A session's line under its folder: a smaller face and row, so it reads
    /// as belonging to the folder above rather than as a folder of its own.
    private static let sessionFont = NSFont.systemFont(ofSize: 15)
    private static let sessionHeight: CGFloat = 24
    /// How far a session line is pushed in under its folder — the room the ✓
    /// sits in (2026-10-09, *"this extra space in front allows you also space
    /// to put the checkbox"*).
    /// **0 since 2026-12-18** (8 until then; Victor: *"mai redu spațiul din stânga
    /// rândurilor"*) — the idle column in front of the terminal icon indents the line.
    static let sessionIndent: CGFloat = 0
    /// The ✓ column of a session line — just the tick's width (`checkGutter`, 18,
    /// is the submenus' `NSMenu` state column) (2026-12-18).
    static let sessionGutter: CGFloat = 12

    // MARK: - State

    private static var panel: NSPanel?
    private static var timer: Timer?
    /// The rows as they are currently drawn. Computed once when the menu opens
    /// and again on every star, so a toggle relays out against what it just
    /// changed rather than re-reading the disk mid-gesture.
    private static var rendered: [Choice] = []
    /// *Workspace ›*'s rows as they stand, nil until a scan has landed.
    private static var workspace: [(title: String, rows: [Choice])]?
    /// The last row, kept so a scan landing can restyle it and the submenu
    /// knows where to hang.
    private static weak var workspaceRow: ActiveRow?
    /// *💀 Recently closed ›* (2026-12-05) and what it offers — nil until the
    /// scan (`fillClosed`) has answered; the last answer is shown meanwhile.
    private static weak var closedRow: ActiveRow?
    private static var closed: [RecentlyClosed.Session]?
    private static var lastClosed: [RecentlyClosed.Session]?
    /// Every live session found, before `regroup` shares them out between the
    /// folder rows and *✨ Workspace* (`children`). Finding them is an
    /// `osascript` and a `ps` (`TerminalBinding.activeAgentSessions`), so it
    /// runs **after** the menu is up (`fillActive`).
    private static var allSessions: [ActiveTerminals.Session]?
    /// The sessions the last opening found — drawn straight away by the next
    /// one, so the lines under the folders are there from the first frame.
    private static var lastSessions: [ActiveTerminals.Session]?
    /// **The rows wait under a ghost until the sessions are found** (2026-11-20,
    /// Victor: *"pot să tolerez jumătate de secundă de așteptare ca să-mi apară
    /// lista să nu se mai modifice după aceea … un fel de loading ghost text, cum
    /// face Facebook-ul"*). Supersedes *drawn from the first frame with the last
    /// opening's sessions*: lines appearing under the hand were the price of that.
    /// The panel opens at once, sized by `lastSessions`, its rows hidden behind
    /// grey bars (`GhostView`); `fillActive` (~0.5 s, measured) puts up the
    /// real list once, and the clock starts then — it is his reading time.
    private static var ghosting = false
    /// A look that never answers does not hold the menu for ever: past this the
    /// last opening's sessions are shown and the fresh look relays out if it
    /// differs, as before. **6 s, not 1.5** (2026-11-20, Victor: *"the loading
    /// icons … should last until the list is fully complete, so there is no
    /// change in the list after it's displayed"*): with 12+ sessions the look
    /// took 1.5–2.9 s and every opening from 11:33 on hit the cap, showed the
    /// old list, then moved it. The cap is for a look that hangs, not a slow one.
    static let ghostCap: TimeInterval = 6
    private static var ghostCapWork: DispatchWorkItem?
    private static var ghostSince = Date()
    /// The sessions drawn under a folder row, by the row's path.
    private static var children: [String: [Choice]] = [:]
    /// The folder rows as drawn, by path, so the sessions landing can give
    /// each its chevron in place.
    private static var folderRows: [String: FolderRow] = [:]
    /// The row the open submenu hangs off — *Active Terminals* or a folder.
    private static weak var submenuOwner: NSView?
    /// The terminal bound when the menu opened, for the tick.
    private static var boundTTY: String?
    private static var subpanel: NSPanel?
    /// A pending close of the submenu — see `submenuGrace`.
    private static var submenuClose: DispatchWorkItem?
    /// The hand on the submenu, which suspends the fade exactly as the hand on
    /// the menu does; `hovered` is either.
    private static var hoveredMain = false
    private static var hoveredSub = false
    /// Where the panel's **top-left** corner is, kept so a rebuild can put it
    /// back there. A menu that grows or shrinks under the hand must not move the
    /// rows the hand is already over, and it hangs *below* the pointer — so the
    /// top edge is the one that has to stay still.
    private static var anchor: NSPoint = .zero
    /// The visible frame of the screen the menu opened on — what its height is
    /// capped to, and what a rebuild is clamped into.
    private static var visible: NSRect = .zero
    /// The menu's rows when they are taller than the screen, nil when they fit.
    private static weak var scroller: NSScrollView?
    private static var chosen: ((Choice) -> Void)?
    /// The hand on the menu, which suspends the fade — see `solidSeconds`.
    private static var hovered = false
    /// Whether the solid period has run out; the fade an exit triggers only
    /// makes sense once it has.
    private static var solidOver = false
    /// A fade is running (its completion has not fired and no un-fade has
    /// reversed it). **Not `alphaValue < 1`**: the window's alpha is still 1
    /// for the first frame of the animation, and the hand crossing from the
    /// menu into its submenu exits one and enters the other inside that frame —
    /// the un-fade read 1, did nothing, and the fade hid the menu under the hand
    /// (Victor, 2026-10-07).
    private static var fading = false
    /// **Where the pointer is, read every 0.1 s once the solid period is over**
    /// — the authority on fading, with the tracking areas only a faster hint.
    /// Entered/exited events go missing: a panel that appears or is rebuilt
    /// under the pointer gets no `mouseEntered`, and a submenu ordered out under
    /// the hand sends no `mouseExited`. The pointer's position cannot be missed.
    private static var watch: Timer?
    private static var handHold: Timer?
    private static var handShown = false
    /// Bumped on every state change, so a fade's completion can tell it has
    /// been superseded by an un-fade and must not hide the panel.
    private static var generation = 0

    // MARK: - Showing

    /// Put it up at `point` (Cocoa screen coordinates — `NSEvent.mouseLocation`),
    /// and call `pick` if he takes one. Nothing is called if he does not: the
    /// caller's default stands, which is the whole shape of this gesture.
    ///
    /// `bound` is the tty the relay is pointed at now, for the tick in the
    /// *Active Terminals* submenu.
    static func show(at point: CGPoint, bound: String? = nil, pick: @escaping (Choice) -> Void) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { show(at: point, bound: bound, pick: pick) }
            return
        }
        hide()
        rendered = rows()
        workspace = workspaceSections()
        boundTTY = bound
        allSessions = lastSessions
        closed = lastClosed
        regroup()
        chosen = pick

        visible = screenFrame(at: point)
        let list = build(size: measure())
        ghost(list)
        let root = frame(list, maxHeight: visible.height)
        let size = root.frame.size

        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        // **Above the chip, above a full-screen window, and above the capture
        // effect** — the dictation this menu belongs to is routinely started
        // over a full-screen window, and it is *always* started on top of the
        // marker that blooms out of the pointer.
        //
        // `.popUpMenu` (101) cleared the chip (`.statusBar`, 25) but lost to the
        // effect panels, which sit at `CGWindowLevelForKey(.maximumWindow)` —
        // and the effect is created *after* the menu (the menu opens at the
        // press, the context shot fires at the release), so ordering could not
        // save it either: the tap ripple played over the top of the menu.
        // Victor, 2026-09-06. One above the maximum is the only level that wins
        // by construction rather than by luck, and `kCGMaximumWindowLevel` is
        // `INT32_MAX - 16`, so there is room above it.
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.maximumWindow)) + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        // **In a Teams/Zoom share, never in the shutter's own frames** (2026-11-20,
        // Victor: *"make sure that your … dialog that you display when I start you in
        // a new terminal is captured by Zoom screen or Teams screen capture, because
        // it's too mysterious otherwise"*). `.readOnly`, like the reply pop-up; the
        // relay photographs the screen during the very dictation this menu opens (the
        // automatic frame, every back-button shot, the film), and `ReplyPanel.outOfShot`
        // drops it to `.none` for each of those pictures (`joinsTheShare`).
        _ = joinsTheShare
        p.sharingType = ReplyPanel.inShot ? .none : .readOnly
        p.contentView = root
        let where_ = origin(for: size, at: point)
        p.setFrameOrigin(where_)
        // The top-left corner, which is what a rebuild puts back — see `relayout`.
        anchor = NSPoint(x: where_.x, y: where_.y + size.height)
        p.alphaValue = 1
        p.orderFrontRegardless()
        panel = p
        hovered = false
        hoveredMain = false
        hoveredSub = false
        generation += 1
        // No clock yet: it starts when the real rows are up (`reveal`).
        ghosting = true
        ghostSince = Date()
        let cap = DispatchWorkItem { reveal(p, why: "no answer in \(ghostCap) s — the last opening's sessions") }
        ghostCapWork = cap
        DispatchQueue.main.asyncAfter(deadline: .now() + ghostCap, execute: cap)
        startHand()
        fillActive(for: p)
        fillClosed(for: p)
        // **A fresh scan on the way past, if the last is stale** — never waited
        // on: the submenu shows the last one, and is redrawn if it is open when
        // the new one lands.
        WorkspaceFolders.refreshIfStale { _ in
            guard panel === p else { return }
            workspace = workspaceSections()
            workspaceRow?.update(items: workspace.map { $0.flatMap(\.rows) })
            if subpanel != nil, let owner = submenuOwner, owner === workspaceRow { openSubmenu(for: owner) }
        }
    }

    /// **Share the live sessions out**: each under the folder row it works in,
    /// the rest under *Active Terminals* (`ActiveTerminals.grouped`). Run when
    /// they land and again when a star moves the rows.
    private static func regroup() {
        guard let all = allSessions else { children = [:]; return }
        // **`~/workspace` claims every session no pinned row does** (2026-11-20,
        // Victor: *"tot ce mai rămâne pui în workspace"*) — the lines under
        // *✨ Workspace*, named by their folder (`items`) since they are not all
        // in one; *Active terminals* is gone.
        let split = ActiveTerminals.grouped(all, under: rendered.map(\.path), rest: workspacePath)
        children = split.byFolder.reduce(into: [:]) { out, group in
            out[group.key] = group.key == workspacePath
                ? ActiveTerminals.items(group.value, boundTTY: boundTTY).map(choice)
                : ActiveTerminals.folderItems(group.value, folder: group.key, boundTTY: boundTTY).map(choice)
        }
    }

    private static func choice(_ item: ActiveTerminals.Item) -> Choice {
        Choice(name: item.name, path: "", tty: item.tty, bound: item.bound, busy: item.busy,
               kamikazed: item.kamikazed, idleSince: item.idleSince, contextTokens: item.contextTokens)
    }

    /// Look for the running sessions off the main thread and hand them to
    /// **this** menu when the answer comes back — a menu picked from, faded or
    /// replaced in the meantime is left alone. The clock is not restarted: the
    /// answer arriving is not him engaging with the menu. Nothing is relaid
    /// out either: the row changes its own text, and an open submenu is
    /// rebuilt where it hangs.
    private static func fillActive(for p: NSPanel) {
        DispatchQueue.global(qos: .userInitiated).async {
            let found = TerminalBinding.activeAgentSessions()
            DispatchQueue.main.async {
                lastSessions = found
                guard panel === p else { return }
                let drawn = children
                allSessions = found
                regroup()
                if ghosting {
                    reveal(p, why: "\(found.count) session(s) found")
                } else {
                    showSessions(relayout: children != drawn)
                }
            }
        }
    }

    /// **The sessions closed in the last day, looked for off the main thread**
    /// (`RecentlyClosed.scan`, tens of ms) and handed to **this** menu: the row
    /// restyles itself in place (its width was measured for both labels), and an
    /// open submenu is rebuilt where it hangs.
    private static func fillClosed(for p: NSPanel) {
        DispatchQueue.global(qos: .userInitiated).async {
            let started = Date()
            let found = RecentlyClosed.scan()
            DispatchQueue.main.async {
                lastClosed = found
                Log.info("💀 \(found.count) session(s) closed in the last day — found in \(Int(Date().timeIntervalSince(started) * 1000)) ms")
                guard panel === p else { return }
                closed = found
                closedRow?.update(items: closedChoices)
                if subpanel != nil, let owner = submenuOwner, owner === closedRow { openSubmenu(for: owner) }
            }
        }
    }

    private static var closedChoices: [Choice]? {
        closed.map { $0.map { Choice(name: $0.name, path: $0.directory, closed: $0) } }
    }

    /// **The ghost goes and the real rows come up**, laid out around the same
    /// top-left corner, and the clock starts.
    private static func reveal(_ p: NSPanel, why: String) {
        guard panel === p, ghosting else { return }
        ghosting = false
        ghostCapWork?.cancel()
        ghostCapWork = nil
        Log.info("✨ the folder menu's rows are up after \(Int(Date().timeIntervalSince(ghostSince) * 1000)) ms — \(why)")
        relayout(restartClock: true)
    }

    /// **Hide every row and lay a grey bar where its words will be** — the
    /// header and the line stay, so the menu says what it is from the first
    /// frame. Hidden views take no clicks and no hover, so nothing can be
    /// picked from a list that may still change.
    private static func ghost(_ root: NSView) {
        var bars: [GhostView.Bar] = []
        var n = 0
        for view in root.subviews {
            let f = view.frame
            let session = (view as? FolderRow)?.indent ?? 0 > 0
            guard view is FolderRow || view is ActiveRow else { continue }
            view.isHidden = true
            // Varied lengths, the same every time: a column of equal bars reads
            // as a table, not as names about to appear.
            let fractions: [CGFloat] = [0.62, 0.45, 0.74, 0.53, 0.68, 0.41, 0.58, 0.49]
            let fraction = fractions[n % fractions.count]
            n += 1
            let height: CGFloat = session ? 9 : 11
            var x = f.minX + rowInset + (session ? sessionIndent + sessionGutter + idleColumn + idleGap : 0)
            if view is FolderRow || view === workspaceRow {
                // The mark's (or Terminal's icon's) place, as a rounded square.
                let side: CGFloat = session ? iconSize - 4 : markSize - 4
                bars.append(.init(rect: NSRect(x: x, y: f.midY - side / 2, width: side, height: side), radius: 4))
                x += side + iconGap + 2
            }
            let room = f.maxX - rowInset - starSize - starGap - x
            bars.append(.init(rect: NSRect(x: x, y: f.midY - height / 2, width: max(40, room * fraction), height: height),
                              radius: height / 2))
        }
        root.addSubview(GhostView(frame: root.bounds, bars: bars))
    }

    /// The sessions as they now stand: the lines under the folders laid out
    /// again when they changed (the top-left corner kept, the clock not
    /// restarted).
    private static func showSessions(relayout changed: Bool) {
        if changed { relayout(restartClock: false) }
    }

    /// **The pointer arriving on the menu — or on its submenu — stops the fade;
    /// leaving both restarts it.** Called from the content views' tracking
    /// areas. Arriving mid-fade is not too late — clicks land during the fade,
    /// so the menu is still answering, and a target that dims under the hand is
    /// one being taken away as it is aimed at.
    static func setHovered(_ on: Bool, submenu: Bool = false) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { setHovered(on, submenu: submenu) }
            return
        }
        if submenu { hoveredSub = on } else { hoveredMain = on }
        // The hand reaching the submenu is the hand arriving where it was going.
        if submenu && on { submenuClose?.cancel(); submenuClose = nil }
        let was = hovered
        hovered = hoveredMain || hoveredSub
        guard hovered != was else { return }
        if hovered {
            if fading { unfade() }
        } else if solidOver {
            // The pointer decides, not the exit: leaving the menu for the
            // submenu is an exit too, and it lands on the menu.
            followPointer()
        }
    }

    /// **The solid period, from now.** `.common`, or it stops running the
    /// moment anything on the main thread enters a tracking loop.
    private static func startClock() {
        timer?.invalidate()
        watch?.invalidate()
        watch = nil
        solidOver = false
        fading = false
        let t = Timer.scheduledTimer(withTimeInterval: solidSeconds, repeats: false) { _ in
            solidOver = true
            // Hovered, the clock has run out and nothing happens: the hand
            // leaving is what lets the fade start — seen by `watch`.
            let w = Timer(timeInterval: 0.1, repeats: true) { _ in followPointer() }
            RunLoop.main.add(w, forMode: .common)
            watch = w
            followPointer()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// The pointer on the menu or its submenu, by position.
    private static func pointerOnMenu() -> Bool {
        let m = NSEvent.mouseLocation
        return [panel, subpanel].contains { $0.map { NSMouseInRect(m, $0.frame, false) } ?? false }
    }

    /// Past the solid period: on the menu → solid, off it → fading.
    private static func followPointer() {
        guard panel != nil, solidOver else { return }
        // Position only: a flag a missed `mouseExited` left on would keep
        // the menu up for good.
        let on = pointerOnMenu()
        if on && fading { unfade() } else if !on && !fading { fade() }
    }

    /// Reverse a fade in flight — invalidating its completion first.
    private static func unfade() {
        guard let p = panel else { return }
        generation += 1
        fading = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            p.animator().alphaValue = 1
            subpanel?.animator().alphaValue = 1
        }
    }

    /// **The hand, kept on the pointer for as long as it is on the menu**
    /// (2026-11-04). The frontmost app's key window takes every `mouseMoved`
    /// wherever the pointer is, so a terminal under the menu sets its I-beam on
    /// each move and `HoverRoot` setting the hand on the same move only races it:
    /// 29 of 534 reads of the system cursor were the I-beam. Position, not
    /// tracking areas, because a rebuild swaps the root under a still pointer and
    /// no `mouseEntered` follows.
    private static func startHand() {
        handHold?.invalidate()
        let t = Timer(timeInterval: 1.0 / 120, repeats: true) { _ in
            let on = pointerOnMenu()
            if on { NSCursor.pointingHand.set() } else if handShown { NSCursor.arrow.set() }
            handShown = on
        }
        RunLoop.main.add(t, forMode: .common)
        handHold = t
    }

    private static func stopHand() {
        handHold?.invalidate()
        handHold = nil
        if handShown { NSCursor.arrow.set() }
        handShown = false
    }

    /// Take it down now — a pick, a cancelled dictation, a second menu.
    static func hide() {
        ghosting = false
        ghostCapWork?.cancel()
        ghostCapWork = nil
        timer?.invalidate()
        timer = nil
        watch?.invalidate()
        watch = nil
        stopHand()
        fading = false
        chosen = nil
        closeSubmenu()
        folderRows = [:]
        panel?.orderOut(nil)
        panel = nil
    }

    private static func fade() {
        guard let p = panel else { return }
        generation += 1
        let gen = generation
        fading = true
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = fadeSeconds
            ctx.timingFunction = CAMediaTimingFunction(name: .linear)
            p.animator().alphaValue = 0
            subpanel?.animator().alphaValue = 0
        }, completionHandler: {
            // Only if it is still this menu **and this fade**: a pick or a
            // second spawn has already put it away, and an un-fade (the hand
            // arriving mid-fade) reversed it — a stale completion must not hide
            // a panel that is solid again.
            guard panel === p && generation == gen else { return }
            // The last word is the pointer's: a hand on it keeps it.
            if pointerOnMenu() { unfade() } else { hide() }
        })
    }

    private static func take(_ choice: Choice) {
        let callback = chosen
        hide()
        callback?(choice)
    }

    // MARK: - Layout

    private static func measure() -> NSSize {
        let all = rendered
        let sessions = (all.map(\.path) + [workspacePath]).flatMap { children[$0] ?? [] }
        // The ✨ in front of every folder name; a session line's indent, tick,
        // icon and name — measured in its own face, and without the star.
        let folderWidth = all
            .map { ((sparkle + $0.name) as NSString).size(withAttributes: [.font: rowFont]).width }
            .max() ?? 0
        // The `3m · 142k` beside the 🤲 is not counted against `maxNameWidth`: a
        // long title truncates, the stats never do.
        let sessionWidth = sessions
            .map { min(maxNameWidth, (sessionText($0) as NSString).size(withAttributes: [.font: sessionFont]).width
                   + sessionIndent + sessionGutter + idleColumn + idleGap + iconSize + iconGap)
                   + contextWidth($0.contextTokens) }
            .max() ?? 0
        let widest = max(min(maxNameWidth, folderWidth), sessionWidth)
        let headerWidth = (header as NSString).size(withAttributes: [.font: headerFont]).width
        // **Measured for its longest label**, so the answer arriving
        // (`fillActive`) rewrites the row without resizing the panel under the
        // hand. Its chevron sits in the star column.
        let activeWidth = [workspaceLabel, workspaceEmptyLabel, closedLabel, closedEmptyLabel]
            .map { ($0 as NSString).size(withAttributes: [.font: rowFont]).width }
            .max() ?? 0
        // The star sits inside every row, so the rows have to be wide enough for
        // the longest name *and* the glyph; the header has no star and is
        // measured on its own.
        let width = max(max(widest, activeWidth) + starGap + starSize, headerWidth) + 2 * (pad + rowInset)
        // *✨ Workspace* under the pinned folders (2026-11-20), *💀 Recently
        // closed* under it, the last row (2026-12-05).
        let bottom = 2 * rowHeight
        let height = 2 * pad + headerHeight + CGFloat(all.count) * rowHeight + bottom
            + CGFloat(sessions.count) * sessionHeight
        return NSSize(width: ceil(width), height: ceil(height))
    }

    /// The rows, at their full height and with no ground under them —
    /// `frame` puts them on the menu's surface, in a scroll view if they are
    /// taller than the screen.
    private static func build(size: NSSize) -> NSView {
        let root = NSView(frame: NSRect(origin: .zero, size: size))

        // Cocoa's y grows upwards, so the groups are laid out bottom-up.
        // **Since 2026-11-03** (Victor: *"mută Active Terminals ca Other
        // terminals, în locul Workspace. Workspace capătă steluțe în față și
        // vine ca ultima opțiune deasupra liniei, după proiectele marcate
        // favorite"*), then 2026-11-20 (*"să se distrugă aia cu Active
        // Terminals"*): *✨ Workspace* at the bottom with every session no pinned
        // row claims, the pinned folders, and the header on top.
        folderRows = [:]
        var y = pad
        // **Last, always** — dimmed rather than hidden with nothing behind it.
        // `evals/test_active_terminals.py` holds this line to being the first
        // row added, i.e. the bottom one.
        // *💀 Recently closed* under it, the very last (2026-12-05).
        y = addClosedRow(at: y, size: size, to: root)
        y = addWorkspaceRow(at: y, size: size, to: root)
        for choice in rendered.reversed() { y = add(choice, at: y, size: size, to: root) }
        _ = addHeader(header, at: y, size: size, to: root)

        return root
    }

    /// **The rows on the menu's surface — scrolled once they are taller than the
    /// screen** (2026-11-20, Victor: *"in case I have a lot of sessions … it
    /// should try to fit as much as possible into the screen, not just fall down
    /// out of the screen … an arrowhead at the top or bottom … and the scroll
    /// wheel up and down inside the pop-up"*). Capped at `maxHeight` (the
    /// screen's visible height): the rows go into a scroll view between a ▲ and a
    /// ▼ strip (`ScrollArrow`), opened at the top. The wheel scrolls it as it
    /// does the *Workspace ›* list; an arrow is drawn only while there is more
    /// that way, hovering it scrolls (an `NSMenu`'s arrows do the same), a click
    /// jumps a page.
    private static func frame(_ list: NSView, maxHeight: CGFloat) -> NSView {
        let full = list.frame.size
        let shown = min(full.height, floor(maxHeight))
        let root = HoverRoot(frame: NSRect(origin: .zero, size: NSSize(width: full.width, height: shown)))
        root.onHover = { SpawnFolderMenu.setHovered($0) }
        addSurface(to: root)
        scroller = nil
        guard full.height > shown else {
            root.addSubview(list)
            return root
        }
        let scroll = MenuScrollView(frame: NSRect(x: 0, y: arrowHeight, width: full.width,
                                                  height: shown - 2 * arrowHeight))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.hasHorizontalScroller = false
        scroll.verticalScrollElasticity = .none
        scroll.horizontalScrollElasticity = .none
        scroll.documentView = list
        let down = ScrollArrow(frame: NSRect(x: 0, y: 0, width: full.width, height: arrowHeight),
                               up: false, scroll: scroll)
        let up = ScrollArrow(frame: NSRect(x: 0, y: shown - arrowHeight, width: full.width, height: arrowHeight),
                             up: true, scroll: scroll)
        scroll.onScroll = { [weak up, weak down] in
            up?.refresh()
            down?.refresh()
            // The submenu hangs level with a row that has just moved.
            if subpanel != nil { closeSubmenu() }
        }
        root.addSubview(scroll)
        root.addSubview(down)
        root.addSubview(up)
        scroller = scroll
        // Unflipped, so the top of the list is its highest y.
        setTopOffset(0)
        return root
    }

    /// How far the rows are scrolled down from their top; 0 when they fit.
    private static func topOffset() -> CGFloat {
        guard let scroll = scroller, let list = scroll.documentView else { return 0 }
        let clip = scroll.contentView.bounds
        return list.frame.height - clip.maxY
    }

    private static func setTopOffset(_ offset: CGFloat) {
        guard let scroll = scroller, let list = scroll.documentView else { return }
        let room = list.frame.height - scroll.contentView.bounds.height
        scroll.contentView.scroll(to: NSPoint(x: 0, y: max(0, min(room, room - offset))))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    /// The menu's ground: rounded, the HUD blur behind it. Shared by the menu
    /// and its submenu so the two read as one surface.
    static func addSurface(to root: NSView) {
        root.wantsLayer = true
        root.layer?.cornerRadius = radius
        root.layer?.masksToBounds = true
        let blur = NSVisualEffectView(frame: root.bounds)
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.autoresizingMask = [.width, .height]
        root.addSubview(blur)
    }

    /// The last folder row: *✨ Workspace ›* —
    /// dimmed `✨ Workspace — none` when the scan found nothing unpinned this
    /// month. A click opens a session in `~/workspace` (the ✨'s promise).
    /// **Under it, the sessions working in `~/workspace` itself** (2026-11-13) —
    /// started in no project, lines like a pinned folder's — **and since
    /// 2026-11-20 every other session no pinned row claims** (*Active terminals*
    /// is gone).
    private static func addWorkspaceRow(at y: CGFloat, size: NSSize, to root: NSView) -> CGFloat {
        let y = addSessionLines(children[workspacePath] ?? [], at: y, size: size, to: root)
        let row = ActiveRow(frame: NSRect(x: pad, y: y, width: size.width - 2 * pad, height: rowHeight),
                            font: rowFont, label: workspaceLabel, emptyLabel: workspaceEmptyLabel)
        row.update(items: workspace.map { $0.flatMap(\.rows) })
        row.onEnter = { [weak row] in if let row { SpawnFolderMenu.openSubmenu(for: row) } }
        let path = workspacePath
        row.onClick = { take(Choice(name: (path as NSString).lastPathComponent, path: path)) }
        root.addSubview(row)
        workspaceRow = row
        return y + rowHeight
    }

    /// **The last row: *💀 Recently closed ›*** (2026-12-05) — hover or click
    /// opens the sessions closed in the last day; dimmed `— none` when there are
    /// none.
    private static func addClosedRow(at y: CGFloat, size: NSSize, to root: NSView) -> CGFloat {
        let row = ActiveRow(frame: NSRect(x: pad, y: y, width: size.width - 2 * pad, height: rowHeight),
                            font: rowFont, label: closedLabel, emptyLabel: closedEmptyLabel)
        row.update(items: closedChoices)
        row.onEnter = { [weak row] in if let row { SpawnFolderMenu.openSubmenu(for: row) } }
        root.addSubview(row)
        closedRow = row
        return y + rowHeight
    }

    private static func addSeparator(at y: CGFloat, size: NSSize, to root: NSView) -> CGFloat {
        let line = NSView(frame: NSRect(x: pad + rowInset, y: y + (separatorHeight - 1) / 2,
                                        width: size.width - 2 * (pad + rowInset), height: 1))
        line.wantsLayer = true
        // A hairline in the label's own ink at a tenth of its weight: it has
        // to be visible over the blur in both appearances and must not read
        // as a row of its own.
        line.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.22).cgColor
        root.addSubview(line)
        return y + separatorHeight
    }

    private static func addHeader(_ text: String, at y: CGFloat, size: NSSize, to root: NSView) -> CGFloat {
        let label = NSTextField(labelWithString: text)
        label.font = headerFont
        label.textColor = .secondaryLabelColor
        label.frame = NSRect(x: pad + rowInset, y: y + (headerHeight - label.intrinsicContentSize.height) / 2,
                             width: size.width - 2 * (pad + rowInset),
                             height: label.intrinsicContentSize.height)
        root.addSubview(label)
        return y + headerHeight
    }

    /// A folder row, and under it — bottom-up, so added first — a line per
    /// session working in it.
    private static func add(_ choice: Choice, at y: CGFloat, size: NSSize, to root: NSView) -> CGFloat {
        let y = addSessionLines(children[choice.path] ?? [], at: y, size: size, to: root)
        let row = FolderRow(frame: NSRect(x: pad, y: y,
                                          width: size.width - 2 * pad, height: rowHeight),
                            choice: choice, font: rowFont)
        // **A click opens a new session, sessions under it or not** (2026-10-07,
        // *"clicking the parent … should start a new one, even if it has
        // children"*).
        row.onClick = { take($0) }
        row.onStar = { starred($0) }
        row.onEnter = { [weak row] in if let row { SpawnFolderMenu.entered(row) } }
        folderRows[choice.path] = row
        root.addSubview(row)
        return y + rowHeight
    }

    /// The session lines under a folder row — bottom-up, so added before it.
    /// A click binds the session (`redirectSpawn`).
    private static func addSessionLines(_ sessions: [Choice], at y: CGFloat, size: NSSize,
                                        to root: NSView) -> CGFloat {
        var y = y
        for session in sessions.reversed() {
            let line = FolderRow(frame: NSRect(x: pad, y: y, width: size.width - 2 * pad, height: sessionHeight),
                                 choice: session, font: sessionFont)
            line.indent = sessionIndent
            line.onClick = { take($0) }
            line.onRaise = { raise($0) }
            line.onEnter = { [weak line] in if let line { SpawnFolderMenu.entered(line) } }
            root.addSubview(line)
            y += sessionHeight
        }
        return y
    }

    /// **The 🤲 on a session line: that terminal to the front, nothing bound**
    /// (2026-11-20, Victor: *"un pătrat cu colțuri rotunjite, care să mi-l aducă
    /// în față dacă apăs pe el"*). The menu stays up and the sentence keeps its
    /// destination — looking at a session is not choosing it; the line's own
    /// click is.
    ///
    /// **Under the pointer, focused — not where it is** (2026-11-21, Victor:
    /// *"ar trebui să aducă focus, să aducă în față sub cursor și focusată. Nu
    /// pare că merge"*). Raised where it was, the window came forward on another
    /// display (log: `brought forward (activate=true …)` on every click) and
    /// nothing changed where he was looking. Now the reply pop-up's click:
    /// `presentAtPointer` — centred on the pointer, size kept, raised. Not a
    /// Terminal.app tab (Orca, tmux, an IDE) → `onRaise`, forward where it is.
    private static func raise(_ choice: Choice) {
        guard let tty = choice.tty, !tty.isEmpty else { return }
        Log.info("🪟 \(tty) — the folder menu's 🤲 clicked")
        DispatchQueue.global(qos: .userInitiated).async {
            if TerminalBinding.presentAtPointer(tty: tty) { return }
            onRaise?(tty)
        }
    }

    /// Brings the terminal on a tty forward — `AppDelegate`'s, which can resolve it.
    static var onRaise: ((String) -> Void)?

    /// `~/workspace` — the *✨ Workspace* row's folder, and the key its
    /// session lines sit under in `children`.
    private static var workspacePath: String { WorkspaceFolders.root.path }

    // MARK: - The submenu

    /// **Hang a submenu off `owner`** — *Active Terminals* or a folder row with
    /// sessions in it — to the right of the menu, its first row level with the
    /// one that opened it; flipped to the left when that would run off the
    /// screen, clamped like the menu. Rebuilt in place when called again (the
    /// answer landing while it is open).
    static func openSubmenu(for owner: NSView) {
        submenuClose?.cancel()
        submenuClose = nil
        guard let p = panel, let window = owner.window else { return }
        // Only *Workspace* has one since 2026-11-20 (*Active terminals* is gone;
        // a folder's sessions are lines under it since 2026-10-09).
        // And *💀 Recently closed* since 2026-12-05.
        guard owner is ActiveRow, owner === workspaceRow || owner === closedRow else { closeSubmenu(); return }
        let isClosed = owner === closedRow
        // Nothing to offer: the row says so and opens nothing.
        if !isClosed, let sections = workspace, sections.isEmpty { closeSubmenu(); return }
        if isClosed, let found = closed, found.isEmpty { closeSubmenu(); return }
        if submenuOwner !== owner { setOpen(submenuOwner, false) }
        submenuOwner = owner
        setOpen(owner, true)
        let row = owner
        let screen = NSScreen.screens.first { $0.frame.intersects(p.frame) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? p.frame
        let content = isClosed
            ? buildClosedSubmenu(closed, maxHeight: visible.height)
            : buildWorkspaceSubmenu(workspace, maxHeight: visible.height)
        let size = content.frame.size
        let rowTop = window.convertToScreen(row.convert(row.bounds, to: nil)).maxY
        var x = p.frame.maxX - 2
        if x + size.width > visible.maxX { x = p.frame.minX + 2 - size.width }
        x = max(visible.minX, min(x, visible.maxX - size.width))
        var y = rowTop + pad - size.height
        y = max(visible.minY, min(y, visible.maxY - size.height))

        let sub = subpanel ?? makePanel()
        sub.contentView = content
        sub.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
        sub.alphaValue = p.alphaValue
        sub.orderFrontRegardless()
        subpanel = sub
    }

    /// **The hand arriving on a folder row or a session line** while the
    /// *Active Terminals* submenu is up: it closes after `submenuGrace` — the
    /// hand may only be crossing this row on its way into it — unless the hand
    /// has reached it by then.
    static func entered(_ row: FolderRow) {
        guard subpanel != nil else { return }
        submenuClose?.cancel()
        let work = DispatchWorkItem {
            submenuClose = nil
            guard !hoveredSub else { return }
            closeSubmenu()
        }
        submenuClose = work
        DispatchQueue.main.asyncAfter(deadline: .now() + submenuGrace, execute: work)
    }

    private static func setOpen(_ owner: NSView?, _ on: Bool) {
        (owner as? ActiveRow)?.open = on
        (owner as? FolderRow)?.open = on
    }

    static func closeSubmenu() {
        submenuClose?.cancel()
        submenuClose = nil
        setOpen(submenuOwner, false)
        submenuOwner = nil
        subpanel?.orderOut(nil)
        subpanel = nil
        hoveredSub = false
        hovered = hoveredMain
    }

    /// What a session row draws as its name: ☠️ when told `kamikaze`, ⏳ when
    /// working, both when it is a kamikaze still at work.
    static func sessionText(_ choice: Choice) -> String {
        // Both marks, not one outranking the other (2026-11-28, Victor: *"e posibil
        // să am sesiuni … care să aibă și ☠️ și ⌛ în fața numelui"*). The skull
        // used to replace the hourglass (2026-11-19), which made a kamikaze still
        // working look exactly like one already done and about to close. The
        // skull is ☠️, the glyph of the reply pop-up's kill button, not 💀.
        // The ⏳ is the rocking ball left of the terminal icon since 2026-12-18.
        (choice.kamikazed ? "☠️ " : "") + choice.name
    }

    /// The submenu's rows: the live sessions, or one dimmed `Looking…` while
    /// the answer is still coming (`nil`). Laid out bottom-up like the menu.
    private static func buildSubmenu(_ found: [Choice]?) -> NSView {
        let items = found ?? []
        let widest = min(maxNameWidth, (items.isEmpty ? [ActiveTerminals.loadingLabel] : items.map(sessionText))
            .map { ($0 as NSString).size(withAttributes: [.font: rowFont]).width }
            .max() ?? 0)
        let icon = items.isEmpty ? 0 : iconSize + iconGap
        let width = ceil(widest + checkGutter + icon + 2 * (pad + rowInset))
        let count = max(items.count, 1)
        let size = NSSize(width: width, height: ceil(2 * pad + CGFloat(count) * rowHeight))
        let root = HoverRoot(frame: NSRect(origin: .zero, size: size))
        root.onHover = { SpawnFolderMenu.setHovered($0, submenu: true) }
        addSurface(to: root)
        var y = pad
        if items.isEmpty {
            let row = FolderRow(frame: NSRect(x: pad, y: y, width: size.width - 2 * pad, height: rowHeight),
                                choice: Choice(name: ActiveTerminals.loadingLabel, path: "", tty: ""),
                                font: rowFont)
            row.enabled = false
            root.addSubview(row)
            return root
        }
        for choice in items.reversed() {
            let row = FolderRow(frame: NSRect(x: pad, y: y, width: size.width - 2 * pad, height: rowHeight),
                                choice: choice, font: rowFont)
            row.onClick = { take($0) }
            root.addSubview(row)
            y += rowHeight
        }
        return root
    }

    /// **`WorkspaceFolders`' sections**, each under a small title, its rows a
    /// folder with ✨ and a star — the menu's own folder rows in the session
    /// lines' smaller face, since a month can hold forty of them. `Looking…`
    /// until the first scan has landed.
    ///
    /// **One column, always; it scrolls once it is taller than the screen**
    /// (2026-10-20, Victor: *"Put them as a single column that I can scroll
    /// through … last day, last month, scrolling from the most recent downwards.
    /// It takes too much of the screen, the three columns"*) — a column per
    /// section from 2026-10-15 until then. Opened at the top, the last day.
    private static func buildWorkspaceSubmenu(_ sections: [(title: String, rows: [Choice])]?,
                                              maxHeight: CGFloat) -> NSView {
        guard let sections, !sections.isEmpty else { return buildSubmenu(nil) }
        let rows = sections.flatMap(\.rows)
        let widest = min(maxNameWidth, rows
            .map { ((sparkle + $0.name) as NSString).size(withAttributes: [.font: sessionFont]).width }
            .max() ?? 0)
        let titles = sections
            .map { ($0.title as NSString).size(withAttributes: [.font: sectionFont]).width }
            .max() ?? 0
        let column = ceil(max(widest + starGap + starSize, titles + 2 * sectionLineMin) + 2 * rowInset)
        let full = ceil(2 * pad + sections.reduce(0) {
            $0 + sectionHeight + CGFloat($1.rows.count) * sessionHeight
        })
        let shown = min(full, floor(maxHeight - 2 * gap))
        let scrolls = full > shown
        // The scroller overlays the rows' right edge, where the star is — a
        // few points more keep the star clear of it.
        let scrollerRoom: CGFloat = scrolls ? 8 : 0
        let size = NSSize(width: 2 * pad + column + scrollerRoom, height: shown)
        let root = HoverRoot(frame: NSRect(origin: .zero, size: size))
        root.onHover = { SpawnFolderMenu.setHovered($0, submenu: true) }
        addSurface(to: root)

        let list = NSView(frame: NSRect(x: 0, y: 0, width: size.width, height: full))
        // Top-down: the most recent section first.
        var top = full - pad
        for section in sections {
            top -= sectionHeight
            addSectionTitle(section.title, at: top, x: pad + rowInset, width: column - 2 * rowInset, to: list)
            for choice in section.rows {
                top -= sessionHeight
                let row = FolderRow(frame: NSRect(x: pad, y: top, width: column, height: sessionHeight),
                                    choice: choice, font: sessionFont)
                row.onClick = { take($0) }
                row.onStar = { starred($0, fromWorkspace: true) }
                list.addSubview(row)
            }
        }
        guard scrolls else {
            root.addSubview(list)
            return root
        }
        let scroll = NSScrollView(frame: root.bounds)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScrollElasticity = .none
        scroll.documentView = list
        // Unflipped, so the top of the list is its highest y.
        scroll.contentView.scroll(to: NSPoint(x: 0, y: full - shown))
        scroll.reflectScrolledClipView(scroll.contentView)
        root.addSubview(scroll)
        return root
    }

    /// **The sessions closed in the last day, newest first** (2026-12-05) — a
    /// two-line row each: the title the window wore (☠️ in front of one that
    /// killed itself), then `folder · closed 12 min ago`. A click resumes it
    /// under the pointer and gives it the sentence (`AppDelegate`'s pick).
    /// `Looking…` until the first scan has answered; scrolls past the screen.
    private static func buildClosedSubmenu(_ sessions: [RecentlyClosed.Session]?, maxHeight: CGFloat) -> NSView {
        guard let sessions, !sessions.isEmpty else { return buildSubmenu(nil) }
        let now = Date()
        let widest = min(maxNameWidth, sessions.map {
            max((RecentlyClosed.headline($0) as NSString).size(withAttributes: [.font: sessionFont]).width,
                (RecentlyClosed.detail($0, now: now) as NSString).size(withAttributes: [.font: ClosedRow.detailFont]).width)
        }.max() ?? 0)
        let column = ceil(widest + iconSize + iconGap + 2 * rowInset)
        let full = ceil(2 * pad + CGFloat(sessions.count) * ClosedRow.height)
        let shown = min(full, floor(maxHeight - 2 * gap))
        let scrolls = full > shown
        let size = NSSize(width: 2 * pad + column + (scrolls ? 8 : 0), height: shown)
        let root = HoverRoot(frame: NSRect(origin: .zero, size: size))
        root.onHover = { SpawnFolderMenu.setHovered($0, submenu: true) }
        addSurface(to: root)
        let list = NSView(frame: NSRect(x: 0, y: 0, width: size.width, height: full))
        var top = full - pad
        for session in sessions {
            top -= ClosedRow.height
            let row = ClosedRow(frame: NSRect(x: pad, y: top, width: column, height: ClosedRow.height),
                                session: session, now: now)
            row.onClick = { take(Choice(name: $0.name, path: $0.directory, closed: $0)) }
            list.addSubview(row)
        }
        guard scrolls else {
            root.addSubview(list)
            return root
        }
        let scroll = NSScrollView(frame: root.bounds)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScrollElasticity = .none
        scroll.documentView = list
        scroll.contentView.scroll(to: NSPoint(x: 0, y: full - shown))
        scroll.reflectScrolledClipView(scroll.contentView)
        root.addSubview(scroll)
        return root
    }

    /// **A section's title, centred between two thick lines** (2026-10-20,
    /// Victor: *"a thicker line between the three sections so I can quickly
    /// spot them … center align … the labels of the separators"*) — the small
    /// left-aligned grey title read as one more row in a forty-row column.
    private static func addSectionTitle(_ text: String, at y: CGFloat, x: CGFloat, width: CGFloat,
                                        to view: NSView) {
        let label = NSTextField(labelWithString: text)
        label.font = sectionFont
        label.textColor = .secondaryLabelColor
        let s = label.intrinsicContentSize
        let labelX = x + ((width - s.width) / 2).rounded()
        label.frame = NSRect(x: labelX, y: y + ((sectionHeight - s.height) / 2).rounded(),
                             width: ceil(s.width), height: s.height)
        view.addSubview(label)
        let lineY = y + ((sectionHeight - sectionLineWeight) / 2).rounded()
        for (from, to) in [(x, labelX - sectionLineGap), (labelX + ceil(s.width) + sectionLineGap, x + width)]
        where to > from {
            let line = NSView(frame: NSRect(x: from, y: lineY, width: to - from, height: sectionLineWeight))
            line.wantsLayer = true
            line.layer?.cornerRadius = sectionLineWeight / 2
            line.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.4).cgColor
            view.addSubview(line)
        }
    }

    /// A borderless, non-activating panel above everything — see `show` for
    /// why each of these settings is what it is.
    private static func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.maximumWindow)) + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        _ = joinsTheShare
        p.sharingType = ReplyPanel.inShot ? .none : .readOnly
        return p
    }

    /// The menu and its submenu leave the share only for the shutter's own
    /// picture (`ReplyPanel.outOfShot` → `inShotChanged`), once registered.
    private static let joinsTheShare: Void = {
        ReplyPanel.inShotChanged.append {
            let type: NSWindow.SharingType = ReplyPanel.inShot ? .none : .readOnly
            panel?.sharingType = type
            subpanel?.sharingType = type
        }
    }()

    // MARK: - The star

    /// **A star toggles a pin and leaves the menu up.** It is a change to what
    /// the menu *is*, not an answer to what it asks — Victor's ask spells that
    /// out (*"dacă debifezi steluța, fără să se închidă dialogul"*), and it is
    /// the only reading that works: the reason to pin a project is so that it is
    /// there the next time, and a star that dismissed the menu would make him
    /// re-open it to use what he had just arranged.
    ///
    /// It rebuilds rather than redraws, because the row it was clicked on has
    /// just moved to the other side of the line — which is the visible half of
    /// what a star means, and the only confirmation the gesture gets.
    ///
    /// **A star in *Workspace ›* leaves that submenu open** (2026-10-15): the
    /// row it was on has moved onto the menu, and the hand is still in the list
    /// it may want to pin a second folder from.
    private static func starred(_ choice: Choice, fromWorkspace: Bool = false) {
        PinnedProjects.toggle(choice.path)
        rendered = rows()
        workspace = workspaceSections()
        // A row may have arrived or gone, and the sessions follow the rows.
        regroup()
        relayout(restartClock: true)
        if fromWorkspace, let row = workspaceRow { openSubmenu(for: row) }
    }

    /// Lay the panel out again around the same top-left corner, and give the
    /// clock back its full solid period.
    ///
    /// **The clock restarts because a star is engagement.** The fade exists to
    /// say the menu was optional and to get it out of the way of a sentence
    /// already being spoken; a hand that has just arranged the list is a hand
    /// about to use it, and taking the menu away three seconds after it opened
    /// would be taking it away mid-gesture. (Hovering already suspends the
    /// clock, so in practice this matters for the moment the pointer leaves.)
    ///
    /// `restartClock` false keeps the clock as it is, for a change that is not
    /// the hand engaging with the menu.
    private static func relayout(restartClock: Bool) {
        guard let p = panel else { return }
        // The row it hangs off is about to be replaced.
        closeSubmenu()
        // A star or the sessions landing keep the rows where the hand had
        // scrolled them.
        let offset = topOffset()
        let root = frame(build(size: measure()), maxHeight: visible.height)
        let size = root.frame.size
        p.contentView = root
        setTopOffset(offset)
        workspaceRow?.update(items: workspace.map { $0.flatMap(\.rows) })
        // The top-left corner stays — unless the rows have grown past the
        // bottom of the screen: then it rises just enough, never off the top.
        let x = max(visible.minX, min(anchor.x, visible.maxX - size.width))
        let y = max(visible.minY, min(anchor.y - size.height, visible.maxY - size.height))
        p.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
        guard restartClock else { return }
        // The hand is on the menu, so an in-flight fade has to be reversed as
        // well as re-timed — the same invalidate-then-reverse `setHovered` does.
        generation += 1
        p.alphaValue = 1
        startClock()
    }

    /// The glyph, drawn once per state and cached: a rebuild makes a new view
    /// for every row, and asking the symbol catalogue on each of them is work
    /// for a picture that never changes.
    ///
    /// **SF Symbols and not a Unicode star**, which is the call `StatusItem`
    /// already made for `mappin` / `mappin.slash`: this is an on/off *pair*, and
    /// a pair whose halves are drawn by two different hands reads as two
    /// unrelated marks. ★ and ☆ are also at the mercy of whatever face the
    /// system falls back to.
    static func star(filled: Bool) -> NSImage? {
        if let cached = starCache[filled] { return cached }
        let config = NSImage.SymbolConfiguration(pointSize: starSize - 2, weight: .regular)
        let image = NSImage(systemSymbolName: filled ? "star.fill" : "star",
                            accessibilityDescription: filled ? "pinned" : "not pinned")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        starCache[filled] = image
        return image
    }

    private static var starCache: [Bool: NSImage?] = [:]

    /// A template glyph in `ink`, centred in a star-sized square — tinted inside
    /// an image of its own, for the reason `StarButton.draw` gives.
    static func tinted(_ glyph: NSImage, ink: NSColor) -> NSImage {
        NSImage(size: NSSize(width: starSize, height: starSize), flipped: false) { rect in
            let size = glyph.size
            glyph.draw(in: NSRect(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2,
                                  width: size.width, height: size.height))
            ink.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }

    /// The visible frame of the screen the pointer is on.
    static func screenFrame(at point: CGPoint) -> NSRect {
        let screen = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }
            ?? NSScreen.main ?? NSScreen.screens.first
        return screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1000, height: 1000)
    }

    /// **Down and to the right of the pointer** — Victor's ask, 2026-09-06,
    /// replacing the down-and-*left* he asked for on 09-04. That one was picked
    /// as the quadrant the chip is never in, since the chip hangs below-right
    /// (`RelayWindow.anchorGap`) and a menu buried under a chip following the
    /// same cursor cannot be clicked. The overlap is real but harmless: the chip
    /// is a `.statusBar` window and this one now sits above every level in use,
    /// so it is the menu that covers the chip and the clicks land on the menu.
    ///
    /// **It is always wholly on screen**, which is the half worth saying out
    /// loud: a menu that opens near an edge opens there precisely when the hand
    /// is far from the middle. So it flips to the other side of the pointer when
    /// the preferred one would hang off, and is then clamped into the visible
    /// frame of **the screen the pointer is on** rather than the main one. At a
    /// corner the clamp can slide it under the pointer; a menu three rows from
    /// the cursor is answerable and one half off the edge is not.
    static func origin(for size: NSSize, at point: CGPoint) -> NSPoint {
        let visible = screenFrame(at: point)

        // Left edge just right of the pointer; flipped left if it would hang off.
        var x = point.x + gap
        if x + size.width > visible.maxX { x = point.x - gap - size.width }
        x = max(visible.minX, min(x, visible.maxX - size.width))

        // Top edge just below the pointer; flipped above it if the rows would
        // run off the bottom of the screen.
        var y = point.y - gap - size.height
        if y < visible.minY { y = point.y + gap }
        y = max(visible.minY, min(y, visible.maxY - size.height))

        return NSPoint(x: x, y: y)
    }
}

// MARK: - The panel's content view

/// Watches the pointer for the menu's clock: entered/exited on the whole menu,
/// which is what suspends and releases the fade (`SpawnFolderMenu.setHovered`).
/// The rows' own tracking areas are about highlighting one folder; this one is
/// about the menu as a target being aimed at.
///
/// **It also owns the pointer's shape: the hand, over the whole panel**
/// (2026-11-04, Victor: *"pe tot panoul ăsta activ e doar mânuța"* — supersedes
/// the arrow of 2026-11-03). This app is never active, so the frontmost app keeps
/// resetting the cursor as the pointer moves — over a terminal or an editor
/// underneath, that is the I-beam. Set here on every move, and between moves by
/// `SpawnFolderMenu.startHand`.
private final class HoverRoot: NSView {
    var onHover: ((Bool) -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate,
                                                 .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.pointingHand.set() }
    override func mouseMoved(with event: NSEvent) { NSCursor.pointingHand.set() }
    override func mouseEntered(with event: NSEvent) { NSCursor.pointingHand.set(); onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
}

// MARK: - Scrolling a menu taller than the screen

/// The menu's rows when they do not fit, telling the menu every time they move
/// — the wheel, an arrow, a rebuild — so the arrows can come and go.
final class MenuScrollView: NSScrollView {
    var onScroll: (() -> Void)?

    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        onScroll?()
    }
}

/// **The ▲ / ▼ of a menu taller than the screen** (2026-11-20). Drawn only while
/// there is more of the list that way, so it says *there is more* and nothing
/// when there is not. Hovering it scrolls (~360 pt/s), the way an `NSMenu`'s
/// arrows do — the hand is already there, and a click per row would be a click
/// per row; a click jumps a page. Its strip is always there, so the rows do not
/// shift as an arrow appears.
final class ScrollArrow: NSView {
    private let up: Bool
    private weak var scroll: NSScrollView?
    private var timer: Timer?
    private var hot = false

    init(frame: NSRect, up: Bool, scroll: NSScrollView) {
        self.up = up
        self.scroll = scroll
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Whether there is more of the list beyond this edge.
    var canScroll: Bool {
        guard let scroll, let list = scroll.documentView else { return false }
        let clip = scroll.contentView.bounds
        // Unflipped: the top of the list is its highest y.
        return up ? clip.maxY < list.frame.height - 0.5 : clip.minY > 0.5
    }

    func refresh() {
        if !canScroll { stop() }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard canScroll else { return }
        let w: CGFloat = 14, h: CGFloat = 7
        let c = NSPoint(x: bounds.midX, y: bounds.midY)
        let path = NSBezierPath()
        let tip = up ? c.y + h / 2 : c.y - h / 2
        let base = up ? c.y - h / 2 : c.y + h / 2
        path.move(to: NSPoint(x: c.x - w / 2, y: base))
        path.line(to: NSPoint(x: c.x, y: tip))
        path.line(to: NSPoint(x: c.x + w / 2, y: base))
        path.close()
        NSColor.labelColor.withAlphaComponent(hot ? 0.9 : 0.5).setFill()
        path.fill()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        hot = true
        needsDisplay = true
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    override func mouseExited(with event: NSEvent) { stop() }

    /// One frame of the hover scroll — by position, since an exit can go missing.
    private func tick() {
        guard let window, bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) else {
            stop()
            return
        }
        step(6)
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        if hot { hot = false; needsDisplay = true }
    }

    private func step(_ points: CGFloat) {
        guard let scroll, let list = scroll.documentView else { return }
        let clip = scroll.contentView
        let room = list.frame.height - clip.bounds.height
        let y = max(0, min(room, clip.bounds.origin.y + (up ? points : -points)))
        clip.scroll(to: NSPoint(x: 0, y: y))
        scroll.reflectScrolledClipView(clip)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        step(max(SpawnFolderMenu.arrowHeight, (scroll?.contentView.bounds.height ?? 0) - 2 * SpawnFolderMenu.arrowHeight))
    }
}

// MARK: - A row

/// One folder, drawn rather than an `NSButton`: this panel never becomes key, and
/// standard controls in a non-activating panel look permanently disabled and eat
/// the first click. Same call `PillButton` and the ✕ already make.
final class FolderRow: NSView {
    private let choice: SpawnFolderMenu.Choice
    private let font: NSFont
    private(set) var hot = false
    var path: String { choice.path }
    /// A session line under its folder: pushed in this far, the ✓ in the room
    /// it makes (2026-10-09).
    var indent: CGFloat = 0
    /// Its submenu is up — keeps the highlight after the hand has moved into it.
    var open = false { didSet { if open != oldValue { needsDisplay = true } } }
    /// False only for the submenu's `Looking…` placeholder: drawn dimmed, never
    /// highlighted, and a click on it is nothing.
    var enabled = true
    var onClick: ((SpawnFolderMenu.Choice) -> Void)?
    var onStar: ((SpawnFolderMenu.Choice) -> Void)?
    /// A session line's 🤲: that terminal to the front (2026-11-20).
    var onRaise: ((SpawnFolderMenu.Choice) -> Void)?
    /// A running session's line — it wears the 🤲 where a folder has its star.
    private var raises: Bool { !(choice.tty ?? "").isEmpty }
    /// **The hand is on the 🤲, not on the line** (2026-12-05, Victor: *"cele două
    /// mânuțe să aibă o evidență mai puternică când le-am făcut hover … pare că
    /// dau click tot pe sesiune, nu pe mânuțe"*): the line drops its highlight and
    /// the 🤲 wears it instead, so the blue says which of the two clicks is next.
    private var raiseHot = false { didSet { if raiseHot != oldValue { needsDisplay = true } } }
    /// The pointer arriving on this row — the menu's cue that the hand has left
    /// *Active Terminals* for another row.
    var onEnter: (() -> Void)?

    init(frame: NSRect, choice: SpawnFolderMenu.Choice, font: NSFont) {
        self.choice = choice
        self.font = font
        super.init(frame: frame)
        let box = NSRect(x: frame.width - SpawnFolderMenu.rowInset - SpawnFolderMenu.starSize,
                         y: (frame.height - SpawnFolderMenu.starSize) / 2,
                         width: SpawnFolderMenu.starSize, height: SpawnFolderMenu.starSize)
        // **A terminal row has nothing to pin — it is not a folder; it has a 🤲
        // in the star's place instead** (2026-11-20), bringing it to the front.
        if raises {
            // A target wider than the glyph (2026-12-05): the pill drawn under the
            // hand is the area that answers, and a 16 pt square was easy to miss
            // into the row.
            let button = RaiseButton(frame: NSRect(x: box.minX - 5, y: 1,
                                                   width: box.width + 10, height: frame.height - 2))
            button.onClick = { [weak self] in
                guard let self else { return }
                self.onRaise?(self.choice)
            }
            button.onHover = { [weak self] on in
                guard let self else { return }
                self.raiseHot = on
            }
            addSubview(button)
        }
        guard choice.tty == nil else { return }
        let star = StarButton(frame: box, pinned: choice.pinned)
        star.onClick = { [weak self] in
            guard let self else { return }
            self.onStar?(self.choice)
        }
        addSubview(star)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        let lit = enabled && (hot || open) && !raiseHot
        if lit {
            NSColor.selectedContentBackgroundColor.withAlphaComponent(0.9).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 1), xRadius: 6, yRadius: 6).fill()
        } else if raiseHot {
            // Faintly, so the line still reads as the one the 🤲 belongs to.
            NSColor.labelColor.withAlphaComponent(0.08).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 1), xRadius: 6, yRadius: 6).fill()
        }
        // White on the selection fill wins in either appearance, the way the ✕
        // does on its red disc.
        let ink = lit ? NSColor.white : (enabled ? NSColor.labelColor : NSColor.tertiaryLabelColor)
        // **A terminal row keeps a tick column** in front of the name, `NSMenu`'s
        // own state column: ✓ on the terminal bound now, blank on the rest, so
        // the names line up whether or not one of them is ticked.
        var x = SpawnFolderMenu.rowInset + indent
        if choice.tty != nil {
            if choice.bound {
                let tick = NSAttributedString(string: "✓", attributes: [.font: font, .foregroundColor: ink])
                tick.draw(at: NSPoint(x: x, y: (bounds.height - tick.size().height) / 2))
            }
            x += SpawnFolderMenu.sessionGutter
            // **Idle for, left of the terminal icon — or, working, a half-full ball
            // rocking left–right** (2026-12-18, Victor: *"în stânga rândului timpul de
            // când sunt inactive / sau clepsidra dacă acum rulează (ideal … bila pe
            // jumate plină animată stg-dr)"*).
            if !choice.tty!.isEmpty {
                let col = NSRect(x: x, y: 0, width: SpawnFolderMenu.idleColumn, height: bounds.height)
                let dim = lit ? NSColor.white.withAlphaComponent(0.75) : NSColor.secondaryLabelColor
                if choice.busy {
                    Self.drawBall(in: col, ink: lit ? .white : .labelColor)
                } else if let since = choice.idleSince {
                    // Red under 15 min, orange under an hour, grey past it.
                    let heat = ActiveTerminals.idleHeat(Date().timeIntervalSince(since))
                    let label = NSAttributedString(
                        string: ActiveTerminals.ago(since),
                        attributes: [.font: heat > 0 ? NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
                                                     : SpawnFolderMenu.statsFont,
                                     .foregroundColor: [dim, NSColor.systemOrange, NSColor.systemRed][heat]])
                    let s = label.size()
                    label.draw(at: NSPoint(x: col.maxX - s.width, y: (bounds.height - s.height) / 2))
                }
                x += SpawnFolderMenu.idleColumn + SpawnFolderMenu.idleGap
            }
            // **Terminal's icon: an existing, running session** (2026-10-07),
            // against the ✨ of the folder rows, which open a new one.
            if !choice.tty!.isEmpty, let icon = Self.terminalIcon {
                let s = SpawnFolderMenu.iconSize
                icon.draw(in: NSRect(x: x, y: (bounds.height - s) / 2, width: s, height: s))
                x += s + SpawnFolderMenu.iconGap
            }
        }
        // Truncated at the tail rather than drawn past the star column: a
        // terminal's title can be any length (`SpawnFolderMenu.maxNameWidth`).
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        // A folder row says *a click here opens a new session* with the ✨ in
        // front of its name — or the project's own mark in the ✨'s slot
        // (`ProjectIcons`, 2026-11-19); a session row says *working* with a ⏳.
        var prefix = enabled ? SpawnFolderMenu.sparkle : ""
        if choice.tty == nil, enabled, let mark = ProjectIcons.mark(for: choice.name) {
            let slot = (SpawnFolderMenu.sparkle as NSString).size(withAttributes: [.font: font]).width
            let side = min(SpawnFolderMenu.markSize, slot - 4)
                - (ProjectIcons.bare(choice.name) ? 2 : 0)
            ProjectIcons.draw(mark, in: NSRect(x: x, y: (bounds.height - side) / 2, width: side, height: side),
                              ink: ink)
            x += slot
            prefix = ""
        }
        let name = choice.tty == nil
            ? prefix + choice.name
            : SpawnFolderMenu.sessionText(choice)
        let text = NSAttributedString(string: name,
                                      attributes: [.font: font, .foregroundColor: ink,
                                                   .paragraphStyle: style])
        let size = text.size()
        var width = bounds.width - x - SpawnFolderMenu.rowInset
            - (choice.tty == nil ? SpawnFolderMenu.starSize : raises ? SpawnFolderMenu.starSize + SpawnFolderMenu.starGap : 0)
        // **`142k`, right-aligned against the 🤲** (2026-12-18, Victor: *"right next to
        // the hands … the token size … as compact as you can"*); dim, **orange past
        // 200k, red past 500k** (*"portocalii peste 200k și roșii peste 500k"*). The
        // name gives up its width, never the count.
        if raises, let tokens = choice.contextTokens {
            let dim = lit ? NSColor.white.withAlphaComponent(0.75) : NSColor.secondaryLabelColor
            let ink = [dim, NSColor.systemOrange, NSColor.systemRed][ActiveTerminals.heat(tokens)]
            let font = ActiveTerminals.heat(tokens) > 0
                ? NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold) : SpawnFolderMenu.statsFont
            let label = NSAttributedString(string: ActiveTerminals.tokens(tokens),
                                           attributes: [.font: font, .foregroundColor: ink])
            let w = label.size().width
            let right = bounds.width - SpawnFolderMenu.rowInset - SpawnFolderMenu.starSize - 5 - 4
            label.draw(at: NSPoint(x: right - w, y: (bounds.height - label.size().height) / 2))
            width = right - w - SpawnFolderMenu.statsGap - x
        }
        text.draw(with: NSRect(x: x, y: (bounds.height - size.height) / 2,
                               width: width, height: size.height),
                  options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    /// **The half-full ball, its fill rocking left ↔ right** — Claude Code's own
    /// ◐ / ◑ working mark, set in motion: a ring, and inside it a half-disc band
    /// sliding from the left half to the right half and back every 1.4 s.
    static func drawBall(in column: NSRect, ink: NSColor, at time: CFTimeInterval = CACurrentMediaTime()) {
        let d: CGFloat = 11
        let ball = NSRect(x: column.midX - d / 2, y: column.midY - d / 2, width: d, height: d)
        let phase = (1 - cos(2 * .pi * time / 1.4)) / 2
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(ovalIn: ball).addClip()
        ink.setFill()
        NSRect(x: ball.minX + phase * d / 2, y: ball.minY, width: d / 2, height: d).fill()
        NSGraphicsContext.restoreGraphicsState()
        let ring = NSBezierPath(ovalIn: ball.insetBy(dx: 0.6, dy: 0.6))
        ring.lineWidth = 1.2
        ink.setStroke()
        ring.stroke()
    }

    /// A working line redraws its ball ~30×/s while it is on screen.
    private var ballTimer: Timer?
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        ballTimer?.invalidate()
        ballTimer = nil
        guard window != nil, choice.busy, !(choice.tty ?? "").isEmpty else { return }
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.needsDisplay = true }
        RunLoop.main.add(t, forMode: .common)
        ballTimer = t
    }

    /// Terminal.app's own icon, drawn once — what a session row stands behind.
    private static let terminalIcon: NSImage? = {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
        else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }()

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    // The star sits inside the row, so the pointer resting on it is still on the
    // row — which is what keeps the highlight up while he reaches for it, and is
    // why these two are not `mouseEntered`-exclusive.
    override func mouseEntered(with event: NSEvent) {
        onEnter?()
        guard enabled else { return }
        hot = true; setStarHot(true); needsDisplay = true
    }
    override func mouseExited(with event: NSEvent) { hot = false; setStarHot(false); needsDisplay = true }
    /// For `WT_SHOOT_*`: the hand on the line.
    func showHot() { hot = true; setStarHot(true); needsDisplay = true }

    private func setStarHot(_ on: Bool) {
        for v in subviews { (v as? StarButton)?.rowHot = on; (v as? RaiseButton)?.rowHot = on }
    }

    // The app is `.accessory` and never active, so *every* click here is a first
    // mouse. Without this the first one would be spent activating nothing.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { if enabled { onClick?(choice) } }
}

// MARK: - Active Terminals

/// **The first row, which opens a submenu instead of being picked.** A
/// chevron where the other rows have their star, highlighted while the hand is
/// on it *or* its submenu is open — the way a cascading `NSMenu` item stays lit
/// while you are in its child — and dimmed, reading `Active Terminals — none`,
/// when there is nothing running to offer.
final class ActiveRow: NSView {
    private let font: NSFont
    /// *✨ Workspace*'s — the row *Active terminals* drew until 2026-11-20.
    private let label: String
    private let emptyLabel: String
    private var hot = false
    /// nil while the sessions are still being looked for.
    private var items: [SpawnFolderMenu.Choice]?
    var onEnter: (() -> Void)?
    /// *✨ Workspace* only: a click opens a session there instead of the submenu.
    var onClick: (() -> Void)?
    /// Its submenu is up — keeps the highlight after the hand has moved into it.
    var open = false { didSet { if open != oldValue { needsDisplay = true } } }

    private var enabled: Bool { items.map { !$0.isEmpty } ?? true }

    init(frame: NSRect, font: NSFont, label: String, emptyLabel: String) {
        self.font = font
        self.label = label
        self.emptyLabel = emptyLabel
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func update(items: [SpawnFolderMenu.Choice]?) {
        self.items = items
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let lit = enabled && (hot || open)
        if lit {
            NSColor.selectedContentBackgroundColor.withAlphaComponent(0.9).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 1), xRadius: 6, yRadius: 6).fill()
        }
        let ink = lit ? NSColor.white : (enabled ? NSColor.labelColor : NSColor.tertiaryLabelColor)
        let text = NSAttributedString(string: enabled ? label : emptyLabel, attributes: [.font: font, .foregroundColor: ink])
        text.draw(at: NSPoint(x: SpawnFolderMenu.rowInset, y: (bounds.height - text.size().height) / 2))
        guard enabled, let chevron = Self.chevron else { return }
        // Tinted inside an image of its own, for the reason `StarButton.draw`
        // gives: a template drawn straight ignores the fill colour.
        let s = SpawnFolderMenu.starSize
        let box = NSRect(x: bounds.width - SpawnFolderMenu.rowInset - s, y: (bounds.height - s) / 2,
                         width: s, height: s)
        SpawnFolderMenu.tinted(chevron, ink: ink).draw(in: box)
    }

    static let chevron: NSImage? = {
        let config = NSImage.SymbolConfiguration(pointSize: SpawnFolderMenu.starSize - 4, weight: .semibold)
        let image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "submenu")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        return image
    }()

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hot = true; needsDisplay = true; onEnter?() }
    override func mouseExited(with event: NSEvent) { hot = false; needsDisplay = true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    // A click opens it too, for a hand that clicked before it hovered —
    // except on *✨ Workspace*, where it opens a session.
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { if let onClick { onClick() } else { onEnter?() } }
}

// MARK: - Recently closed

/// **A session whose window is gone** (2026-12-05): Terminal's icon, the title
/// it wore on the first line (☠️ when it killed itself), `folder · closed 12 min
/// ago` dimmer under it. Lit under the hand like every row; a click resumes it.
final class ClosedRow: NSView {
    static let height: CGFloat = 40
    static let detailFont = NSFont.systemFont(ofSize: 12)
    private let session: RecentlyClosed.Session
    private let now: Date
    private var hot = false
    var onClick: ((RecentlyClosed.Session) -> Void)?

    init(frame: NSRect, session: RecentlyClosed.Session, now: Date) {
        self.session = session
        self.now = now
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        if hot {
            NSColor.selectedContentBackgroundColor.withAlphaComponent(0.9).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 1), xRadius: 6, yRadius: 6).fill()
        }
        let ink = hot ? NSColor.white : NSColor.labelColor
        let dim = hot ? NSColor.white.withAlphaComponent(0.8) : NSColor.secondaryLabelColor
        var x = SpawnFolderMenu.rowInset
        let s = SpawnFolderMenu.iconSize
        if let icon = Self.terminalIcon {
            icon.draw(in: NSRect(x: x, y: (bounds.height - s) / 2, width: s, height: s))
        }
        x += s + SpawnFolderMenu.iconGap
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let width = bounds.width - x - SpawnFolderMenu.rowInset
        let title = NSAttributedString(string: RecentlyClosed.headline(session),
                                       attributes: [.font: NSFont.systemFont(ofSize: 15), .foregroundColor: ink,
                                                    .paragraphStyle: style])
        let detail = NSAttributedString(string: RecentlyClosed.detail(session, now: now),
                                        attributes: [.font: Self.detailFont, .foregroundColor: dim,
                                                     .paragraphStyle: style])
        let th = title.size().height, dh = detail.size().height
        let gap: CGFloat = 1
        let base = (bounds.height - th - dh - gap) / 2
        detail.draw(with: NSRect(x: x, y: base, width: width, height: dh),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        title.draw(with: NSRect(x: x, y: base + dh + gap, width: width, height: th),
                   options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    private static let terminalIcon: NSImage? = {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
        else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }()

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hot = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hot = false; needsDisplay = true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { onClick?(session) }
}

// MARK: - The ghost

/// **The rows before the sessions are known** (2026-11-20): grey rounded bars
/// where the names will be, a lighter sheen sweeping across them left to right
/// — the loading skeleton a feed draws. `draw` paints the bars (so
/// `WT_SHOOT_MENU`'s `cacheDisplay` sees them); the sheen is a gradient layer
/// masked to the same shapes. Never hit: the menu's hover still lands on its root.
final class GhostView: NSView {
    struct Bar { let rect: NSRect; let radius: CGFloat }
    private let bars: [Bar]
    private let sheen = CAGradientLayer()

    init(frame: NSRect, bars: [Bar]) {
        self.bars = bars
        super.init(frame: frame)
        wantsLayer = true
        autoresizingMask = [.width, .height]
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.labelColor.withAlphaComponent(0.12).setFill()
        for bar in bars {
            NSBezierPath(roundedRect: bar.rect, xRadius: bar.radius, yRadius: bar.radius).fill()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil, let layer, sheen.superlayer == nil else { return }
        var light = NSColor.white.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            light = NSColor.labelColor.withAlphaComponent(0.16).cgColor
        }
        let clear = light.copy(alpha: 0) ?? light
        sheen.frame = bounds
        sheen.colors = [clear, light, clear]
        sheen.startPoint = CGPoint(x: 0, y: 0.5)
        sheen.endPoint = CGPoint(x: 1, y: 0.5)
        let path = CGMutablePath()
        for bar in bars {
            path.addRoundedRect(in: bar.rect, cornerWidth: bar.radius, cornerHeight: bar.radius)
        }
        let mask = CAShapeLayer()
        mask.frame = bounds
        mask.path = path
        sheen.mask = mask
        layer.addSublayer(sheen)
        let sweep = CABasicAnimation(keyPath: "locations")
        sweep.fromValue = [-0.35, -0.175, 0]
        sweep.toValue = [1, 1.175, 1.35]
        sweep.duration = 1.0
        sweep.repeatCount = .infinity
        sheen.add(sweep, forKey: "sweep")
    }
}

// MARK: - The star

/// **The pin, as a thing to click.** A subview rather than a region tested
/// inside `FolderRow.mouseUp`, because the two clicks mean opposite things —
/// one opens a session and dismisses the menu, the other rearranges the menu and
/// keeps it up — and a hit test that got the boundary wrong by two points would
/// start a session he did not ask for. A subview cannot get it wrong: the window
/// server decides.
///
/// An unpinned row's star is **dim but always drawn**, never revealed on hover.
/// It is the only thing on this menu that has to be *discovered*, and a control
/// that appears when the pointer is already on it is one he has to find by
/// accident first.
private final class StarButton: NSView {
    private let pinned: Bool
    var onClick: (() -> Void)?
    /// Whether the row underneath is highlighted, which flips the ink the way
    /// the row's own text flips.
    var rowHot = false { didSet { if rowHot != oldValue { needsDisplay = true } } }

    init(frame: NSRect, pinned: Bool) {
        self.pinned = pinned
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        guard let image = SpawnFolderMenu.star(filled: pinned) else { return }
        // Filled reads as a state and hollow as an offer, so the hollow one is
        // additionally held back in weight — otherwise five equally solid
        // outlines below the line look like five half-pinned projects.
        let ink: NSColor = rowHot ? .white
            : (pinned ? .labelColor : NSColor.labelColor.withAlphaComponent(0.35))
        // **The tint has to happen inside an image of its own.** A template
        // image drawn straight ignores the fill colour, and the obvious repair —
        // draw it, then `fill(using: .sourceAtop)` over the same rectangle —
        // paints the *whole box*, because the destination it composites against
        // is the row and the blur behind it, both opaque. The stars came out as
        // five solid squares. `NSImage(size:flipped:)` hands the handler a
        // transparent backing of its own, so `.sourceAtop` there can only reach
        // the glyph's own pixels.
        let box = NSRect(origin: .zero, size: bounds.size)
        let tinted = NSImage(size: box.size, flipped: false) { rect in
            image.draw(in: rect)
            ink.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        tinted.draw(in: box)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { onClick?() }
}

// MARK: - The 🤲 on a session line (2026-11-20)

/// **A 🤲 (a rounded square until the same afternoon) where a folder row has its star: a click brings that
/// terminal to the front** (Victor: *"un simbol … să fie ca un pătrat cu colțuri
/// rotunjite, care să mi-l aducă în față dacă apăs pe el"*). Drawn, a subview of
/// the row for the star's reason (two clicks that mean different things never
/// share one hit test), dim like the hollow star until the row or it is under
/// the hand.
final class RaiseButton: NSView {
    var onClick: (() -> Void)?
    /// The hand arriving on / leaving the 🤲 — its line hands the highlight over.
    var onHover: ((Bool) -> Void)?
    var rowHot = false { didSet { if rowHot != oldValue { needsDisplay = true } } }
    private(set) var hot = false

    /// **🤲, not a drawn ▢** (same day, Victor: *"instead of the box, put a hand
    /// offering"*) — the session held out to him. An emoji keeps its own colours,
    /// so the dim-until-hovered of the star is an alpha, not an ink.
    static let glyph = "🤲"

    /// **Hovered, it wears the menu's highlight and grows** (2026-12-05): the blue
    /// pill the line gives up (`FolderRow.raiseHot`), the glyph a third larger —
    /// the click about to happen is unmistakably this one, not the session's.
    /// **Grey until the hand is on it, the line's hover included** (2026-12-06,
    /// Victor: *"să rămână mâinile gri când e selectat rândul. Să devină colorate
    /// și mai opace când mouse-ul e pe ele"*): its colours are the hover's.
    override func draw(_ dirtyRect: NSRect) {
        let glyphSide = min(SpawnFolderMenu.starSize, bounds.height)
        if hot {
            NSColor.selectedContentBackgroundColor.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2.4, yRadius: bounds.height / 2.4).fill()
        }
        let side = glyphSide * (hot ? 1.45 : 1.2)
        let box = NSRect(x: (bounds.width - side) / 2, y: (bounds.height - side) / 2, width: side, height: side)
        let image = hot ? Self.colour : Self.grey
        image.draw(in: box, from: .zero, operation: .sourceOver, fraction: hot ? 1 : (rowHot ? 0.75 : 0.5))
    }

    /// The 🤲 drawn once into an image, and its greys (`ProjectIcons.grey`).
    private static let colour: NSImage = {
        let side: CGFloat = 64
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let text = NSAttributedString(string: glyph, attributes: [.font: NSFont.systemFont(ofSize: side * 0.78)])
            let size = text.size()
            text.draw(at: NSPoint(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2))
            return true
        }
    }()
    private static let grey: NSImage = ProjectIcons.grey(colour)

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hot = true; needsDisplay = true; onHover?(true) }
    override func mouseExited(with event: NSEvent) { hot = false; needsDisplay = true; onHover?(false) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { onClick?() }

    /// For `WT_SHOOT_RAISE_HOT`: the state the hand on it draws.
    func showHot() { hot = true; needsDisplay = true; onHover?(true) }
}

// MARK: - Looking at it

/// **Draw the menu into a PNG and quit** — `WT_SHOOT_MENU=/tmp/menu.png`.
///
/// This panel was `sharingType = .none` until 2026-11-20 (it is `.readOnly` now,
/// out of the shutter's frames only), so **no screen capture could contain it**: the one route to seeing
/// a layout change was to make a spawn dictation and look with your own eyes,
/// inside three and a half seconds, at a menu that then faded. That is the same
/// problem `docs/overlay-states.html` was built to solve for the chip, and the
/// same answer — the real views drawing themselves — minus the catalogue, since
/// this one has a single layout rather than 36 states.
///
/// It paid for itself immediately: the star came out as five solid squares (see
/// `StarButton.draw`), which is invisible in code review and obvious in a
/// picture.
extension SpawnFolderMenu {
    /// **With the *Active Terminals* submenu open** (2026-09-23), hung where
    /// `openSubmenu` hangs it and the first row lit as it is while the hand is
    /// in the submenu — the state the new row exists for. The sessions are this
    /// Mac's real ones, looked for the way the menu looks for them; with none
    /// running the picture is the dimmed `Active Terminals — none` row alone.
    static func shoot(to path: String) {
        rendered = rows()
        // The scan is waited for here: the picture is of the menu once it has.
        WorkspaceFolders.adopt(WorkspaceFolders.scan())
        workspace = workspaceSections()
        // No panel to fill later here, so the sessions are asked for up front —
        // the picture is of the menu once they have landed.
        boundTTY = ProcessInfo.processInfo.environment["WT_SHOOT_BOUND"]
        allSessions = TerminalBinding.activeAgentSessions()
        closed = RecentlyClosed.scan()
        regroup()
        let list = build(size: measure())
        var submenu: NSView?
        // `WT_SHOOT_GHOST=1`: the menu as it opens, before the sessions land.
        let showGhost = ProcessInfo.processInfo.environment["WT_SHOOT_GHOST"] == "1"
        if showGhost { ghost(list) }
        // `WT_SHOOT_RAISE_HOT=1`: the hand on the first session line's 🤲 (2026-12-05).
        if ProcessInfo.processInfo.environment["WT_SHOOT_RAISE_HOT"] == "1",
           let line = list.subviews.compactMap({ $0 as? FolderRow }).last(where: { row in row.subviews.contains { $0 is RaiseButton } }),
           let button = line.subviews.compactMap({ $0 as? RaiseButton }).first {
            line.showHot()
            button.showHot()
        }
        // `WT_SHOOT_MAX_HEIGHT=<pt>`: a screen that short — the rows scrolled,
        // the ▼ drawn (2026-11-20).
        let maxHeight = ProcessInfo.processInfo.environment["WT_SHOOT_MAX_HEIGHT"]
            .flatMap { Double($0) }.map { CGFloat($0) } ?? .greatestFiniteMagnitude
        let menu = frame(list, maxHeight: maxHeight)
        let size = menu.frame.size
        var canvas = size
        // The sessions are lines of the menu itself (*Active terminals* is
        // gone, 2026-11-20); `WT_SHOOT_WORKSPACE=1` draws *Workspace ›* open.
        let showWorkspace = ProcessInfo.processInfo.environment["WT_SHOOT_WORKSPACE"] == "1"
        // `WT_SHOOT_CLOSED=1` draws *💀 Recently closed ›* open (2026-12-05).
        let showClosed = ProcessInfo.processInfo.environment["WT_SHOOT_CLOSED"] == "1"
        let owner: NSView? = showGhost ? nil : showClosed ? closedRow : showWorkspace ? workspaceRow : nil
        if let row = owner {
            setOpen(row, true)
            let screenHeight = NSScreen.main?.visibleFrame.height ?? 1000
            let sub = row === closedRow
                ? buildClosedSubmenu(closed, maxHeight: screenHeight)
                : buildWorkspaceSubmenu(workspace, maxHeight: screenHeight)
            // Right of the menu, its first row level with *Active Terminals* —
            // `openSubmenu`'s geometry, in the menu's own coordinates.
            let top = row.convert(row.bounds, to: menu).maxY + pad
            let origin = NSPoint(x: size.width - 2, y: top - sub.frame.height)
            let low = min(0, origin.y)
            sub.setFrameOrigin(NSPoint(x: origin.x, y: origin.y - low))
            menu.setFrameOrigin(NSPoint(x: 0, y: -low))
            canvas = NSSize(width: origin.x + sub.frame.width,
                            height: max(size.height, top) - low)
            submenu = sub
        }
        let root = NSView(frame: NSRect(origin: .zero, size: canvas))
        root.wantsLayer = true
        root.addSubview(menu)
        if let submenu { root.addSubview(submenu) }
        guard let rep = root.bitmapImageRepForCachingDisplay(in: root.bounds) else { return }
        root.cacheDisplay(in: root.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
        }
    }
}
