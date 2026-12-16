---
paths:
  - "Sources/WalkieTalkie/StatusItem.swift"
  - "Sources/WalkieTalkie/MessageLog.swift"
  - "Sources/WalkieTalkie/GestureGuide.swift"
  - "Sources/WalkieTalkie/Permissions.swift"
---

# The menu bar item

Rules for the 🤖 in the menu bar and its menu (`StatusItem`), the Prompt Log page (`MessageLog`)
and the Gesture Guide (`GestureGuide`, which replaced the About panel `AboutWindow`).
Full history and reasoning: docs/journal.md — see the sections named after each rule below.

## The menu teaches nothing; the Gesture Guide does (2026-11-12) — supersedes the legend rules below

Victor: *"The Walkie Talkie menu is huge and useless. Rather than having this endless list of
gestures that are explained prefer to have a page to teach schematically the gestures. Starting
from the image of the Logi mouse I have. The sketch animated … in a window that shows when the
user clicks the menu entry. You can remove most of those things in there and bring the options
that are right now in engine top level."*

- **The menu, top to bottom (2026-11-21):** header · Paste last prompt ⌘V / Prompt History (opens the
  Full Log, no submenu) / Recover Dictation / Replay Last Heard Audio · Mic ▸ / Engine ▸ / Gestures ▸ / 𝓯𝔁 ▸ / Autosend / Show live captions (+3.5 GB RAM) / Play Start/Stop Sounds 🔊 / Wake on "Hey Claude / Santa" → Claude Desktop voice (one row since 2026-12-16; the `Hey Claude opens Claude Desktop voice` tick of 2026-12-09 merged into it) / Display cost at turn end / Send to Orca · — · Capture: anything copied to clipboard / Capture: Text Selection / Capture: Screen at Start / Capture: face 😊/🥱 / Capture: voice tone 😡/🤷‍♂️ (below the line only what a prompt takes in, 2026-12-04) ·
  **the engine switches** (Live captions (local) — off by default since 2026-11-22, 👂 Hey Claude (🗣️ Hey Gepetto, its own tick 2026-11-15, removed 2026-12-04), Capture: face 😊/🥱 (was 🙂 Read my face), Capture: voice tone 😡/🤷‍♂️ since 2026-12-04 (`tone` added 2026-12-09) — `VoiceAffect.isEnabled` (`voiceAffect` default), on by default, 🐋 Send to Orca IDE (experimental) since 2026-11-19 — `OrcaBridge.enabled`, off by default, greyed when Orca is not installed, Display cost at turn end since 2026-11-20 (renamed 2026-11-25 and 2026-12-04, emoji dropped) — `TurnCost.enabled`, on by default) · **Gesture Guide** · `Built …` · Quit.
- **Gesture Guide lives in `Gestures ▸`, under the Logi row; `Custom` is a switch below the two** (2026-11-22,
  Victor: *"gestures guide să fie intrare de sub 'logi' din submeniul gestures. și mai adaugă încă un meniu
  'custom' în gestures"*) — supersedes *· Gesture Guide ·* as a top-level row in the bullet above. The submenu,
  rebuilt whole by `applyLogiGesturesRow`: `✓ Logi — side buttons from Options+` / `  Gesture Guide` (indented) /
  `Wheel — the wheel carries the dictation` / separator / `Custom — your own triggers for the same gestures`
  (ticked when on) / `  Edit Custom Gestures…` (only while Custom is on). The parent row reads
  `Gestures: Logi + Custom`. **Custom is a tick, not a third radio row**: Logi or Wheel stays chosen under it.
  Ticking (`setCustomGestures`) turns `CustomGestures.shared.enabled` on and opens `CustomGesturesWindow`;
  unticking turns it off, closes the window and keeps the bindings (`customGesturesOn`,
  `customGestureBindings` in the defaults). Off by default — for Victor nothing but the one row.
- **The "Custom gestures" window** (`CustomGesturesWindow.swift`, 2026-11-22): a titled
  `.nonactivatingPanel` that can become key, brought up with `orderFrontRegardless` + `makeKey` — no
  `NSApp.activate`. One row per `CustomGestureAction` (the ten Logi chords + *Bind and prompt*), named as the
  guide names them with the Logi gesture in grey; a `RecorderField` per row (click → *Make the trigger…* →
  a local event monitor reads the next button or key **over the window**), ✕ clears, Esc or a plain click
  ends the recording, the refusal (`CustomTriggerRefusal.message`) in red in the footer. While a field
  listens `CustomGestures.recording` stops the tap translating, so a bound trigger can be pressed again.
  Written for somebody with an ordinary mouse who never saw Options+. Review:
  `CUSTOM_GESTURES_PNG=<dir> swift test --filter CustomGesturesTests` (dark + light; copies in
  `docs/readme/custom-gestures-*.png`). Not on the states page — no menu or window is shot there.
- **Bind / Disconnect / Rebind to… / End / Cancel Dictation are off the menu** (2026-11-21, Victor:
  *"nu folosesc niciodată … end dictation, cancel dictation … bind terminal, disconnect, rebind to …
  folosesc din mouse direct"*) — the items are still built and kept in step, only not added; this
  supersedes *End / Cancel stay as the rescue* below. **`Paste last prompt` shows ⌘V** (*"pune
  shortcut-ul lângă"* — the clipboard holds the sentence, Q17); **`Prompt History` opens the Full Log
  on the click** (no submenu); **`Replay Last Dictation` → `Replay Last Heard Audio`**.
- **`Fallback ☁️ → 💻 (Pre-Transcribe)` is inside `Engine ▸` again, above `Last used`** (2026-11-21,
  Victor: *"poți să spui pre-transcribe. Nu backup … fall back, remote to local … mută-l în meniul de
  engine"*) — `AutoLocal.menuTitle`, the top-level `Backup Local Pre-Transcribe` since 2026-11-12.
  The Engine list now reads: engines · — · Fallback ☁️ → 💻 · Last used · 🧾 quota · — · ✍️ Redactor ·
  Redactor Dictionary.
- **`Last used` is inside `Engine ▸`, above the 🧾 quota; the menu names a local model `💻 V3 Large LoRA`**
  (2026-11-21, Victor: *"pune Last Used înăuntrul meniului de Engine … scoate local … dacă pui laptop în
  față, nu mai e nevoie de local"*, then *"zi doar Engine: V3 Large LoRA, așa se scrie, fără 3,5 giga"*):
  `StatusItem.menuName` turns `Local [Whisper] Turbo|Large…` into `V3 …` on the Engine rows, the
  `Engine:` title and `Last used`; **no GB on the `Engine:` row any more** (the tooltip keeps the RAM).
  The panel, the tabs and the envelope keep their own names.
- **`✍️ Redactor` and `Redactor Dictionary` live inside `Engine ▸`, at its foot under a separator**
  (2026-11-21, Victor: *"hai să-l numim redactor … îl pui sub engine înăuntru … Redactor Dictionary.
  Tot așa pune-l în Engine"*) — they were the top-level `✍️ Edit plain dictation (Haiku)` tick and
  `Editor Dictionary` under Gesture Guide. `applyEngineRow` re-adds both items after the 🧾 quota;
  `engineSubmenu.autoenablesItems = false` so the dictionary row really greys without `walkie-dict`.
- **`Redactor Dictionary`** (`Editor Dictionary` until 2026-11-21; 2026-11-19, Victor: *"un mode în care să văd și dicționarul redactorului,
  ideal și cu sursa+timpul când a fost învățat sau dedus"*) runs `~/.local/bin/walkie-dict show`
  with `/usr/bin/python3` (3.9 — keep the script 3.9-clean) and opens
  `~/Library/Caches/ro.victorrentea.wispr-relay/dictionary.html`, generated on the click like the
  Prompt Log: every `vocabulary.txt` entry, newest first — **Word · Source · Added · Synced to**
  (`vocabulary-log.jsonl` — each `add` since, plus `walkie-dict backfill` from the Claude
  transcripts —, the harvest's `ledger.json`, Wispr's `createdAt` / `source`, the 2026-10-22 seed;
  synced = `✍️ editor ⇄ Wispr Flow` or `editor only`), then the pairs the weekly harvest is still
  counting. **No transcript text on the page** (same day, Victor: *"I don't need the transcript
  summary. Just the source (session folder + time) + sync to what"*) — the log keeps the session id.
  Greyed with a tooltip when the script is not installed.
- **Gone:** the legend rows (`Prompt at caret`, `Prompt to bound`, `Prompt to new`, `Dictate (no
  Enter)`, `Transcribe Locally Now`, `Record Screen`, `Take Screenshot`, `Select Screen Area`,
  `Pick from Chrome`), their callbacks (`onStartDictation`, `onNewSession`, `onShot`,
  `onToggleScreenRecording`, `onLocalNow`, `isFilming`), and the whole one-glyph shortcut column
  (`gestureRows`, `Chord`, `applyGestureColumn`). **No row carries a chord.** End / Cancel stay as
  the rescue for a sentence the mouse can no longer end.
- **`Engine ▸` is the engines, the 🧾 quota and, since 2026-11-21, ✍️ Redactor + its dictionary**; the other switches are top-level ticks
  (`applySwitchRows`, at every open, `checkmark`/blank like Autosend).
- **`GestureGuide`**: a `.nonactivatingPanel` holding a `WKWebView` (the page is only a drawing
  surface — nothing fetched, links open in the browser). Each card animates one gesture on
  `Glyphs.mouse` (rendered to PNG once per pressed state, one CSS class each — inlined per card
  the page was 2 MB): the held button red, the mouse sliding the way of the swipe, a ring for a
  click; keycaps for keys, a trackpad for the ⌃⌥⌘ chord, a bubble for 👂. **The mouse is seen from
  above, nose up** (`Glyphs.mouse(guide: true)`: no island round the wheel, both thumb buttons always
  drawn) — the three-quarter `mouseIso` of the first build made a swipe right look like pushing the
  mouse away (Victor: *"ori din spate reprezentat, ori de sus"*). **A normal-level window**, not
  floating (*"să nu mai stea on top"*). Sections: Forward,
  Back, while a prompt records, Keyboard, Trackpad, Voice, and the build at the foot (`#about`).
  `Gesture Guide` opens it at the top, `Built …` and the Dock's About at the foot. The texts are
  the Logi set, written by hand in `GestureGuide.cards` — **a gesture changed in `HotkeyTap` is
  changed there too**. With *Gestures: Wheel* a banner says the side buttons are off.
  `GestureGuide.logiGesturesOn` is published by `StatusItem` at launch and on the tick
  (`GestureHintBar` reads it; `AboutWindow`'s copy was only ever set on an About click).
- **Review:** `GUIDE_HTML=<dir> swift test --filter GestureGuideTests` writes `guide.html` and
  `frozen.html` (every scene paused mid-gesture) for a browser; `POST /test/about` opens the real
  window and answers `{shown, window, frame, loaded, cards}` — `screencapture -l <window>` photographs
  it (it is not `sharingType = .none`: it is a guide he may show a room).

## The header and the menu's job

- **Every string in `StatusItem` is English.** The menu is where every gesture is written down —
  `Connect Terminal` / `Disconnect` / `Start dictation to new claude` and their chords, the three
  dictation rows, `Engine: …`, the legends, `Autosend`, `About`, `Quit`, the model name.
  → journal: *UI language: English only*
- **The header `Bound to: folder@branch` is written from `AppDelegate.showBound` only** — the
  single place the chip's line and the menu's header are set, so they cannot disagree. Only the
  bound form carries the prefix; unbound the header is the drawn map pin (`Glyphs.mapPin`) plus
  **`Unbound`** (2026-09-14) — it was `🤖 <launch label>`, and a login item's launch label is `/`,
  so the row named the directory `launchd` started the app in as though it were a destination. The chip
  shows the same line without `Bound to:` — beside the cursor a folder name has nothing else to
  name; above a stack of commands a bare name reads as a section title.
  → journal: *The menu bar item*
- **The label is read in `menuWillOpen`, not pushed on a timer.** With two overlays up, two
  identical 🤖 say nothing about which session a click is about to end; the only moment the answer
  has to be right is the moment he is looking at it.
  → journal: *The menu bar item*
- **The menu is the only legend, so it has to be complete: every action is an always-visible row
  naming the mouse or key that performs it, greyed when it cannot act *this second* — never
  hidden** (*"indiferent de starea în care sunt acum"*). `Take Screenshot`, `Select Screen Area` and
  `Pick Element in Chrome` are permanently disabled legend rows: *this is something you do, not
  something you pick*, under a separator of their own below the rows that end a dictation.
  → journal: *The chip teaches nothing; the menu does*
- **`Start dictation to new claude` is `startLocalRecording(spawn: true)`; `Take Screenshot` is
  `plusOneShot` after a 0.35 s beat** — AppKit dismisses the menu and the screen redraws a frame or
  two later, so a capture fired on the click photographs the menu that ordered it.
  → journal: *The chip teaches nothing; the menu does*
- **The separator groups by what a row is *for*.** Above it, everything about a destination
  (point at one, let it go, paste the last sentence); below it, everything done with a dictation
  open plus the two rows that open one — `Start Dictation` and, directly under it, `Start dictation
  to new claude`, the same verb with the two destinations there are.
  → journal: *Every row has an icon, and two alphabets share the column*

## Every row has an icon

| row | icon | shortcut column |
|---|---|---|
| `Bind Terminal` (`Connect Terminal` until 2026-09-22) | `mappin`, in Google Maps red | `⬅️ + 🛞` |
| `Disconnect` | `mappin.slash` | `➡️ + 🛞` |
| `Paste last prompt` | 📋 | none since 2026-09-28 (⌘⇧P removed, Q17 — the clipboard holds the sentence) — **enabled off the log, not off this run's memory** (2026-09-22) |
| — separator — | | |
| `Prompt at caret` (2026-09-29, legend — disabled) | `text.cursor` | `🔼` |
| `Prompt to bound` (`Start Dictation` until 2026-09-29) | `mic` | `🔼 →` / `🛞` |
| `Prompt to new` (`Prompt new Claude` until 2026-09-29, `Dictate to New Claude` and `Start dictation to new claude` until 2026-09-22) | `mic.badge.plus` | `🔼 ↑` / `🛞🛞` |
| `Dictate (no Enter)` (2026-09-29, legend — disabled) | `keyboard` | `🔽 →` |
| `End Dictation` | `mic.slash` | `🛞` |
| `Cancel Dictation` | 🗑️ | `🛞 2s` |
| `Recover Dictation` (`Recover Cancelled Dictation` until 2026-09-22) | `arrow.up.trash` — out of the bin | |
| `Replay Last Dictation` / `Stop Replay` (2026-11-05) | `play.circle` / `stop.circle` | none — the newest of the corpus's last WAV and the cancelled take (`LastTakeReplay`), read from disk so it survives a restart; greyed while a sentence is open or in flight, because that take is not filed yet; a sentence opening stops it |
| `Take Screenshot` | 📷 | `⬇️` |
| `Select Screen Area` | ✂️ | `🛞 drag` |
| `Pick from Chrome` (`Pick Element in Chrome` until 2026-09-22) | ✋ | `⌘⇧ + ⬅️` |
| `Engine: <what is listening>` | `waveform` | `>` — a two-row submenu |
| `Last used: <engine>` (2026-10-29, readout — disabled) | `clock.arrow.circlepath` | none — the engine that wrote the last delivered sentence (`AppDelegate.engineName(via:)`, so a local fallback / ⌘⌃X shows); `—` before the first one this run; `GET /test/state.lastEngineUsed` |
| `Mic: <glyph> <device>` (`Microphone` until 2026-09-22, shortened for width) | `mic` | `>` — automatic + the six devices; the same six rows Victor Mac shows, and the same shared preference file |
| `Gestures: Logi` / `: Wheel` (`Mouse Gestures` until 2026-09-22) | `computermouse` | `>` — a two-row submenu |
| `𝓯𝔁` (`Halo 𝓯𝔁 when…` until 2026-09-28 — *"no ellipses, no other words, just the FX stylish font"*; plain `Halo fx` until 2026-09-22; destination rows `Prompt at caret` / `Prompt to bounded` / `Prompt to new Claude` / `Plain dictation`, pre-process `Bass (kick per syllable)` → `Syllable beat`) | `sparkles` | `>` — the lightning ring, a line, the ported effects, the presets (greyed `— engine not bundled` until `butterchurn.min.js` is in `assets/milkdrop/`), then a row per destination with the same list, then `Engine: projectM｜Web` and `Pre-process: <chain>` (`Fx engine` / `Fx voice` until 2026-09-22 — *"doar «projectM», că deja știu cine e"*, and the parentheses shortened so the open list fits at the right edge of the screen) |
| `Autosend` | the same pair — a `checkmark` when on, **nothing** when off | |
| `Capture: anything copied to clipboard` / `Capture: Text Selection` / `Capture: Screen at Start` (2026-10-15; top level since 2026-12-04, was `Auto-attach ›`) | tick / blank | each a tick (`checkmark` / blank, blank as wide as the ✓), all on by default (`AutoAttach`, `screenshots-and-selection.md`) |
| `Prompt Log` | 📜 | |
| `Victor's Walkie Talkie (<build>)` | ℹ️ | | |
| `Quit` | `power` | | |

- **`Paste last prompt` asks the question `⌘⇧P` used to** (the key is gone since 2026-09-28) — `AppDelegate.pastableDictation`:
  this run's `lastDictation`, else the newest line in the outbox. Victor, 2026-09-22: *"în prompt
  history apar elemente, dar «paste last prompt» e dezabilitat. Nu prea are sens asta, nu?"* — and
  it did not: `lastDictation` is born nil, so every relaunch greyed the row out above a
  *Prompt history* submenu listing twelve sentences the key would have pasted. The two rows were
  reading different stores and only one of them survives a restart. **Read lazily, at most once a
  run** — `MessageLog.recent()` parses the whole outbox (two megabytes, and it grows forever) and
  this is asked at every menu open, so it is only ever consulted while `lastDictation` is still
  nil. A caret sentence writes no outbox line and so cannot be seen here, which is honest: what is
  restored is the last sentence that was *sent somewhere*, the same set the submenu lists.
- **The shortcut column above is the wheel vocabulary — live only with *Mouse Gestures: Wheel*.** Each `gestureRows` entry carries two legends, `(item, label, logi, wheel)`, and
  `restyleGestures` picks one; the Logi set (default since 2026-09-09) is `◀️ + 🔼` bind, `🔽 ↓`
  disconnect, `🔼 →` start/end, `🔼 ↑` new claude, `🔼 ←` cancel, `🔽`
  screenshot, `🛞 drag` area, `⌘⇧◀️` pick. Vocabulary: an emoji for the button (`◀️`/`▶️` left
  and right, `🔼`/`🔽` the stacked forward and back side buttons, `🛞` the wheel), a thin text arrow
  for the movement, `+` only to join a held button to the wheel — no `+` in `⌘⇧◀️`, since hold-and-
  click is one gesture (2026-09-09). `restyleGestures` runs on the toggle as well as on every open,
  and the tab stop is measured against the wider of the two sets so the column cannot resize under
  the pointer.
  → journal: *Use Logi Gestures — the tick that chooses between the two sets*
- **Rebind to… sits with the destination rows** (2026-09-10) — its rules are below.
  → journal: *Rebind to: the destinations already spoken to, most recent first (2026-09-10)*
- **The whole chord is one glyph, in AppKit's own shortcut column** (2026-09-22, after three asks
  and two rejected arrangements). The item's **`keyEquivalent`** carries it, so it is drawn flush
  with the `>` of the submenu rows and with `⌘Q` — which is what Victor asked for three times
  (*"chiar nu avem nici o opțiune să trecem shortcuturile să fie pe aceeași coloană cu >"*).
  **The style of the arrow is the button and its direction is the movement**: dotted `⇢ ⇠ ⇡` is the
  front side button, doubled `⇑ ⇓` the back one. Where the gesture has no direction the glyph is a
  mark instead — `●` a press, `⤢` the wheel drag, `⟳` a 2 s hold, `◐`/`◑` a button held while
  another is pressed, `◎` the wheel, `⦿` twice.
- **Why it cannot be two glyphs, measured.** AppKit reserves the disclosure-arrow gutter **after**
  every row's content — **31 pt**, or **47** once any row carries a key equivalent — so anything
  written into a title pushes the gutter right along with it and the gap never closes. A right tab
  stop, a negative kern to under-report the measured width, and a trailing pad were all built and
  all three moved the column and the arrow together. `keyEquivalent` is the only thing drawn
  *inside* that gutter, and it holds **one glyph** plus `⌃⌥⇧⌘`: `"▲→"` draws `▲`, `"ABC"` draws
  `⇧A`.
- **Do not split the gesture across the title and the column.** Both halves were tried in one
  night — the button as `▲`/`▼` at the end of the title with the movement in the column, then the
  two swapped (*"nu in titlu, ci in key shortcut tre sa fie arrowheadul"*) — and both were rejected
  on sight: a gesture in two columns is read as two marks. *"revino la 2 tipuri de sageti: punctata
  pt forward si inca una pt back."* The first attempt at the convention was rejected too
  (*"punctat = but din fata e neintuitiv"*) and came back anyway, because the alternative costs a
  reading of **every** row; the convention costs one reading of the About window, which draws it on
  a picture of his own mouse.
- **Plain `→ ← ↑ ↓` are normalised by AppKit into `▶ ◀ ▲ ▼`**, the arrow-*key* glyphs — the second
  reason the two families are the dotted and the doubled ones: those it draws as given.
- **None of these fire as key equivalents**: this app is never the key app, so the menu matches
  them only while it is open, and `⇢` is not a key any keyboard produces. ⌘⌃B and ⌘⌃D are not
  written on rows at all; ⌘⇧◀ is drawn by AppKit from the mask and belongs to `HotkeyTap` (⌘⇧P was, until 2026-09-28).
- **The emoji legend moved to the About window** (`AboutWindow`, `Glyphs.mouse`): a menu row holds
  one glyph, a drawing of his own mouse holds the vocabulary.
  → journal: *Every row has an icon, and two alphabets share the column*
- **`attributedTitle` rewrites `title` — store labels in `gestureRows`, never read them back off
  the item.** `restyleGestures` once built its string from `row.item.title`, so the second pass
  concatenated the chord onto a title already carrying one: every gesture row printed its chord
  twice, on two lines, right on first open and wrong every open after.
  → journal: *Every row has an icon, and two alphabets share the column*
- **An attributed title stopped AppKit dimming a disabled row**, and no gesture row has one any
  more: with the chord in the shortcut column the titles are plain again, AppKit dims the row
  *and* its glyph, and `restyleGestures`'s re-inking from `menuWillOpen` went with it. `Chord.head`
  is still wired through `applyGestureColumn` for the day something has to ride beside the glyph —
  and the ink rule is kept there, because that is the moment it would be needed again.
  → journal: *Every row has an icon, and two alphabets share the column*
- **Every icon in the column is a template SF Symbol** (Victor, 2026-09-21: *"să fie toate
  monocrome"*). The column used to have two alphabets — SF Symbols wherever a row had an *off*
  half (Unicode has no crossed-out map pin or microphone, and a pair drawn by two alphabets reads
  as two unrelated rows), emoji everywhere else — and by the end only two emoji were left, 🆕 and
  ✨, which read as two rows that are *special* rather than two rows that are *different*. They
  are `mic.badge.plus` (pairing with `mic` / `mic.slash` above and below) and `sparkles` (✨'s own
  symbol). `StatusItem.emojiIcon` is gone; `symbolIcon(_:tint:)` keeps its `tint`, unused, and a
  tint costs the image its template flag and with it the highlight and dark mode.
  → journal: *Every row has an icon, and two alphabets share the column*
- **`mappin`, not 📍.** 📍 is `ROUND PUSHPIN`, a thumbtack at an angle; `mappin` is the teardrop
  marker everybody means. Victor raised it by name.
  → journal: *Every row has an icon, and two alphabets share the column*
- **The word `hold` is gone from every chord.** Where a hold has a duration the duration says so
  (`🛞 2s`); elsewhere the chord is unambiguous without it. Legend chords carry no `while
  dictating` qualifier and no `@🎙️` marker (removed 2026-09-04) — the section says the condition.
  → journal: *Every row has an icon, and two alphabets share the column*
- **The back button is drawn, not spelled** (`⬇️` in the journal's table, `🔽` in the Logi
  legends). The arrows in this menu are already mouse buttons.
  → journal: *Every row has an icon, and two alphabets share the column*

## The Engine row: which recogniser is listening (2026-09-14)

- **Since 2026-09-25 the list is `☁️ ElevenLabs + Live`, `☁️ ElevenLabs`, `💻 Local`, in that
  order, and the model details are on the tooltips** (`StatusItem.engineDetails`): model ids,
  published prices, the key, the RAM. Victor: *"move the details of what models into the
  tooltips"*. `⚠️` (no key) and `⏳` (loading) stay on the row — *cannot run now* belongs where he
  picks. Ids: `eleven-live`, `eleven`, `whisper`, `wispr`. → journal: *ElevenLabs + Live: the words beside the pointer (2026-09-25)*
- **`☁️ Wispr Flow` is the last row** (`StatusItem.wisprEngineDefault = true`). `WT_WISPR_ENGINE=0|1`
  overrides it for a run — env → `elevenlabs.env`, re-read at every menu build
  (`StatusItem.wisprEngineSwitch`); switched off, the row shows only while Wispr *is* the engine.
  `GET /engine.wisprRowShown` answers whether the row is in the list now.
  → journal: *Wispr Flow's Engine row behind a switch (2026-09-28)*

- **It replaced `Replace WisprFlow`, and that row is gone from the menu.** A checkbox named after
  another app reads as *that app: yes or no* (*"nu mai trebuie să fie un checkbox «Wispr» sau nu,
  ci un submeniu din care să aleg modelul de utilizat"*). A tick can only name one of the two
  engines; the unnamed one is exactly what he is asked about in a room — *"așa se vede și numele
  modelului, dacă mă întreabă cineva ce folosesc"*. The caret-paste mode itself is untouched and
  still lives on the forward side button; what it has lost is its row, its tick and its legend.
  → journal: *The engine is a choice with two names on it (2026-09-14)*
- **Wispr Flow is the third row again since the evening of 2026-09-22**, behind the firewall
  (`HotkeyTap` drops its ⌘V, the relay reads its `History` row) — the exact condition the
  paragraph below asked for. Its title says so: *its own app, the relay reads its History row*.
- **Wispr Flow left the list on the morning of 2026-09-22, and the list was two rows** — `Local` and
  `ElevenLabs`. Victor: *"scoate wisprflow ca sursă de dictare din lista de Engine — n-am reușit
  niciodată să-l integrăm ca lumea în fluxul nostru să-i preluăm ce text injectează."* It is a
  capability and not a ranking: the other two hand the app a transcript, Wispr pastes into
  whatever has focus and the wrap never made that dependable. **`WisprFlowSource` is not deleted**
  — 🔽 → still posts its chord raw, `hearingChanged` still feeds the ⚡ ring, and the wrap is left
  standing for the day the injection can be blocked outright. What went is the row, the
  `engine(named:)` case and the `(W)` mark.
  → journal: *Wispr Flow leaves the Engine list (2026-09-22)*
- **The row is a readout of `AppDelegate.source` first and a control second.** Its title is
  `Engine: ElevenLabs` or `Engine: Local (2.6 GB)`, so the answer is readable without opening
  anything. No `…` on it — the arrow already says there is more.
- **It is an ordinary submenu with the arrow** — *"tre submeniu obișnuit cu >, nu un modal"*
  (Victor, 2026-09-14, after seeing the alternative). It was a dispatched `popUp` for one build, on
  `Rebind to…`'s gutter argument carried over rather than re-tested; a detached list of two reads
  as a modal instead of as a branch of the menu. `Rebind to…` keeps its pop-up — its list is long,
  live and searched. **The submenu's rows are rebuilt in `applyEngineRow`**, which `menuWillOpen`
  already calls, not by a delegate of the submenu's own.
- **The tick in the list is drawn from what is running, never from the click.** `StatusItem` holds
  `engineId` only as a mirror; `AppDelegate.setEngine` is what decides and calls `setEngine` back —
  including when it **refuses**, which it does with a sentence in flight (`listening`, `settling`,
  `speculative`, `source.isRecording`). A source swapped between `didStopListening` and
  `didTranscribe` leaves the old one holding a transcript with nobody wired to receive it.
- **Picking the local model brings the weights up on the spot.** `LocalWhisperSource.prepare()` is
  deliberately a no-op, but a deliberate pick *is* the gesture that asks for it — a first dictation
  answered with `the local model is still loading` reads as the switch having failed.
- **`GET /engine` answers `engine` (`whisper` / `eleven`) beside `source`**, so a test asserts the
  pick without matching a display name. A stored `dictationSource=wispr` from before 2026-09-22
  falls through `engine(named:)`'s default and comes back as `eleven` — the migration is the
  fallback, deliberately, because an engine that can run but cannot be picked is the one state
  where the chip and the menu disagree.

- **The bottom tab names the local model `💻 Whisper V3 Turbo +LoRA`, never `Local …`** (2026-11-12, Victor:
  *"don't add "Local " prefix but only "Wisper V3 Turbo +Lora""*) — `WhisperModels.tabName`, read by
  `engineBannerTitle` (launch tab and the green microphone tab) only; the menu, the panel and the
  envelope keep `displayName`.
- **Every engine name starts with ☁️ or 💻, everywhere** (2026-10-09, Victor: *"be sure to start
  with the laptop emoji everywhere … so it's clear from the first character if this is a local …
  in the overlay in the bottom, in the pre-flight panel, everywhere"*) — **supersedes every
  name-then-emoji example below and in `whisper-and-corpus.md`** (2026-09-30's *after the name*).
  `StatusItem.cloud` / `StatusItem.local`: the Engine list (`☁️ ElevenLabs + Live 💸x3`,
  `☁️ ElevenLabs`, `💻 v3-turbo`, `💻 v3-turbo-victor`, `☁️ Wispr Flow`), the top row
  (`Engine: 💻 v3-turbo-victor 1.5 GB`), the launch and green tabs (`☁️ ElevenLabs + Live`,
  `☁️ Wispr Flow` — the full name since 2026-10-20, `☁️ Wispr` before), and the prompt panel's `Engine: ☁️ ElevenLabs Scribe (scribe_v2)` /
  `Engine: 💻 Local Whisper (…)` (`AppDelegate.heardLine`).
- **The local engine is one row per model, siblings of the cloud engines** (2026-10-03; nested
  under `Local 💻` for one build the same day — Victor: *one radio group, one checkmark, short
  titles*). The list: `ElevenLabs ☁️ + Live 💸x3`, `ElevenLabs ☁️`, `Local 💻 · turbo (original)`,
  `Local 💻 · turbo-victor (LoRA, your voice)`, `Wispr Flow ☁️`. The label after `·` is the card's
  `label` (`model-card.json`, else its `name`); date, cost, WER, data, method, base go on the tooltip
  (`WhisperModels.Option.details`, first line `summary`), never on the row. Tick = local engine live
  **and** that model picked. A click picks the weights first, then the engine (`localModelPicked`),
  so the bring-up loads the right ones. `GET /engine.engineRows` (the list as AppKit holds it),
  `whisperModels`, `whisperModelSelected`, `whisperModelPending`; `POST /test/whisper {"model": id}`
  picks the weights alone. The ⏱ checkbox's tooltip names the local model it would use.
- **Local rows `💻 Local Turbo`, `💻 Local Turbo LoRA ★`, `💻 Local Large LoRA`, in that order, and
  every Engine tooltip in sections** (2026-10-21, Victor: *"the tooltip should be cleaner to read …
  explain the model, the machine I've used, its cost if I would buy it, the time I rented it for and
  for how much, the word error ratio improvement, the expected latency … change the star to the local
  LoRA … emphasize the turbo side … I'm showing that part often to people"*) — supersedes 2026-10-14's
  `Local` / `Local LoRA` / `Local LoRA Large` and 2026-10-04's Large-first order. **The ★ is the card's
  `"recommended": true`** (`StatusItem.starred`; no card flagged → lowest WER, 2026-10-15's rule).
  Tooltip = headline, `WHAT` / `ACCURACY` / `SPEED ON THIS MAC` / `TRAINING` (or `COST`), one fact per
  line, a blank line between sections, rendered by `WhisperModels.tooltip` from the card; the picked
  row adds `Now: … GB RAM`. Cloud rows: `WHAT` / `SPEED` (`DecodeRate.typical` at 10 s and 1 min,
  his own sentences, read at every open) / `PRIVACY`. Stored picks are paths, so the rename kept his pick.
- **`Backup Local Pre-Transcribe` — a checkbox under the engine rows, between two separators**
  (2026-09-28, 22:25 as *Auto fallback to local (p98)*; renamed 2026-09-29 to *Prepare local
  transcript (p95)* when it stopped inserting, and 2026-10-06 to this title, Victor's words) — Victor: *"Auto fallback to local model should be a checkbox in the Engine submenu."*
  `UserDefaults` `autoLocalFallback` (`AutoLocal.isOn`, key kept so his setting survives the
  rename), **default ON**; the tick drawn like every other switch here (`checkmark` / `blankIcon`
  image, never `NSMenuItem.state`), read from the defaults at every build and repainted by
  `refreshAutoLocal()` when `POST /test/local-auto` moves it. The tooltip says what it does (decode
  ahead to be ready by the engine's p95, offered as `Use local ⌘⌃X`, nothing inserted unless pressed)
  and the local model's RAM now (`whisperFootprint`). It governs only the decode ahead, its row and
  keeping the weights warm; Q14 and the Wispr-not-running borrow are not its. OFF: ⌘⌃X's plain row.
  → `dictation-source.md`, *Prepare local transcript (p95)*
- **🧾 The account's quota is the last row of the list, under a separator (2026-09-28)** —
  `🧾 ElevenLabs −33 / 10k / ?` = remaining / total in k / reset `Mon d`, **red** once remaining
  ≤ 0; words, sources and the `user_read` hint on the tooltip; click → elevenlabs.io (API keys
  while the key lacks `user_read`, subscription otherwise). It was built into Victor Mac first
  and moved here the same morning — *"quota lui 11labs are sens doar in walkie - addons nu
  foloseste eleven labs de loc."* `ElevenLabsQuota`: `GET /v1/user/subscription` (needs
  `user_read`; the key answered `401 missing_permissions` on 2026-09-28), else used =
  `/v1/usage/character-stats` over the last 30 days and total = `WT_ELEVEN_QUOTA` (10 000). The
  reset date is never invented. Off main, cached 5 min, refreshed on menu open and every 30 min;
  lands in `.common` so an open list repaints. `GET /test/state.elevenQuota`;
  photographed with `POST /test/engine-menu {"appearance"}`.
- **No `$x.xx` on the ElevenLabs rows since 2026-09-28** — *"scoate $ de după nume. Îmi ajunge
  quota consumată."* Rows are `☁️ ElevenLabs + Live 💸x3` / `☁️ ElevenLabs` (+ ` ⚠️` keyless; the `💸x3` since
  2026-09-28 — captions bill each second three times, 1.06 vs 0.29 credits/s, figures on the
  tooltip, source `evals/elevenlabs-cost.md`); the
  tooltip lost its `Spent so far:` block with it. `ElevenLabsCost` still counts, read only by
  `/test/state.elevenCost` (harness B-cases).

## The Microphone row (2026-09-19)

Victor: *"Listening(E)... turns to Listening(🎙️⇒E)... (XLR) or Listening(💻⇒E)... (Mac's
microphone) or Listening(🎤⇒E)... (for the RX portable bt mic) or Listening(🎧⇒E)... (for BOSE mic),
and source should be selectable via menu too. those unavailable disabled"* — and, the same evening,
*"instead of `⇒`, use `/`"*, so the mark ships as `Listening(🎙️/E)...`.

- **Directly under `Engine`, because it is the same question one level down.** That row answers
  *what is listening to me*, this one *through what*; together they are the two halves of the mark
  the chip wears, and a man who read one off the chip should not hunt for the other.
  → journal: *The chip says which microphone, and the menu picks it (2026-09-19)*
- **The list is the four he named, never the whole of CoreAudio.** This Mac answers with fifteen
  inputs, eleven of them virtual (Loopback ×3, Wave Link ×2, Zoom, Teams, Webex, Iriun…). A menu
  offering all of them would be a device chooser, which System Settings already is; what it would
  not be is readable at a glance while he is teaching. → journal: same
- **`Auto` is first, ticked by default, and never disabled** — and it says what it does:
  `Auto: 🎙️ > 🎤 > 🏛️ > 🎧 > 💻` (2026-11-25: was `Automatic — … ▸ …` over a separator; now no line —
  it is one of the picks, not a heading), the first that is plugged in. **The rows below are
  in that same order**, because `InputDevice.known` is the one list that is both the menu and the
  ladder; a menu ordered differently from the automatic pick would teach the wrong preference every
  time he opened it. → journal: same
- **An absent device is disabled, and grey is the whole of it** (2026-11-21, Victor: *"e evident că e
  not connected, că e gri … zi doar DJI"*) — supersedes the bullet's old half: no ` — not connected`
  after the name, here or in Victor Mac' 🎙️ menu. Until then: `🎤 DJI — not connected`. A
  grey row with no explanation is indistinguishable from a broken one, and the explanation is the
  only thing he can act on: it is a cable. → journal: same
- **Two names per device, `Engine`'s rule applied here** — the top row gets `short`
  (`Microphone: 🎙️ XLR`), the list under the arrow gets `label` (`🎙️ Elgato Wave XLR`). The row
  above it learnt this by stretching the whole menu to the width of a model id.
- **`micSubmenu.autoenablesItems = false`, and it is load-bearing.** AppKit re-enables any item
  with a valid target and action unless the *menu* says otherwise, and that flag is per `NSMenu` —
  the one set on the top-level menu buys this list nothing. Without it the `— not connected` rows
  are fully clickable and the greying is decoration. It is the same trap that made `Disconnect`
  clickable with nothing bound.
- **The top row says what would record; the tick says what he asked for.** They differ exactly when
  a picked device has been unplugged (`InputDevice.resolve` falls back to automatic), and that
  difference is the sentence he needs — *you asked for the receiver, you are on the built-in*.
  → journal: same
- **Rebuilt in `applyMicRow` from `menuWillOpen`**, like `applyEngineRow`, and for a sharper reason:
  a receiver is plugged in *while* the menu is up at least as often as before it, so the list is
  asked of CoreAudio at every open and never cached.
- **A pick is never refused mid-sentence, unlike `Engine`.** Switching engines rewires five
  callbacks under a dictation in flight; `InputDevice.select` is read once, at `MicRecorder.start`,
  so a pick takes effect on the next sentence and cannot disturb this one — which is also the
  honest behaviour, because the words already spoken did come through the old device. The chip is
  re-marked at once even so, and the flash says `— from the next sentence` while he is talking.
- **`GET /engine` answers a `mic` block and `POST /test/mic {"id": …}` makes the pick**, so the
  fallback and the chip's mark are assertable without photographing a menu.

## Autosend, and the Mouse Gestures row

> **Renamed on 2026-09-22** (Victor's menu pass): `Mouse Gestures` → `Gestures`, `Connect Terminal` → `Bind Terminal`, `Dictate to New Claude` → `Prompt new Claude`, `Pick Element in Chrome` → `Pick from Chrome`, `Mic: 💻 MacBook` → `Mic: 💻 Mac`, `Halo fx` → `Halo 𝓯𝔁 when…` (no readout; rows `At caret` / `Bounded` / `New Claude` / `Dictate`, `Pre-process` → `Filter`), and `Prompt History` moved up to sit under `Paste last prompt`. The older names below are history.

- **Switch state lives in the icon column — a `checkmark` when on, a blank image of the column's
  exact width when off — never `NSMenuItem.state`.** A ticked row makes AppKit reserve the state
  column for the **whole** menu, shoving every other row sideways the moment one is switched on.
  Blank, not ⏸️ or ⏩: a picture in the column claims the row is *doing* something, and these two
  is the menu's only switch left, so the one fact to carry is on or off (*"autosend să aibă bifă în
  față, nu ⏩ când e activ"*, 2026-09-07). The same `checkmark`-or-blank pair draws the tick inside
  the `Engine` and `Mouse Gestures` submenus, where the chosen row wears it.
  → journal: *Autosend*
- **Autosend persists across launches** (since 2026-09-07; so does the caret-paste mode, whose
  preference moved to `AppDelegate.replaceWisprKey` when its row went). Ticked,
  the pre-send panel still opens for `AppDelegate.autosendHold` = 1 s — the receipt, without
  which a delivery cannot be told from a drop — **with no Send and no Cancel and no buttons' row**:
  two buttons up for one second are two buttons nobody can reach. State lives on the item and is
  pushed through `onToggleAutosend`, so tick and behaviour cannot disagree.
  → journal: *Autosend*
- **The two mouse wirings are a submenu, not a tick** (2026-09-14, Victor: *"cu submeniu din care
  aleg cele 2 variante (ca la Engine)"*). The row reads `Mouse Gestures: Logi` or `: Wheel` and
  opens `Logi — side buttons from Options+` / `Wheel — the wheel carries the dictation`; it was the
  checkbox `Use Logi Gestures`, which could say that Logi was off but had no word for what was on
  instead. `applyLogiGesturesRow` rebuilds both rows, `gesturesPicked` ignores a click on the row
  already ticked, and `setLogiGestures` is still the one writer of the preference and of
  `restyleGestures`.
  → journal: *Use Logi Gestures — the tick that chooses between the two sets*
- **It defaults to Logi, and the default has to be written out:**
  `object(forKey:) as? Bool ?? true`. `UserDefaults.bool(forKey:)` answers `false` for a key never
  written, which would have shipped the wheel gestures to the Mac already configured for the new
  ones.
  → journal: *Use Logi Gestures — the tick that chooses between the two sets*

## The Halo row (2026-09-20, three destinations since 2026-09-21)

- **`Disable on Battery` is the first row under `𝓯𝔁`, ticked by default** (2026-10-20, Victor: *"On
  the battery I should not see any animation on my desktop. It eats the battery."*). `BatteryFx`:
  `UserDefaults` `fxOffOnBattery`, the power source read at launch and on IOKit's
  `IOPSNotificationCreateRunLoopSource` (never per sync). While held, `syncBorrowedGestures` keeps the
  ring, rewind, coast, pin, dial and dock down — the chip, the orange outline and delivery are
  untouched; an F7/F9 preview still plays. Plug in mid-sentence and the ring comes up on the spot.
  `GET /test/state.fxOnBattery {on, onBattery, held}`.

- **`Halo fx`, the shape `Engine` and `Mouse Gestures` have** — a readout with the
  list under the arrow, the tick drawn as an icon on the chosen row. The first row is today's
  film and the default; under a separator, the nine effects ported from the `voice-halo` page at
  tag `swift-port-01`, in the order Victor ranked them. `applyHaloRow` runs on every open and reads
  the preferences, so the tick is whatever is running — including a choice made with the wheel
  dial mid-dictation (`.claude/rules/mouse-gestures.md`).
- **There are three picks, one per destination** (`HaloDestination`: caret, bound, spawn), so the
  submenu has two shapes at once: the **full list at the top sets all three** and is ticked only
  while all three agree — with three different picks **nothing is ticked and the row drops its
  readout** (`Halo fx`, no colon), because naming one of three is the one claim that is false —
  and **a row per destination under it** (`At the caret: Tunnel`, `Bound terminal: Tendrils`,
  `New claude: Sparks`), each carrying the same list under its own arrow. `Fx engine` stays last.
  Victor: *"să nu apară niciunul selectat … dacă îl selectez precis, atunci toate trei sunt puse pe
  același … mi-ar plăcea să pot alege separat cele trei efecte"*.
- **`Transcribing: Dust` under the destination rows** (2026-11-13): what stands in the prompt's
  corner while the words are transcribed — `Dust` / `Reverse tunnel` / `Atom` (`CornerTunnel.Dress`,
  `cornerFxPicked` → `CornerTunnel.setDress`, rebuilt on the spot). → `replace-wispr-and-halo.md`
- **`onPickHalo` carries the destination** (`nil` = the top-level list = all three) →
  `CaretHalo.setStyle(_:for:)` / `setStyleEverywhere`, which write the preference and rebuild the
  ring on the spot if what changed is the dress being worn.
  → journal: *The ring says where the sentence is going (2026-09-21)*

## Rebind to…, Recover, Quit and readouts

- **`Rebind to…` puts up `RebindPanel`, a window with a search field** (2026-09-12) — the rows and the search over the session journals are in `.claude/rules/terminal-binding.md`. What stayed from the pop-up: dispatched out of the click, built when asked for, the app's own icon per row, a row that cannot be acted on greyed rather than hidden.
  → journal: *The list takes typing, and searches the session journals (2026-09-12)*
- **It was a dispatched pop-up before that, and never a submenu** (2026-09-10). AppKit reserves the
  disclosure-arrow gutter on every row as soon as one item has a submenu, and one arrow moved the
  whole gesture column (*"a fugit toată coloana de meniuri din cauza >"*). The row builds an
  `NSMenu` on click and `popUp`s it at the pointer; **dispatched**, not inline — the click is still
  closing the menu it came from, and a menu put up inside that closing lands underneath it and
  takes no clicks.
  → journal: *Rebind to: the destinations already spoken to, most recent first (2026-09-10)*
- **Plain titles in the pop-up, deliberately.** An attributed title stops the dimming, and the
  rows that cannot be clicked — already bound, a closed window, an IDE panel with no Terminal.app
  tab — are exactly the ones that must read as disabled. Titles come from one
  `TerminalBinding.liveTitles()` AppleScript (~30 ms for the machine, about one `title(forTTY:)`);
  a tty the history remembers and the map does not is greyed, not deleted.
  → journal: *Rebind to: the destinations already spoken to, most recent first (2026-09-10)*
- **⏳ lives only in the menu bar (`StatusItem.refreshGlyph`), never beside the cursor.** The
  model loads at launch (2026-09-06), so nobody waits on it; what remains is `⏳🤖` and
  `<model> — loading…` in the menu. `AppDelegate.setEngineLoading` is a one-liner into
  `StatusItem`; ⏳ is the only badge that claims the glyph.
  → journal: *The recogniser*
- **The DJI transmitter's battery rides after `Mic: 🎤 DJI`, as in Victor Mac' menu** (2026-10-07:
  *"display also the battery … of my DJI the same way macOS add-ons does it"*): `80 %`, `— no TX`,
  nothing when not live. **Asked of Addons (`GET 127.0.0.1:55123/test/dji/state`), never read off the
  receiver** — its vendor USB interface is exclusive and Addons holds it for its low-battery banner.
  `DjiBattery.refresh` at `menuWillOpen`; the row shows the last reading, then repaints in the open menu.
- **`Local`, `Local LoRA`, `Local LoRA Large` since 2026-10-14** (Victor: *"it says something like V3
  Large Victor, which is not nice to read. Instead, just [write] there, Local LoRA … the same … in the
  engine selection"*). Same single source (`WhisperModels.name(_:)`): turbo goes unsaid, a word that
  is not Whisper's own (`victor`) makes it `LoRA`, no `turbo` makes it `Large`. The envelope reads
  `💻 Local Whisper LoRA` (no second *Local*). **Supersedes the names in the bullet below** (and in
  the Engine-list bullet above); the mechanism there still holds.
- **One name per model, everywhere, since 2026-10-07: `v3-turbo`, `v3-victor`, `v3-turbo-victor`**
  (Victor: *"I want to unify them all … V3 Turbo Victor. No LoRA, it just takes space … small caps
  with kebab case … in the menu, in the submenu, when it starts … in the prompt preview panel
  everywhere the same name"*). `WhisperModels.Option.title` / `displayName` / `name(_:)` derive it
  from the card's `name` (else the folder or repo id); the cards' `label` / `short` are no longer
  read. The Engine list, `Engine: v3-turbo-victor💻 1.5 GB`, the launch tab, the engine tooltip and
  the panel's `Local Whisper (v3-turbo-victor)` all go through it. **This supersedes every model
  name in the bullet below.**
- **The local model's name reads `mlx-community/whisper-large-v3-turbo — 2.6 GB RAM`, in full,
  read when the menu opens — in the *submenu*.** It was a disabled row of its own at the bottom of
  the menu until 2026-09-14, then the Engine row's own title; since the same day the top-level row
  says only `Engine: Local (2.6 GB)` (`engineShortTitle`; **since 2026-10-05 `Engine: Turbo💻 1.5 GB`,
  `Turbo LoRA Victor💻`, `Large LoRA Victor💻`** (*"V3t-victor -> rename to "Turbo LoRA Victor💻". si
  celelalte similar"*; 2026-10-04 it was `V3t` / `V3t-victor` / `V3-victor`), no brackets round the GB;
  a LoRA's short name is the `short` of its `~/.walkie-talkie/models/<folder>/model-card.json`; the list reads *Large V3
  Victor · Large V3-turbo · Large V3-turbo Victor LoRA*, full-size before turbo, original before LoRA,
  names from each `model-card.json`'s `label`/`short`) and the full id stays one hover away, in
  the list under the arrow. A model id on the top-level row stretched the whole menu to the width
  of a string nobody reads with the menu open over their work; the size stays on both because it is
  the half that changes. The org
  prefix stays — *"trece numele modelului: mlx…"* is how Victor says it, and a name he has to
  reassemble to repeat is not the name. **It is never `Local Whisper`**: that category was the
  fallback while the helper was down, i.e. most of the time the row is read;
  `LocalWhisperSource.configuredModel` answers the id that *would* load instead, and must be kept
  in step with `helpers/whisper_helper.py`'s `MODEL`. The number is `ri_phys_footprint` from
  `proc_pid_rusage` — Activity Monitor's "Memory", not `ps`'s RSS, because MLX puts weights in
  unified memory and the two disagree. It doubles as liveness: a dead helper has no footprint and
  the row goes back to its bare name.
  → journal: *The menu says what the model costs*
- **The build stamp is a `Version: <build>` row one above Quit (2026-09-13)** — formerly the
  clickable About row `Victor's Walkie Talkie (<build>)`, before that `Quit — built Aug 28,
  17:48`. Same plain readout in Victor Mac and Victor Effects. The stamp **is the executable's
  own mtime**, never a sed'ed constant.
  → journal: *The menu bar item*, *Version row and ⌘Q (2026-09-13)*
- **It is clickable again since 2026-09-22 and opens `AboutWindow`** — a native
  `.nonactivatingPanel`, not the HTML page in a browser it was for a day (*"să fie nu webpage ci
  pagina swift de about"*). It stopped being the only dead row in the menu; the title stays the
  plain version readout, and what makes it worth clicking is what the panel holds — the mouse
  drawn with every button named, which is the legend the gesture rows gave up when their chords
  moved into AppKit's shortcut column. Still reachable from the Dock tile's main menu too.
- **The panel is adjusted to the live gesture vocabulary** (*"ajustat după alegerea actuală de
  gestures"*): it names `Logi` or `Wheel` in its headings, shows **only** that set's column, and
  derives each button's action list from the table `StatusItem` publishes rather than from a
  hand-written one — so a chord that moves, or a vocabulary switched, changes the panel with
  nobody editing it. A button idle in the live set says so by name.
  → journal: *The About page becomes a window (2026-09-22)*
- **Quit carries ⌘Q as a key equivalent (2026-09-13)**, matching the other two apps; it fires only
  while the menu is open (the app never becomes key), the real ⌘Q is in the main menu `main.swift`
  installs. Quit goes through the same `endSession(reason:)` as the ✕, so the outbox gets its
  `session_end`.
  → journal: *Autosend*, *Version row and ⌘Q (2026-09-13)*

## ❗ on the row above Quit, and the Permissions page (2026-11-22)

Victor: *"un semn de exclamare dacă n-ai toate permisiunile date … să-ți arate frumos, într-o
pagină, de ce permisiuni mai ai nevoie de dat și de ce ai nevoie de ele"*.

- **System Audio Recording Only is no longer a permission of this app** (2026-12-04): its one user, `AppMute` (muting the ChatGPT app's chime), went with the ChatGPT shortcut — no row on the page, no `NSAudioCaptureUsageDescription`, no `TCCAccessPreflight`. Where the bullets below name it, read *Camera and Open at Login*.
- **`Permissions.catalogue` is the one table** — the page, the README's table and the tests read the
  same seven entries. **Required** (they raise the ❗): Accessibility, Microphone, Screen Recording,
  Automation ▸ Terminal. **Optional** (shown grey, never an alarm): System Audio Recording Only (the
  Codex chime mute, `AppMute`), Camera (Capture: face), Open at Login.
- **The `Built …` row reads `❗ 2 permissions missing` while a required one is `missing` or
  `not-asked`**, the stamp moves to its tooltip, and the click opens `PermissionsPage` instead of the
  guide's foot. With everything granted the row is exactly what it was; the page is then the
  `Permissions` link in the Gesture Guide's footer (`walkie://permissions`) — no new menu row.
- **Nothing here may raise a system dialog.** Preflight forms only: `AXIsProcessTrusted`,
  `AVCaptureDevice.authorizationStatus`, `CGPreflightScreenCaptureAccess`,
  `AEDeterminePermissionToAutomateTarget(…, askUserIfNeeded: false)`, `TCCAccessPreflight`
  (`dlsym`, `unknown` if absent — System Audio has no public preflight), `SMAppService.status`.
  The asking stays in `requestGrantsAtLaunch` and at the first use.
- **Read at three moments only:** launch (one `permissions:` log line), menu open, and every 2 s
  **while the page is visible** (the timer dies with the window; the page reloads only when a state
  changed). The Automation answer needs Terminal running and can wait on the AppleEvent manager, so
  it is read off main and cached — `unknown` (Terminal not running, never yet answered) does not count.
- **`CGPreflightScreenCaptureAccess` is stale until the app restarts — and so is TCC's own
  preflight** (measured in the guest, 2026-11-22). A **child** is asked instead: this binary with
  `--preflight-screen-recording` (`main.swift`, before the LaunchServices relaunch), only while the
  in-process answer is *no*, cached 5 s (`Permissions.probeScreenRecording`).
- **The page is the house window** (`GestureGuide`): non-activating `NSPanel` + `WKWebView`, English,
  light and dark. Each row: state, one sentence of why, and — only when lacking — *Without it* and an
  `Open Settings` link (`x-apple.systempreferences:…`, opened by the navigation delegate).
- **Photograph it without revoking anything**: `POST /test/permissions {"fake": …, "png": …}` or
  `WT_SHOOT_PERMISSIONS` (`desk-testing.md`); a faked page says *simulated states* in its footer.
  `docs/readme/permissions-page.png` is that picture — **re-shoot it whenever a row changes** (last
  2026-12-04, six rows): the old one's fakes (`screen-recording: missing`, `automation-terminal:
  not-asked`, `camera: missing`, the rest `granted`) + `png`, then `{"fake": null}`.
- **A missing permission switches its feature off, says so, and the feature comes back with the
  grant** (same day; every row verified in the lab guest by flipping the real switch in System
  Settings — `docs/vm-lab.md`, *Flipping a privacy switch*):

  | | missing | granted while running |
  |---|---|---|
  | Accessibility | no tap; `waitForAccessibility` checks every 2 s (only while missing) and on macOS's `com.apple.accessibility.api` notice. **Revoked while running: the tap is taken out of the chain** (`HotkeyTap.disarm`) — the heal no longer rebuilds against a refusal every 30 s | tap created / rebuilt (`HotkeyTap.arm`), canary alive, `✅ Accessibility granted` — **no restart** (re-armed in < 2 s) |
  | Microphone | `startDictation` refuses (not for Wispr's own microphone, not while macOS has yet to ask) | **macOS demands a restart** (*"will not have access to your microphone until it is quit"* → Quit & Reopen, which ends the session cleanly); the status stays `denied` in-process until then |
  | Screen Recording | `ScreenCapture.grab` / `grabArea` / `ScreenFilm.start` return nil — no wallpaper-only picture reaches an agent | **no restart needed** although macOS offers one: after *Later* the child probe says granted and both `screencapture` and the in-process film show real windows |
  | Automation ▸ Terminal | `osascriptOutcome` reads `-1743` → `Permissions.automationRefused()`; bind answers 409 | the next bind works, row and page clear by themselves |
  | Camera (denied in the guest), System Audio (never asked) | prompts record without a face tag; nothing crashes | — |

- **The hint is one chip line**, `❗ <Permission> permission missing — the menu's ❗ row says why`
  (`Permissions.hint`, rate-limited per permission: 2 s for the dictation gesture, 60 s for pictures,
  5 min for Automation); at launch one line names everything refused, 2 s in. They replace
  `⚠️ grant Accessibility to Walkie Talkie` / `⚠️ grant Microphone …`.
- **❌ a required one that is missing, ⚠️ an optional one not granted, nothing for one whose feature
  is off** (2026-11-22, later the same day — Victor, asked whether Screen Recording and Automation
  stay "required": *"arată un ❌ pentru astea 2, un ⚠️ pentru celelalte"*). Read as: the four required
  ones stay required and wear ❌ (red; `not-asked` too); System Audio Recording Only, Camera and Open
  at Login wear ⚠️ (amber badge and border, *Without it* + `Open Settings` as before) — they were grey
  `– Not granted`. `Permissions.mark(_:idle:)` is the one decision (`granted｜missing｜warning｜idle｜unknown`).
  **The ❗ is gone everywhere: the row above Quit is `❌ N permissions missing`**, the chip hints and
  the page's banner say ❌ (the headings and older bullets here still say ❗ — same row).
  **The menu row moves only for required ones** — the Camera is refused on purpose on many Macs and
  Open at Login is a choice, so the ⚠️ lives on the page: per row, and quietly in the banner
  (`✓ Every required permission is granted. ⚠️ 2 optional ones are off.`, only when nothing required
  is missing). **Idle = its feature is switched off in the app** (`Permissions.idleNow`: Camera while
  Capture: face is unticked): `– Not needed: Capture: face is off`, no mark, no button, not counted.
  A new optional permission with a switch goes into `idleNow` + `idleNote`. The page repaints when the
  idle set changes too. `docs/readme/permissions-menu-row.png` still shows the ❗ (a menu cannot be
  photographed without opening it on a screen — re-shoot in the guest).
- **Guards read `Permissions.real`, never a fake** — a test route must not be able to switch his
  dictation off.
- **The first click on `Open Settings` only brings the page forward** when another app is in front
  (a non-activating panel); the second opens the pane. All six panes open from their links (guest).
- **Nothing about a third-party dictation app on this page or in the README's table** — no permission
  exists solely for it.

## Prompt Log (`MessageLog`)

- **Generated on the click, never maintained.** A mirror kept in step with every send is a second
  writer on the send path; on demand, "the last 48 hours" (`MessageLog.window`) means back from
  *now*.
  → journal: *Prompt Log: the outbox read back as a page*
- **It lands in Caches — `~/Library/Caches/ro.victorrentea.wispr-relay/message-log.html` —
  beside the `shots` folder, not inside it.** `ScreenCapture.prune` walks that directory and counts
  what it finds, and a page is not a shot. The outbox itself stays in `~/.walkie-talkie`.
  → journal: *Prompt Log: the outbox read back as a page*
- **Local time grouped by day, newest first all the way down.** `ts` is UTC; three hours off in
  summer makes yesterday evening look like today. The page is opened for the sentence just said.
  → journal: *Prompt Log: the outbox read back as a page*
- **Pictures are `stat`ed at generation time**; a missing one is a dashed row saying the frame is
  gone. Shots live in Caches so the system may take them, and a broken-image box says nothing.
  → journal: *Prompt Log: the outbox read back as a page*
- **No CDN, both palettes, one inline script.** Opened off `file://`, where a remote stylesheet
  may not answer. Tokens on `:root` with a `prefers-color-scheme: dark` override. The script is
  the one bend in "no script": a dozen lines, delegated from `document`, and with JS off the page
  still shows every message minus a button.
  → journal: *Prompt Log: the outbox read back as a page*
- **The prompt is read as he made it** (2026-11-25, Victor: *"pune inline în prompturile astea pozele + dacă mut să
  văd roșu-verde chenar … human-readable view … filmele să apară … cropul să apară selecția și de unde … zi și cărei
  sesiune trimiteai"*). The card renders `line` (else `text`): each `[📸n]` is its picture **where it was said**, a
  row of its own (`[📸0 auto]` a 150 px thumbnail); an area `[📸n✂️…]` is its cut-out beside the whole screen greyed
  outside the box, **red, and green for `moved to` with a white arrow** — `AreaContext`'s colours, drawn as SVG over the
  800 px copy in the original's pixels (`MessageLog.areaSVG`); `[selected|copied|typed: …]` a quote; the footer rows
  (`MessageLog.split` / `isMeta`) become `<video>` players for `🎦n` (poster, contact-sheet link) and small chips.
  **The head names the session**: `→ <tab title>` from `delivery.title`, which `Outbox.stampTitle` writes at the
  send (one `liveTitles` on the outbox queue, terminal deliveries only, never in tests); an older row shows the tab's
  title *now*, marked `title now`; a spawn reads `✨ new session in <folder>`. The page is built off main (titles cost
  ~0.5 s). Tests: `MessageLogRenderTests` (`PROMPT_LOG_HTML=<file>` renders the real outbox to look at).
- **Copy copies the exact `line` from the outbox, with `$WALKIE_SHOTS` spelled out** (2026-11-25, *"copiezi
  promptul real … cu căi de fișiere"* — `MessageLog.copyText`); otherwise byte for byte what the clipboard got at delivery (Q17). `commit`
  writes `line` (the `terminalLine` the delivery used) into the JSON; older lines have none and
  `MessageLog.payload` re-assembles them — close, not identical. The payload rides in a **hidden
  `<pre>`**, not a `data-` attribute (a dictation is arbitrary text). `document.execCommand` is the
  fallback and not vestigial: the Clipboard API needs a secure context and `file://` is not one
  everywhere. The glyph is an SVG, not 📋, so it takes the button's ink at 12 px in both palettes.
  → journal: *Prompt Log: the outbox read back as a page*
- **A bad line is skipped, never thrown.** The file is appended to by a live process while the page
  reads it; one truncated tail line is not a reason to refuse the other five hundred. Lines with
  neither words nor pictures (`session_start` / `session_end`) are dropped; a missing outbox gives
  an empty page with a sentence saying so.
  → journal: *Prompt Log: the outbox read back as a page*
- **The row carries no callback into `AppDelegate`.** It needs nothing but the file on disk.
  → journal: *Prompt Log: the outbox read back as a page*

## No mirror on the other screens (2026-10-26)

- **`MenuBarMirror` is gone.** From 2026-08 it drew a dimmed copy of the status glyph at the centre
  of every inactive display's menu bar, believing an `NSStatusItem` shows only on the focused
  display. It shows in every menu bar, so Victor saw the robot twice on every screen he was not
  typing on (*"iconița … cu galben în jur, de două ori, fix pe centru menu barului … doar pe
  ecranurile care nu sunt selectate"*). Do not bring it back; the real item is already everywhere.
  → journal: *The 🤖 on the other screens* (superseded)

## Do not

- Do not put gesture legend rows or chords back in the menu — they live in `GestureGuide` (2026-11-12).

- Do not hide a row the app cannot act on right now — grey it.
- Do not put `Rebind to…` back as a submenu, and do not put its panel up inline from the click.
- Do not turn the `Engine` submenu back into a pop-up, and do not let it tick a row the app has
  not switched to.
- Do not put `Replace WisprFlow` back as a row without asking — it was removed deliberately.
- Do not take **Wispr Flow** out of the `Engine` submenu again without asking — it went on the
  morning of 2026-09-22 and came back that evening once the firewall made its words as sure as
  the other engines'. Removing the row would not remove the firewall.
- Do not set `NSMenuItem.state` on any row, and do not read a label back off an item that has an
  `attributedTitle`.
- Do not give `Quit` a ⌘Q key equivalent in the status menu.
- Do not fetch anything over the network from the Prompt Log page, and do not write it into
  `shots`.

## Renames of 2026-09-22 (evening)

Victor, from the projector: `Recover Dictation` (icon `arrow.up.trash`, *"un coș de gunoi cu capacul
ridicat"*), `Dictate to New Claude`, `Mic`, `Record Screen` / `Stop Recording Screen`, and in
`Halo fx`: `Engine: projectM｜Web` (rows `projectM (native)` / `Web (butterchurn)`) and
`Pre-process: …` with its parentheses cut to two words each. In `Engine` the Wispr row is
`Wispr Flow ☁️` — a cloud after it like ElevenLabs', nothing else. The `Halo fx` rows are what
`HaloDestination.title` and `HaloStyle.title` say; the picks he confirmed that evening are
Tendrils at the caret, Tunnel bound, Sparks into a new claude, **Mosaic for Wispr's microphone —
whoever routes the words** (`AppDelegate.wisprMicSentence`; behind the firewall `foreignMic`
alone read a 🔽 → sentence as bound).

- **No microphone disc beside it** — added 2026-10-07 (*"display the microphone currently connected
  in a orange circle in the menu bar icon"*) and taken off the same evening (*"remove from the menu
  bar icon the emoji of the mic from the right of the walkie main icon"*). The walkie alone.
- **The menu bar icon is always the same device, a monochrome template since 2026-11-05**
  (`Glyphs.walkie`, drawn; the orange-yellow disc from 2026-09-28 stays the app's and the extension's
  icon) — `StatusItem.boundIcon` at every state; the bare `walkie-idle` no longer means unbound
  there (the chip's `📍 Unbound` row and the Bind row do). `⏳` beside it still means the engine is
  loading.

## The squelch closes the microphone too (2026-12-04, `StartChime`)

- Victor: *"un sunet de radio squelch și când închid dictarea, cu sau fără … acel bip adițional, dacă e
  bound"*, then *"să fie cumva faded out, să se diferențeze de cel care deschide"*. `dictationStoppedListening`
  plays `stop-squelch.wav` / `stop-squelch-bound.wav` (bound as asked at the close): the start's files with
  the burst faded linearly to silence, 150 / 130 ms (`tools/build-stop-squelch.py`). Stop and cancel alike;
  only for a sentence whose opening played (`chimedOpen` — a rejected wake candidate is silent). Same
  `Start/Stop Sounds` tick, same note to the phone.
- **The close is a sparkle since the same evening** (Victor, on myinstants' *sparkle_hitsound*: *"în locul
  radio squelch-ului … la orice dictare, când o închid"*): `stop-sparkle.wav` for every close — caret, bound,
  new session, ⚡, plain; no bound variant. 0.85 s of his 1.68 s mp3, mono, −12 dB (peak −18 dBFS), 150 ms
  lead silence. The phone still gets the plain squelch for a close (Victor Net maps any file but
  `chat-voice-on.wav` to `plain`).
- **A cancel tears paper** (same evening, *"să-l pui pe Cancel … la volum un pic mai mic"*): `cancel-tear.wav`
  (0.49 s, −17 dB, peak −21 dBFS) instead of the sparkle. `cancelDictationInFlight` sets `closingOnCancel`
  with the mic open (the close reads it, however late the recogniser reports the stop); with the words
  already in flight it tears at once, cutting the sparkle. A `quiet` cancel (stuck state, rejected wake
  candidate) tears nothing.
- **One radio for every sentence since 2026-12-05** (Victor: *"tonul de final pentru absolut toate
  dictările să fie cele două sunete de sfârșit, dar inversate, iar tonul de început … cel cu terminal bound"*):
  every opening is `chat-voice-on.wav` (squelch, then roger beep rising ~1250 → 1700 Hz), every close
  `chat-voice-off.wav` (the same tones falling 1700 → 1250 Hz, then the squelch), a cancel still
  `cancel-tear.wav`. `StartChime.file` ignores `bound`; `start-squelch.wav` and the sparkle stay in `assets/`,
  unplayed. Victor Net forwards the three as `/chime?k=open|close|cancel`, and the phone plays the same three
  — for these and for its own Wispr Flow bubble (`victor-phone-addons` `MediaPause`).
- **A cancel is an error beep since 2026-12-06** (Victor, on myinstants' *error-100*: *"sunetul de cancel
  să fie asta, trimuind liniștea din laterale"*): `cancel-error.wav`, 0.33 s of sound from his 1.95 s mp3,
  mono, −10 dB (RMS −40 dB like the tear, peak −31 dBFS), 150 ms lead silence; `cancel-tear.wav` stays in
  `assets/`, unplayed. Victor Net maps both names to `cancel`; the phone plays `cancel_error`.
- **The cancel is one buzz since 2026-12-08** (Victor: *"lasă un singur buzz dacă dau cancel"*): the error
  beep's first 80 ms buzz and the 20 ms gap after it are cut (samples 7056–11466); the 200 ms buzz stays,
  0.39 s in all. The phone's `cancel_error.wav` (victor-phone-addons) is still the two-buzz cut.
- **The bound terminal opens on the beeps alone** (same day, Victor: *"să nu mai facă hârâitul de început …
  metafora e că deja sunt conectat și atunci direct vorbesc cu el"*): `roger-beep.wav` = `chat-voice-on.wav`
  from 0.35 s (tones only), 150 ms lead silence. Every other opening keeps the squelch; closes unchanged.
  Phone kind `beep`.
- **Every close is the two beeps alone, falling, since 2026-12-07** (Victor: *"fără radio scroll și doar două
  bipuri inversate decât cele de la început"*): `roger-beep-off.wav` = `chat-voice-off.wav` cut at 0.31 s
  (150 ms lead silence, 1700 → 1250 Hz, its own silence at the cut — no fade), the mirror of `roger-beep.wav`.
  `chat-voice-off.wav` stays bundled for `VoiceDialog`. Victor Net maps it to `close`; the phone's
  `squelch_close.wav` is the same file since that day.
- **The close = the opening's two tones, swapped, same day** (Victor: *"durata tonurilor trebuie să fie aceeași
  și la început și la final… eventual un pic de spațiu în fața tonurilor… să activezi boxa Bluetooth"*):
  `roger-beep-off.wav` is `roger-beep.wav` cut at its quiet point between the tones (0.2274 s, sample 0) and the
  halves swapped — 1700 Hz (81 ms at half amplitude) then 1250 Hz (61 ms), each with its own fades, identical to the
  opening's. **400 ms of lead silence** (the opening has 150 ms, but its squelch covers a waking Bluetooth speaker;
  the old 150 ms cut sometimes lost the first tone), 30 ms tail. Earlier that day: a +14 dB try and a longer
  synthesized pair, both reverted — the tones must match the opening's, only the lead may differ.
