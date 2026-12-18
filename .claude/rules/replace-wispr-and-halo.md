---
paths:
  - "Sources/WalkieTalkie/CaretHalo.swift"
  - "Sources/WalkieTalkie/DropArrow.swift"
  - "Sources/WalkieTalkie/PasteHint.swift"
  - "Sources/WalkieTalkie/WisprWatch.swift"
  - "assets/caret-halo-5x5.png"
---

# Replace Wispr, the halo and the drop arrow

Rules for the caret-paste mode (Replace Wispr), the film halo that rides every dictation
(`CaretHalo`), and the arrow that asks for a place to paste (`DropArrow`).
Full history and reasoning: docs/journal.md — see the sections named after each rule below.

## Replace Wispr: the relay as a way to type

A mode (since 2026-09-02) that turns the relay into a dictation tool for the machine: the
**forward side button** opens and closes the microphone and the words are **pasted at the caret** —
no outbox line, no terminal, no prompt panel, no countdown.

**It has no menu row since 2026-09-14.** `Replace WisprFlow` was replaced in the menu by the
`Engine` picker, on Victor's reading that a checkbox named after another app says *that app: yes or
no* rather than *which recogniser*. Nothing about the mode changed: the flag, the preference key
and the forward button are where they were, the flag simply moved from `StatusItem` to
`AppDelegate.replaceWisprKey`. What it costs is that the mode can now only be turned over through
`POST /test/replace-wispr`, and that the chip's `⌨️ at the caret` is the only place it can be read.
The mouse-5 legend went with the row. → `.claude/rules/menu-bar.md`, *The Engine row*

| | bound dictation | Replace Wispr |
|---|---|---|
| gesture | 🛞 | the forward side button |
| destination | the bound terminal | wherever the caret is |
| what travels | words, shots, selections, picks | the words, plus any shot or pick he took |
| review | the held prompt (`minHold`–`maxHold`, 4–7 s in code) | none — it is pasted |
| back button | the shutter | the shutter (was Return until 2026-09-08) |

- **The forward button, not the wheel.** Every wheel meaning is about a *terminal*; a mode that
  types into whatever is in front must not collide with them. It outranks the mouse-5 double click
  that binds a window — waiting out the double-click interval is exactly the wait Victor removed
  from the wheel. → journal: *Replace Wispr: the relay as a way to type*
- **`pasteMode` is decided at the press and consumed in `stopLocalRecording`** — read and cleared
  there, so a transcript landing a second later goes where the press said even if the tick was
  clicked since (the rule `Message.spawn` already follows). → journal: *Replace Wispr: the relay as a way to type*
- **A deliberate bind mid-sentence overrules it** (2026-09-09): left+wheel or ⌘⌃B during a caret
  dictation sends the words to that terminal, the chip stops saying `at caret`, and the 5 s bind
  grace applies. The mode itself is untouched. → journal: *Replace Wispr: the relay as a way to type*
- **No automatic context shot — and that survives the shutter being live.** The selection probe
  that comes with the frame posts a ⌘C into the field he is about to dictate into, which in this
  mode is the whole subject (*"nu trebuie să facă poză originală"*). The shutter and
  the selection watcher are live; nothing *automatic* is. → journal: *Replace Wispr: the relay as a way to type*
- **The chip says `at caret` behind the drawn map pin** (`RelayWindow.pinGlyph`, `Glyphs.mapPin`,
  not 📍), in the slot a spawn uses. **It stays up through the decode** and comes down where the
  words land and on every path that gives up on them (`clearSpawn`); a dictation that is neither a
  spawn nor a paste takes the row down as it opens, so a stale caret cannot ride the next sentence.
  `at caret`, not `at the caret` (2026-09-09). → journal: *Replace Wispr: the relay as a way to type*
- **Persisted across launches.** `AppDelegate` seeds the flag and the tap from `UserDefaults`
  (`replaceWisprKey`) **without** going through `setReplaceWispr`: that call flashes the
  overlay, and a restored mode is not an event to announce. → journal: *Replace Wispr: the relay as a way to type*
- **The transcript goes on the clipboard as well** (`pasteText` → `holdOnClipboard`) and sets
  `lastDictation`, so a paste that landed somewhere unhelpful is one ⌘V away — and since Q17
  (2026-09-28) **every** finished sentence does, whatever the destination (`destinations-and-outbox.md`). → journal: *Replace Wispr: the relay as a way to type*
- **`POST /test/replace-wispr {"on": true}`** goes through `setReplaceWispr`, so the tap's flag and
  the flash cannot disagree. → journal: *Replace Wispr: the relay as a way to type*
- **The corpus keeps everything**: `captureLocal` runs before the branch. → journal: *Replace Wispr: the relay as a way to type*

## What a caret dictation carries (2026-09-08)

`AppDelegate.caretLine` is `terminalLine` with everything **automatic** taken out and everything
**deliberate** kept, in identical wording:

| clause | terminal | caret |
|---|---|---|
| the words | ✓ | ✓ |
| `screenshots during dictation are in: …` (was `[the shots I took: …]` until 2026-09-13) | ✓ | ✓ — identical wording |
| `[selected: …]` | ✓ | ✓ — identical wording, since 2026-09-09 |
| the context frame, `[Focused window: …]` | ✓ | — none is taken |
| `[this text was dictated in RO or EN…]` | ✓ | — |

- **Paths stay, the language hint goes.** A path or selector is noise he asked for by pressing a
  shutter; the hint is unconditional ceremony, and a stray sentence about mis-hearing pasted into a
  Slack message is the mode failing at its one job. → journal: *What a caret dictation carries (2026-09-08)*
- **Selection is filed here too** (2026-09-09): `plusOneShot` calls `stashExtraSelection` (the only
  route that sees a highlight in a Chrome page) and `syncSelectionWatch` gets a bare `live`. Mind
  what the caret sits in — a selection made *in the target field* to be replaced by the dictation is
  one this will file; it has to settle two seconds first and the chip says `“ selecting …`. → journal: *What a caret dictation carries (2026-09-08)*
- **Open the bookkeeping by hand.** `captureContext` is never called in this mode, so
  `dictationInFlight` (makes `plusOneShot` attach rather than send alone) and `dictationStartedAt`
  (the zero every shot is named from) must be set explicitly, or a shot is named by wall-clock and
  dropped for want of a destination. → journal: *What a caret dictation carries (2026-09-08)*
- **`caretLine` clears `pendingScreen` even though it can never be set** — `shotsClause(screen:
  nil)` regardless, so a frame that did arrive cannot survive to the next sentence. → journal: *What a caret dictation carries (2026-09-08)*
- **Both `/test` routes honour the mode**: `/test/dictation/start` opens a caret dictation when
  Replace Wispr is on, `/test/dictation` pastes `caretLine` instead of calling `send`. → journal: *What a caret dictation carries (2026-09-08)*
- **Every AppKit call in an `ElementPicker` callback needs its own main hop.** The first start route
  called `overlay.setSpawnDestination` on the picker's listener thread; `layoutContent` set a window
  frame and the app died with `SIGTRAP` inside `NSWMWindowCoordinator`. → journal: *What a caret dictation carries (2026-09-08)*

## The halo: up for every dictation, breathing on the voice (2026-09-11)

- **`CaretHalo` is up for every dictation, not only a caret one; it is the beacon now.** Its
  alpha and its scale both ride `MicRecorder.level`: envelope `floor + (ceiling − floor) × level`
  sampled at 20 Hz, with the three-second linear fall living in `MicRecorder`. `rest` 0.075 /
  `loud` 0.27 (**+20 % on 2026-09-16**, was 0.225 — only the bright end moved, so what got louder is
  the difference a syllable makes) × `artworkGain` 1.98 → **0.148 / 0.535** window alpha; the swell is a scale of 0.2
  off the same sample (*"chiar 20%"*) — from the voice, never a timer. Measured: 94.5 pt at rest vs
  113.5 pt at full voice, ratio 1.201. → journal: *It is the beacon now, and it breathes on his voice (2026-09-11)*
- **Every ring grows out of the pointer** (2026-09-12 for a bound sentence, **all of them since 2026-09-14**): `setActive(opening:)` holds the stage at `collapseEnd` and blooms it to full size over `expand` — 0.5 s, the collapse reversed, which is the *"durată comparabilă cu cea de închidere"* he asked for and the reason nothing about the animation itself changed. `CaretHalo.Opening` has three cases and the only difference between the two blooming ones is what they wait for: **`.afterFlash`** waits for `grow()`, called beside `CaptureFlash.announce`, so a bound or spawn ring comes out of the mark the yellow bubble has just made (`growGrace`, 1.5 s, grows it anyway if no bubble comes; `growOnShow` remembers a `grow()` that landed before the ring was up, because `dictationBegan` takes the picture a line before it raises the ring); **`.fromPointer`** blooms one main-queue hop after `orderFrontRegardless` — for every dictation that announces nothing, where the bloom *is* the arrival and `growGrace` would be a second and a half of a four-point dot. `.whole` is left for the state shots. `grow()` on a ring not held small is a no-op, so there is never a second bloom. Victor: *"să apară din cursor și să se mărească inelul dictării"* (09-12), then *"să apară din mouse, să se mărească în momentul în care începe să asculte … se mărește din centru spre exterior"* (09-14). → journal: *The ring grows out of the pointer (2026-09-12)*, *Every ring grows out of the pointer now (2026-09-14)*
- **The panel `side` grew by the same 20 %.** It was measured to hold exactly the falloff at rest,
  so at full voice the outer glow was cut off square by its own window — found on the contact sheet,
  not on screen. → journal: *It is the beacon now, and it breathes on his voice (2026-09-11)*
- **Silence no longer brightens the ring.** It answers *is the microphone open*; `patience` and
  `swell` (2 s each) are `DropArrow`'s schedule now. → journal: *It is the beacon now, and it breathes on his voice (2026-09-11)*
- **`RelayPanel`, not `NSPanel`.** `constrainFrameRect` would shove the ring off the cursor at the
  top of the screen. Same trap as `BindFlight` and `UnbindPop`. → journal: *The ring round the pointer, when the destination is not a place (2026-09-09)*
- **Global *and* local mouse monitors** — the chip rides the same cursor and is not click-through,
  so without the local half the ring stops dead when the pointer crosses it. → journal: *The ring round the pointer, when the destination is not a place (2026-09-09)*
- **`sharingType = .none`, verified twice**: `screencapture -l <window id>` answers *could not
  create image from window*, and a whole-screen shot with the halo up shows no gold annulus (mean
  R−B in the core band −19.03 vs −17.20 outside, where 5 % would have added +11). It therefore
  cannot be reviewed with a screenshot either — that is what `WT_SHOOT_HALO` is for. → journal: *The ring round the pointer, when the destination is not a place (2026-09-09)*
- **`NSColor.systemYellow` is never used** — dynamic, shifts with appearance; this is drawn over
  whatever is on screen. → journal: *The ring round the pointer, when the destination is not a place (2026-09-09)*
- **Both edges are logged** (`◯ caret halo on/off`): nothing behind them is visible on screen. → journal: *The ring round the pointer, when the destination is not a place (2026-09-09)*

## No effect while the screen is filmed (2026-11-22, `FxHold`)

Victor: *"cât durează recordul de ecran să nu se afișeze niciun alt efect (edge sau mouse dust)."*

- **One hold, two reasons**: `FxHold.why(battery:filming:)` → `.filming` while `AppDelegate.film != nil`,
  else `.battery` (`BatteryFx`). `syncBorrowedGestures`' `fxHeld` reads it, so a film takes down exactly
  what battery does — the ring / pointer dust (`ringUp`), the rewind, the coast, the pin's heads
  (`setDelivering`), the corner tunnel (`cornerTunnel.held`), the fly-to-corner, the halo dial
  (`haloUp`) — **and the edge in whichever phase** (`edgeDust.drop`: `listen(nil)` only ends an edge
  still being said, and one *waiting* for its message would have stayed through the film).
- **The pin is not held by battery** (2026-11-27, Victor: *"show me the red pin when I dictate or I prompt
  at the caret, even if I'm on battery"*). It says where the words go; it is not an effect. While he speaks
  with the ring held, `CaretHalo.setPinAlone` arms it and drives it with its own 10 Hz tick (it was drawn
  only from the ring's 20 Hz `refresh`); after the stop `setDelivering` asks `film == nil`, not `fxHeld`.
  A film still holds both. Log `📍 the pin alone — the ring is held…`.
- **At the film's start they are off in the call, not wound down** (2026-11-23; teaser take 6b: no new
  dust was added, but the pointer's and the right edge's dust already in the air drifted on for ~4 s).
  `startFilm` calls `vanishEffectsForFilm()` **before** its sync: `CaretHalo.vanishForFilm` (panel ordered
  out — live, collapsing, docked or flying to the corner — pin hidden, `cancelled` set so the sync's
  `setActive(false)` takes `hide`'s short branch: no collapse, no fade), `EdgeDust.vanish` (any phase,
  **`leaving` too**; `teardown`, so no grain is kept for the edge that returns), `CornerTunnel.vanish`
  (`teardown`: no grace, spiral or `dieOut`). The sync's own line is `edgeDust.vanish` now — `drop` drains
  and skips an edge already leaving; it stays battery's. No `dock` while a film runs. Halo first: the
  corner's wheel may be the pointer's own dust. The wheel drag's film (`filmTheBoxUnderTheWheel`) starts
  through the same `startFilm`, at the box's completion — until then the crop's veil hides the ring, not
  the edge. Coming back at the stop is unchanged. Proven in `FxHoldTests` on panels never ordered front
  (edge `down` from every phase, ring `visible` false / `closing` false in the call); **not seen on a
  running app** — desk check owed: `state` straight after `back-up` → `edgeDust` `down` (never
  `leaving`), `halo.ring.visible` false, `halo.ring.closing` false, with `fxHeld` `filming`, not `battery`.
- **Both edges of a film sync**: `startFilm`, `stopFilm` (with frames and without) call
  `syncBorrowedGestures()`, `takeFilms` (the sentence ended while recording) hops one to main. So the
  effects come back at the stop if the sentence is still open, in the dress it has then.
- **Stay**: the `● REC` corners and border (`FilmBorder`), the chip, the red outline of the caret's
  window (`FocusFrame` — information, as on battery), the subtitle band, flashes, the corner hint bar.
  **Not held** (not asked, each a one-off of its own gesture): the shutter's echo and ripple, the
  stop's wave, a bind's flight, the reply pop-up's burst.
- **They were never in the film's pictures anyway**: `ScreenFilm.grab` runs inside
  `ReplyPanel.outOfShot` (every window `.none` for the grab) and `FilmVideo` excludes the whole
  application from its `SCContentFilter`. The hold is for his eyes and for a Teams/Zoom share.
- `GET /test/state.fxHeld` (`"filming"` / `"battery"` / `""`) beside `filming`, `ringUp` and the new
  `edgeDust` (the edge's phase: `down` · `listening` · `waiting` · `leaving`). Tests: `FxHoldTests` —
  the rule, and the wiring held to the source (the sync reads the film, the edge is dropped, both edges
  of a film sync). **Not seen live**: written against the installed build's absence (stage only), so
  the desk check is still owed — `POST /test/dictation/start`, `POST /test/gesture {"name":"back-up"}`,
  then `state`: `filming` true, `fxHeld` `filming`, `ringUp` false, `edgeDust` `down`/`leaving`; `back-up`
  again and `ringUp` is back.

## The film asset (`assets/caret-halo-5x5.png`)

- **25 frames of his GIF (`neon-electric-ring.gif`, 236 px, 20 fps), keyed off black with
  `a = max(r,g,b)`, packed five across.** A glow on black is its own premultiplied form, so the key
  is exact — the difference from the September reference that came out olive mud. → journal: *What ships now: his picture, and it runs as a film (2026-09-10)*
- **The grid comes out of the file name** (`-<cols>x<rows>`, absent = one frame); a still and a
  film are the same code path. → journal: *What ships now: his picture, and it runs as a film (2026-09-10)*
- **Measure the film once, not per frame.** The mean ring radius over all 25 (86 px) is mapped onto
  `core` (105 pt) with one transform; per-frame measurement lets the ring breathe a pixel or two,
  which reads as pulsing out of true. → journal: *What ships now: his picture, and it runs as a film (2026-09-10)*
- **The envelope is a `CAGradientLayer` mask, not a pixel pass** — 25× the launch cost otherwise. → journal: *What ships now: his picture, and it runs as a film (2026-09-10)*
- **Discrete keyframes on `contents`, `isRemovedOnCompletion = false`.** Lightning does not tween;
  and the panel is ordered out between dictations rather than rebuilt, so a self-tidying animation
  leaves a still ring the second time. → journal: *What ships now: his picture, and it runs as a film (2026-09-10)*
- **A third of the GIF's rate, 6.7 fps** (*"mai lentă animația 3×"*): 25 frames come round in
  3.75 s. Faster is a flicker at the edge of vision. → journal: *What ships now: his picture, and it runs as a film (2026-09-10)*
- **Light is matched on the panel, not in the bitmap.** The film carries 0.51× the band's flux, so
  `artworkGain` is 1.98; any gain in the pixels flattens the filaments into a solid annulus. → journal: *What ships now: his picture, and it runs as a film (2026-09-10)*

## The plateau envelope

- **Full alpha across the central fifth of the ring's thickness, ramps to zero at both rims,
  `rampGamma` 2.2, `core` 105.** Two fades compose: this spatial one, fixed, and the temporal one on
  the whole panel. Gamma puts the ramp mid-point at 19 % (inner ramp mid 20 % → 6 % of band ink,
  outer 21 % → 9 %). → journal: *What ships: `codex3`, and the envelope became a plateau (2026-09-10)*
- **`plateauInner` / `plateauOuter` are named because two things read them** — the envelope and
  any texture that spreads across the plateau — and must not drift apart. → journal: *What ships: `codex3`, and the envelope became a plateau (2026-09-10)*
- **The flux-gain clamp belongs on the ink, envelope applied after.** `min(1, coverage × gain ×
  envelope)` saturated every pixel with envelope > 0.4 at gain 2.5 and cut both ramps to a hard
  edge. → journal: *What ships: `codex3`, and the envelope became a plateau (2026-09-10)*
- **Spread texture by `sqrt` of the lane, not evenly in radius** — an annulus at r has 2πr to fill;
  a constant count per radius was 40 % down by the outer circle inside the "uniform" plateau. → journal: *What ships: `codex3`, and the envelope became a plateau (2026-09-10)*

## Spin, collapse, layers

- **16 s clockwise per revolution** (41 pt/s at the rim, `CursorMarker`'s direction). → journal: *It turns while it is up, and it collapses into the pointer when it goes (2026-09-10)*
- **Close is a 0.5 s collapse to 2 %, not `orderOut`.** Scale and ink are sampled against one eased
  progress (smoothstep, 24 steps) and the fade keyed off the last fifth of the *travel*. 2 %, not
  zero: a layer scaled to nothing has no defined last frame. → journal: *It turns while it is up, and it collapses into the pointer when it goes (2026-09-10)*
- **It keeps chasing the pointer while collapsing**: mouse monitors outlive `hide` by 0.5 s, so
  `show` installs them only when none exist — a dictation opening inside the collapse would leak a
  pair. → journal: *It turns while it is up, and it collapses into the pointer when it goes (2026-09-10)*
- **Three layers — `stage` (collapse), `pulse` (swell), film (spin) — because two animations on one
  `transform` overwrite rather than compose.** The stage is ours, not the view's backing layer,
  which AppKit resets on any layout. → journal: *It is the beacon now, and it breathes on his voice (2026-09-11)*
- **Neither animation writes a model value.** The spin is `isRemovedOnCompletion = false`; the
  collapse fills forwards and is removed on the beat the panel is ordered out, so the layer snaps
  back unseen — or the next ring comes up at 2 %. → journal: *It turns while it is up, and it collapses into the pointer when it goes (2026-09-10)*
- **A `show` mid-collapse takes it back whole**: animations removed, a generation counter
  invalidating the delayed `orderOut` — otherwise the old tidy-up puts the new ring away half a
  second after it came up. → journal: *It turns while it is up, and it collapses into the pointer when it goes (2026-09-10)*

## The ring covers Wispr Flow's dictations too (2026-09-11)

- **`WisprWatch` lights the ring while Wispr Flow holds the microphone, with no gate.** Replace
  Wispr is down most days and with it down Wispr Flow is what he dictates into everywhere — *"în
  orice context în care dictez … că este la cursor, peste tot"*. Halo active is `listening ||
  wisprDictating`. → journal: *The ring covers Wispr Flow's dictations too (2026-09-11)*
- **The signal is `kAudioProcessPropertyIsRunningInput` on every audio process object whose bundle
  id has the prefix `com.electron.wispr-flow`** — prefix and OR, because Electron spreads over
  `.helper` and `.accessibility-mac-app` and which one holds the device changes between versions.
  → journal: *The ring covers Wispr Flow's dictations too (2026-09-11)*
- **Never use the device's `DeviceIsRunningSomewhere`** — measured 2026-09-11 with nothing being
  dictated, `ai.krisp.krispMac` and `com.rogueamoeba.audiohijack` sit at `runningInput = 1` all
  day. A flag that is always true is not a signal. → journal: *The ring covers Wispr Flow's dictations too (2026-09-11)*
- **Never draw it from `HotkeyTap.postWisprHandsFree` instead.** That chord is a *toggle this app
  sends*, so the state drifts the moment Wispr misses one or he stops from Wispr's own window, and
  it is blind to a dictation started from the keyboard. → journal: *The ring covers Wispr Flow's dictations too (2026-09-11)*
- **Listen on the process list as well as on each process.** An Electron helper is only filed as an
  audio object once it first touches audio, so the one that will hold the microphone this afternoon
  may not exist at launch. → journal: *The ring covers Wispr Flow's dictations too (2026-09-11)*
- **The ring breathes because the relay opens its own microphone alongside Wispr's**
  (`MicRecorder.startMetering`, a second `MicRecorder`) — a boolean cannot drive a ring that moves
  on syllables, and a timer is the substitution the beacon died for. Nothing is written; see the
  whisper rule. `AppDelegate.voiceMeter` picks the relay's own session when it is running. → journal: *The ring covers Wispr Flow's dictations too (2026-09-11)*
- **`atCaret` is `pasteMode || (wisprDictating && !listening)`** — Wispr pastes at the caret, so the
  arrow belongs there too (*"Da, ca la at-caret"*); the relay's own live dictation outranks it on
  that half only, because the chip is naming a destination. → journal: *The ring covers Wispr Flow's dictations too (2026-09-11)*

## The ring covers them again, in every engine (2026-09-18)

The half of the 09-11 rule above **was lost on 09-12** and nobody noticed for six days: when Wispr
Flow became the *source*, `wisprDictating` came out of the halo's gate on the reading that
`listening` now covered every Wispr dictation. It does not. `listening` is **the relay's own
sentence**, so the ring went dark for exactly the dictations the 09-11 section exists for — the
ones he starts himself. Victor, 2026-09-18: *"când pornesc Wispr Flow cu gestul de mouse back sau
când activez eu Wispr Flow cu tastele … să apară același cerc cu fulger în jurul cursorului …
fulgerul să arate că cineva ascultă"*.

- **Halo active is `listening || speculative || wisprHearing`.** The third is
  `AppDelegate.wisprHearing`, fed by `WisprFlowSource.hearingChanged` — every edge of
  `WisprState.listening`, wired **at launch** beside the music pause rather than in
  `wireDictationSource`. That is what makes it work in every engine: with the Engine on the local
  model or on ElevenLabs the Wispr source is not wired at all, so none of the five
  `DictationSource` events fire, and 🔽 → posts Wispr's chord raw in **all** of them.
- **Not `WisprWatch`, though it is the witness the 09-11 rule names.** Measured 2026-09-13 it is
  0–6 s late and produced **no edge at all** in five of five runs, and with the Engine elsewhere
  this source's `watch` is never started. `WisprState` joins it with Wispr's `History` row, written
  at the gesture — 182 ms, measured 2026-09-18. Same reason `hearingChanged` and not a second
  CoreAudio reader.
- **The ring, and nothing else, for a microphone that is not ours** — `foreignMic`, i.e.
  `wisprHearing && !listening && !speculative`, forces `atCaret` to false. This **reverses** the
  09-11 line two sections up (*"`atCaret` is `pasteMode || (wisprDictating && !listening)`"*), for
  two reasons: the heads promise *the words are landing here, do not move the mouse* about a
  delivery this app is not making, and their schedule is silence read off `source.meter`, which for
  a foreign dictation is a recorder that is not running — a **stale** reading, not a quiet one.
  Victor asked for the lightning and explicitly for nothing else: *"fără tooltip neapărat"*.
- **It will not breathe, and that is honest.** The ring pulses on `source.meter.level`; nothing
  opens the relay's microphone for a sentence it is not running. It sits at rest alpha, which is
  the whole of what is known — *a microphone is open*.
- **The edge goes through `syncBorrowedGestures`, not `syncMusic`.** The halo hangs off that one
  switch and the music is synced from inside it; everything else it recomputes is unchanged by a
  foreign microphone, so the rest is a no-op by construction.
- **The 600 s ceiling takes the ring down with the music.** `wisprHearingCap` calls
  `wisprIsHearing(false)` rather than undoing the flag by hand — a ceiling that undoes two of three
  things leaves a ring at the pointer for ever, which is the 09-15 failure the idle sweep exists
  for.
- **`GET /test/state.wisprHearing`** is why the ring is up when `listening`, `speculative` and
  `settling` are all false. Nothing that rides the pointer can be screenshot, so without it that
  ring is unexplainable from a desk.

## `DropArrow` — six heads closing in (2026-09-12)

- **Armed on `pasteMode`, re-read on every `setActive`**, so a ⌘⌃B mid-sentence gives the words a
  terminal and the heads stop asking; the ring stays up. → journal: *`DropArrow`: three dashes and a head, pointing down at the cursor (2026-09-11)*
- **`CaretHalo.patience` 2 s of quiet, then `swell` 2 s up to 0.75.** Two seconds because gaps
  inside a sentence are ordinary. Measured 0.164 → 0.333 → 0.483 → 0.633 → 0.750. → journal: *`DropArrow`: three dashes and a head, pointing down at the cursor (2026-09-11)*
- **Three heads above pointing down, three below pointing up, symmetric about the hot spot** —
  `gap` 18, `step` 13, so 18…44 pt out, inside the halo's hole and the faint inner ramp. The old
  single dotted arrow is gone: an arrow hanging above the pointer is a thing to *read*, it costs a
  fixation, and it is off-centre by construction. → journal: *Six heads closing in, instead of one arrow hanging above (2026-09-12)*
- **The flash runs outside → inside**, phased with **`timeOffset`, never `beginTime`**: the panel is
  built once and shown again on every silence for the rest of the day, so an absolute timeline point
  would phase them against whenever it happened to be built. → journal: *Six heads closing in, instead of one arrow hanging above (2026-09-12)*
- **Both heads of a ring share one layer**, so the pair cannot drift a frame apart and read as two
  hints. **Open Vs, never filled triangles** — a stroke is a direction, a fill is an object in the
  way. **Linear**, the dashes' old rule: a hint that eases is a hint being admired. → journal: *Six heads closing in, instead of one arrow hanging above (2026-09-12)*
- **`dim` 0.40, measured off the white half of the sheet** — at 0.28 the unlit heads vanished on
  paper (0.28 × `ceiling` = 0.21 of amber on white). Amber with a shadow outline, so it is neither
  part of the blue-and-magenta ring nor lost on a page. → journal: *Six heads closing in, instead of one arrow hanging above (2026-09-12)*
- **Leaving is a 0.18 s fade (`recall`), not a cut** (*"ele fac fade-out repede"*), and it needs the
  `fading` flag: every 20 Hz tick would otherwise start another, and an overruled fade's completion
  handler would order out a panel that is visible again. `hide()` stays a hard cut. → journal: *Six heads closing in, instead of one arrow hanging above (2026-09-12)*
- **Its own window, never a layer in the halo's panel.** The halo's window alpha *is* the voice and
  these appear when the voice has stopped: as layers they were drawn through the ring's floor,
  0.75 × 0.148, a stain no layer opacity recovers. `CaretHalo.follow` places both off one
  `origin()` in one call, so they cannot be a frame apart. → journal: *`DropArrow`: three dashes and a head, pointing down at the cursor (2026-09-11)*
- **`DropArrow.picture()` is posed, not animated** (`ChipWipe.shoot`'s rule) — the middle ring lit,
  the only frame that shows what the sweep is doing. → journal: *Six heads closing in, instead of one arrow hanging above (2026-09-12)*

## The heads converge on the caret, and its window wears an outline — orange, red since 2026-10-26 (2026-10-13)

Victor: *"When I'm dictating at caret … highlight in an orange line … the window which is receiving
currently my prompt … The same should happen for the plain dictation … only show this border if the
window … is visible … the arrow heads … should be centered on where the cursor is currently, which
will receive the input … [if it is] a hidden terminal … don't display the arrowheads."*

- **`FocusFrame`** — driven from `syncBorrowedGestures` on `atCaret && !quickAsk && (listening ||
  speculative || settling)`: the forward-click prompt at the caret and the plain sentence, from the
  first word to the ⌘V. Every 0.2 s it reads the frontmost app's focused window
  (`TerminalBinding.focusedWindow(pid:)`, AX then the window server) and its caret
  (`TerminalBinding.caret(pid:in:)`), off main, one read in flight at a time.
- **A plain sentence the auto-bind turned to the tab under the caret keeps both** (2026-12-02,
  Victor: *"mi-a dispărut iarăși caretul în mijlocul dictării … a apărut inițial … doar apoi a
  dispărut"*). 🔽 over Claude Code in Terminal → `bindClaudeInFront` → `retarget` cleared `pasteMode`
  ~1 s in, so `atCaret` went false and the outline and the pin went with it (`🟧 focus frame off`
  right after `📍 a plain dictation over Claude Code on ttysNNN`). `plainAutoBoundHere`
  (`cleanSentence && cleanRedirected && cleanAutoBound`) counts as *at the caret* for the halo sync
  while he talks and for `beginSettling` — display only, routing untouched. A gesture's redirect
  clears `cleanAutoBound`, so 🔼 → / ⌘⌃B still take them down.
- **Visible or nothing.** The window must be in the on-screen window list at the same frame (not
  minimised, not on another Space) and not wholly covered by layer-0 windows in front (9 × 9 sample
  grid); the caret must be on a screen and uncovered. Not visible → no outline and no heads.
- **The caret is the right edge of the character before it, not the left edge of the one under it**
  (2026-10-26, Victor: *"pinul de caret nu stă pe cursor în terminal … ci stă la stânga liniei"*).
  `TerminalBinding.axCaretReading`: at the end of a terminal's text the character at the caret's
  location is the row break, and Terminal.app answers its bounds as the **start of the next row** —
  logged as a caret at x 1740 in a window starting at 1730, one row under the prompt, while the real
  caret sat 494 pt in. `AXStringForRange` on the previous character decides: a line break → the
  character under the caret (the head of a line); anything else → `bounds(location − 1, 1).maxX`.
  VS Code's chat input and IntelliJ's chat are a different story — see the Monaco note of 2026-10-22
  (the column is known to nobody outside the app; the pin stands at the start of its last line).
- **Claude Desktop's composer: the tree built, then text markers** (2026-12-18, Victor: *"the caret
  doesn't show up in Claude desktop chat window"*). Every reading there was `no focused element
  (-25212)`: Electron builds its tree only when asked. On `-25212` from `com.anthropic.claudefordesktop`
  `axCaretReading` sets `AXManualAccessibility` once a launch (`treeBuilt`, as `ClaudeVoice` does) and
  asks again; never for VS Code. The composer (`AXTextArea`) then answers `AXBoundsForRange` with an
  empty rect at the origin, so `markerCaret` asks `AXBoundsForTextMarkerRange` of
  `AXSelectedTextMarkerRange` — measured 0×29 at the character after `:ie-`, photographed on the spot.
  A marker box larger than `caretSized` (a whole field, Monaco's answer) is refused.
- **The outline is 4 pt red — `Glyphs.mapPin`'s `systemRed`, the pin's own (2026-10-26, Victor: *"aceeași culoare cu pin-ul roșu, să se înțeleagă că e aceeași poveste"*; orange until then) — drawn inside the window's edge** (10 pt corners) — a maximised or tiled
  window has no outside. `.floating`, click-through, `sharingType = .none`.
- **`CaretHalo.headsAt`** replaces the pointer as the heads' centre (`placeHeads`, `headsOrigin`);
  **nil → the heads stay down** (`armed` requires it): no caret found, or not
  visible. The ring still rides the pointer; the heads' schedule (silence, then `hold` in flight) is
  unchanged.
- Log `🟧 the words go to <app> — window W×H at (x, y), outlined[, no caret found in it — no heads]`;
  `GET /test/state.focusFrame {active, visible, shown, app, window, caret}`. Desk:
  `POST /test/dictation/start {"clean": true}` → read it → `POST /test/cancel`.

## The heads became a map pin on the caret, and a crossed pin says *nowhere* (2026-10-14)

Victor: *"there should be the same icon as the one displayed in the tooltip but larger like a pin on
Google Maps, which is pointing exactly to where the caret is … if that … cursor location changes, [it]
should follow it. And that can allow you to replace the arrows … when I am silent. By making the pin
… glow … shining diagonally"*; then *"when you don't have where to put the pin, there is no cursor,
tell that visually somehow"*. **Supersedes the six heads** in the two sections above and below
(their schedule stands; what it drives changed).

- **`DropArrow` draws the pin now** (name kept, every entry point kept): `Glyphs.mapPinShape` — the
  chip's `caret` glyph, shared with `Glyphs.mapPin` — 92 pt (46 until 2026-10-15, *"two times larger"*), red with a dark rim and a short black
  shadow, **its tip `tipLift` 8 pt above `headsAt`** (the caret line's middle), so it stands on the
  line. Placed by `CaretHalo.placeHeads` on every `FocusFrame` reading (5 Hz) and pointer event.
- **Up for the whole caret sentence**, not only the silence: `refresh(quiet:)` shows it plain while
  he talks; `patience` + `swell` of quiet now ramps **the shine** — an amber glow breathing round it
  (1.6 s) and a white band sweeping it bottom-left → top-right (0.7 s, then 0.9 s dark), clipped to
  the pin — and the shine goes in `recall` 0.18 s when he talks again.
- **Words in flight: ×1.3 (`holdScale`, about the tip — a doubled pin is in the way), shine at full**;
  a cut at the ⌘V as before. **It stays through the rewind** (`rewindHidesHeads` is gone): the
  effect says which window, the pin where in it.
- **In flight it breathes and its hole fills** (2026-10-20, Victor: *"once I end the dictation, it
  gets bigger … pulsates smaller bigger … during the transcription. Shining as well"*, then *"the
  [shine] should be something continuous … a progress bar inside the hole, on that pin"*): ×1.4
  (`holdScale`, 1.3 until then) pulsing to ×1.15 of that over 0.9 s (`transform.scale` on the pin,
  the model value untouched), the glint sweeping with no rest between sweeps, and **a subtle amber
  glow on the inside of the hole's rim, sweeping round it** (*"an interior wide border … no space
  between the pin margin and that progress bar … a glow … Something subtle"*): eight overlapping 9 %
  bands flush with the rim, clipped to the hole, ~53 % at the rim fading a third of the way in, the
  middle clear — clockwise from twelve, **and the only light in the hole**: the outer glow's breath is
  masked out of it (*"I can't tell if it's progress bar or the glow"*),
  **and no outer glow at all while in flight** (2026-10-22, Victor: *"pinul în timpul transcrierii …
  să nu mai aibă glow exterior, să aibă doar glow interior care reprezintă progress bar"*;
  `setInFlight` hides the breath, `shineLayers[0]`; the quiet's glow is unchanged),
  **from zero to full at the moment the local model would take the sentence anyway** (same day:
  *"complete when the local model would [deliver] … anyway"*, *"you tend to constantly underestimate
  the time"*): linear over the AutoLocal budget from the close (`AppDelegate.syncLocalNow` →
  `CaretHalo.setLocalClock` → `DropArrow.localClock`), over the decode estimate when no budget runs
  (`setDelivering(_:estimate:)`); full stays full (`DropArrow.progress`, 30 Hz timer); none when
  crossed. A spinner, a creeping 97 % ring and a thin white arc were all tried that day and dropped.
  `halo.heads.progress` / `.localBudget` in `GET /test/state`; `WT_SHOOT_HALO`'s `words in flight`
  column draws it at two thirds.
- **⚠️ The pin no longer grows at the close: `holdScale` is 1** (2026-11-23, Victor: *"când termin
  dictarea să nu se mărească dimensiunea, ci să rămână exact cum e și să înceapă să-și facă progress
  bar înăuntru"*). Supersedes the ×1.3 / ×1.4 above: from the close to the paste the pin stays 92 pt
  where it stood; the ring filling in its hole, the unbroken glint and the missing outer glow are what
  say *in flight*. `WT_SHOOT_HALO`'s `words in flight` column picks its ring by name, not by scale.
- **The ring keeps its fill across a focus change** (2026-10-21, Victor: *"If I change the focus of a
  window during the progress bar … the wheel seems to start anew from scratch. It should continue
  where it left off"*). Clicking through a window with no caret (`no caret found in it — no pin`)
  sets `headsAt`/`noCaretAt` nil → `pinMoved` disarms → `DropArrow.hide`, and the next caret reading
  raises it with a fresh `hold` — which restarted `holdFrom` at *now* and had also dropped
  `localClock`. Now the clock is the sentence's: `CaretHalo.setDelivering(true)` stamps
  `deliverFrom` (the close) and every `hold(…, since: deliverFrom)` fills from it; `hide()` no
  longer clears `localClock` (`setDelivering(false)` does, and `syncLocalNow` whenever no budget
  runs). The ring is drawn at its fill in the same call, and while crossed the clock runs on with
  the ring hidden (`applyCrossed` shows it again). Desk: `halo.heads.progress` keeps climbing across
  a hide/raise during the settle.
- **Nowhere to type → grey pin, red ✕, no shine** (`DropArrow.crossed`, `CaretHalo.noCaretAt`):
  `FocusFrame` finds no caret **and** `TerminalBinding.focusTakesNoText` — the focused element is
  an `AXWebArea` with no `AXEditableAncestor` (a page with no field focused: Chrome, Safari,
  Electron) or Finder outside a rename → the window's middle; the frontmost app has no window at all
  → the pointer's screen's middle. **Anything else is *cannot tell*, never *nowhere***: Word reports
  its document as an `AXSplitGroup` while its caret blinks (measured 2026-10-14 — the first build
  crossed out every Word sentence), IntelliJ no role; they show no pin, as before. Log
  `🟧 … nothing in it takes text — the pin crossed out`; `GET /test/state.focusFrame.noCaret`,
  `halo.heads.crossed` / `.shine`.
- `WT_SHOOT_HALO`'s `…-arrow.png` has four columns: `quiet + pin`, `words in flight`, `full voice`
  (plain), `no caret`.
- **The pin's window stays on the caret's display** (2026-10-20, *"the pin … is flickering between
  two terminals"*). Its box is the ring's (`CaretHalo.side`, 422 pt) centred on the caret; for the
  two terminals tiled at x = 1730 (the ASUS starts at 1728) ~180 pt of it hung onto the Retina, and
  with separate Spaces per display a window across two displays is drawn on one at a time — the
  pin flickered while `focusFrame.caret` (polled at 10 Hz) and Terminal's key window (an AX
  observer) each changed once per click. `DropArrow.move` slides the window inside the caret's
  screen and shifts the content back with the content layer's `sublayerTransform`; a pin closer to
  an edge than its half-width is clipped there. `GET /test/state.halo.heads.frame` / `.shift`.
  The ring itself (pointer-riding, same box) still straddles near an edge — untouched.

## VS Code's caret is its focused element's own frame (2026-10-16)

Victor: *"When I am dictating to the terminal of Visual Studio Code … I don't see … the red pin …
I want to have that red icon pop."* Every `Code` line in the log said `no caret found in it — no
pin`, and it was **not** the asleep tree: with VS Code in front `kAXFocusedUIElement` answers (as
`caretInVSCodeTerminal` has relied on since 2026-10-06) — it is `kAXBoundsForRange` that answers a
0×0 rect for every range, which `bounds()` rightly refuses.

- **A caret-sized focused text element is the caret** (`TerminalBinding.caretReading`, `caretSized`
  60×60 pt, a `textRoles` role only — a focused button or Finder icon must still cross the pin): xterm.js reads keys through a textarea parked on the cursor cell — measured a 10×22
  `AXTextField` at exactly the `❯ █` of a Claude Code prompt. Taken only after all three range
  probes fail, so Terminal.app and IntelliJ's editor (a 1569×840 `AXTextArea` whose ranges answer)
  keep their exact caret. Desk: `focusFrame.caret` on the prompt line, `halo.heads` armed, not crossed.
- **VS Code's editor pane gives the line, not the column**: with `editor.accessibilitySupport: off`
  Monaco's `inputarea` is 0×40 at the **line start** whatever the column (measured cols 1/20/40 →
  same x). The pin stands at the start of the caret's line. Nothing outside the app knows the column.
- **…so `victor-vsc` moves that element onto the caret** (2026-10-28, Victor: *"the caret stays at
  the beginning of the line in Visual Studio … IntelliJ moves correctly … fix this"*). Since 1.10x the
  focused element is `.native-edit-context`, laid by Monaco's `ScreenReaderSupport.render` at
  `_doRender(top, contentLeft, divWidth, lineHeight)` — the caret's row, the content's left edge,
  the editor's width (read in VS Code's own bundle). `vscode-patch/workbench.js`
  (`caretToEditContext`, every 120 ms while that div is focused and empty) sets its `left` to the
  primary `.cursor`'s and its width to 0, so AX answers a 0×lineHeight `AXTextArea` on the caret and
  the caret-sized branch above takes it — no Walkie change. Measured: 0×25 at the end of a 52-char
  line, on the drawn cursor; the chat input gets the same. Missing after a VS Code update ⇒ the patch
  was not reapplied (`POST /apply-patch` on the extension's listener, then `./reload-window.py`).
- **Copilot's chat input (and any short field) puts the pin at its last line's start** (2026-10-22,
  Victor: *"când dictez în Visual Studio Code în chat … același simbol de Google Maps pin … în Visual
  Code în general"*). Every chat sentence logged `focused AXTextArea 378×35, no bounds for its caret`:
  the input is Monaco on `native-edit-context`, AX value empty (*"The editor is not accessible at this
  time"*), and `AXBoundsForTextMarkerRange` on `AXSelectedTextMarkerRange` answers the whole field
  (measured 584×30 both ways). After the caret-sized branch, a text-role element ≤ `caretLineField`
  (120 pt) tall stands in: `(minX, maxY − min(h/2, 15))` — exact for an empty input, the line start
  otherwise. An editor pane (hundreds of points) still shows no pin.
- **IntelliJ's terminal is unmeasured** (no terminal tool window was open). The log line now says
  why a caret was missed — `no caret found in it (no focused element (-25212))`, `(focused AXTextArea
  1569×840, no bounds for its caret)`, `(its caret … is outside the window)` — read it from his next
  IntelliJ terminal sentence before building anything (a `/caret` on `live-coding` is the fallback).
- **IntelliJ's terminal is measured** (2026-10-19): `focused no role, no bounds for its caret` on
  every sentence (classic engine, JediTerm). `caretReading` now asks the `live-coding` plugin when AX
  finds nothing in a JetBrains app — `IDEBridge.caret(pid:)` → `GET /caret` (endpoint found by the
  pid it publishes, 0.4 s timeout), which answers the focus owner's caret in AWT screen space (= AX's
  top-left space): an editor's `visualPositionToXY` (also the reworked terminal), JediTerm's IME
  location (the cursor cell's bottom-left) minus `myCharSize.height`, or a `JTextComponent`'s
  `modelToView2D`; 404 when the IDE does not hold the keyboard or the caret is scrolled out. A miss
  logs both reasons (`…; live-coding /caret: HTTP 404`) — an old plugin answers that.
- `AXManualAccessibility` is still not set by the app (`terminal-binding.md`) — nothing here needs it.

## The heads stay up while the words travel to the caret (2026-09-15)

Victor: *"dacă dictez la caret, după ce dictarea se oprește, fulgerul dispare, doar că rămân
săgețile care curg până când efectiv se inseră textul la caret … să-mi atragă atenția că dictarea
încă se procesează și curge spre cursor și să nu plec cu cursorul de acolo."*

- **`CaretHalo.setDelivering(settling && settlingAtCaret)`**, driven from `syncBorrowedGestures`
  **before** `setActive` — the collapse reads the flag to decide whether the arrow goes down with
  the ring. `arrow.armed = (on && atCaret) || delivering`.
- **Only the caret case, and only the heads.** A bound sentence is addressed to a terminal and the
  mouse may go where it likes; the ring stays *microphone open* and still goes down at the stop,
  because a ring standing over a sentence already pasted into Word is the 09-13 lie this must not
  bring back. The heads were never about the microphone, which is why they are the half that can
  stay.
- **`DropArrow.hold(at:)` outranks the meter.** `refresh(quiet:)` ramps with the silence, which is a
  question about whether he has stopped talking; past the close the answer is yes, and a meter still
  answering must not dim the heads. `holding` is idempotent (it is called from every `follow`), fades
  in over `recall` rather than the swell's 2 s — the wait has already begun — and is cleared only by
  `hide()`.
- **They go in a cut, at the ⌘V.** `endSettling` for this mode *is* the paste (`pasting at the
  caret`, a line before `pasteText`), and what replaces them is the words appearing. A fade there is
  a hint still asking him to stay put after the sentence has landed.
- **The pointer monitors outlive the ring now** — `releaseMonitorsIfIdle()` (`!live && !closing &&
  !delivering`), and `follow()` runs on `live || closing || delivering`. `follow` is what moves the
  heads; a teardown that asked only about the ring would leave them standing where the pointer used
  to be, which is the opposite of what they are up to say.
- **`GET /test/state.arrowsUp`** is the only way to assert this — nothing that rides the pointer can
  be screenshot.
- **They are twice the size for that stretch** (2026-09-22) — Victor: *"când o dictare la caret
  este în procesul de transcriere, săgețile cele trei de sus și jos … trebuie să se dubleze ca
  mărime … Cele care apar atunci când fac o pauză în dictare să rămână ca până acum."*
  `DropArrow.holdScale = 2`, a transform on the container about its own centre (the pointer's hot
  spot), so the arrangement stays symmetric about the thing it points at.
  - **The two states were drawn identically and mean different things.** The silence one is a
    *suggestion* — he may perfectly well go on talking, and then the heads fade and nothing was
    owed. `hold` has a deadline in it: the microphone is shut, the sentence is coming, and the
    pointer must not move. Same size for both left the one moment that cannot be ignored looking
    exactly like the one that can.
  - **Size and not colour, speed or count**, because size is the only channel on this shape not
    already carrying something — the amber is *this is the arrow*, the wave's rhythm is *inward*,
    three a side is the sequence. Doubled, the outermost pair sits 88 pt out, past the ring's hole
    and into its band, which is where a bigger shape has to be to stay legible.
  - **Instant, both ways** (`setScale`, inside a `CATransaction` with actions off). Core Animation
    would interpolate a transform over a quarter of a second on its own; the growth *is* the
    message, and the shrink is only ever seen on a window already ordered out. `refresh` sets it
    back to 1 on every tick, which is why it is guarded on the value — a 20 Hz assignment is 20
    chances a second for an implicit animation.
  - **The contact sheet has a column for it**: `WT_SHOOT_HALO`'s `…-arrow.png`, middle column,
    `words in flight` — the one pose of this shape that is on screen for a fixed second or two of
    every caret dictation and can therefore never be looked at for long.

## The rewind replaces the heads while a caret sentence is transcribed (2026-09-23)

Victor: *"pe durata transcrierii … să redai efectul de reverse tunnel pe baza sunetului la ceea ce
ai abia dictat, astfel încât, în loc de acele săgeți care se duc spre cursor, să-mi atragă atenția
că trebuie să las acel cursor într-un câmp text … condensat ca să încapă în timpul transcrierii …
fade out foarte repede, după ce dictarea s-a injectat cu succes. În timp cât încă lucrează, el curge
în continuare."*

- **`CaretHalo.setRewind`**, from `syncBorrowedGestures` **before** `setDelivering`, on
  `settling && settlingAtCaret && !listening && !speculative`. The ring changes dress to
  **Reverse tunnel** (`milkdrop7Reversed`, native only) with `use`, never `setStyle` — nothing is
  written down — and `setDestination` keeps answering the rewind's dress while it runs. The
  destination's own dress comes back after the fade (`collapse` + 0.1 s, only if no ring is up).
- **Fed the take, backwards.** `MicRecorder.lastTake` is the whole recording in memory (Int16, last
  120 s, reset at `start`, its **own `takeLock`** — `lock` is held across the teardown, which is
  exactly when the take is read: a `try` on it came back empty on a desk run). `AppDelegate`
  snapshots it at the close into `settleTake`. `rewindWindow` reads it back to front at
  `take / estimate` speed (the chip's estimate), clamped **1×…8×**, by skipping samples — the engine
  is the only listener — and **loops** past the start. `lift` + `undoInputGain` still apply;
  `seeded`/`tailed` do not.
- **Full ink for as long as it runs** (`coastFactor` is 1 while rewinding) and **out in 0.15 s**
  (`rewindFade` = `RewindTimeline.collapse`) when the words land, instead of the half-second collapse.
- **Timed to the engine's typical round trip, not to twice the chip's ceiling** (2026-09-23, late:
  *"the transcription finishes earlier than the animation completes"*). `RewindTimeline.pose`
  runs the approach from Reverse tunnel's own warm-up (`Preset.warmup`, **0.6 s**,
  `WT_REWIND_WARMUP`; every other preset keeps 1.5 s) to `DecodeRate.predict` — 90 % there on
  time, creeping toward 97 % and never at rest when late, C¹ at the seam — and the delivery never
  waits on it. The old span, `max((estimate − 1.5) × 2, 3)` against the local model's ceiling,
  left a 3 s Scribe sentence a third of the way in. `swift test` covers early / on time / late.
- **Ends at 1.2× the prediction, eased out** (2026-09-25: *"estimate to finish in 120% of the time
  estimated … so that the animation is interrupted half way by the transcription done rather than
  having to continue the reverse tunnel effect after scaling down to its final size. also, decrease
  size more accelerated at start"*). Supersedes the 90 % / 97 % creep above: progress is
  `RewindTimeline.easeOut(u)` = `1 − (1 − u)^1.5` over warm-up → `end(predicted:)` = 1.2 × predict,
  then held at rest. On time the words land at u ≈ 0.8, progress ≈ 0.91 (≈ 1.2× rest size), not
  arrived. The opacity still reaches full at the prediction itself (`Pose.time`).
- **Instead of the heads, not beside them**: `arrow.armed` stays down while rewinding. It refuses —
  and the heads keep the job exactly as before — when the take is under 0.5 s, when Reverse tunnel
  cannot be drawn (web engine picked) or with `WT_HALO_REWIND=0`; the log says `⏪ no rewind — …`.
- **The switch costs projectM's 1.7 s warm-up**; the outgoing panel stays up meanwhile (`retiring`)
  and is fed the same reversed samples so it does not freeze.
- **Centred on the receiving window, not on the pointer** (2026-09-30: *"shouldn't be following
  the mouse but should be placed in the center of the terminal or whatever window is receiving the
  input … (or the bound terminal if I'm dictating to a bound terminal)"*). At the close
  `AppDelegate.aimRewind` reads `TerminalBinding.receivingWindowFrame(latch target)` off main — the
  bound tab's window by tty (AppleScript), an IDE/keystroke target's focused window, or with a caret
  sentence (prompt at caret, plain dictation) the frontmost app's focused window — into
  `settleAim` (**in `Envelope`**), pushed to `CaretHalo.rewindAim` while settling. `aim` replaces
  `NSEvent.mouseLocation` in `panelFrame` / `aimEffectAtPointer` while rewinding, and `fadeAim`
  keeps it through the fade. Log `⏪ the rewind aims at the middle of <addr> (x, y)`.
  **No window → the middle of the pointer's screen** (2026-10-01: *"când n-ai pe ce centra tunelul
  … pe centrul ecranului pe care e mouse-ul"*) — a spawn (🔼 ↑, its terminal does not exist yet), a
  sentence whose terminal is no longer bound (set at once), or a window that did not answer (set when the read comes back). Log
  `⏪ the rewind aims at the middle of the pointer's screen (x, y) — …`.
- **Visible from the start at 20 %, as tall as the screen, on the window at half the prediction**
  (2026-10-04, Victor: *"un reverse tunnel vizibil deja … douăzeci la sută opac … de diametru egal
  cu înălțimea ecranului și din locul în care era mouse-ul … să ajungă acolo … la jumătatea duratei
  estimate a transcrierii, urmând ca apoi să se micșoreze"*; not for a spawn, which keeps Sparks).
  `RewindTimeline.stamp`'s opacity floor `startAlpha` 0.2, reached over `fadeIn` 0.15 s once the
  warm-up is over (`Pose.shown`); the start size `RewindTimeline.from(screenHeight:…)` per rewind
  (`CaretHalo.rewindApproachFrom`, the pointer's screen at the close); `travel(elapsed:predicted:)`
  is a smoothstep on the clock to `arriveShare` 0.5 × `DecodeRate.predict`. Supersedes the
  2026-10-02 *on the window once the ring is half the screen across*. Shrink untouched.
- **The warm-up is a burst, and the travel waits for it** (2026-10-05: *"începe să scrie
  transcribing, deși încă n-a apărut reverse tunnel-ul"*). Measured in the log: the fresh engine
  showed at +770 ms after the close (preset load ~170 ms + the 0.6 s wall-clock warm-up), local
  Whisper landed at 0.9–1.8 s, and `travel` had already arrived at 0.5 × prediction — so the
  tunnel appeared on the window and went out. Now `Preset.burstWarmup` renders the warm-up's
  frames at once off screen (`ProjectMHalo.preroll`, log `◯ projectM 7: the warm-up in one burst —
  … in X ms`), `CaretHalo.rewindVisibleFrom` is 0.25 s, and `travel(…, visibleFrom:)` holds it on
  the pointer until then, arriving at half of what is left of the prediction (≥ 0.3 s).
  `WT_REWIND_BURST=0` brings the wall-clock warm-up back.
- **No travel: it falls straight onto the receiving window, sized to *that* window's screen**
  (2026-10-07, Victor: *"the tunnel effect … should just land directly onto the target terminal.
  Not move from around the mouse like before … coming from outside, the reverse tunnel should
  focus on the window and fit on it on its screen, on its center"*). `rewindPoint` is
  `rewindAim ?? rewindStart` — the pointer only while the window is still being asked for, or when
  there is none; `fitApproach(to:)` re-sizes the start when the aim lands. Supersedes the travel
  (and *from where the mouse was*) of the two bullets above; `RewindTimeline.travel` is unused.
- **A bound sentence flies its own effect to the terminal instead** (2026-10-08, Victor: *"instead of
  the reverse tunnel that goes towards the receiving terminal … that effect from around the mouse to
  move … towards that terminal by replaying the sound recorded up to that point backwards …
  condensed to fit the time estimated for the flight"*). `CaretHalo.boundFlight`: destination
  `.bound` and a bound dress that rides the pointer (a preset or page effect, not anchored, no
  `pinnedHorizon`, not the film) → `rewindStyle` is that dress (no rebuild, no warm-up), `rewindPoint`
  lerps `rewindStart` → `rewindAim` on `RewindTimeline.flight` (smoothstep over the whole
  `DecodeRate.predict`), the render timer calls `follow()` each tick, no `approach`/shrink, full ink,
  take backwards at `rewindSpeed` (one pass over the prediction, then looping). Not docked on the
  prompt panel — it ends on the terminal like the tunnel. Anything else bound keeps the Reverse
  tunnel; `WT_HALO_FLIGHT=0` brings it back. Log `⏪ the rewind: … — flying from the pointer to the terminal`.
- **The bound dress is the Retina's height and rides at half the pointer's travel** (2026-11-05,
  Victor: *"cât înălțimea ecranului retina … 50%, în stil paralax. Să nu urmeze direct mouse-ul"*).
  `CaretHalo.parallaxes`: destination `.bound`, its own dress, a riding square (not `coversScreen`, not a
  Reverse tunnel worn for it). `pointerAim` = the middle of the pointer's screen + `parallaxShare`
  0.5 of his offset from it, and it is what `aim` and `rewindStart` read, so the flight leaves from
  the effect, not from the pointer. He drew the allowed box as 396,274 → 1553,909 on a 1920×1080
  frame; half travel is 480,270 → 1440,810. Crossing to another screen jumps with the pointer's
  middle. `WT_HALO_DEMO_DEST=bound` wears it in a demo, on a binary that has the engine.
  `HaloParallaxTests`.
- **A prompt at the caret flies too; only the dust waves and circles** (2026-10-08, Victor: *"Unify
  the experience … if I prompt at caret … I don't want to see the reverse tunnel"*, then *"Only the
  dust effect should go circle … the tendrils … go straight to the target. The dust should be more
  fluid … going on an oscillation towards the destination, and then there it circles around"*).
  `CaretHalo.flies` covers `.caret` as well as `.bound`. A dress with a trail or fluid (`hasTrail` —
  his caret Smoke) flies **straight to the ring's nearest point** (`entryAngle` — superseded the sine
  wave on 2026-10-09: it always aimed at the ring's rightmost point, so from the left the dust crossed
  the ring and orbited back the way it came, *"going exactly backwards"*) and from there
  `RewindTimeline.orbit(…, from: angle)` — clockwise, 1.2 s a turn, **round the window on a
  circle ½ of its shorter side across** (`orbitRadius(for:)`, from the frame `aimRewind` reads; 50 pt with
  no window; *"diameter equals to two thirds of its smallest axis, leaving dust in a circle form"*, then the
  same afternoon *"a circle of the diameter of fifty percent of the window minimum size"*), the
  flight landing on the ring (`orbitEntry`) **by half the prediction** (`dustArriveShare` 0.5, ≥ 0.6 s —
  over the whole prediction it landed with the words and the ring was never seen; Tendrils keeps the whole) — a 50 pt ring opening from the centre until then; any other (Tendrils) goes straight and stays on the centre. The
  afternoon's bow (*"a bit elliptical"*, then *"concave"*) is gone. The Reverse tunnel is left only
  for a dress that cannot ride (and the spawn keeps Sparks).
- **A ⚡ quick question wears Reverse tunnel and nothing else** (2026-10-09, Victor: *"the effect associated during the dictation should be the reverse tunnel … no second effect … then getting smaller until it disappears, fading out around the mouse"*). `CaretHalo.quick` (pushed from `syncBorrowedGestures` as `quickAsk`) makes `setDestination` wear `tunnelStyle`; the same sync keeps `setRewind`, `setCoasting`, `setDelivering` and the arrow off, so the close goes straight to `hide`'s collapse into the pointer — `quickCollapse` 1 s, the ink fading the whole way rather than in its last fifth. The reply pop-up sits above the halo's level and opens on the answer's first words, not before (*"no prompt preview because it's super fast"*).
  **Superseded on the dress, 2026-10-11**: the effect is the `Question` row's (`HaloDestination.quick`),
  default **Question mark** (`HaloStyle.questionMark`). `setDestination` no longer forces
  `tunnelStyle` when `quick` — doing so since the row existed (2026-10-10) had made the row a dead
  switch. The one-effect, no-rewind, 1 s collapse rules above stand.
  **Centred on the Retina, full screen, gone in silence** (same evening, Victor: *"centrat pe retină,
  indiferent unde este mouse-ul … pe tot ecranul și să dispară complet atunci când nu se aude niciun
  zgomot … când face fade-in, să continue cu fulgere"*): `HaloStyle.isAnchored` (the anchored presets
  + this) places the panel once in `show` — `anchoredFrame` answers the Retina's whole frame (lid
  shut: the pointer's screen) — and `follow` never moves it; the bloom and the collapse scale about the
  screen's middle. The film is **`assets/question-mark.mov`, HEVC with alpha** in an `AVPlayerLayer`
  (aspect-fill: the 16:9 clip loses a sliver of each side on the 16:10 Retina), one `AVQueuePlayer` +
  `AVPlayerLooper` for the app, played in `show`, paused when the collapse orders the panel out — so
  under a silent (alpha 0) panel the reel goes on and a voice fades in on lightning in motion. A
  sprite sheet at screen size was 3× upscaled or ~100 MB of cells. **Colour goes into the encoder
  premultiplied**: Apple's decoder returns HEVC-alpha frames premultiplied, and straight colour came
  out 1/α too bright (gold → lemon, bolts white). `tools/build-question-mark.py` keys (`a = max(r,g,b)`
  over a 0.03 floor), picks the 4 s stretch whose ends match best and smoothsteps the last 16 frames
  into the ones that lead into the first. Window alpha = `questionLoud` 0.92 × `level`, times a fade
  to 0 across `questionQuiet` 0.35…1 s of `quietSeconds` — no floor, no swell. **`WT_HALO_DEMO` with
  `WT_HALO_DEMO_AUDIO` shows nothing for it**: `DemoVoice`/`ClipVoice` update `level` only inside
  `samples()`, which only a web host calls; use the fabricated voice (no `_AUDIO`). It **can** be
  checked with the display asleep: `screencapture -o -l<window id>` of the demo's panel (verified
  2026-10-11: centred, 26–44 % of the screen lit while voiced, 0 % from 6 s of silence).
- **⚠️ The ⚡ question wears the dust now, and its edge is the left one** (2026-11-19, Victor: *"the
  question mark animation during asking mode is a bit too distracting … a border similar animation
  like the ones for new terminal or bound terminal, but on the left border … sketch question marks
  with the animated dots … question marks 90 rotated cw … the mouse to keep its sand effect in this
  mode too"*). `HaloDestination.wearsDust` (prompts + `.quick`) → `current(for: .quick)` is Smoke
  under `promptsWearDust`, so the ❓ film, its fly-in and its 𝓯𝔁 row are not reached (kept in the
  file; `WT_PROMPT_DUST=0` brings them back). `syncBorrowedGestures` gives `.quick` the **left** edge
  (`EdgeDust.Edge.left`); `EdgeDustV7` draws it in **marks** mode (`edge` 2): the same grains, finer
  (×0.62) and slower (×0.25), lit inside `v7_qmark` — a question mark's signed distance (hook R 15 round
  (0, 49) from 170° to −90°, stem 34→25, dot at 7, half-width 4.2) turned 90° clockwise (its up = away
  from the edge, its right = down the screen), 10 pt off the edge, one every ~120 pt with jitter, each
  forming and crumbling to loose dust on its own slow clock (`pres`), larger with the voice; a thin bed
  of dust along the edge. The mask fades it from 70 % of the depth (30 % for the fire). Checked offline
  only (`swift tools/render-edge-dust.swift 2 <png> [level] [times…]` — renders the shader from between
  its markers); the live strip was not photographed (screen locked). Desk: `POST /test/edge-dust
  {"edge": "left"}`.
- **The ⚡ marks stand upright, larger, in several cuts, drifting in and out** (2026-11-20, Victor:
  *"vertical, mai mari, să se plimbe în afară și înăuntru"*, then *"un pic mai mari, eventual și de alte
  tipuri de fonturi, mai mici, mai mari"*; he likes the multicolour as it is). `v7_qmark(g, R, hw, open)`
  takes the cut; `v7_mark` draws one per 170 pt cell in **one of five cuts** (`cR`/`cHw`/`cOpen`: the
  first one, heavy round, hairline, condensed, wide light) — **never slanted** (same morning: *"nu mai
  de înclinat, doar schimbă fontul. Folosește patru, cinci fonturi diferite"*) —, scale ×1.45–2.35 (~90–175 pt tall); the
  neighbouring cell is drawn too, since a tall mark spills past its own. Each bobs ±8 pt and slides (its clocks ×1.15, `pace`, *"mărește viteza cu 15%"*)
  between its axis 10 pt past the edge and as far in as the 110 pt strip allows (`92 − halfW`); the
  left mask fades from 80 % of the depth. No longer turned 90°.
- **⚠️ The ⚡ marks walk in and lose their grains, gone by ~230 pt; the edge's cancel fades in 0.3 s**
  (2026-11-20, second pass, Victor: *"din pixelii care apar în partea stângă să se alcătuiască semne de
  întrebare … și care apoi fac fade out, dispărând punctele lor, pe măsură ce se află pe centru"*, the
  band marked on the screen ~240 pt wide; *"să dispară cu fade out pe zero trei secunde. Nu e brutal
  instant"*). Supersedes the in-and-out swing above: each 170 pt cell runs **lives** (4.6–6.8 s, own
  phase); a life is born a third past the edge out of loose dust, forms over its first quarter while
  walking in (eased), and from 30 % of its life its density falls, so grains drop out by their own
  thresholds (never a uniform alpha); a second fade on `d` makes it zero by `gone` 232 pt. Each life
  is a new mark (cut, size, place hashed on the life index). The left strip is `EdgeDust.leftThickness`
  240 pt (knob `edgeDust.leftThickness`), mask from 90 %. **`EdgeDust.cut` fades in `cutFade` 0.3 s**
  (every edge, not only the left) — the rest of the cancel's graphics still vanish at once. The ⚡
  question's edge ends by `cut` every time (its stop reaches `cancelDictationInFlight`), which is why
  it read as brutal. Offline: `swift tools/render-edge-dust.swift 2 <png> 0.3 1 2 3 4 5 6` (a 240 pt strip).
- **The ⚡ marks are a little more visible, and a hidden knob pushes them further for a film**
  (2026-11-22, Victor: *"semnele de întrebare să fie mai vizibile în video (și un pic mai mult și-n
  realitate de fapt)"*). **In reality, a little:** strokes 10 % heavier (`hw × 1.10`), formed density
  `0.92 + 0.30 f` (was 0.80), a grain's threshold reaches 1.15 not 1.3 (more of a stroke's grains lit),
  grains ×1.18 brighter, the binding glow 0.20 against the fire's 0.12, the fade from 35 % of the life
  (was 30 %). Still grains with gaps between them — never a filled glyph; the fire edges and the pins
  are untouched. **For filming: `edgeDust.marksBoost`** (`defaults write ro.victorrentea.wispr-relay
  edgeDust.marksBoost -float 2`, or `WT_MARKS_BOOST=2` for one run; the environment wins; 0.5…3,
  default 1; no menu row; read when an edge is built, so set it before the launch). It is one more
  uniform (`boost`) scaling the same five numbers: at 2 a mark is a near-solid glittering shape, good
  on a compressed video, too loud for daily use; 1.5 is in between. The offline renderer carries its
  own copy of the uniforms (a test pins the two lists): `MARKS_BOOST=2 EDGE_BG=light swift
  tools/render-edge-dust.swift 2 <png> 0.3 1 2 3 4 5 6` (`EDGE_BG=light`: over a white page).
- **The ⚡ left edge stays until the reply pop-up is closed** (2026-11-20, Victor: *"the question mark
  that comes from the left should appear … until I close the answer panel … even if I ask you to dig
  again … during your transcription process, your searching, your initial response"*). It went ~2 s
  after the stop (`patience`), before the answer. `EdgeDust.holds` (`edge == .left &&
  ReplyPanel.quickShown`) keeps the waiting edge's `lastPending` fresh and lifts the 90 s `ceiling`;
  `ReplyPanel.onClosed` → `EdgeDust.release(.left)` 0.25 s later (`quietFade`) unless a sentence is
  open — 🔼 → over the pop-up closes it and opens the follow-up, which takes the edge back. 🔼 ← still
  cuts it. Log `🌫️ the left edge goes — the ⚡ reply pop-up is closed`.
- **⚠️ …until the answering is over, not until the pop-up is closed** (2026-11-24, Victor: *"once the
  questioning, the adversarial is all over, the question marks that come from the left … should
  disappear progressively"*, *"if I'm asking another follow-up question … the question mark starts
  floating again"*). Supersedes the bullet above: `EdgeDust.questionHolds` = left && `quickShown` &&
  `ReplyPanel.liveOpen` (the pop-up still being written: answer, 🌐, 😠, a 🪏 more). When the review
  ends the poll lets go after `patience` (1.2 s) and the edge **drains** — no new marks, the ones on
  their way run out (≤ 6.8 s), log `🌫️ the left edge goes — nothing of the sentence is on its way`.
  A follow-up is a new sentence on the left edge; a 🪏 more on a finished answer brings it back with
  `EdgeDust.hold(.left)` (not on battery, not while filming). Closing the pop-up earlier still
  releases it. Test `testTheQuestionsEdgeIsHeldOnlyWhileItsAnswerIsBeingWritten`. **Not watched on
  the screen yet.**
- **⚠️ The caret's prompt has the bottom edge, its dust making the red pin now and then** (2026-11-22,
  Victor: *"atunci când fac promptare la caret, aș vrea să vină de jos … o animație similară cu cele care
  vin de sus sau din dreapta … punctele care vin să alcătuiască, din când în când, forme care seamănă cu
  pinul acela roșu"*). Supersedes *none at the caret* below: `destination == .caret` → `EdgeDust.Edge.bottom`,
  `EdgeDustV7` `edge` 3 — the same fire (faded from 33 pt in the shader, its mask starting at 90 %)
  plus `v7_pins`: `Glyphs.mapPinShape` as an SDF (`v7_pin`, tip down), in `systemRed` finer grains, one
  260 pt cell each, ~3 lives in 5 a pin (5–7 s), rising from a third below the edge, forming over the
  first quarter, crumbling from 34 %, gone at the strip's top; a life under way at t = 0 is drawn only if
  still forming. Drained: pins crumble where they stand (`drain` 2.8 s). **The strip is at most 13.5 % of
  the screen's height** (same morning: *"să nu ocupe mai mult de 10-15% din înălțimea ecranului … acele
  pinuri"*): `bottomThickness(screenHeight)`, knob `edgeDust.bottomShare` 0.135 (150 pt on the Retina),
  the pins 0.42–0.58 of it (~60–85 pt). The swell is **even ×1.15 about the bottom middle** — ×2 in depth
  alone stretched a pin into a V, more would break the 15 %. Ends with the swell from `pinLanded` (`edgeDust.sent(only: .bottom)`), not the 12 s ceiling;
  `caretLanding` counts in `stillPending`. Seen live in a screen recording the same morning. Offline:
  `swift tools/render-edge-dust.swift 3 <png> 0.3 1 3 5`; desk: `POST /test/edge-dust {"edge": "bottom"}`.
- **⚠️ The stop's wave is back on the local engine, and every fire edge ends by its grains riding out** (2026-11-22
  afternoon, Victor: *"un semn vizual evident că am terminat de vorbit"* — the wave wipes the pointer's dust only,
  the edge stays until the words are in; of the right edge, filmed: *"să dispară fără să se deformeze, pur și simplu
  să nu mai intre alte puncte"*). The wave had not fired since 2026-11-16: `endDictation` asked
  `recorderBehindListening` AFTER `source.stop()`, and the local recorder drops `isRecording` inside that call (Wispr's
  drain kept it true). `AppDelegate.stopWaveOnce` now runs before the stop (2 s guard for a second press). The bullet
  below, for the bottom edge, holds for top and right too: no density cut, no swell on `sent` (`EdgeDust.leave`),
  rows born after `stop` not drawn (`alive` for every non-marks edge), `drain` 3.4 s. Not seen live when written:
  the next sentence's log must say `🌊 the stop's wave leaves`.
- **The caret's bottom edge ends by its grains rising out — no swell, no lifting line; its peaks 18 % lower**
  (2026-11-22, Victor: *"un pic mai mici vârfurile munților, 15%, 20%"*; *"se ridică tot cu o linie artificială
  în sus, sare și se deformează … când dau efectiv paste-ul, ar trebui să se ducă punctele în sus și să dispară
  natural … să nu mai apară altele noi"*). Supersedes the ×1.15 swell and the 52 pt/s density cut for this edge:
  `EdgeDust.leave` skips `setSwell`/intensity 2 on `.bottom`; in the shader (`pins`) the fire's density is not
  cut — each sheet's rows of grains that left the edge after `stop` are not drawn (`alive`, per row, so no
  grain is clipped), the rest ride on and die at the tips; the glow goes in 0.8 s, a pin crumbles in 1.4 s;
  `drain` 3.4 s. `h *= 0.82`. Offline: `EDGE_STOP=2 swift tools/render-edge-dust.swift 3 out.png 0.3 1.9 2.4 3 3.8`.
- **The ❓ opens by flying out of the pointer** (2026-10-29, Victor: *"semnul întrebării … să plece
  de sub mouse către centrul ecranului când apare. Zoomeze in"*). `flashQuestion` animates `stage`
  (`question-fly`) from `questionFrom` 0.08 of its size centred on the pointer (clamped to the
  Retina) to the whole screen over `questionFly` 0.4 s at `questionLoud`; the 0.3 s fade starts when
  it lands (`questionFlashUntil` covers both). `show`, `hide` and `dock` remove the animation.
- **Under Victor Mac' ⌥⇧ zoom an anchored dress goes above the glass** (2026-10-28, Victor: the ❓
  never showed while zoomed). The zoom is an opaque window at `.maximumWindow + 3` filming the display,
  and the halo is `sharingType = .none` — not filmed and under the glass. `CaretHalo.restLevel`:
  zoom on (`ReplyPanel.shareZoomOn`, its watcher's `shareZoomChanged` re-levels a ring already up) and
  `drawn.isAnchored` → `.maximumWindow + 4`, unmagnified over the picture like Victor Effects. A dress
  that rides the pointer stays under: the zoom draws its cursor away from the real pointer.
- **The dust circles the caret when Accessibility can find one** (2026-10-10, Victor: *"shouldn't go
  and circle around the window, but should circle around the cursor if we can locate a cursor into
  the window … the diameter … should be a bit smaller … only for the dust"*). `aimRewind` asks
  `TerminalBinding.receivingCaret(target, in: frame)` beside the frame: the receiving app's focused
  element → selected range → bounds of the character **at** the caret (left edge kept; a zero-length
  range answers 0×0 in Terminal.app, a `\n` answers the rest of the line). Terminal.app gives its real
  cursor (measured: just after `❯ `); VS Code its focused textarea's frame (2026-10-16, below the pin
  section). A caret outside the window frame is dropped. `CaretHalo.rewindCaret` → the dust's ring
  centre, radius `RewindTimeline.caretOrbitRadius` 70 pt (`WT_CARET_ORBIT`); every other dress keeps
  the window. Log `⏪ the rewind aims at the middle of … — its caret at (x, y)` / `— no caret found in it`.
- **The dust sweeps the lane right of the caret, not the caret itself** (2026-10-14, Victor: *"the
  target of the dust shouldn't be exactly the cursor, but cursor plus twenty percent … of the width of
  the screen to the right … That's where the text will usually land"*). Supersedes the 70 pt ring of
  the bullet above: `RewindTimeline.caretLane` — an ellipse from the caret to `laneShare` 0.2 × the
  caret's screen width right of it, clipped at the receiving window's right edge (`rewindLanding`),
  ≥ `laneMinWidth` 80 pt, `laneHalfHeight` 36 pt; the period stretched to keep the old ring's pace.
  Flight lands on the lane's nearest point (`entryAngle(on:from:)`). No caret → the window ring as before.
- **Tendrils lands on the caret too; the puzzle and the stars shrink onto it** (2026-10-10, Victor:
  *"și tendrils … să se ducă la poziția carrot-ului similar. Iar dictation-ul simplu să se micșoreze
  … puzzle … să se ducă … pe poziția cursorului. Și la fel și stars"*). A straight flyer aims at
  `rewindCaret ?? rewindAim`. An anchored dress (`CaretHalo.anchoredFlight`: destination `.wispr` —
  the plain dictation's Mosaic — or `.spawn`'s Sparks) is kept through the transcription instead of
  the Reverse tunnel: `flyAnchor` slides its square (`anchor`, from `anchorStart`) on `flight`'s
  clock onto the caret, else the window's middle — for a spawn onto the pointer latched at the close
  (its terminal does not exist yet) — while it shrinks at `sparksShrink`. Log `⏪ the rewind: … —
  shrinking onto the caret` / `… onto the pointer`. `WT_HALO_FLIGHT=0` brings the tunnel back.
- **The plain dictation's puzzle zooms into the receiving window, and the heads stay on its caret**
  (2026-10-14, Victor: *"the puzzle effect should zoom into the receiving border, not on the cursor
  … but on the receiving border of the application that we input. And also display … the arrowheads
  going towards where the cursor is placed"*). Supersedes the bullet above for `.wispr` only:
  `AppDelegate.aimRewind` writes the window frame to `CaretHalo.rewindLanding`, and `flyAnchor` then
  runs `coverFlight` (the dock's move, shared with `dockTick`) on `flight`'s clock — the panel's frame
  goes from the square to the window inset by `FocusFrame.lineWidth` (the orange outline stays in
  sight round it), the picture scaled to cover it, no `sparksShrink` inside. `settleLanding` (in
  `show`/`rebuild`) gives the panel its size back. **The heads are not replaced by this rewind**
  (`rewindHidesHeads` false for `.wispr` + anchored): they hold on `headsAt` (the caret) through the
  transcription, above the puzzle (`.statusBar` over `.statusBar − 1`). No window found → the old
  caret/middle slide. Log `⏪ the puzzle zooms into the receiving window — W×H at (x, y)`.
- **A spawn's stars fly straight onto the new terminal — one journey** (2026-10-10, Victor: *"am
  văzut acum două mișcări … vreau să fac o singură mișcare de la unde era către unde se duce la
  dictarea în terminal nou"*). They shrank onto the pointer, then docked on the prompt panel, and the
  outline flew on to the window. Now `AppDelegate.aimRewind` asks `SpawnTerminal.predictedFrame(near:)`
  off main at the close (the same `board` + `slot` the launch uses, against Terminal's windows now —
  Terminal not launched to ask) and writes its middle to `CaretHalo.spawnLanding` (no lateral display →
  the pointer); `anchoredTarget` holds still until it lands. The ring is then **not docked** on the
  panel. Log `⏪ the stars fly to where the new terminal will open — W×H at (x, y)` (Cocoa) beside the
  launch's `tiled at` (AppleScript), `◯ halo not docked … — the stars end where the new terminal opens`.
  **Superseded 2026-10-14: into the prompt panel's corner instead** (Victor: *"the stars … should go
  into the corner … where the preview prompt window appears in a moment … you don't know where the
  new terminal is going to land"*). `aimRewind` writes the middle of `RelayWindow.promptCornerEstimate()`
  (the pointer's screen's top-left, `margin` in, ≤ 520 × 200) to `spawnLanding` at once — no
  AppleScript; `SpawnTerminal.predictedFrame` is deleted — and the ring **is docked** on the real
  panel when it comes up; the send flight carries the panel on to the window. Log `⏪ the stars fly to
  the prompt panel's corner — (x, y)`.
- **At the close the spawn's stars and a bound sentence's effect freeze and fade; the bound one
  comes back still on the terminal's middle** (2026-10-29, Victor: *"să înghețe în modul în care era
  la momentul închiderii dictării și să facă fade-out pe durata de juma de secundă sau și mai puțin …
  să nu se ducă spre locul în care apare preview-ul … fără să mai facă slide … pe centrul … ariei
  terminalului, fără să se rotească ca acum"*). Supersedes, for `.spawn`, the flight into the prompt
  panel's corner and the dock on it (2026-10-14 above); for `.bound` with a dress that rides
  (`flies` — his Reverse tunnel, which has a trail), the flight to the caret and the orbit round it.
  `CaretHalo.freezeAndFade`: the engine's loop stops (`stop` keeps its last frame), the panel fades
  over `stillFade` 0.4 s; `frozeThisRing` blocks the dock. A spawn stays out until `hide`; a bound
  one (`stillLanding`) waits for the fade **and** `rewindAim` (the window's middle — not the caret),
  then `landStill` places it there, restarts the engine fed the take backwards, and fades in over
  `stillReturn` 0.2 s — no flight, no orbit, no `flightScale` shrink; the tunnel keeps its own
  approach. The words' landing takes it out in `rewindFade` as before. A bound take too short to
  rewind freezes and does not come back. `WT_HALO_STILL=0` brings the flights back. Log `⏪ the … freeze
  at the close and fade`, `⏪ the effect is back on the terminal's middle (x, y)`,
  `◯ halo not docked on the prompt panel — it froze and faded at the close`.
- **The stop's wave wipes the frozen effect, at the press** (2026-11-06, Victor: *"ringul acela să
  curețe orice animație care a înghețat … s-o șteargă pe măsură ce merge"*). Supersedes `stillFade`
  whenever a wave leaves; the 0.4 s fade stays only for a sentence no press of his ended.
  `AppDelegate.endDictation` → `StopWave.fire`, then `CaretHalo.wipeWithTheWave`: same condition as
  the close's freeze (`freezesAtClose`), but **the freeze moves to the press**, because on Wispr the
  close is 171 ms later at the median and 6.5 s at worst, and a picture still alive under the ring
  would lose in one frame all the ring had crossed. The close finds `frozeThisRing` and only says
  where a bound effect lands. The panel is alpha 0 and the mask off once the crest has passed its
  farthest corner (`StopWave.clearing`, ~0.35 s for the 1117 pt bound square, not the wave's 1.1 s),
  so `landStill` does not wait for the ring to leave the screen. **A frozen panel does not ride**
  (`follow` returns while `frozenAt` is set): the mask is cut for where it froze. `show` takes a
  mask left behind. Caret sentences do not freeze, they fly, so the wave leaves them alone.
  Review on the real page: `WT_PROJECTM_DIR="/Applications/Walkie Talkie.app/Contents/Resources/projectm"
  WT_HALO_ENGINE=native WT_HALO_DEMO=8 WT_HALO_DEMO_DEST=bound WT_HALO_DEMO_WIPE=3.6 WT_HALO_DEMO_AUDIO=1
  ./.build/debug/WalkieTalkie` with `screencapture -V`; **press while the effect is loud**, at a pause
  in the clip milkdrop7 has already gone out by itself and it reads as a wipe ahead of the ring. Log
  `🌊 the wave wipes …`, `⏪ the … freeze at the press`.
- **Nothing moves on screen while the words are transcribed** (2026-11-09, Victor: *"când valul …
  curăță ecranul, pe durata transcrierii nu mai vreau să văd niciun alt efect pe ecran. Ajunge doar
  acel atom din colț … efectul grafic este când eu dictez. Transcrierea e un proces de background"*).
  `CaretHalo.quietSettle` (on; `WT_QUIET_SETTLE=0` brings the old settle back). The wave now wipes
  **every** dress at the press (`freezesAtClose` no longer asks the destination — caret, bound,
  spawn, Wispr), and from there to the words' landing `syncBorrowedGestures` keeps down the rewind /
  flight / `landStill`, the coasting ring, the delivering heads and the orange `FocusFrame` (it stays
  for the microphone, not the settle). After the wipe `headsOrigin` answers nil, so the heads do not
  come back during Wispr's drain. What is left: the chip's `Transcribing…` row and the corner atom.
  Supersedes, while it is on, every *through the settle* bullet in this file (rewind, flights, dust
  orbit, heads held, `landStill`). A film dress (no web view) cannot freeze: it collapses at the close.
- **Two things come back into the quiet settle** (2026-11-10). **The caret pin**, with its ring
  filling in the hole (Victor: *"când fac dictare la caret sau promptare la caret, în continuare
  trebuie să arate pinul acela cu progresbarul interior ca înainte"*): `setDelivering` is no longer
  gated on `quiet`, the wave hides the arrow only off the caret, and `headsOrigin` answers for a
  caret sentence after the freeze. **The pin no longer breathes** (*"să facă la fel un fel de shine
  la diagonală … să nu se umfle și să se dezumfle … să rămână fix în locul … în care va intra
  textul"*): `DropArrow.pulses` off (`WT_PIN_PULSE=1` brings it back) — held at `holdScale`, the
  glint sweeping unbroken and the ring filling are what move. **Reverse tunnel in the atom's
  corner** (*"în locul acelui atom din colțul ecranului … pune-i efectul de reverse tunnel, redând
  audio înregistrat pentru [propoziția] care acum se transcrie"*): `CornerTunnel`, its own
  `ProjectMHalo` square (230 pt, the preset with no trail canvas, a radial mask so no square edge
  shows) on `PromptAtom.home`, fed the take backwards at `take / DecodeRate.predict` (1…8×,
  looped) — from the close to the landing (`settle`, from `syncBorrowedGestures`), and on through the
  held prompt in the atom's place (`hold`, from `RelayWindow.syncPromptAtom`, which then shows no
  atom; a hover that reveals the dialog fades it, leaving brings it back). The atom stays the
  fallback where there is no take: typed prompt, test route, a take under 0.5 s, battery, ⚡. A take
  is this sentence's only — still settling, landed < 3 s ago, or already claimed by the held prompt;
  `release` drops it when no prompt rests. `WT_CORNER_TUNNEL=0` turns it off. Desk: `POST
  /test/corner-tunnel {"on": true, "capturable": true, "seconds": 6}` (a synthetic 140 Hz take),
  `GET /test/state.prompt.cornerTunnel`. Log `🌀 …`. Trap paid for: `show` after a `hide` still
  fading must animate the alpha back — a plain `alphaValue = 1` loses to the running animator.
  **Second trap, same day: the pin's caret comes from `FocusFrame`** (`onCaret` → `headsAt`). The
  quiet settle had turned the frame off, and `setActive(false)` answers `onCaret(nil)` — no `pinAt`,
  `armed` false, the pin gone with the wave though `setDelivering` was on. The frame now stays active
  through the settle with `outlines = false`: it reads the caret every 0.2 s and draws no red line.
- **⚠️ The wheel is under the pointer, not in the corner** (2026-12-16, Victor: *"the loading wheel with dust
  in the corner should appear right under the mouse, exactly centered on the mouse, and the dust should
  actually literally start from right under the mouse, fading quickly in and then rotating … so it doesn't
  distract me by showing the spinning wheel in the corner"*). `CornerTunnel.atPointer` (`WT_WHEEL_AT_POINTER=0`
  for the corner, one run): `settle(true)` centres `home` on `NSEvent.mouseLocation` at that moment and the
  wheel stays there (it does not follow); `hold` keeps it (it moved it to the atom's corner until then). A
  fresh dust wheel still opens out of its centre — the pointer — and now fades in over `fadeIn` 0.15 s. The
  class keeps its name. Its square is where the send's outline leaves (`wheelFrame`, `overlay-chip.md`).
  Not yet seen on his screen when written.
- **The corner has three dresses; Dust is the default** (2026-11-13, Victor: *"I wanted to go back
  to the Atom. Or also maybe try the dust effect that moves like a loading icon, not perfectly
  regular … moving on a circle … within the area of the current reverse tunnel effect"*).
  `CornerTunnel.Dress` — `dust` / `tunnel` / `atom`, defaults key `cornerFx`, picked under
  `𝓯𝔁 ▸ Transcribing: …` (`WT_CORNER_FX=…` for a run; `WT_CORNER_TUNNEL=0` = atom). **Dust** is his
  caret Smoke (`pmh_set_canvas` mode 6) on a canvas of its own in the same 230 pt square, its stamp
  driven round `dustPoint` at 60 Hz: clockwise, a lap every 1.6 s on average, the pace wandering
  0.5–1.5× and the ring 0.15–0.25 of the side, fed the same take backwards. **Atom** draws nothing
  here: the atom for the held prompt, an empty corner through the settle. Three numbers paid for on
  desk shots: his saved Smoke `Size` (0.0012, set for a screen) is a wisp on 230 px, so the dust has
  its own knobs (`dustKnobs`: radius 0.003, gain 0.35, fade 0.9; `cornerDust.radius|gain|fade|opacity`
  in the defaults); the solver grid is ¼ of the canvas, 4 pt blocks at 230 px, so the canvas is 3×
  the square (`dustGrain`, `cornerDust.grain`); and it does not take `FluidTuner` from the pointer's
  halo (`ProjectMHalo.tunes = false`). The demo route rebuilds the engine, so a `defaults write` +
  `POST /test/corner-tunnel` shows a new knob with no restart. **Photograph the screen the pointer
  is on** — the answer's `frame` says where (the first shot of an empty main screen was that).
- **A fresh install looks like his Mac: the built-in defaults are his settings** (2026-11-22, Victor,
  of the teaser filmed in a clean VM: *"Dar de ce e cercul de fulgere? Nu mai vreau. Default trebuie
  să fie dust, efectul de dust, și cu marginile de edge. Ia setările actuale din aplicația reală
  instalată pe Mac-ul fizic și setează-le ca default-uri în aplicația Walkie Talkie."*). The dust is a
  trail and only the native engine draws one, and an unset `haloEngine` read as `web`: so
  `smoke.isAvailable` was false, `promptsWearDust` was skipped, the prompt took its destination's
  preset (Tunnel, bound) on butterchurn and that ended as the film — while the Metal edge strips drew
  fine. His Mac has `haloEngine = native` saved, which is why nobody saw it. Now:
  `HaloEngine.unset` = native (`defaults write … haloEngine web` still the escape hatch),
  `HaloVoice.unset` = spectrum, the caret's `fallback` = Smoke, and `FluidTuner.builtIn` carries the
  two sliders he had moved (Smoke `Size` 0.0012 against the solver's 0.002, Ink `Force` 7401 against
  12000) — the tuner's Reset returns to those. `FreshInstallLookTests` pins them. **A visual
  preference he settles on becomes the code's default the same day**; a look that exists only in his
  `defaults` is a look no one else gets. Proof without his screen or his preferences:
  `CFFIXED_USER_HOME=<empty dir> RELAY_SHOOT=1 WT_ALLOW_DIRECT=1 WT_PROJECTM_DIR=$PWD/assets/projectm
  WT_HALO_DEMO=9 WT_HALO_DEMO_DEST=bound WT_HALO_DEMO_AUDIO=clip WT_PM_ORBIT=1 WT_PM_SHOOT=<dir>/pm
  ./.build/debug/WalkieTalkie` — an empty preferences domain, every window offstage, the engine's own
  frames as PNGs; the log must say `smoke — Smoke, … in the native engine`. (Without
  `WT_PROJECTM_DIR` that run does not find `assets/projectm` and draws the film.) Not proven: that
  projectM's OpenGL context comes up inside the Tart guest — if it does not, `ProjectMHalo.fail`
  still ends in the film there.
- **Every prompt wears the dust, and an edge of the screen says which prompt** (2026-11-16, Victor:
  *"besides the clean dictation, all the prompting should use the same dust effect … to distinguish
  the 3 from each other, during the dictation into a new terminal, there should be an effect similar
  to dust, but spread over the entire top edge … The same dust effect, spread over the entire right
  edge, should happen for the prompting bound to the terminal behind. The effect should be delicate
  on the edge, barely visible"*). `HaloStyle.promptsWearDust` (on; `WT_PROMPT_DUST=0` for a run):
  `current(for:)` answers Smoke for caret / bound / spawn (`HaloDestination.isPrompt`), their saved
  picks are kept and not read, their three rows are off the 𝓯𝔁 menu — *"momentarily remove the other
  2 … comment them out for a second"*, so do not delete the styles. Plain dictation (`wispr`) and the
  ⚡ question keep their own. **`EdgeDust`** owns a click-through strip on that edge (110 pt deep,
  masked to nothing away from the edge, panel alpha 0.9) and the lifecycle; **the picture in it is
  `EdgeDustV7`, *Shader fire dust*** — a Metal fragment shader: tongues of fine multicoloured grains
  (cells 3.9 / 5.4 / 7.5 pt) licking in from the edge, dense at the base, single grains at the tips,
  each tongue its own hue, taller with his voice. **How it was chosen, so it is not re-derived**: the
  first build's Smoke with a stamp sweeping the edge — *"să nu se miște pe edge nimic"*; a still
  glitter of emitter grains — *"e prea slab"*, then *"nu arată a dust"*; then nine pictures written
  by subagents and shown in turn with their names mid-screen (`POST /test/edge-dust-show`), three
  viewings: Real smoke, Emitter smoke, Field dust, Dust flames, Ember dust refused and deleted
  (commit `279a3867` has them), Shader smoke (`EdgeDustV3`) and Curl dust (`EdgeDustV4`) the other
  finalists, still in the build and commented out of `EdgeDustPictures.all` (*"7 rămâne. comentează pe
  celelalte 2. șterge pe cele precedent refuzate"*). Numbers he set on 7 by eye, in four asks: grains ×1.5
  then ×1.15, brightness ×1.2 then ×1.5, reach ×0.7 then ×1.15. Top for a spawn, right for a bound sentence, none at the caret; from
  `syncBorrowedGestures`. **It outlives the microphone**: `waiting` while `stillPending` (settling, a
  panel coming or held, keystrokes or a spawn in flight), then `sent()` from `deliverToTerminal`'s
  `.delivered` / `spawnClaude`'s bound window — *"it doubles its size and opacity and then fades out,
  suggesting the message was sent"*: strip ×2 deep about the edge (`sublayerTransform`), alpha ×2,
  the picture at intensity 2, 0.35 s, held 0.45 s, out in 0.8 s. **It comes in from beyond its edge**
  (2026-11-21, Victor: *"să se ridice de la margine spre interior, nu să apară brusc, deja deschise"*):
  a fresh edge slides the strip in from one depth off the screen over `EdgeDust.enter` 0.7 s
  (ease-out) while the panel fades up — every edge, the ⚡ left one too. **The top edge is 143 pt
  deep** (`edgeDust.topThickness`, ×1.3 the right's 110 — *"fă-o 30% mai mare"*, same day). Nothing pending for 1.2 s, a flip
  to the caret mid-sentence, a cancel, or 90 s: out in 0.4 s with no swell. Knobs
  `edgeDust.alpha|thickness`. A new picture is an `EdgeDustPicture` (`EdgeDustPictures.swift`) added
  to `all`; `edgeDust.variant` / `POST /test/edge-dust-pick` choose among those listed. Desk: `POST
  /test/edge-dust {"edge", "seconds", "sent", "capturable"}`. Log `🌫️ …`.
- **A cancel is wiped where it is, by the wave** (same day: *"când dau cancel să nu meargă în colț
  stânga sus, ci să facă acel wave în jurul mouse-ului care să curețe animația"*). The cancel's short
  settle sent the dust to the corner like a stop; `cancelDictationInFlight` now fires `StopWave` and
  `CaretHalo.wipeForCancel` (which refuses the flight for this ring), and drops the edge.
- **⚠️ The flight to the corner is OFF; the wave wipes the dust again** (2026-11-16, the evening's
  last word on it, after four passes: *"m-am răzgândit în privința fumului: la terminarea dictării,
  să revenim la inelul care se mărește din dreptul mouse-ului și șterge ecranul. nu mai vreau ca
  dustul să se ducă la spin wheel. revenim și la spin wheel de dust cum era ieri în colțul stânga
  sus. iar când termină injectarea textului spin wheel dispare făcând un fadeout scurt"*).
  `CaretHalo.dustFliesToCorner` is false (`WT_DUST_FLIGHT=1` for a run): `flyToCorner` answers false,
  `wipeWithTheWave` runs as before 2026-11-16, `CornerTunnel` draws its own Dust wheel (its 0.2 s
  warm-up is kept). **The two bullets below this one and the *At the stop the dust flies* one describe
  code that is still in the file and not reachable** — do not re-enable it on the strength of them.
  New with this: **the wheel stays until the text is in** — `CornerTunnel.stillDelivering` (a panel
  coming, keystrokes or a spawn in flight, `caretLanding`) keeps it turning past the settle's end,
  re-asked at 5 Hz, 15 s at most, then out in 0.25 s. **A cancel cuts everything at once, no wave**
  (*"iar la cancel dispare brusc toată grafica de pe ecran (fără inel)"*, superseding the same
  day's *wave on cancel*): `cancelDictationInFlight` → `CaretHalo.vanishForCancel` (panel alpha 0 and
  out in the call; `hide` only stops the engine), `EdgeDust.cut`, `CornerTunnel.cut`.
- **⚠️ The edge is on the pointer's screen, and follows it there** (2026-11-22, Victor: *"Efectul de edge
  trebuie să apară pe ecranul pe care e și mouse-ul. Nu doar pe Retina întotdeauna. Dacă mut mouse-ul, se
  mută și efectul pe acel ecran. Să schimbăm asta."* — **supersedes the bullet below**). `EdgeDust.show`
  takes `EdgeDust.screen(under:of:)` (the screen holding the pointer, else the nearest — negative
  coordinates, the top row's `y == maxY`, a gap, the lid closed all land on a real screen), the demo route
  too. While the edge is `listening` or `waiting`, a 10 Hz timer (`startFollowing`, no event monitor,
  nothing per frame) asks `ScreenFollow.step`: **the pointer must have been on one other screen for
  `ScreenFollow.dwell` 0.3 s** — a brush over the seam or a display crossed on the way moves nothing. Then
  `move(to:)`: the old strip is ordered out at once (no drain there), a **new panel** is built for that
  screen's frame and depth (the bottom's share of *its* height; a new `MTKView`, so the backing scale is
  the new screen's) and slides in over `enter`; `phase`, `edge`, `turn`, the poll and the feed are
  untouched. **An edge that is `leaving` never moves** — it drains where it is (the timer dies in `leave` /
  `cut`). Do not go back to reading the pointer's screen once in `show`: that was 2026-11-21's *stuck on
  the screen it started on*. Log `🌫️ the … edge moves to the pointer's screen`. `EdgeDustTests` hold the
  pure part; the move itself was **not seen live** when written (it needs two displays and his hand).
- **~~The edge is always on the Retina~~ — superseded 2026-11-22 by the bullet above** (2026-11-21, Victor: *"animația de Edge rămâne blocată pe
  ecranul pe care a pornit … pune animația de Edge doar pe retina întotdeauna"*): `EdgeDust.show` takes
  `CaretHalo.retina`, the pointer's screen only with the lid closed — like the subtitle band.
- **An edge is drained, not faded** (2026-11-21, Victor: *"să nu facă fade, ci pur și simplu să nu
  mai vină altele, iar cele care au venit deja să-și continue traiectoria până dispar cum dispar de
  obicei"*). `EdgeDust.leave` asks `EdgeDustPicture.drain()` (default 0 = the old fade): `EdgeDustV7`
  sets its `stop` uniform — the fire's density is cut where the field left the edge after `stop`
  (52 pt/s), so the flames lift off their base and die at their tips (~2.6 s); a ⚡ question mark born
  after `stop` is never drawn, the walking ones finish (≤ 6.8 s), the bed lifts at 14 pt/s. A sent
  message still swells (intensity 2, ×2) on top. Then a 0.15 s fade for leftovers. `cut` (a cancel)
  keeps its 0.3 s fade. Offline: `EDGE_STOP=2 swift tools/render-edge-dust.swift 0 out.png 0.3 1.9 2.4 3 3.8`.
- **The Dust wheel opens out of its centre, and a cancel only stops it** (2026-11-21, Victor: *"la fel
  la acel punct în care dispare … dintr-un punct central … o spirală scurtă până ajunge pe
  circunferință … dacă la orice moment se întrerupe … nu faci fade out, ci pur și simplu nu mai continui
  mișcarea"*): a fresh show is `collapse` backwards — no alpha fade, the ring's radius 0 → full over
  `collapseTime` (smoothstep), the stamp ×2 → ×1 (`startCircling(grow:)`). `cut` on the dust: the
  stamp stands where it is, fed silence, fading over `dieOut` (see the 2026-12-04 bullet below); other
  dresses still go at once.
- **The cancel's "no wheel" mark lasts 2 s** (2026-11-22): a cancel that opened no settle left `CornerTunnel.cancelled`
  up and the next sentence drew the atom instead of the Dust wheel; `cancelledAt` + `cancelSettleWindow`.
- **No corner wheel for a cancelled sentence** (2026-11-21, Victor: *"if I cancel a dictation, there
  should be no spinning wheel in the left corner top"*): `CornerTunnel.cut` lands before the cancel's
  own short settle, which brought the wheel up again; `cut` now sets `cancelled`, that settle draws
  nothing, and its end clears it.
- **The Dust wheel ends by winding into its centre and dying out there — no fade** (2026-11-21,
  Victor: *"la final, mișcarea să se ducă spre centru și apoi să se stingă de la sine, în loc să facă
  fade … să se mărească ca mărime și să se oprească în centrul cercului"*). `CornerTunnel.collapse`
  replaces the dust's half-lap fade: over `collapseTime` 0.7 s the ring's radius goes to 0
  (smoothstep) while the lap speeds up, the stamp (`PMH_FLUID_RADIUS`) grows ×2; then the stamp stands
  on the centre, fed silence (`quiet`), and the smoke dissipates by itself for `dieOut` 1.6 s; only
  then a 0.2 s fade for what is left, and out. A show in the meantime restores the radius and the
  ring, at the angle it had. **The collapse waits `collapseGrace` 0.3 s, still circling** — the
  settle's end and the atom's hold come ms apart, and a collapse begun between them drew two comets
  (same evening: *"apar de două ori"*). The tunnel dress keeps its `fadeOut`.
- **⚠️ …and the dying-out is a slow fade with no cut at the end** (2026-12-04, Victor: *"se oprește
  din învârtire, face un pic de difuzie fumului. Dar apoi … un fade foarte rapid, ori pur și simplu îl
  dispare cu totul. Trebuie să facă fade natural cât mai lent până dispare cu totul de la sine"*).
  Supersedes *`dieOut` 1.6 s, then 0.2 s* above: the dye dissipates at `fade` 0.9/s (≈ e^−0.9t), so
  ~20 % of it was still there when the 0.2 s fade cut it. Now `CornerTunnel.dieOut(_:_:after:)` — for
  the collapse (from the moment the stamp reaches the centre) and for `cut` — fades the panel's alpha
  over `dieOut` **3.5 s**, eased in (`controlPoints 0.5, 0, 0.9, 0.7`), and the dye dissipates at a third of
  its 0.9/s meanwhile (`dieOutFade`) — at 0.9/s it was gone in ~2.5 s on screen, before the alpha moved.
  A `show` meanwhile animates the alpha back and restores the dissipation.
- **The pointer's own smoke is the wheel — one unbroken movement** (2026-11-16, third pass: *"dustul
  care vine de la mouse trebuie să devină mai mic și mai intens pentru a da senzația că chiar el
  începe să se învârtă. ideal chiar acel smoke să se învârtă pe bune … ca o animație continuă"*).
  Supersedes the hand-over in the bullet above: arrived, `CaretHalo.aim` goes on along
  `CornerTunnel.dustPoint` round the atom's centre, on the same engine and panel. **It joins the ring on
  the tangent** (`entryAngle`, `wheelPoint`): the flight used to end at 3 o'clock whatever the
  direction, and the clockwise ring then ran back at the pointer — *"să nu se «întoarcă» … a pornit
  cw, «împotriva» direcției pe care a venit"*. During the flight
  its knobs run (cubic, so the streak keeps his look) from his sliders to `cornerKnobs(canvas:)` —
  the corner dust's radius, gain and fade re-expressed for a screen-sized canvas, plus force and
  **`PMH_FLUID_KNEE`** (new knob, `look.motionKnee`): at the standard 0.5 canvas-widths/s a 46 pt
  ring on a 1728 pt canvas is worth ~1 % dye, so the knee is scaled by `side / width`. `hide` keeps
  the panel and its render timer; `CornerTunnel.sync` asks `standIn.adopt` before drawing and, while
  `delegated`, draws nothing and calls `standIn.end` when it would have hidden → `endCornerOrbit`
  (fade 0.6 s, sliders restored, engine stopped). Unadopted for 2.5 s after arriving (no take, another
  dress) it goes by itself; 90 s is the ceiling; a new ring restores the sliders at once. The
  corner's own engine still draws the wheel when no pointer dust flew (typed prompt, battery, the
  demo route). Log `💨 …`, `🌀 the corner's wheel is the pointer's own dust`. Not seen on a screen
  when written.
- **The edge's picture is a variant, and nine are in the build to choose from** (2026-11-16, of the
  glitter: *"dustul de pe margine nu arată a dust. mai încearcă încă 5 moduri … să imite animația
  dust din jurul mouse-ului dar liniară … redă-le alternativ cu un label mare pe centru ecran, să le
  aleg"*, then *"și încă 3 efecte tip «foc» dar cu praf"*). `EdgeDustPicture` (`EdgeDustPictures.swift`)
  draws into the strip `EdgeDust` hands it; `EdgeDustPictures.all`: 0 Glitter, 1 Real smoke
  (`ProjectMHalo` Smoke, puffs dropped at shuffled spots — `pmh_lift_pointer` lifts the stamp so a
  jump is not a streak), 2 Emitter smoke, 3 Shader smoke (Metal, 1 px/pt), 4 Curl dust (CPU dye
  buffer in a curl-noise field), 5 Field dust (SpriteKit noise field), 6 Dust flames (emitter
  segments), 7 Shader fire dust (Metal), 8 Ember dust (CPU grains with short trails). Each was written
  by a subagent and checked only on offscreen stills, never live. Sentences wear `edgeDust.variant`
  (defaults; `POST /test/edge-dust-pick {"variant": n}`); **the show**: `POST /test/edge-dust-show
  {"seconds", "rounds", "only": [n…], "capturable"}` — each on both edges with `n · title` mid-screen
  and a synthetic voice, `{"stop": true}` ends it. Once he has picked, delete the losers.
- **A cancel is wiped where it is, by the wave** (same day: *"când dau cancel să nu meargă în colț
  stânga sus, ci să facă acel wave în jurul mouse-ului care să curețe animația"*). The cancel's short
  settle sent the dust to the corner like a stop; `cancelDictationInFlight` now fires `StopWave` and
  `CaretHalo.wipeForCancel` (which refuses the flight for this ring), and drops the edge.
- **At the stop the dust flies to the corner's wheel** (same day: *"when the dictation finishes, the
  dust, wherever it is at that point, should head towards the spinning wheel … and then starts
  spinning while the transcription is performed"*). `CaretHalo.flyToCorner` — from `endDictation` in
  place of `wipeWithTheWave` (the wave itself still leaves), and from `syncBorrowedGestures` for a
  settle no press began; never on a cancel. For a prompt in Smoke with the corner in its Dust dress:
  nothing freezes, `aim` runs from where it was to `CornerTunnel.dustPoint(at: 0)` on that screen
  over `cornerFlightTime` 0.7 s (smoothstep, driven by the render timer through `follow`), the
  engine drawing the trail a fast hand would; `onCornerFlight` sets `CornerTunnel.notBefore` to 40 %
  of the flight and the corner's Smoke warms up in 0.2 s, not the standard 1.5 s — the first build
  asked for the wheel at the arrival and he saw *"a dispărut și apoi a început spinnerul … continuă
  mișcarea"*; `hide` keeps the panel drawn through the flight and 0.25 s more, then fades it over
  `cornerFlightFade` 0.6 s, on top of the wheel already turning. It sets `frozeThisRing`, so no wipe, no second freeze and no dock on the
  prompt panel follow. Log `💨 …`. Supersedes, for these three, *the wave wipes every dress*.
- **📍 The pin stays until the delivery says the words are in** (2026-11-11, Victor: *"pinul acela
  roșu … să nu dispară decât după ce ai confirmarea că ai inserat textul … abia după o secundă, două,
  apare efectiv textul în terminalul Claude"*). The settle ends when `deliver` *starts* a caret
  delivery; a caret prompt is typed into Claude Code's tty after that (log, 19:45:04 pin down →
  19:45:09 `⏎ caret prompt typed`), and a plain sentence waits for `DictationEditor` first.
  `AppDelegate.caretLanding` (a serial from `holdPinUntilLanded`, taken just before that
  `endSettling`) keeps `setDelivering` on and `FocusFrame` reading the caret, outline off, until
  `pinLanded`: `submitPrompt` returned, VS Code's paste, the ⌘V (edited or not), or the fallback
  paste; a new dictation drops it, 12 s is the ceiling (`caretLandingCeiling`). Log `📍 the pin goes — …`.
  **A Claude Code tab's pin goes when the words are in the box, not after the Return watch**
  (2026-11-20, Victor: *"mai rămâne o secundă … chiar dacă deja textul a fost trimis și injectat"*):
  `writeToTerminalApp` types in one `osascript` and calls `typed` (`submitPrompt(_:toTTY:typed:)`),
  then the Return + read-back in a second one, 0.5 s after the first returned — the pin had waited
  0.85 s of delays plus up to 4 s of watch. Log `📍 the pin goes — typed into Claude Code on … — the Return follows`.
- **The circling dust fades out still circling** (2026-10-09, Victor: *"când dustul dispare din
  mișcarea ei de rotație să se facă fade, nu să dispară brusc când transcrierea este terminată și
  injectată"*). At the words' landing a flying dress with a trail (`hasTrail`, page engine) sets
  `CaretHalo.orbitFading`: `rewindStart` is kept, `aim` stays on `rewindPoint` (the orbit goes on),
  the render timer keeps feeding the take backwards and calling `follow()`, and the panel fades over
  `dustFade` 0.9 s (ease-in) with no collapse into a point; the timer, the page and the panel go
  when it ends. Every other dress keeps `rewindFade` (0.15 s, the tunnel's *"fade out foarte
  repede"*). A new ring in the fade takes over (`show` clears the flag; generations guard the ends).
- **A straight flyer shrinks to a fifth on the way; Tendrils is ×1.2 at rest** (2026-10-08, Victor:
  *"when the tendrils move to the target window, it should be decreasing in size … to twenty percent
  of its original size … the default size around the cursor should increase by twenty percent … on
  its way, it should keep animating"*). `RewindTimeline.flightScale` = 1 → `flightEndScale` 0.2 on
  `flight`'s clock, into the engine's `zoom` (`approach`) each render tick for a flying dress without
  a trail — the picture keeps running, only its size moves. `ProjectMHalo.start` puts `zoom` back to
  whole on the next ring (the panel is never rebuilt after a flight). Tendrils' `scale` 0.357 → 0.428;
  the trail/fluid cases that share its preset keep 0.357.
- **The take is kept for every destination** (2026-09-30): the call ran for all since 09-23, but
  `settleTake` was still `latchedAtCaret ? lastTake() : []`, so every bound sentence logged `⏪ no
  rewind — only 0 samples`.
- Log: `⏪ the rewind: <s> s of his voice, backwards at <k>× (estimate <e> s)` … `⏪ the rewind ends`.
  Measured at the desk 2026-09-23: 4/4 caret dictations (DJI 16 kHz and the built-in 48 kHz mic),
  2.3–2.6 s takes at 1.5–1.6×.

## The effect docks on the prompt panel (2026-10-07)

Victor: *"atunci când apare panel acela în colț care sumarizează prompt-ul, vreau ca să mi se ducă
efectul … toate efectele, inclusiv puzzle … în colțul ecranului unde apare acel panel, micșorându-se
… de la mouse … de la centrul ecranului … peste el, la opacitate 50% ca să pot să citesc prin el. Și
la final dispar."*

- **`CaretHalo.dock(onto:)`, called by `AppDelegate` right after `showSentPrompt` holds a prompt**,
  with `RelayWindow.sentPromptFrame` — the frame the last layout *asked for* (`laidOutFrame`), not the
  one mid-unfold, nil once no prompt is held. Asked at 60 Hz: the panel moving or growing (an edit)
  is followed, nil is the end.
- **Except the Reverse tunnel** (2026-10-07, Victor: *"I want the reverse tunnel to focus on the
  target terminal or application that received the dictation and not the preview panel"*): a ring
  in the tunnel's dress that is rewinding or just rewound (`fadeAim`) is not docked and ends on the
  window in its own fade. Log `◯ halo not docked on the prompt panel — the reverse tunnel ends …`.
  The bullet below now holds for every other dress.
- **Whatever is on screen flies** — after a rewind that is Reverse tunnel, and it keeps being fed the
  take backwards while docked (`rewindTake` is no longer cleared at the rewind's end; the next rewind
  replaces it). The destination's own dress comes back only at the undock, because changing it
  rebuilds the panel: the rewind's delayed `use(…)` is skipped while docked.
- **Scaled, never resized.** The window frame travels from where it was to the panel's over
  `dockFlight` 0.6 s (smoothstep); the content keeps its size (`autoresizesSubviews = false`) and is
  scaled by the content view's `sublayerTransform`, about the layer's anchor. A page laid out again
  at the panel's size would be another picture, and a projectM square cannot resize at 60 Hz. The
  effect's centre — `aim` (pointer, or where the tunnel converged) for a riding effect, the middle of
  the on-screen part for an `anchored` one (Stars, Mosaic) — lands on the panel's centre, scaled to
  **cover** the panel (`fill`, capped at 1, so the film ring keeps its size); the window clips it.
  Proven with a standalone `WKWebView` + `sublayerTransform` + shrunk window capture before writing it.
- **Over the panel at `dockAlpha` 0.5, click-through**: level `.statusBar + 1` for the dock (normally
  one *under* the chip), `ignoresMouseEvents` as always, so Send/Cancel and the hover pause work.
- **Out in `dockFade` 0.3 s when the panel goes**, then ordered out, page stopped, geometry and level
  restored. A ring coming up (`show`) or a rebuild takes it back **at once** (`settleDock`, which also
  settles a dock still fading). `hide` while docked keeps the panel and its feed (`◯ caret halo off —
  it stays docked …`); `follow`, `refresh`, `aimEffectAtPointer` and the idle sweep stand aside.
- **Only a ring that is up, collapsing, or down for under `dockLate` 1.5 s docks** (revived if its
  page was already stopped), and never one still hearing a sentence (`live && !coasting`). A prompt
  with no ring before it (typed, `/test/dictation` alone) has nothing to fly.
- Log: `◯ halo docks on the prompt panel — <style> from …`, `◯ halo leaves the prompt panel — …`.
  `GET /test/state.halo.ring.docked` / `.frame`. Pointer-riding and `sharingType = .none`, so it
  cannot be screenshot; the state route is the review.

## `PasteHint` — after every delivered sentence (2026-09-22, widened 2026-09-23; **⌘V since 2026-09-28**)

**Q17 (2026-09-28): the row says `📋 Re-paste  ⌘V`** (`PasteHint.label` / `keys`; was `Re-paste ⌘⇧P`
until 2026-09-28, `On the clipboard ⌘V` for a few hours, `Re-paste ⌘V` since). ⌘⇧P is
removed — the key in `HotkeyTap`, the menu row's chord — because the clipboard now always holds the
finished sentence (`AppDelegate.holdOnClipboard`, `destinations-and-outbox.md`). A cancelled prompt
puts its envelope on the clipboard too, so its hint is still true. Everything below about *when*
still holds; read `⌘⇧P` in it as the re-paste it was. `evals/test_paste_row.py` checks the keys.

Victor, 2026-09-22: *"după ce ai dat cancel la dictare sau după ce s-a încheiat o dictare la caret
… să apară foarte transparent, încă un hint, cu tastele pe care le apăs ca să dau paste la acel
prompt … și apoi să crească opacitatea … și apoi să dispară. Un singur puls."* And 2026-09-23,
superseding it: *"indiferent prin ce mecanism am închis o dictare — că e la caret, că e bound, că
e nou — să afișeze pentru trei secunde, cu opțiunea de 80% pentru două secunde și jumătate … Uneori
îl plasez greșit, lasă-mă să-mi amintesc constant ce este asta."*

- **Every delivery, whatever the destination** (2026-09-23): the caret (`deliver`, as the ⌘V goes
  out), a bound terminal and a new session (`commit`, after `deliverToTerminal` / `spawnClaude`),
  (a prompt kept undelivered gets none — its flash names ⌘V; the hold for a bind is gone, 2026-11-22), and Wispr Flow's dictations routed by the
  relay (they reach `deliver` like any other, plus its two *inserted it itself* branches). And a
  cancelled **prompt**, as before. **Superseded: *two moments only*.** That was reasoned as *the
  caret is the one delivery the app cannot read back* — but reading a terminal back answers *did it
  arrive*, never *was it the terminal he meant*, and he says the bound and spawned ones get misaimed
  too; a hint shown only sometimes also cannot teach a shortcut, which is what *"constant"* asks for.
  `commit` pulses only for a message with words in it (`pastable`), because for one without, `⌘⇧P`
  would paste the sentence before.
- **Never after a cancelled dictation.** There is no sentence there, so `⌘⇧P` would paste the one
  before last — the `copy_last_text` failure under its own *never reintroduce* rule, arriving by a
  new door. That case has *Recover Cancelled Dictation*, which is a different offer and already
  made in the banner.
- **An ordinary chip row, not a window of its own** (2026-09-23, afternoon, commit `629040b`) —
  `RelayWindow.pasteRow`, `📋 Re-paste  ⌘⇧P`, built by the same `installEmojiRow` as
  `☠️ Kamikaze`: `hintFont`, `secondaryLabelColor` on a light ground / white with the halo on a
  dark one, no border. Victor rejected the panel it used to be: *"it has a border around it, with a
  different font, which is wrong … I just want you to display yet another row in the mouse
  tooltip … just like any text in the tooltip."* `evals/test_paste_row.py` keeps the two rows
  twins. `PasteHint` itself now only keeps *when*: `pulse` puts the row up for `hold`, a second
  pulse restarts the clock, `hide` takes it down at once.
- **`hold` is 3.0 s, and there is no fade of its own** — `PasteHint.hold`. The old window's
  **0.80 at once, held 2.5 s, faded out over 0.5 s** (`PasteHint.peak` / `hold` / `fall`,
  `WT_PASTE_HINT_PEAK`) went with the window: a chip row has no alpha of its own, so the three
  seconds his *"trei secunde"* asked for is the whole showing, up at once and dropped at once.
  **Superseded before that: peak 0.20, 0.8 s up, 1.2 s down**, on the argument that a hint shown
  dozens of times a day had to sit beneath notice — reversed the same afternoon by his own 80%/2.5s
  number, which is what the row inherits.
- **A second showing restarts the first**, keyed by a generation counter so a stale timer from an
  earlier showing cannot take down the row a later one put up.
- **It rides the pointer because the chip does** (2026-09-23) — *"tastele de apăsat pentru paste
  să fie în tooltip-ul de lângă mouse pentru acea durată de timp, nu lipite pe ecran"*; a window of
  its own used to be re-placed under the pointer every frame, but as a chip row it needs no
  placement of its own, only `setPasteHint(true)`/`layoutContent()`. When it is the chip's only row
  it is also what puts the chip on screen at all (`refreshPresence` counts rows).
- **Under the destination row, never above it** (2026-12-18, Victor: *"să apară ăla sub iconița mică de
  Walkie Talkie … ca să nu mai sară iconița"*). The chip hangs from its top edge, so the row laid out
  above `titleRow` moved the walkie down a row when it came and back when it went; now it follows
  `titleRow` (☠️ Kamikaze, when up, stays last).
- Dropped in a cut when a ring goes up (`syncBorrowedGestures`): a hint about the last sentence has
  nothing to say over this one. `POST /test/paste-hint` fires one from a desk,
  `GET /test/state.pasteHint` reads it back, `WT_SHOOT_HINT=<path>` draws it on both grounds at its
  real opacity and at full ink.

## The ring is up before anything is opened (2026-09-12)

Victor, 2026-09-12: the ⚡ ring has to be on screen **when Wispr Flow starts recording** — not
when the first level sample arrives, not when the first word is transcribed.

- **`syncBorrowedGestures()` runs first on the edge, `startMetering()` second.** It was the other
  way round, and the other way round put a synchronous device open in front of the beacon. Measured
  on a build with no microphone grant: `-[AVAudioEngine inputNode]` **never returned**, so the old
  order was a Wispr dictation with no ring at all rather than one with a ring that does not
  breathe. The ring needs no level to be drawn — `show()` puts it at `rest` and the 20 Hz timer
  picks the swell up on its next tick. → journal: *The ring is up before anything is opened (2026-09-12)*
- **The Wispr meter is opened and closed on `wisprMeterQueue`, never on main.** Serial, and both
  edges go through it, so a `stop` cannot overtake the `start` it undoes. → journal: *The ring is up before anything is opened (2026-09-12)*
- **`MicRecorder.level` and `.quietSeconds` use `lock.try()` and return the last value when
  contended.** They are read from the halo's 20 Hz timer on the main thread, and `start(to:)` holds
  the same lock across the device open — so a blocking read freezes the app, ring included, for as
  long as opening a microphone takes. A 20 Hz readout has nothing to gain from being exactly current
  and everything to lose from being late. → journal: *The ring is up before anything is opened (2026-09-12)*
- **`CaretHalo.prewarm()` builds the panel at launch.** `makePanel` decodes the 236×236 ×25 sheet
  and integrates its alpha twice (centroid + flux for `artworkGain`); measured **419–438 ms**, and
  it was being spent on the main thread inside the first `show()`. Same trade the Whisper weights
  already make: the relay is a login item that is up before he is. The log line says how long it
  took, and `◯ caret halo film` appearing *after* `◯ caret halo on` in a log is the symptom of this
  regressing. → journal: *The ring is up before anything is opened (2026-09-12)*
- **`⚡ ring up <n> ms after Wispr Flow opened the microphone` is written on every real edge**, off
  `WisprWatch.edgeAt` (stamped on the watcher's queue just before the hop to main). It is suppressed
  for `POST /test/wispr`, which enters below the watcher and would print the age of the last real
  dictation. → journal: *The ring is up before anything is opened (2026-09-12)*
- **The chevrons are not gated on a binding and never were.** `atCaret` is `pasteMode ||
  (wisprDictating && !listening)` and `syncBorrowedGestures` reads no `hasDestination` for the halo,
  so an unbound Wispr dictation arms `DropArrow` exactly like a bound one. When they appeared to be
  missing unbound it was the `.map(NSNumber.init)` crash below: the heads are built at
  `patience`, so *every* Wispr dictation with a two-second pause took the app down at the instant
  they were due. → journal: *The ring is up before anything is opened (2026-09-12)*

## The ring is up on Wispr's keystroke, not its microphone (2026-09-12, second pass)

Moving the ring ahead of `startMetering` was not enough — Victor still saw it arrive late. The
CoreAudio edge is the *truth* but not the *first* moment: Electron has to wake, raise its overlay
and open a device before `IsRunningInput` flips.

- **`HotkeyTap.onWisprMaybeStarting` fires on Wispr Flow's own start gestures, read out of its own
  config** — `~/Library/Application Support/Wispr Flow/config.json`, `prefs.user.shortcuts`, keyed
  by keycodes joined with `+`: **`49+59+63` = `popo`** (fn ⌃ Space, the hands-free toggle
  `postWisprHandsFree` already posts) and **`54+61` = `ptt`** (right ⌘ + right ⌥ held,
  push-to-talk — **historical**: since Q9 step 2, 2026-09-28, right ⌘⌥ is Walkie's own and Wispr's
  ptt is `61+60`, not watched). Watched, never taken. → journal: *The ring is up on Wispr's keystroke (2026-09-12)*
- **Push-to-talk is two modifiers and produces no `keyDown`** — it is a `flagsChanged`, and the
  test has to be on the **device-dependent** bits (`NX_DEVICERCMDKEYMASK` 0x10,
  `NX_DEVICERALTKEYMASK` 0x40). `.maskCommand`/`.maskAlternate` would raise the ring on every ⌘⌥ in
  the day. → journal: *The ring is up on Wispr's keystroke (2026-09-12)*
- **A speculative ring must be able to be taken back.** `wisprSpeculativeGrace` 1.5 s: if no
  microphone follows the keystroke, the ring goes down and says so. A beacon that lies is worse
  than one that is late — that is the whole reason the CoreAudio edge stayed the confirmation.
  → journal: *The ring is up on Wispr's keystroke (2026-09-12)*
- **Both numbers are logged**: `⚡ ring up <n> ms after <gesture> (speculative …)` and
  `⚡ mic edge confirms the ring <n> ms after the hotkey`. Measured through the test route, the
  first is **0.6–0.7 ms**. → journal: *The ring is up on Wispr's keystroke (2026-09-12)*
- **The meter comes up with the guess**, not with the confirmation, so the ring breathes from the
  first syllable. `start(to:)` is a no-op on a session already open, so the confirming edge costs
  nothing. → journal: *The ring is up on Wispr's keystroke (2026-09-12)*

## The ring goes down when the words land (2026-09-12)

Victor: the ⚡ ring and the chevrons go away when the text is **inserted**, not when the microphone
closes. Between the two is the whole transcription — the stretch in which he is waiting.

- **`settling` is a fourth reason for the ring to be up**, beside `listening`, `wisprDictating` and
  `wisprSpeculative`, and it carries `settlingAtCaret` so the chevrons do not disarm underneath it.
  → journal: *The ring goes down when the words land (2026-09-12)*
- **A Wispr paste is another app's ⌘V; the pasteboard's `changeCount` is the only thing there is to
  observe.** Polled at 20 Hz *only while settling*. Wispr writes the transcript there and presses
  ⌘V, exactly as `pasteText` does. → journal: *The ring goes down when the words land (2026-09-12)*
- **The relay's own caret dictation ends its settle from `pasteText`**, at the ⌘V and not at the
  transcript: the words are on screen when the key goes out. `watchClipboard: false` there — it
  *is* the paste and needs no guessing. → journal: *The ring goes down when the words land (2026-09-12)*
- **A bound dictation is deliberately not settled.** Its words go through the held prompt, up to
  seven seconds of countdown with a panel already saying so; a ring over that is a second indicator
  for a state that has one, and it would outlive `settleTimeout` besides. → journal: *The ring goes down when the words land (2026-09-12)*
- **`settleTimeout` 6 s, and the log says which ended it** — `⚡ ring down: <reason> — <n> ms after
  the recording ended`, one of *pasted at the caret* / *Wispr pasted at the caret* / *timed out
  waiting for the text* / *nothing was recorded*. That line is what makes "the ring went away too
  early" answerable from the file. → journal: *The ring goes down when the words land (2026-09-12)*
- **A cancel never settles.** There are no words to wait for, so the ring goes at once
  (`wisprCancelling` tells the closing edge that follows Wispr's Escape not to start one).
  → journal: *The ring goes down when the words land (2026-09-12)*

## The ✕ cancels the dictation (2026-09-12)

- **The ✕ on the overlay cancels the dictation in flight, and only ends the session when there is
  none.** It is hidden until the pointer is over the overlay and the overlay is a panel he can reach
  *during* a dictation — so at the one moment it is reachable it must mean *stop this sentence*, not
  *quit the app that drew the ring*. `AppDelegate.cancelDictationInFlight` returns whether there was
  anything to cancel; the ✕ falls through to `endSession` when there was not. → journal: *The ✕ cancels the dictation (2026-09-12)*
- **⬅️ cancels a Wispr dictation too** (2026-09-12): `hotkeys.onLocalCancel` — the forward button
  held and the mouse flicked left (`VK_F11` under ⌃⌥⌘), and the wheel held with Logi gestures off —
  goes through `cancelDictationInFlight` like the ✕ and the menu row. The gesture that abandons a
  sentence must not depend on which app is hearing it; local behaviour is untouched because
  `localRecording` is tried first. → journal: *The ✕ cancels the dictation (2026-09-12)*
- **A Wispr Flow dictation is cancelled with `HotkeyTap.postWisprCancel()` — ⌃Escape on the wire.**
  **Not a bare Escape.** Wispr's own config files `53+59` as `dismiss` — Escape plus Control — in
  the same `prefs.user.shortcuts` map as the hands-free chord. A bare Escape is whatever the app
  under the caret does with Escape.
  Built out of `postWisprHandsFree` and sharing everything that makes it correct: the Options+
  settle, the wait for Victor's own modifiers to come off (a held ⌘ would make this ⌘Escape), the
  `hidSystemState` source and `backButtonStamp` so this app's own tap lets the keystroke through.
  Nothing of Wispr's is read — the database rule is untouched. → journal: *The ✕ cancels the dictation (2026-09-12)*
- **The ring comes down on Wispr's own closing edge, not on the cancel.** Nothing guesses at the
  state, so a cancel Wispr ignores leaves the beacon truthfully lit. → journal: *The ✕ cancels the dictation (2026-09-12)*
- **The menu bar's *Cancel Dictation* row reads `isDictationCancellable`, not `isRecording`.**
  `isRecording` still gates *Start Dictation*, *New Session* and *Recover*, which are all about the
  relay's own microphone and must go on being. → journal: *The ✕ cancels the dictation (2026-09-12)*

## Tooling

- **Changing `vendor/projectm/lib/*.a` does NOT relink the app** (2026-09-21, and it cost a
  whole repair round). `Package.swift` links projectM with `.unsafeFlags(["-L", …])` +
  `.linkedLibrary`, and SwiftPM tracks neither as a build input: swapping the `.a` and running
  `swift build` prints `Build complete` without running the linker, so `build-app.sh` installs the
  **old** engine and the bug you just fixed is still there. `rm -f .build/release/WalkieTalkie`
  (and `.build/debug/…`) first, and check the output actually says `Linking WalkieTalkie`. The
  same trap catches anyone iterating on a projectM fork: the binary under test can be two engine
  builds behind the library on disk.
- **A crashing projectM takes the whole app with it, and it looks like *the app will not start*.**
  2026-09-21, four `EXC_BAD_ACCESS` in `libprojectM::Audio::WaveformAligner::Align` ←
  `PCM::UpdateFrameAudioData` ← `ProjectM::RenderFrame` ← `ProjectMHalo.frame()`, on the
  `…wispr-relay.projectm` queue, one per dictation that drew a **native** preset; a dictation that
  drew Sparks (the web route) in between was fine. The halo is the first thing a dictation raises,
  so the app dies 2 s in, relaunches, and the log shows nothing but a fresh `ready`. Read
  `~/Library/Logs/DiagnosticReports/Walkie Talkie-*.ips` — the faulting thread's queue name says
  which engine — and cross-check the halo style in `relay.log` at the same second.
  `defaults write ro.victorrentea.wispr-relay haloEngine web` is the escape hatch: it takes
  projectM out of the picture entirely with nothing to rebuild.
- **Every demo, sweep or shoot that puts a window on his screen or captures it runs under
  `hands-off run "<what>" -- <command>`, for the WHOLE run** (2026-09-20, late — paid for: a
  15-style sweep ran on his screen while he was working, with the locks up only for the pointer
  parking, and the parked pointer read as *"why is it stealing my focus?!"*). The demo path sets
  `.accessory` and every panel is `.nonactivatingPanel`; nothing in it activates — the thing he
  feels is his pointer being moved. Batch captures into one locked run; never one per style
  with the locks dropping in between. A `.build/debug` demo does **not** displace the installed
  app: `WT_HALO_DEMO` / `WT_SHOOT_*` return before `AppDelegate` exists, so `SingleInstance.enforce`
  never runs in them (the installed app kept its pid through fifty demo runs that evening).

- **`WT_HALO_DEMO=25` is the only thing that sets `CaretHalo.capturable`** (`.readOnly`); the
  demo has no dictation, transcript or chip in frame. It drives a fabricated voice (six seconds of
  syllables at 3 Hz, six of silence) and ends with the collapse. Measured off the window server:
  alpha rides 0.148 → 0.445 and sits flat at the floor through silence; six `screencapture` crops
  show a different filament pattern in each (mean abs diff 1.0–1.6) — the film, which no still can
  show. → journal: *`WT_HALO_DEMO` — the answer to *does it actually move**
- **The sheet cannot catch an animation bug — `WT_HALO_DEMO` is the regression check.**
  `DropArrow.picture()` is *posed*, so it never builds the flash at all; a static render of the six
  heads looked perfect on the build that crashed the app 7 s into the first dictation that raised
  them. `WT_HALO_DEMO=11` arms the arrow and crosses `patience` at t=8: measured 2026-09-12, exit
  **133** (SIGTRAP) with the bug and **0** with it fixed. Run it after touching anything animated
  here. → journal: *Six heads closing in, instead of one arrow hanging above (2026-09-12)*
- **`WT_SHOOT_HALO=/tmp/halo.png` draws the sheet and quits** — two grounds (dark, light), state
  columns carrying each row's own `opacity(_:for:)` with gain, and a full-strength column with no
  gain, to judge the falloff. It also writes `/tmp/halo-arrow.png` (`CaretHalo.shootArrow`), the
  only way to see the arrow at all; the arrow is drawn at its own opacity in its own host so the
  sheet cannot reproduce the stain bug. → journal: *`WT_SHOOT_HALO` — because a falloff cannot be judged from code*
- **When a sheet is downscaled for review, say by how much.** The first review measured 2–3 px
  strokes off a 4× downscaled sheet; they were 8 px. → journal: *Spokes: the halo stylised with lines (2026-09-10, in progress)*
- **`/test/dictation/start` opens no microphone**, so `level` and `quietSeconds` stay at zero and
  the halo sits at rest for ever there — it reads exactly like a broken swell and is not one. → journal: *What ships: `codex3`, and the envelope became a plateau (2026-09-10)*
- **`POST /test/wispr {"hotkey": true}` fakes Wispr's *start gesture*, one step earlier than its
  microphone.** The real path is `HotkeyTap`'s event tap, which needs an Accessibility grant a
  `.build/debug` binary does not have — so without this the speculative ring is unreachable at a
  desk. The sequence that exercises the whole life of the ring: `{"hotkey": true}` →
  `{"on": true}` → `{"on": false}` → write something to the pasteboard. → journal: *The ring is up on Wispr's keystroke (2026-09-12)*
- **`POST /test/wispr {"on": true|false}` fakes Wispr Flow's microphone.** `WisprWatch` reads a
  CoreAudio boolean about *another app's* process, so before this the ⚡ ring, the chevrons and the
  ✕'s cancel could only be exercised by actually dictating into Wispr Flow — which is how a crash in
  the chevrons survived a day of testing. It enters at the watcher's own edge
  (`wisprDictationChanged(_:measured:)`), opens the relay's meter like the real thing, and is the
  regression check for *unbound* too: `POST /unbind` first, then this, then wait past `patience`.
  → journal: *The ring is up before anything is opened (2026-09-12)*
- **`POST /test/cancel` is the ✕'s cancel from a desk.** In a build with no Accessibility grant the
  Escape it posts is dropped by the window server, so the route is verified from the log line
  (`🗑️ Wispr Flow dictation cancelled via … — posting Escape`) rather than from Wispr reacting.
  → journal: *The ✕ cancels the dictation (2026-09-12)*
- **A debug binary run out of `.build` has no microphone grant and `AVAudioEngine.inputNode` hangs
  in it for ever.** That is not a product bug, but every main-thread wait behind it is: it is how
  both main-thread hazards above were found. If a test build stops logging after `◯ caret halo on`,
  `sample <pid>` before suspecting the feature. → journal: *The ring is up before anything is opened (2026-09-12)*

## Measured findings that still bind the design

- **Peripheral vision is a low-pass filter; hairlines have no low frequencies.** Through a mild blur
  six stroke designs lost 86–94 % of contrast where the smooth band lost 14 %. This mark is only
  ever seen out of the corner of an eye. → journal: *Spokes: the halo stylised with lines (2026-09-10, in progress)*
- **Strokes cannot reach the band's visibility — the brief as stated is unsatisfiable.** The band
  covers 20.4 % of its disc at peak; strokes top out at 9–15 % before they stop being strokes, and
  no opacity setting recovers a fill factor. Mass out of geometry, never out of alpha. → journal: *Spokes: the halo stylised with lines (2026-09-10, in progress)*
- **Spinners, compasses and marquees are all wrong readings**: arcs/spirals say *wait*, cardinal
  axes give direction, two dotted circles are marching ants. → journal: *Spokes: the halo stylised with lines (2026-09-10, in progress)*

## The beacon is gone (2026-09-11)

- **`RecordingBeacon.swift` is deleted; do not bring back a microphone on the bottom edge.** The
  halo is drawn round the thing his hand is on, which is the spot the beacon moved twice failing to
  find. `CaretHalo.refresh` is `RecordingBeacon.watchLevel` with a scale spent alongside the alpha. → journal: *The beacon is gone — the halo took its job (2026-09-11)*
- **Pointer-avoidance and one-panel-per-display are deliberately gone.** A mark centred on the
  cursor cannot be in its way and is on the pointer's screen by construction. → journal: *The beacon is gone — the halo took its job (2026-09-11)*

## Other halos: the `voice-halo` page and the MilkDrop engine, in web views (2026-09-20, evening)

- **`HaloStyle` picks what is drawn round the pointer; `.lightning` is the film, the default,
  native, and never waits on a web view.** The eight hand-written effects of the `voice-halo` page
  are run **by the page itself** in a transparent, click-through `WKWebView` (`HaloPage`) on a
  panel the size of the pointer's screen; the six MilkDrop presets by the real engine in its own
  page (`MilkDropHalo`, `assets/milkdrop/halo.html`), a square of side `max(w, h)` × the preset's
  scale that follows the pointer as a window. The panel, the pointer-following, the collapse (a
  fade of the panel's alpha for a web view), the arrow and the idle sweep are unchanged. The
  CoreGraphics ports of nine effects (`HaloEffects.swift`, tags `swift-port-01/02`) went:
  measured on this Mac, a full-screen CoreGraphics trail pass is 48–86 ms a frame and the page's
  ring with its shadow blur 58 ms, so the page's geometry at the screen's resolution was never
  going to run on the CPU, and the hand ports were small, coarse and — for the water — missing the
  scene. **The hand-drawn water (`Lagoon`) is gone for good** (Victor: *"drop those hand-drawn
  meteors — go back to the MilkDrop variant"*); `Water Dream` (MilkDrop 103) is the water.
- **The names are Victor's** (the page's `name` field): Pulse, Amethyst, Crown, Prism, Eclipse,
  Atom, Gemini, Beads; ⚡ • Tunnel, ⚡ Cauldron, ⚡ • Tendrils, ⚡ Snowflake, ⚡ ★ Sparks, ⚡ ★ Water
  Dream. **He does not always use them back**: the Wispr dress came back as *"efectul de mozaic"*
  and Snowflake as *"efectul de stars"* — a dictated ask names what he saw, so read it against the
  destination it is about (`picks` in `POST /test/halo`) rather than against this list.
  **A size ask is a factor on what is drawn today**, not on the page's `FORMULAS` number: *"mai mic
  cu treizeci la sută"* twice over is 0.75 → 0.525 → 0.3675, and the page's entry still says 0.75.
  Sparks then went ×3 the same evening (*"should be three times larger than it is right now"*) —
  0.3675 → 1.1025, a 1905 pt canvas, wider than the built-in screen: the two shrinks were
  asked of it while the destinations were still moving, the ×3 of it wearing the one it keeps.
  **And ×0.5 an hour later**, watching that one run (*"efectul de stars e prea mare. Micșorează-l
  cu cincizeci la sută"*): 1.1025 → 0.55125, a 953 pt canvas — inside the screen again, and
  still ~1.5× the 635 pt it wore before the ×3, which is the part that earned the ×3 in the first
  place. **Then ×1.3 twice** (*"fa stars mai mare cu 30%"*, the same sentence minutes apart) —
  0.55125 → 0.716625 → **0.9316125**, 1610 pt. Six factors on one preset in two days, the last
  three of them him homing in by eye on a thing that only exists while it is running; the chain
  lives in full in `HaloStyle.swift` beside the preset. Apply the next ask to the number the app
  draws at **now**, never to the page's 0.75 and never to an earlier link in the chain.
  **Those pt figures are what the square really occupies only since the fix below**: until
  2026-09-21 evening the web route drew `max(w, h) × scale²`, so every one of those asks landed
  **squared** — the ×3 was ×9 on screen, the ×0.5 was ×0.25 — which is most of why it took five
  of them to find the size. Sparks grew 1500 → 1610 pt when the second scale went, and `scale` is
  linear from here.
  **Sparks sits in the middle of the screen since 2026-09-29** (*"has to remain fixed at the
  center of the screen where the mouse is … in the same style as the puzzle"*): `anchored` +
  `centred` — placed once when the ring rises, at the centre of the pointer's screen, and never
  moves for the sentence; Mosaic (the puzzle) stays `anchored` alone, placed from the pointer.
  Size ×1.4 the same ask (*"a bit bigger to better fill the entire screen"*): 0.4658 → 0.6521,
  1127 pt — the Retina's height.
  **Both live on the Retina since 2026-10-05** (*"să fie mereu pe retina când apar"*): `anchoredFrame`
  places them on the built-in display whatever screen the pointer is on (`CaretHalo.retina`);
  the puzzle starts from the pointer only when it is on the Retina, else from the middle.
  **Superseded 2026-12-02: on the pointer's screen, following it** with the edge's `ScreenFollow`
  dwell (a `rebuild` there while the microphone is open) — journal, *The puzzle follows the pointer's screen*.
  Lid shut ⇒ the pointer's screen. **`rebuild` clears `anchor` before `makePanel`** (same day,
  *"arăți puzzle-ul pe ecranul de sus, nu pe retina"*): a Mosaic built after a Sparks sentence was
  sized from Sparks' 2254pt anchor, `show` moved only its origin, and the ~2254pt-tall window sat
  mostly on the screen above — with separate Spaces per display, macOS shows it only there. Log
  witness: `Mosaic, a 2254pt square` (right after a `Sparks` line) instead of 1296pt.
- **A replaced halo panel fades out in 300 ms, never cuts** (2026-09-29, *"when the puzzle effect
  ends, it should not disappear abruptly"*): the mic's close swaps Mosaic for the rewind through
  `CaretHalo.retireOld`, which used to `orderOut` in one frame. Every dress change crossfades now.
  **"Not centred on the tip of my mouse" was a size complaint**, measured that evening:
  `docs/projectm/captures/sparks-on-pointer-2026-09-21.png` — the demo on his own screen with the
  pointer in frame, differenced against a baseline capture — puts the cloud's centre of light
  within ~10 pt of the tip at 0.3675, over four frames. A ~160 pt knot in a 635 pt canvas leaves
  the pointer at its edge, and a knot that wanders frame to frame reads as off-centre. Reach for
  `scale` before `centerAt`/`offset`; a static shift on a composition that is already centred is
  what made Tunnel *"no longer centred"* the other way. `Eclipse` and `Water Dream` are his own words. A `−` on the page (Petals, Silk, Nova,
  Royal, **Mosaic** — *"the bricks look lame"*) is not implemented.
- **One menu, `Halo fx`** (his spelling; *"there must be ONE menu, not 2: and the MilkDrop ones
  should have a lightning bolt in the name"*): the film first and apart, the hand-written effects,
  a line, the presets with their ⚡ (`HaloStyle.menuTitle`). The menu bar runs Microphone, Engine,
  Mouse Gestures, `Halo fx`. `WT_HALO_STYLE=<case>` overrides for one run; a saved style that no
  longer exists reads as that destination's default.
- **One effect per destination, not one per app** (2026-09-21). `HaloDestination` — `caret`,
  `bound`, `spawn`, `wispr` — has a preference each (`UserDefaults` `haloStyle.<case>`; the single
  old `haloStyle` key is no longer read) and a default each. **Victor named all four in one breath
  on 2026-09-21** (*"când am Wispr Flow, dictare să apară mozaic. Când am dictare în terminal nou,
  să apară stars. Când am dictare legată, să apară Cauldron. Și când am dictare nelegată la
  carrot, îmi apare tunnel"*), and that reading is the current one: **Tunnel** at the caret,
  **Cauldron** bound, **Sparks** into a new claude (*"la dictarea in terminal nou, sa redai
  efectul stars, nu snowflake"* — the correction of that same day), **Mosaic** for Wispr's own. One effect lost
  a destination that morning and stays on the list a tick away — **Tendrils** (bound until
  Cauldron took it). **Snowflake** held the new claude for a few hours of that same morning, on a
  reading of *stars* as a title (Zylot's *Star Ornament* is the only star in the catalogue) rather
  than as a picture, and went back off the offered list when Sparks was given it back: a
  destination's dress is named by what it **looks like**, so look in `docs/projectm/captures/`
  before matching a dictated word to a menu row. `AppDelegate.syncBorrowedGestures`
  pushes the destination into `CaretHalo.setDestination` **only while the ring is up**, on every
  sync, from the same facts `atCaret` is read from, `foreignMic` tested first.
- **A foreign Wispr dictation is its own destination** (2026-09-21, later the same day). It wore
  the caret's dress first, on the reading that Wispr types at the caret so the two are one thing;
  Victor split them: *"Wispr-ul este o dictare … la fel de dictare. Folosește un efect MilkDrop
  rămas pentru el"*. Cauldron is the *rămas* — the only offered preset none of the other three had
  claimed (Snowflake was off the menu that morning and is back on it since the afternoon; Water
  Dream is built but off). It stays deliberately out of
  `atCaret` either way, because that flag arms `DropArrow` and the heads must not promise a
  delivery this app is not making.
- **Every open Wispr microphone gets a halo, however it was opened** (Victor, 2026-09-21: *"ori
  de câte ori Wispr Flow interceptează vocea, trebuie să fie o animație pe ecran … că pornesc cu
  apăsat taste, că pornesc din gesturi de mouse"*). Three witnesses, all unconditional now:
  `HotkeyTap`'s two chords — `54+61` (right ⌘ + right ⌥ held, `ptt`, tested on the **device-right**
  flag bits; **gone since Q9 step 2, 2026-09-28** — Wispr's own sentences get no halo, they are
  Wispr's alone) and `49+59+63` (fn ⌃ Space, `popo`); `onWisprRawChord` for the chords this app posts
  itself (🔽 →, the back-button stop), which the tap filters out by design; and
  `WisprFlowSource.watch`, the CoreAudio edge.
- **The watch is started by `watchMicrophone()`, not by `prepare()`** — that was the bug. `prepare()`
  is called on the **selected** source only, so with `dictationSource` on `eleven` or `whisper` the
  CoreAudio witness never ran, and a dictation started any way other than the two chords (the F18
  Scratchpad hold, a rebound shortcut, Wispr's own window) had no witness at all: no `gestureSeen`,
  no `hearingChanged`, `ringUp` false, nothing on screen. `AppDelegate` now calls `watchMicrophone()`
  beside `wisprMic.start()`, always; `WisprWatch.start()` is idempotent so `prepare()` may still call
  it. **Only the watch** — the Scratchpad sweep and the front-restore stay in `prepare()`, because
  the relay wraps nothing it did not start. Cost of the CoreAudio route: it is 0–6 s late, so a
  chord-started dictation is still the one that lights instantly.
- **`use` draws, `setStyle` writes.** `CaretHalo.use(_:)` changes the dress without touching a
  preference; `setStyle(_:for:)` writes one destination's, `setStyleEverywhere` all three. **F7/F9
  (`cycleStyle`) only draw** — they are how he browses the list outside a dictation, and browsing
  must not rewrite a pick (*"F7, F9 rămân doar de preview așa"*). **The wheel dial (`dialStyle`)
  writes**, to the destination being worn: it turns only while the ring is up, so the turn is a
  decision about that kind of dictation, and the flash names it (`✨ Tendrils · Bound terminal`).
- **`POST /test/halo` previews by default**: `{"style": …}` draws without saving, `"for":
  "<destination>"` makes it a write (or, alone, wears that destination's dress). The answer carries
  `destination` and `picks`.
  → journal: *The ring says where the sentence is going (2026-09-21)*
- **Vendored, pinned, never fetched.** `tools/vendor-voice-halo.sh` copies `index.html` +
  `water.js` from `~/workspace/voice-halo` at the commit/tag it pins into `assets/voice-halo/`
  (+ `VERSION`); `build-app.sh` runs it (a no-op without the sibling) and copies the folder into
  `Resources/voice-halo` beside `Resources/milkdrop` (the engine's page, the engine and the preset
  packs; `butterchurn.min.js` is still dropped in by hand — without it the preset rows are greyed
  `— engine not bundled`). A change on the page reaches the app by bumping the pin and rebuilding;
  `WT_HALO_PAGE_DIR` points a run at the working checkout, `WT_MILKDROP_DIR` at another engine folder.
- **The pin is on voice-halo's `walkie-pin` branch, not `main`** (main has moved on; `6697660`
  since 2026-09-27). **Never edit `assets/voice-halo/` by hand** — every build re-vendors over it:
  cc37d00's start burst (1 s of synthetic level on `halo.start()`, `BURST_S`/`BURST_PEAK`) lived
  only in the vendored copy and each build dropped it, leaving `index.html` modified in `git status`.
  A page change is a commit on `walkie-pin`, a push, and a bump of `TAG`.
- **`?embed=1` is the page's own mode for this host** (in `victorrentea/voice-halo`, not injected):
  transparent `html`/`body`, no chips, buttons, bars, version line or drawn cursor; the drawing
  origin on the real pointer through the page's walk offset (`halo.center(x, y)` on every move);
  `halo.pick(i)` by `FORMULAS` index (`HaloStyle.pageIndex` — the page never reorders that list,
  and the name it answers with is logged); `halo.probe()` says what the page sees
  (`WT_HALO_PAGE_PROBE=1` logs it 5 s in). **Audio is pushed, and the analyser is emulated**:
  `halo.audio(<base64 Float32>)`, the last 1024 samples at 16 kHz, 30 Hz; the page upsamples the
  last 683 to a 2048-point 48 kHz window, Blackman + FFT, `2|X|/N`, time smoothing 0.72² per call,
  −100…−30 dB to bytes. No `getUserMedia`, no running `AudioContext`, no output device.
  `halo.start()` clears the trail and starts the frame loop; `halo.stop()` halts it.
- **Why the presets are not in that page** (measured, not found): the same engine, fed the same
  bytes with the same preset, renders **dark** inside the page in a `WKWebView` — engine buffer
  mean 2/255 against 67 in `halo.html`, with every JS-side variable identical (levels, `cx/cy`,
  viewport, texture size, shader link status, no console errors, context not lost), and the
  canvas shows the composition when put on screen directly. The old page through the new host is
  bright; the cause was not found in the time there was. `halo.html` stays, with what Victor asked
  of Tunnel that evening: `halo.preset(name, fade, {fadeRadius, fadeFloor, gain, rot})` — Tunnel at
  the full canvas, fading to **nothing** at half the screen's width from the pointer, at **2×
  intensity** (`gain`, before the key) and **2× rotation** (our copy of the preset: `a.rot*=2`
  appended to its compiled frame equations, the vendored pack untouched).
- **Composited over the live screen, always.** Nothing captures the desktop: a web view is a
  window layer over whatever is there, verified by two captures 1.5 s apart over an animated
  window under every style (all changed) and a near-black census over a bright window (none above
  the baseline the window's own text sets). Additive effects are faint over pure white, as on the
  page over its own light — that is the design, not a bug. The engine's black is keyed to alpha
  (`a = max(r, g, b)`), so a dark preset region is translucent, never a black box.
- **Failure has a floor, and it is the film.** Page or engine missing → film, said in the log. A
  page that fails to load, a WebContent process that dies, a preset that will not pin, or no
  `ready` 2 s after the ring is asked for → `onFailure` → `CaretHalo.fallBack`: the panel is
  rebuilt as the film **in the same call**, mid-dictation if need be, and `pageBroken` stops the
  retry until the style changes. `drawn` is what the panel shows; `style` stays the preference.
  Proven the hard way: a JavaScript error in the page put the film up two seconds later, as designed.
- **What it costs, measured** (`top`, 1 s samples, ring up, demo voice, 3456×2234): the film
  0.3 % CPU / 46 MB; a hand-written page effect 4–6 % in the app + 4–7 % WebContent + **20–95 %
  of a core in the WebKit GPU process** (canvas 2D is drawn there), 50–110 MB + ~40–55 MB; a
  MilkDrop preset 4 % + ~30 % + ~67 %, **~280–330 MB WebContent + ~240–290 MB GPU process**.
  Route B (projectM 4.1.7, native, spiked 2026-09-20) renders the presets in 2–3 ms a frame at
  ~40 MB but needs a from-source build, a 2-line fork (it hard-binds FBO 0), three of the seven
  presets that exist only as butterchurn JSON, and a texture pack; route C (an engine in
  Swift/Metal) is 5–8 k lines and 10–15 days for a first render that would still not match
  butterchurn. The web views are the route until the cost is felt.
- **The host multiplies `scale` into the view; the page must NOT do it again** (2026-09-21,
  *"oare la stelute poti mari rezolutia? apar un pic blurate punctele. animatia din pagina web e
  mai 'precisa', 'neblurata'"*). `halo.html` used to lay its canvas out at the host view's full
  side and then `transform: scale(var(--k))` it by the preset's `scale` — on a view whose side
  `CaretHalo.panelFrame` had **already** multiplied by that same `scale`. Two faults in one line:
  - **the blur.** It asked the compositor to resample a 3220 px canvas into 3000 device px every
    frame. Measured with a 1-device-pixel grid pushed through the real panel and read off a
    `screencapture`: before, a hairline arrives as `39 40 104 176 · 39 39 167 112 · 39 39 230 49`
    — split across two pixels with a phase that drifts along the line; after, `255 38 38 38 · 255
    38 38 38`. Modulation depth **121 → 150 of 255** on the same alpha. Nothing was gained for it:
    the extra 220 px were thrown away in the resample.
  - **the square.** The halo was `max(w, h) × scale²` while `ProjectMHalo`, on the same number,
    drew `max(w, h) × scale` — the two engines disagreed about the size of the same preset, and
    a size ask on the web route landed squared.
  Both are one deleted CSS transform. The canvas is the view, at the backing scale, 1:1 with the
  screen; `k` is still in the `halo.size` signature and is ignored. The page reports the geometry
  it settled on — `MilkDrop 87: ok · 1610pt canvas, 3220px` — because *what size is it actually
  drawing at* was a question only a patched page could answer until that evening.
  **The ruler is how to ask it again**: a copy of `assets/milkdrop/` whose `preset()` draws a
  4-px white grid into `src` and returns, `WT_MILKDROP_DIR` at it, one `screencapture`, and read
  a column. A 1:1 path gives `255 38 38 38`; anything else is resampling something.
- **Resolution is a feature-size dial for a MilkDrop preset, not a quality dial** (2026-09-21,
  the same evening, after the fix above did not settle it — *"parcă tot puncte cețoase văd"*).
  A preset's features are **not** a constant fraction of its canvas: measured on the same 10 % of
  the canvas at the same second of the same clip, a chain-breaker spark is **~5 canvas px at 1610,
  ~20 at 3220, ~56 at 6440** — it grows faster than the canvas does, so more pixels means bigger,
  softer, more crowded sparks that merge into a wash, and fewer pixels means small separate stars.
  On his screen at 1:1 the 3220 canvas is a milky veil with the text under it unreadable and the
  1610 one is stars over a readable desktop (`docs/projectm/captures/sparks-resolution-2026-09-21/`).
  So **a big halo with small sparks is only possible by rendering the canvas coarser than the
  screen** — `HaloStyle.Preset.renderScale`, canvas pixels per point, nil = the backing scale,
  **1 for Sparks alone**; `WT_MD_SCALE` overrides, `ProjectMHalo`'s `WT_PM_SCALE` twin. Keep the
  ratio an **exact integer** (1 pt = 2 device px), because a fractional one is the blur of the
  bullet above. Reach for it only for a preset Victor calls foggy — everything else wants 1:1.
- **Tunnel opens on trails already in flow, its centre fading in** (2026-09-26, Victor: *"în loc
  să văd linia, vreau să văd urmele lungi deja construite"*). A ring raised again on the same
  engine (no style change between — so not after a rewind) opened on a thin continuous circle at
  frame 2–3 that then thickened. `Preset.preroll` (0.2 s, both Tunnel styles) renders 6 frames off
  screen before the first visible one, at the **last ring's loudest** level (the seed's level reads
  as silence after lifted speech — black pre-roll, the line came back); `centreFade` (0.2 s) +
  `centreBand` 0.50…0.80 fade the middle in through the key shader's `centreIn`, 1 = the old pass.
  The fresh path (warm-up) is untouched. **To see the opening at all**: `WT_PM_SHOOT_FIRST=<dir/t>`
  writes the first 12 visible frames + the one 1 s later per ring-up, `WT_HALO_DEMO_REPEAT=3` raises
  the ring three times on one engine (ring 1 = fresh, 2–3 = reused); `WT_PM_PREROLL=0
  WT_PM_CENTRE_FADE=0` is *before* on the same binary. **The PNGs are straight alpha** (CGImage
  un-premultiplies on write) — composite rgb×α, or every near-transparent pixel reads as a
  saturated pink field; `docs/projectm/captures/tunnel-opening-2026-09-26/sheet.py` does it.
  → journal: *Tunnel opens on trails already in flow, the centre fading in (2026-09-26)*
- **Review**: `WT_HALO_STYLE=<case> WT_HALO_DEMO=11 WT_HALO_DEMO_AUDIO=1` puts one effect on the
  real pointer, capturable; `WT_HALO_CYCLE=1.5` dials through all of them on the live ring. The
  log says `halo page ready: 20 effects, webgl true` and which page entry a style picked, or
  `MilkDrop <n>: ok`.

## Halo pages: decisions and known limits

- **Decided, not omitted**: a style change rebuilds the web view, **~115 ms** to the first
  frame of a hand-written effect (measured `+117 ms page ready`). Victor does not feel it and
  chose the simpler rebuild-per-change over keeping a page alive — do not "fix" it.
- **Not done, known**: (2) a preset's lag after F9 is the **1.5 s warm-up**
  (`MilkDropHalo.warmup`) + ~0.3 s load — the previous panel stays up meanwhile, so nothing
  blinks, but the preset itself cannot come sooner without a shorter warm-up (0.5 s = a flash
  of bare waveform); (3) Atom's dots scale with its `scale` since the last commit (`dotK`, reference 0.0696),
  so the outline tracks the size both ways; (4) **presets render dark inside the whole
  voice-halo page in a WKWebView** (engine buffer 2/255 vs 67 in `halo.html`, every JS variable
  identical) — unexplained; the presets live in `halo.html` because of it, and the page's
  `Comets`/Water Dream hybrid is Mac-only for the same reason.
- **`Comets` is out** (Victor, 23:05), marked `−` on the page like the other dropped ones;
  `comets.js` and the Water Dream hybrid stay committed — built twice already (Lagoon, then
  the hybrid's top layer), he may want it again. No `HaloStyle` case; nothing offers it.
- **Reading a preset's equations**: on the loaded page, `mdPresets[name].frame_eqs_str` is the
  compiled JS as text — easier than the minified packs. Tunnel and Cauldron drift `cx/cy` (±0.11
  of sines); `pinCenter` appends `a.cx=a.cy=0.5`. Sparks and Snowflake do not drift.

## The idle sweep (2026-09-15)

- **Nothing of the halo's may stand at the pointer with no dictation in flight, and once it did.**
  Victor: *"the mouse was having a caret, although there was no dictation currently open"* — after a
  sentence that began at the caret, was redirected to the bound terminal a second later and took a
  highlight, a shot, an area crop and a picked element on the way. The log said `◯ caret halo off`,
  every flag in `/test/state` read clean, four desk replays of that shape left the window list empty,
  and an `orderOut` landing mid-fade in a standalone panel was clean too. **Not reproduced.**
- **So `CaretHalo.startIdleSweep` runs from launch**: every 0.5 s, while `live`, `closing` and
  `delivering` are all false, both panels are asked `isVisible`; two consecutive yeses take the window
  down (`orderOut`, `arrow.hide`, monitors released) and log `◯ a halo window stood at the pointer
  with no dictation in flight — …` with the panel named and every flag it claimed. That line is the
  evidence the next look at this starts from; `GET /test/state.halo` is the same reading from a desk.
- **`isVisible` is the gate, not the window server's list.** AppKit answers false the instant
  `orderOut` is called; `CGWindowListCopyWindowInfo` still lists the window for a frame or two
  afterwards (measured), which is why the sweep wants two ticks and the harness's window list is the
  slower witness.

## Do not

- **Do not re-key the September reference image.** Keyed off its flat `(246,246,246)` white it is
  the better picture at 100 % and nothing at all at 15 %; if the halo is ever wanted with texture,
  the opacities have to go up with it. → journal: *The ring round the pointer, when the destination is not a place (2026-09-09)*
- **Do not gate the ring on `pasteMode` or `isBound`** — it is the microphone's beacon now, and
  since 2026-09-11 that includes a microphone another app opened. → journal: *It is the beacon now, and it breathes on his voice (2026-09-11)*
- **Do not write `.map(NSNumber.init)` for `keyTimes` or `values`.** That bare function reference
  compiles and resolves to an **`NSValue`** initialiser, so the array fills with `NSConcreteValue`,
  which has no `floatValue`; QuartzCore's `copyFloatVector` then throws an unrecognised-selector
  **NSException inside the `CATransaction` flush**, which Swift cannot catch — the app dies with
  `SIGTRAP` in `-[NSApplication _crashOnException:]` and nothing in the relay log says why. Bare
  literals under a `[NSNumber]?` contextual type bridge correctly (`__NSCFNumber`), and that is what
  every other keyframe in this app uses. → journal: *Six heads closing in, instead of one arrow hanging above (2026-09-12)*
- **Do not breathe the ring on a timer.** A ring breathing on a clock proves a clock is running,
  the substitution that took the beacon's own free-running blink out. → journal: *It is the beacon now, and it breathes on his voice (2026-09-11)*
- **Do not post a context shot or a ⌘C probe in Replace Wispr.** → journal: *Replace Wispr: the relay as a way to type*

## The voice in the F7/F9 preview, and the voice rows (2026-09-23)

- **The preview listens to the microphone** (`CaretHalo.previewMic`, metered only — `startMetering`,
  nothing written), opened and closed on its own queue; the bundled clip stands in until it opens
  or if it will not. It was the clip alone, played silently — an effect moving to a voice nobody
  in the room could hear. Victor: *"sa iei in seama si vocea, exact ca atunci cand e live dictarea"*.
- **Fairy dust and Liquid cursor answer the voice the same way**: the louder, the more is
  sprinkled round the pointer (the page's `D.acc`, the glue's `voice_dust`). Both get two rows on
  top of the tuner panel: *Voice filter* (the one `HaloVoice` preference the menu row also writes)
  and *Voice threshold* (0…0.5, default 0.1, saved as `voiceThreshold.fairyDust` /
  `voiceThreshold.liquidCursor`): below it nothing, above it re-stretched to 0…1 over `0.6 − t`,
  so a lower threshold is both earlier and stronger. **Smoke has the same two rows** (`voiceThreshold.smoke`):
  there the threshold moves both of `voice_puffs`' bars — `I > 2t` and `level > slow × (1 + 2.5t)`,
  which at 0.1 are the 0.2 and 1.25× it shipped with. **Both `voice_puffs` and `voice_dust` sit behind `voice_gate`** (2026-09-23, *"smoke e foarte activ … liniste perfecta"*): the ceiling-relative level turned room hiss into voice once the ceiling sank to 0.02, so nothing counts below `MicRecorder.meter`'s own voiced bar — 9 dB over a tracked noise floor, and over 180/32768. For Fairy dust the filter is run by the page
  host's own `VoicePrep` over the fresh part of each feed (the windows overlap; the chain is
  stateful).
- **The voice rows are global since 2026-09-24, and the panel shows for every effect** (Victor:
  *"for the tunnel, also have the settings in the bottom right, but the settings for the voice
  processing and the thresholds should apply to all the effects … the effects themselves might have
  an additional threshold"*). *Voice filter* (`HaloVoice`) and *Voice threshold* (`haloVoiceGate`,
  0…0.5, **default 0 = off**) sit on top of the panel for every effect; the threshold is a gate at
  the end of `VoicePrep` — `voice_gate`'s noise-floor test plus *level ≥ t × the falling ceiling*,
  5 ms up / 150 ms down — so the native presets, the fluids and **every** page effect hear the same
  gated voice (the page skips the chain only when it is `Direct` with the gate off). Below them an
  optional *Effect threshold* for an effect with a sensitivity of its own on top of the gate:
  Liquid cursor and Smoke (`voiceThreshold.liquidCursor` / `.smoke`). **Fairy dust lost its own
  threshold** (`voiceThreshold.fairyDust`, the page's `halo.voice`) — the gate does that job
  now. An effect nothing attached rows for (Tunnel, every preset) gets the global rows alone under
  its own name (`FluidTuner.effectTitle`, set by `CaretHalo.preview`). *Reset* leaves the two
  global rows alone.
- **`HaloVoice` only reaches what is fed audio.** The Reverse tunnel at the end of a dictation
  is fed the sentence's replay (`rewindWindow`), so a filter shows there only as much as the
  preset's `audioGain` lets it (0.55 → 0.8 the same evening).
