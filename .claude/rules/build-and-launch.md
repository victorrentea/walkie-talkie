---
paths:
  - "build-app.sh"
  - "Sources/WalkieTalkie/main.swift"
  - "Sources/WalkieTalkie/SingleInstance.swift"
  - "Sources/WalkieTalkie/Relaunch.swift"
  - "Sources/WalkieTalkie/QuitGate.swift"
  - "relay-restart.sh"
  - "safe-restart.sh"
  - "tools/restart_gate.py"
  - "assets/**"
---

# Build, install and launch

Rules for `build-app.sh`, the icon it generates from `assets/`, what `main.swift` does before
`NSApplication.shared`, the single-instance and restart discipline, and the two places the old
name `wispr-relay` survives.
Full history and reasoning: docs/journal.md — see the sections named after each rule below.

## Diagnosing a stale bundle

- **Read the bundle, not the repo, when a fix "did not take":
  `find "/Applications/Walkie Talkie.app" -type f`.** On 2026-08-28 three faults were reported
  separately — ⌘⌃D no longer bound a terminal (macOS's "look up in dictionary" took it), Local
  Whisper refused with `cannot import mlx_whisper`, the menu bar showed an old glyph — and had one
  cause: the installed app predated three commits (`e635128`, `584ecd2`, the icon assets) while the
  working tree was clean at HEAD. The ⌘⌃D one looks exactly like an OS shortcut winning a fight; it
  isn't — **nobody was claiming the key**. A Resources folder without `walkie-idle.png` dates the
  build older than the icons.
  → journal: *A stale bundle in /Applications is three bugs at once*
- **A fresh bundle can still be the wrong bundle: there is a second worktree** (2026-09-21).
  `/Applications/Walkie Talkie.app` was **newer than every commit on master** (installed 10:16,
  the last halo commit 09:11) and still had none of the halo work — Victor's *"în continuare nu
  văd efectul … pe dictarea Wispr Flow"*. `git worktree list` says why: `~/workspace/walkie-talkie-projectm`
  is a live checkout of this repo on `projectm`, six commits behind master, and a `./build-app.sh`
  run there installs over the same `/Applications` path with no trace of where it came from. One
  `.app`, two trees that write it, last writer wins.
  **The test is the binary, not the timestamp:** `strings -a "/Applications/Walkie Talkie.app/Contents/MacOS/Walkie Talkie"
  | grep "<a string only the new code has>"` — here `Wispr Flow's own`, a menu title — answers *is
  my change in there* in one line, where the mtime answered *somebody built something*.
  Then rebuild from the tree the feature is in and say so, because the other session will build again.
- **Source mtimes lie.** `build-app.sh` copies with `cp`, so every file in the bundle carries the
  *install* time whatever its contents. The build stamp in the menu exists because "am I running
  what I just built?" had no answer anywhere in the app.
  → journal: *A stale bundle in /Applications is three bugs at once*

## Two builds into /Applications leave an app with no identity (2026-09-21)

- **The bundle is assembled beside /Applications and swapped in whole; a lock keeps a second
  build out.** Three worktrees of this repo exist (`walkie-talkie`, `-projectm`,
  `-state-machine`) and each carries this script, so two runs into the same `/Applications`
  path is not hypothetical — on 2026-09-21 two of them interleaved over three minutes and
  what was left had **no `Contents/Info.plist` at all**, a signature made at 13:16:57 with
  the executable copied in at 13:17:02 and the preset packs at 13:17:45, i.e. resources added
  after sealing. The assembly window used to be the whole two minutes of `cp`; it is now one
  `mv`.
- **No Info.plist means no bundle identifier, and TCC then falls back to the executable
  path.** This is the same end state as launching the app by its path (the section below),
  reached without launching anything by its path — and it is worth separating, because the
  rule below was read as *the only* way to get a path row and it is not. Two tells in
  `codesign -dv`, both present that day: `Identifier=Walkie Talkie` (codesign defaults to the
  executable's **file name** when it cannot read a plist) and **`Info.plist=not bound`**.
- **The symptom is the app going completely dead with the checkbox still ticked.**
  `accessibility trusted=false eventTap=false`, no hotkey, no gesture, while System Settings
  shows Accessibility on for a row called "Walkie Talkie" — the *bundle-id* row, which the
  process was no longer being matched to. Nothing in System Settings can fix it; the fix is
  `./build-app.sh`. The startup line now carries `bundle=…` so the question is answered in
  one word instead of a TCC query.
- **`codesign --identifier "$BUNDLE_ID"` is passed explicitly**, so a missing plist can no
  longer be signed over in silence, and **`build-app.sh` verifies before it installs**: the
  plist exists and its `CFBundleIdentifier` matches, `codesign --verify --deep --strict`
  passes, the signed `Identifier=` matches, and the plist is *bound*. A build that fails any
  of them leaves the working app where it is and names the line that failed.
- **The corruption was collateral damage from a machine already thrashing.** Each tiny `cp`
  in that window took 10–60 seconds (a jetsam report at 12:40 shows WindowServer at 10.3 GB
  and a Virtualization VM at 12.9 GB on a 64 GB Mac), which is both why two builds overlapped
  so widely and why the Mac had to be shut down with the power button
  (`ResetCounter… Boot faults: btn_rst,finger_reset force_off`). Worth remembering when a
  build "did nothing wrong" and the bundle is still wrong.

## Never launch the installed app by its executable path

- **`open "/Applications/Walkie Talkie.app"` — never
  `"/Applications/Walkie Talkie.app/Contents/MacOS/Walkie Talkie"`**, however much easier the
  second makes reading the log on stdout. macOS keys a privacy grant to a bundle identifier only
  for a process it launched itself; one started by its own path is attributed to the **path**, as a
  second, unrelated application. Found 2026-09-08 with two already on this Mac:

  ```
  kTCCServiceScreenCapture | ro.victorrentea.wispr-relay                              | 0 | 2026-08-15
  kTCCServiceScreenCapture | /Applications/Walkie Talkie.app/Contents/MacOS/Walkie…   | 1 | 2026-09-08
  kTCCServiceAppleEvents   | ro.victorrentea.wispr-relay            → com.apple.Terminal | 0 | 2026-08-15
  kTCCServiceAppleEvents   | /Applications/Walkie Talkie.app/Contents/MacOS/Walkie…  → com.apple.Terminal | 1 | 2026-08-28
  ```

  `client_type` is the whole story: `0` is a bundle id, `1` is a path. System Settings showed
  **two rows both called "Walkie Talkie"**, one with the app's icon and one with the generic
  `exec` icon, each holding Screen Recording of its own — and each revocable independently, so the
  app can lose Screen Recording while a checkbox next to its name is still ticked.
  → journal: *Never launch the installed app by its executable path*
- **The rows are indistinguishable in the UI; the query is the diagnostic.**
  `/Library/Application Support/com.apple.TCC/TCC.db` for Screen Recording and Accessibility,
  `~/Library/Application Support/com.apple.TCC/TCC.db` for Automation and the microphone — readable
  with `sqlite3` from a terminal with Full Disk Access, **neither writable** without root, and
  `tccutil reset` takes a bundle identifier so it cannot name a path row. **Removing one is a click
  in System Settings** (select the row, press `−`), the only route there is.
  → journal: *Never launch the installed app by its executable path*
- **`main.swift` makes it structurally impossible: `relaunchThroughLaunchServicesIfNeeded()`
  runs before `NSApplication.shared` is so much as touched.** If the parent is not launchd (pid 1)
  **and** the executable sits inside a `.app`, it re-execs the bundle through `open -n -a … --args`
  and exits, having asked macOS for nothing. `WT_ALLOW_DIRECT=1` overrides it.
  → journal: *Never launch the installed app by its executable path*
- **Development runs are untouched** — that is why the test is the bundle, not the parent alone:
  `swift build` puts the binary in `.build`, which is not a `.app` and has no bundle identity to be
  mistaken for. `RELAY_SHOOT` and `docs/shoot-overlay-states.sh` run exactly as before.
  → journal: *Never launch the installed app by its executable path*

## Only the installed bundle registers as a login item (2026-09-12)

- **`startAtLogin()` returns unless `Bundle.main.bundleURL` ends in `.app`.** The debug binary
  (`RELAY_SHOOT`, `WT_SHOOT_*`, any `.build/debug/WalkieTalkie` run) is ad-hoc signed with a new
  cdhash per build, so `SMAppService` saw a new app each time and registered it — 32 stray
  `WalkieTalkie` login items in `sfltool dumpbtm`, and a *"Login Item Added — WalkieTalkie"*
  banner on every rebuild. The banner names the executable (no space), which is how to tell a
  debug registration from the installed app's. → journal: *Only the installed bundle is a login
  item (2026-09-12)*
- **Stray rows are removed by hand** (System Settings → General → Login Items & Extensions, the
  `WalkieTalkie` rows). `SMAppService` can only unregister the running app; `sfltool resetbtm`
  resets every login item on the Mac.

## The app icon and the build stamp

- **The icon is generated at build time from `assets/walkie-bound.png` (the device in its orange
  ring) by `assets/make-appicon.swift` + `iconutil` — never a committed `.icns`.** The PNG stays
  the single source of truth; the ring is what makes the icon findable at 32 px in a folder of a
  hundred (*"iconul app sa fie cu cercul portocaliu in jur, ca originalul"*, 2026-08-28). The
  bundle is `touch`ed afterwards or Finder and the Dock keep serving the cached old picture.
  → journal: *The app icon and the build stamp*
- **Touching the bundle is not enough for the Dock: delete `com.apple.dock.iconcache` (darwin
  user cache dir) and restart the Dock — only when the `.icns` checksum changed.** Measured the
  day the grid inset landed: the installed `.icns` and `NSWorkspace.iconForFile:` were new while
  the Dock went on painting the old tile across a `killall Dock`; that file survives a Dock
  restart. A Dock restart is a visible flicker and the script runs on every build, hence the
  `shasum` compare. Verified by capturing the Dock: 72 px against a neighbour's 76.
  → journal: *The app icon and the build stamp*
- **The tiles are inset to Apple's icon grid: 790/1024.** `sips -Z` scales to *fill* and the PNG
  fills its canvas corner to corner, so until 2026-09-07 the ring was drawn at the full Dock slot
  and read visibly fatter than its neighbours (spotted in the Dock and ⌘-Tab). Measured on this
  Mac, not taken from the HIG: Finder's and Chrome's bodies are **824** across on a 1024 canvas
  (80.5 %; the 83.6 % an alpha bounding box reports is drop shadow), and a **circle** gets the
  smaller slot, **790** (77.1 %), because at equal width a disc reads as the larger object. Victor
  Addons, circular, sits at 77.0–78.1 %.
  → journal: *The app icon and the build stamp*
- **The padding cannot live in the artwork.** `walkie-bound.png` is *also* the 19 pt menu bar
  icon, which has no grid and must not be inset. One source of truth, two framings.
  → journal: *The app icon and the build stamp*
- **Swift, not a `sips` loop and not Python.** `sips` cannot pad with transparency (`--padColor`
  takes an opaque RGB triple); CoreGraphics from Python needs PyObjC, which `/usr/bin/python3` does
  not have; the Swift toolchain is already a hard dependency of `build-app.sh`.
  → journal: *The app icon and the build stamp*
- **The build stamp is the executable's own mtime, not a constant stamped into the source.**
  Addons seds a `BUILD_TIME` literal into a tracked Swift file on every build, which dirties the
  tree and lands in commits as noise; the file date says the same thing for free, cannot go stale,
  and works for a plain `swift build`. Read once a session, on the About row.
  → journal: *The app icon and the build stamp*

## Activation policy and the Dock tile

- **The app is `.regular` since 2026-09-07 — `setActivationPolicy(.regular)` in `main.swift`, no
  `LSUIElement` in the plist `build-app.sh` writes.** The Dock tile is the escape hatch: ⌥-click →
  **Force Quit** is the gesture his hands know, and an `.accessory` app's only ways out of a hang
  were Activity Monitor or a `pkill` in a terminal — possibly the very terminal the relay was
  typing into (2026-09-07, the deadlock).
  → journal: *The Dock tile is the escape hatch*
- **Nothing calls `NSApp.activate`.** The overlay and the Gesture Guide (`GestureGuide`, the About panel `AboutWindow` until 2026-11-12) are
  `.nonactivatingPanel`s; the Prompt Log opens a page in the browser. The one change is that a click on
  the tile makes the app frontmost — so `main.swift` installs a minimal main menu (About, Hide,
  Quit ⌘Q); a `.regular` app with no `mainMenu` shows an empty menu bar, which reads as a broken
  app.
  → journal: *The Dock tile is the escape hatch*
- **The "never becomes key" comments (`SpawnFolderMenu`, `RelayWindow`, `GestureGuide`) are still
  right in spirit.** Each is about a mouse monitor or a click-through: the app is never frontmost
  *by its own doing*, so every click still arrives at a background app and counts as a first click.
  Clicking the Dock tile is the deliberate exception, ending in Force Quit or ⌘Q.
  → journal: *The Dock tile is the escape hatch*

## The bundle id and the legacy home

- **The bundle id stays `ro.victorrentea.wispr-relay`** — and with it the Caches path and the
  dispatch-queue labels. macOS keys Accessibility, Screen Recording and the microphone to that
  string plus the signing identity; changing it costs three grants re-ticked by hand on an app
  whose job is to be running before Victor starts talking. `build-app.sh` says so beside the line,
  because it is exactly the inconsistency a later reader would tidy up.
  → journal: *The rename, and the two places the old name survives*
- **`~/.wispr-relay` is merged into `~/.walkie-talkie` on first launch (`Outbox.adoptLegacyHome`)
  — a merge, not a rename.** It holds the voice corpus, 300 MB of Victor's speech paired with
  transcripts, the one thing that cannot be regenerated. The VS Code extension and the skill's
  `install.sh` create `~/.walkie-talkie/` before the first renamed relay runs, so a rename-if-absent
  would have skipped itself forever. Each entry moves only when the destination lacks one of that
  name; directories present on both sides are merged one level down; nothing is overwritten.
  → journal: *The rename, and the two places the old name survives*
- **A `--home` override skips the merge, checked rather than assumed.** Without the guard a test
  instance would drag the real corpus into a scratch directory.
  → journal: *The rename, and the two places the old name survives*
- **`IDEBridge` reads both registries** — an extension host keeps the code loaded when its window
  opened, and an unreloaded window would otherwise fall back to a blind paste.
  → journal: *The rename, and the two places the old name survives*

## Restarting the installed app

- **There is never more than one overlay: `SingleInstance.enforce()` terminates every other copy
  (by bundle id, or by executable path for a copy out of `.build`) and waits for it to go.** Two
  would tap the same shortcuts, open the microphone on the same gesture and relay into different
  outboxes. The newest launch wins.
  → journal: *The overlay's states are photographed, and the page is part of the change*
- **`./relay-restart.sh` and `docs/shoot-overlay-states.sh` stand the installed app down through
  `SingleInstance` and put it back — and both obey Victor's rule:** *"niciodată să nu mai dai
  restart la Walkie Talkie … în dictare — oprești și aștepți să se termine dictarea, să se
  livreze, abia apoi faci restart"*, then *"legat dar nu în dictare poți să-l restartezi totuși,
  ideal ar fi să-l re-legi la același terminal automat"*. A dictation in flight is a stop; a
  binding is a thing to put back. It cost one on 2026-09-09, when the shoot script restarted the
  app while he was bound.
  → journal: *Restarting keeps the binding, and never interrupts a sentence (2026-09-09)*
- **Both facts come from `~/.walkie-talkie/bound-tty`, read before anything stands the app down**
  (launch clears it): absent unbound, `ttysNNN` bound, `ttysNNN listening` while the microphone is
  open. One `cat`, written from the two switches that own those facts.
- **…and read again once the process is gone** (2026-09-26, TD12). An app quitting while
  `.replacing` is fresh leaves the binding it had **at quit** in the file (every other quit still
  removes it); `relay-restart.sh` prefers that to the pre-SIGTERM read, so a bind made while the quit
  was deferred for a sentence is the one put back. For tmux the line is `ttysNNN %N` and the script
  posts `{"tty","pane"}` (TD13) — `relay_bound_pane`.
- **A restore is never a deliberate bind** (2026-09-26, TD5, TD6): `picker.onBindTTY`,
  `restoreBinding` and `adoptSpawnedWindow` call `showBound(_, deliberate: false)`, so a restore or
  a spawned window arriving mid-sentence never takes back `pasteMode` or `spawnPending`.
  → journal: *Restarting keeps the binding, and never interrupts a sentence (2026-09-09)*
- **Wait for `busy == false`, then `QUIET_AFTER_DELIVERY` (5 s) after the last ended dictation.**
  `GET /test/state.busy` is `AppDelegate.restartBlockers`. `tools/restart_gate.py`, tested by
  `evals/test_restart_gate.py`.
- **…on every engine, and five seconds after his hands** (2026-09-28, after a restart at 18:39:14
  landed while he was dictating — *"restart is only possible after 5 secs of inactivity after the
  last insert of text"*). `restartBlockers` also carries the local fallback, the sentence queue,
  the live caption, another engine's microphone and **Wispr Flow's own** — its microphone
  (`wisprMicOpenNow`) and a History row still `NULL`/`processing`/`raw_transcript` under 60 s old
  (`RestartGate`, tested by `RestartGateTests`); `restart_gate.py` reads the same from
  `wisprLive` and from `flow.sqlite` itself, so an older build is gated too. `/test/state` has
  `lastInputAt` (the tap's stamp and the HID system's clock — keys, buttons, drags, wheel, never a
  plain move), `lastInsertAt` (delivery, own clipboard write, Wispr's finished row) and
  `lastDictationEdgeAt`; the gate wants `QUIET_AFTER_DELIVERY` (5 s) since the last ended
  dictation. **His hands do not hold it** (21:20 the same day: *"there should only be 5 seconds
  since the last ended dictation for the walkie deploy to be authorized to happen"*): the 5 s of
  no key/click/scroll added at 18:39 is gone, `lastInputAt` is read for the logs only. The Wispr
  checks are not in `quitBlockers`: ⌘Q and the Dock tile's click are his own. **A harness run
  holds the gate too** (21:26 the same day: an install landed between two sentences of a desk run
  and the relay came back on the run's engine, bound to its witness tab): a live pid in
  `~/.walkie-talkie/wispr-loop.lock` keeps `wait` closed.
- **Never swap the bundle under the running app** (2026-09-28). `relay-restart.sh --build` swapped
  it at 19:54:13 and then correctly waited on the gate — and for those seven minutes the running
  app's on-disk bundle no longer matched its code signature: every AppleEvent to Terminal was
  refused (*"Terminal.app would not name its front tab's tty"*, seven binds by Victor). Now
  `--build` runs `build-app.sh --stage-only` (signed, verified, in `~/.walkie-talkie/staging/`) and
  `--swap-staged` only after the gate and the quit, right before the relaunch; the swap moves the
  bundle beside `/Applications`, re-verifies it, then renames old aside / new in. The gate logs
  *bundle already replaced under the running app* when the executable is newer than the process.
- **An app that does not answer is refused, never restarted** (2026-09-28, superseding *a relay
  silent for a minute is wedged — go ahead*). The gate waits, and at 60 s exits 4 with a note for
  the operator; `--force` (relay-restart.sh and the gate) goes past that one refusal only, asks a
  human at a terminal to type `force`, and still waits for Wispr and his hands.
- **Every stand-down goes through the gate**: `relay-restart.sh` (`--build` stages ungated and swaps
  only after the quit), `docs/shoot-overlay-states.sh` (`relay_wait_idle` before the shoot binary's
  `SingleInstance` stands the app down), `helpers/wispr_loop.py`'s *Wispr alone* (the gate before
  its `pkill`, outside the `try` whose `finally` opens the app), TD12 (`relay-restart.sh --dry-run`
  before its own SIGTERM). Not gated, on purpose: `build-app.sh` (swaps the bundle, never touches
  the process), `tools/vm-lab.sh deploy` (the guest's app), the Dock tile (his click; waits on
  `restartBlockers`), the `relay` skill's `install.sh` / `start.sh` (his own `/relay`).
- **Audio staged for Recover blocks a restart, not a quit** (TL18, 2026-09-26 batch 6): a launch
  wipes `cancelled/`, so `restartBlockers` carries `audio staged for Recover (N s left)` for the five
  minutes (`cancelledGrace`) or until it is recovered — the gate, the Dock tile. `quitBlockers` (the
  same list without it) is what `applicationShouldTerminate` waits for. `restart_gate.py` also reads
  `state.recoverable` directly, so a build from before the fix is gated too; `--dry-run` exits 3 at
  `--max-wait` while it is staged.
- **A quit mid-sentence is refused and retried, never `.terminateLater`** (`QuitGate`): SIGTERM is
  routed through `applicationShouldTerminate`; `SingleInstance.enforce()` waits while the older
  instance keeps `.quit-deferred` fresh. `RELAY_SHOOT` / `WT_QUIT_NOW=1` quit at once.
  → journal: *Restarting keeps the binding, and never interrupts a sentence (2026-09-09)*
- **The restore addresses a tty (`POST /bind {"tty"}`), never the front window, never a toggle,
  no flight, no flash.** At the end of a build the frontmost window is whatever the build was
  watched in.
  → journal: *Restarting keeps the binding, and never interrupts a sentence (2026-09-09)*
- **The retry waits ten seconds for an answer (`curl -m 10`), not one.** A bind is one to two
  `osascript` round trips and the route answers only when finished; `-m 1` timed out on a bind that
  had **succeeded**, the loop bound again and again — seven re-binds over 70 seconds after one
  restart, one stealing a binding Victor had made by hand, another redirecting a caret dictation.
  The retry is for a port not open yet, which fails in milliseconds; it must never fire against a
  bind still running.
  → journal: *Restarting keeps the binding, and never interrupts a sentence (2026-09-09)*
- **A `.keystroke` target has no tty and cannot be restored**; the script says so and the app runs
  either way.
  → journal: *Restarting keeps the binding, and never interrupts a sentence (2026-09-09)*

- **A second Quit goes at once, and a quit let through is gone in 2 s** (2026-11-22, `QuitGate.verdict`,
  `QuitGateTests`). 13:56 that day: a Quit deferred behind two sentences that could never land (their
  microphone had not opened), a SIGTERM 58 s later refused the same way, the 10 min ceiling far off —
  SIGKILL. Now any new ask (menu, ⌘Q, SIGTERM) ≥ `insistAfter` 1 s after the first deferral is let
  through (`quit: asked again N s into the wait — … is given up`; flash `↻ quitting after this
  sentence — Quit again to leave now`), and every `.terminateNow` arms `QuitGate.armHardExit`: a
  background thread `_exit(0)`s 2 s later whatever `applicationWillTerminate` is waiting on. The
  first ask still waits for a sentence, as before. `relay-restart.sh` is unchanged.
- **A Quit or a Dock restart with the microphone open ends the sentence first** (2026-10-09, `closeMicrophoneToLeave`): the words are delivered the ordinary way, then the app goes. Waiting was right for words in flight and wrong for an open microphone, which nothing closes — the deferred quit's ceiling is 10 min. `relay-restart.sh` is unaffected: its gate never lets it ask while anything is busy.

## A click on the Dock tile is a restart (2026-09-14)

- **`applicationShouldHandleReopen` restarts the app and returns `false`** (Victor: *"When I open
  the walkie-talkie again from the sidebar in macOS, it should restart it rather than refocus on
  it"*). There was nothing to refocus *to* — the overlay is a `.nonactivatingPanel` already on
  screen whatever is frontmost — and the tile's other two uses are ⌥-click → Force Quit and the
  restart after a build. `false` declines the default reopen, because the app is on its way out.
  → journal: *The Dock tile restarts it (2026-09-14)*
- **It obeys both halves of the 2026-09-09 rule, exactly**, and it can answer the first one
  properly rather than by sleeping: `listening || settling || phase.isWaitingForWords ||
  overlay.isHoldingPrompt` is the gate's `busy`, asked in-process. The click flashes
  `↻ restarting after this sentence` once and waits with **no ceiling**.
  → journal: *The Dock tile restarts it (2026-09-14)*
- **The tty travels in `~/.walkie-talkie/.rebind`, not in `bound-tty`** — that file is cleared at
  quit *and* at launch. Written by `Relaunch.stashBinding` before anything stands the instance
  down, taken exactly once by the instance that comes up, time-boxed at 60 s. The restore is
  `bind(tty:)` off the main thread, three attempts a second apart, no toggle, no flight, no flash.
  → journal: *The Dock tile restarts it (2026-09-14)*
- **`open -g -n`, never a `pkill` and a launch.** `-n` is `main.swift`'s own argument: LaunchServices
  starts the replacement, so the grants stay keyed to the bundle id, and `SingleInstance.enforce()`
  in the newcomer both kills this instance and writes `.replacing`, so no `session_end` reaches the
  agent. **`-g` is load-bearing**: a Dock click activates the app on the way in, and without it
  `open` hands the front to the replacement as well — a restart that ends with the relay sitting in
  front of the terminal he was typing in. The process arguments travel with it, so a `--home`
  instance restarts as itself.
  → journal: *The Dock tile restarts it (2026-09-14)*
- **Testable from a desk: `open "/Applications/Walkie Talkie.app"` on the running app sends the
  same reopen event the Dock does.** 1.3 s from the click to a re-bound relay.
  → journal: *The Dock tile restarts it (2026-09-14)*

## The photo run sits beside the installed app and must not touch it (2026-10-21)

- **`RELAY_SHOOT` (`docs/shoot-overlay-states.sh`) is a second live process, not a replacement.**
  `SingleInstance` matches by bundle id or executable path, and `.build/debug/WalkieTalkie` has
  neither in common with the installed app (`bundle=<none>`), so nothing was ever stood down.
  2026-10-21 17:07:18–45: the shooter's tap — newest, so first in the session chain — took
  Victor's 🔼 / 🔼 ↑ / 🔼 ← for the whole shoot and recorded him with *its* engine (ElevenLabs)
  on windows parked off-screen; the installed app logged nothing from 17:07:11 to 17:07:45.
  Then the script's "put it back" `open -g` hit the still-running app as a **reopen event =
  Dock-tile restart** (every shoot since 10-15 is followed ~1 s by `↻ restart asked from the
  Dock tile`). Victor: *"I was pressing the dictation and had to restart"*.
- **Under `RelayWindow.shooting`: no event tap, no Accessibility flash, no `Outbox.send`, no
  `publishBound`, no `FromWalkieDevice.set`, no `markPrompting`** — the shooter quit used to
  write `session_end` into the real outbox, clear `bound-tty`, and turn "From Walkie" off under
  the running relay. The script no longer waits for idle, reads the binding or reopens the app.
- **`relay.log` is opened `O_APPEND`.** It was a seek-to-end once, so two processes wrote at
  their own offsets over each other's lines (the shoot's lines started mid-stamp, `0-21 17:07:18`).

## Do not

- Do not launch `/Applications/Walkie Talkie.app` by its executable path, and do not remove
  `relaunchThroughLaunchServicesIfNeeded()` from in front of `NSApplication.shared`.
- Do not commit an `.icns`, put grid padding into `walkie-bound.png`, or replace the Swift icon
  script with `sips`.
- Do not sed a build time into a tracked source file.
- Do not change the bundle id `ro.victorrentea.wispr-relay`.
- Do not turn `adoptLegacyHome` into a rename-if-absent, and do not let it run under `--home`.
- Do not restart the installed app while `bound-tty` says `listening`, and do not restore a
  binding with a one-second curl timeout.
- Do not let the Dock tile's restart take the front: `open` without `-g` leaves the replacement
  frontmost over whatever he was typing in.

## A crash opens its own investigator (2026-10-26)

- **`CrashAgent.checkAtLaunch()`** (Victor: *"ridică automat un debug agent după orice crash walkie
  de acum"*): at every launch, the newest `~/Library/Logs/DiagnosticReports/Walkie Talkie-*.ips`
  newer than `<home>/crash-seen` opens a Claude Code session in `~/workspace/walkie-talkie`
  (`WT_REPO` overrides) through `SpawnTerminal.launchClaude` — tiled like a spawn, **not bound** —
  with a brief naming the report and the log. The marker is written before the window opens: one
  report, one agent. Skipped under `RELAY_SHOOT`. Log `💥 … opening a debug session on <name>`.
- **`/test/state` answers `{"ok": false, "quitting": true}` once a quit is under way**
  (`AppDelegate.terminating`): the restart gate polls through the quit, and a snapshot taken
  mid-teardown produced a value `JSONSerialization` aborts on (12:47 that day, pid 71057, SIGABRT
  in `ElementPicker.respond`). **`respond` repairs any non-JSON body and logs its key paths**
  (`🧹 an answer that was not JSON, repaired — …`) instead of aborting — `try?` never catches the
  Objective-C exception it throws. The value that went bad is not known; the next one is logged.

## The gate counts down on the Retina before it says yes (2026-12-18)

Victor: *"display yourself on Retina countdown timer … the gate itself outside of the actual code should
warn. Don't pollute the code of the application."* Once the gate is open, `restart_gate.py wait
--countdown N` holds it open N more seconds (`RELAY_COUNTDOWN`, default 10, `0` = none; none on
`--dry-run`) with `tools/restart-countdown.swift`'s pill at the bottom of the built-in display —
`Walkie Talkie restarting in 10 s`, then `5`, `4` … `1`; click-through, never activating. A sentence
started meanwhile calls it off (`⏸ countdown called off — …; waiting again`, the pill killed by its pid)
and a new one runs at the next quiet. `relay-restart.sh` compiles the pill into `~/.walkie-talkie/bin/`
when the source is newer; no `swiftc` → the countdown runs without it. **Nothing of it is in the app.**
**Never edit `relay-restart.sh` while a run of it is going** — bash reads the file as it runs (a run
finished with `unexpected EOF` after an edit, harmless that time because it was past the relaunch).

