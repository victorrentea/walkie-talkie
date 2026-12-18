---
paths:
  - "Sources/WalkieTalkie/RelayWindow.swift"
  - "Sources/WalkieTalkie/OverlayStates.swift"
  - "Sources/WalkieTalkie/Glyphs.swift"
  - "Sources/WalkieTalkie/StopWave.swift"
  - "docs/build-overlay-states.py"
  - "docs/shoot-overlay-states.sh"
  - "docs/states/**"
---

# The overlay chip: rows, glyphs, states, placement

Rules for the chip that rides the pointer (and the panel it grows into): what each row says, how
it is drawn, which loops may relayout, and how the states catalogue is kept honest.
Full history and reasoning: docs/journal.md — see the sections named after each rule below.

## The states page is part of every change

- **No change to the overlay is finished until `docs/overlay-states.html` is rebuilt.**
  `./docs/shoot-overlay-states.sh` shoots every `Shot` in `OverlayStates.swift` and regenerates the HTML. That covers a new
  row, a reworded string, a changed glyph, a different colour, a state that starts or stops
  existing. A new state means a new `Shot` in `OverlayStates.swift`; a state that goes away means
  deleting one. **Never edit `docs/overlay-states.html` by hand** — it is overwritten on the next
  run. The catalogue, order, sections and prose live in `OverlayStates.swift`; the pictures are the
  real views drawing themselves through `RelayWindow.snapshot`; `build-overlay-states.py` only
  lays them out. The script stands the installed app down (`SingleInstance`) and puts it back.
  → journal: *The overlay's states are photographed, and the page is part of the change*
- **The corner hint bar is on the page too** (2026-11-22): a `Shot` with `bar: <GestureHintBar.Stage>` and
  `shape: "bar"` is the bar drawing itself (`GestureHintBar.writeStill`, 2× its Retina size, solid as across the
  seam), not the chip — group *The corner hint bar*, each stage with the Logitech mouse attached and without
  (`mouse-gestures.md`, *The corner hint bar*). `apply` is empty for those.
- **The shoot shows nothing on his screens** (2026-10-08, Victor: *"mereu mă frânez din a dicta, stau și mă uit la ele … îmi apare și în jurul mouse-ului"*). Under `RELAY_SHOOT`, `Offstage` (installed from `main.swift`) swizzles every `NSWindow` frame setter and order-front to shift the window 12 000 pt left of where it was asked — the chip, the panel's corner, the hint bar, the halo, every flight — and `StatusItem` hides its menu-bar item. Snapshots are `cacheDisplay`, which needs a window, not a visible one. Measured with a `CGWindowList` watcher over a whole shoot: 0 windows on a display (the menu-bar item, 5 × 37, before it was hidden). It also stopped his typing leaking into the `prompt-editing` field (`gol'l` in the old picture).
- **Three hint-bar changes of 2026-11-22, evening** (`mouse-gestures.md` has the rules): a ⚡ question's bar
  shows neither ✨ nor the `>_` terminal; a plain dictation's bar is `⏹️ + ⏎` on both centres and 🗑️ on
  🔼 ←, nothing else, no keys row; the crop's mouse carries `🔽↑ 🔴` on its body while the box is dragged
  and the *Prompt after a crop* column is gone. Shots `bar-question-mouse`, `bar-plain-mouse` /
  `-no-mouse`, `bar-crop-mouse`, `bar-fingers-rest-no-mouse` and the three README sheets redrawn.
- **A row whose string carries a picture is measured off the label, never off the font** (2026-09-19). `measure(_:font:)` knows one font and cannot answer for a run that is an image, so `rowWidth` is gone and both the engine row and the ⌘-pick row call `sizeToFit`. Measured on the real chip the day the microphone glyph shipped: the row asked for **158** and needed **161.5** drawn — and a label 3.5pt short does not lose 3.5 points off the end, it drops the whole tail, so `Listening(🎙️/E)...` reached Victor as `Listening(🎙️/`. The transcribing row measures the same way — through `statusLines` → `hintRows` → `sizeToFit` — which is why the engine logo could move onto it without a second width bug. → journal: *The chip says which microphone, and the menu picks it (2026-09-19)*
- **`RELAY_SHOOT` photographs states, not transitions.** The `HQ` pop and every
  other animation are skipped under it — a transition is by definition not a state, so none of
  them needs a `Shot`. → journal: *A tag pops out when it fills (2026-09-08; it said `HQ` from 2026-09-09)*
- **`snapshot` always renders at 2×** (2026-09-09). `bitmapImageRepForCachingDisplay` answers at
  the backing scale of the display the window is on, so the catalogue came out 1× with the
  external monitors awake and 2× on the built-in panel — and every file in `docs/states/` turned up
  in the diff with nothing to explain it. `snapshot` builds the rep itself at a fixed 2×; the page
  lays each picture out at its size in **points** (`build-overlay-states.py` writes
  `width=`/`height=` from the manifest). → journal: *Size: minimal, per state*
- **Every rendered string is English**, even the dormant hint rows. Current strings:
  `Self.shotHint` + `recordText`, `engineText` (`Listening...`), `hqBadge` + `elapsedText`
  (language-neutral by luck — must stay so), `Self.pickHint` + `pickText`, `titleText`,
  `flash(_:)`/`flashTitle(_:)` call sites in `AppDelegate.swift`, and `StatusItem.swift`.
  → journal: *UI language: English only*
- **Freeze frames exist for the catalogue only.** `pinListenWarmth(_:)`, `pinTranscribeWarmth`,
  `pinListenElapsed`, `pinTranscribeOverdue`, `pinSelectionSettled`: the shutter fires immediately after `apply`, so
  without a chosen frame every dictating state on the page would be a photograph of its own first
  200 ms. `reset` pins the full bar; `listening-cold` and `listening-warming` pin their own;
  `transcribing` pins 0.45 (with no audio behind it `transcribeWarmth` answers a **full** bar, so
  the one picture of the wait would show nothing waiting).
  → journal: *Two implementation traps, both paid for*; *The wait fills too (2026-09-08)*

## Title states

Titles are `<emoji> <label>: <state>`, label = `folder@branch` (`SessionLabel`, re-read every 10 s,
yields to `--label`).

| state | label |
|---|---|
| idle **and unbound** | **nothing at all — no window on screen.** See *The pointer is clean when nothing is bound*. No exception since 2026-11-22 (the `📨 N waiting — bind to send` row of 2026-09-26 is gone with the hold) |
| idle, bound | the destination app's icon + `petclinic@main` — no state word: "standing by" is what he can already infer from nothing happening |
| dictating | `🤖 ai@master`, unchanged, **plus the recording row below it** |
| bound to a terminal | the destination app's icon + `petclinic@main`; the 🤖 is *replaced*. See *What the chip says when bound* |
| bound to an app with no readable directory (a blind-paste target) | the icon + the app's own name — the one case where the icon has no subject beside it |
| dictating | `🎤 Prompting → ⬮...` — the device emoji, then the recogniser's logo (see *The microphone breathes in front of the word*, below); **which microphone is hearing him** (2026-09-22 evening; `Listening(<glyph>/<letter>)...` from 2026-09-19, the letter alone from 2026-09-18). 🎙️ Elgato Wave XLR · 💻 the built-in · 🎤 the DJI receiver · 🎧 Bose. A device that is none of the four leaves the mark empty and the row is the plain `Listening...` — *listening to* with nothing after it is worse than not saying it. **Pushed in as a string by `AppDelegate`** — the chip may not ask which device it means (`RelayWindow.setMicMark`), and it is re-read at every `dictationBegan`, because cables move between sentences. **The glyph is drawn as a picture** (`Glyphs.emoji` → `inline`, cached in `wordGlyphs`), never as a character in the string, and it is **always lit** while the letters ramp: a picture has no unlit state that reads as *not yet*, and dimming it by alpha is the halo problem the opaque grey exists to avoid |
| transcribing | `Transcribing via <logo>...` for a cloud engine, **the plain `Transcribing...` when the local model reads it** (2026-11-22; `via 💻` until then) — **which recogniser is actually reading it** (2026-09-22 evening). The logo is drawn in **exactly the row's ink** (`Glyphs.Engine` → `Glyphs.engine`, cached per colour in `wordGlyphs`): ElevenLabs' pause-in-a-ring, Wispr Flow's five bars traced off its own icon. Then `✍️ Redacting...` while the Redactor rewrites a plain dictation. Pushed as a string by `AppDelegate` (`setEngineMark`), carried as a **private-use character** so the chip still cannot branch on which engine it is; `transcribeString` gained `applyEngineText`'s *non-ASCII is a picture* branch the day the mark landed on this row, because until then every character in it was ASCII |
| the dictation was cancelled | `🗑️ Cancelled` in the row `Listening…` was in — 1.5 s, swapped in and out **in one frame**; the oblique wipe that used to carry it both ways was removed on 2026-09-18 (*The chip swaps in one frame*). The 🗑️ came back on 2026-09-02: it was dropped while a flash still drew the lone 🎙️ title row above it, where Apple's lid-flying-off bin read as a second glyph on a two-glyph line; that row no longer appears under a flash, so the bin is the row's only picture |
| dictating in Replace Wispr | **the drawn map pin alone** (2026-10-22, *"nu mai vreau să scrie efectiv caret, doar să apară acea iconiță"* — `identity` answers `""` for `caret` behind `pinGlyph`; `caret` behind it until then, `at caret` until 2026-10-04) — the same slot a spawn takes, and for the same reason |

- **Dictating has no title of its own.** The top line stays `🤖 folder@branch` through the whole
  dictation; what changes lives one row down. Liveness is the pulsing 🔴 — a frozen recording row is
  indistinguishable from a hung app. → journal: *Title states*
- **The pulse takes the microphone's place** (2026-09-07): 🎙️ → `🔴 Listening...` in place and
  `petclinic@main` slides down — to the second row until 2026-10-26, to the last since; `⏳ Transcribing...` is the same slot at the next
  moment. **Only the chip** — the held panel keeps its title first. → journal: *The recording rows*

## Rows: order, tally, geometry

- **No interrupt row since 2026-12-09 evening** — the interrupt is the menu's `Interrupt the running turn`
  tick alone; `interruptRow` and its shot are gone (`mouse-gestures.md`). The bullet below is history.
- ~~**`🛑 Interrupt` is a row of its own, under `🧠`**~~ (2026-11-22, Victor: *"să apară un tag nou în tooltip"*):
  `RelayWindow.interruptRow` / `setInterrupt`, built by `installEmojiRow` like kamikaze's (width in the
  emoji-rows measure, both halo branches), on the chip and on the prompt panel; 🔽 ← over a sentence
  bound for the terminal puts it up, again takes it down. `setInterruptible` only feeds the corner
  bar (`🛑 interrupt`, crossed out once on). `🧠` reads `Fable/med`, `Sonnet/high` or `Opus/high`. Shot
  `listening-interrupt`. Not ⚡ — that is the quick question's.
- **☠️ Kamikaze is the chip's very last row, under the destination** (2026-11-22, Victor: *"Kamikaze în
  tooltip vine mereu … ultimul"*) — on the prompt panel it keeps its place among the rows.
- **Row order, top to bottom: the dictation's state, the shots, the quoted highlight, Chrome, and
  the destination last** (2026-10-26, Victor: *"mută simbolul de caret care apare în tooltip mereu să
  vină ultimul, sub toate celelalte … cum are label"*): the row with the map pin or the terminal's
  icon and its `folder@branch` (`titleRow`) is the foot of the chip —
  it holds still for the whole sentence; the rows that change stay together at the top. From
  2026-09-07 to 2026-10-26 it was the second row, Chrome the last. *"citatul să apară mereu deasupra
  Chrome-ului"* still holds: a highlight belongs to this message; the ⌘⇧ row outlives it.
  → journal: *The order of the rows, and Chrome is last (2026-09-09)*; *The destination row is the chip's foot, on black bands (2026-10-26)*
- **Black bands under the glyph column and under the words of every row while a sentence is in
  flight** (2026-10-26, Victor: *"când merge dictarea bound la terminal care nu are focus … pune sub
  textul din tooltip și sub emoji-urile niște benzi translucente negre, opacitate 30%"*).
  `RelayWindow.placeBands` / `RowBand`: black 30 %, 4 pt corners, 3 pt of air round the ink, the row's
  height less 2, two per row (the icon column and the words are two things), behind the pulses and
  washes. Only on the anchored chip while `gathering`, with no prompt panel and no flash. Every
  dictating state on the page shows them.
- **The tally is one row of badges under the dictation's row** (2026-12-16, Victor: *"sub prompting să
  se strângă într-un singur rând … ca niște badge-uri în tooltip unul lângă altul … să se îngălbenească
  când se ia ceva nou. Lucrurile copiate în clipboard, separat … numărul de videouri înregistrate,
  separat"*; then *"și grupează"*). `RelayWindow.tallyRow` / `TallyBadge` / `layoutBadge`, in this
  order: 📸 pictures, `“` highlights, the Copy icon (copied text), ⌨️ typed lines, the red dot
  (recordings, the running one included, glowing while it runs) — each `×N` in its own grey bubble
  (`RowBand`'s look, so the row takes no bands of its own), each only when N > 0, each with its own
  `ChangePulse`. `AppDelegate.quoteCountsLocked` counts the envelope by kind → `setQuotes(_:pulse:)`.
  The film badge lost its seconds and frames (the `● REC` corner counts down). Flights land on their
  badge's glyph (`shotLanding`, `selectionLanding(kind)`). **Supersedes the column below and the
  `🔴 ×2(∑5s/…)` film row.** States `listening-everything`, `listening-change-pulse`, `listening-filming`.
- **A new session's destination row is `<logo> ✨ <folder>`** (2026-12-16, Victor: *"pune iconița de
  proiect, apoi steluță și numele proiectului. Dacă e new, altfel fără steluță, dacă e bounded"*) — the
  logo in the icon column, the ✨ after it (`✨ <logo> folder` from 2026-11-26). Bound: `<logo> name`,
  unchanged. No logo: `✨ folder` as before. Shot `spawn-folder-logo`.
- ~~**The tally is the icon column read downwards**~~, each count two characters wide:

  ```
  🔴 Listening... [HQ] (2m)
  📸 ×3
  “  ×2 + public Order placeOrder(Cart…  ← the last quote, always
  [chrome] ×3 ⤢
  [Terminal] petclinic@main              ← the destination, last since 2026-10-26
  ```

  **The quoted row is `“ ×N`, the count alone, since 2026-12-16** (Victor: *"nu vreau să-mi arăți …
  textul efectiv copiat în tooltip de acum înainte, ci doar câte citate s-au copiat"*) — highlights,
  copies (Copy icon) and typed lines alike; the receipt for *which one* is the flight of its pixels
  into the glyph (`screenshots-and-selection.md`, *The highlight flies into the `“`*). **Supersedes
  the bullet below.** ~~**The quoted row is the exception to `×N`**~~ (2026-09-14): it used to collapse to `×2` four
  seconds after the newest highlight, so the chip would not carry a line of somebody else's code
  beside the cursor for the rest of the sentence. Victor weighed that against what it took away —
  *"ultimul citat selectat, textul selectat trebuie întotdeauna arătat … în fața lui va apărea ori
  unu plus, ori doi plus"* — and the text stays: `×N + ` counts the **earlier** quotes in the
  tally's own notation, the quote itself is the last one caught. A count alone cannot answer the question he asks the row, which
  is whether the relay caught the right highlight.

  `×N`, **nothing at zero**; bound dictation says `×1` from the first frame (`publishShotCount`);
  Replace Wispr takes no automatic frame, so the row appears at the first shutter. It shows
  through the decode too — `RelayWindow.gathering` is `listening || transcribing` — but the
  **invitation** half of the Chrome row stays on `listening` alone (⌘⇧ goes back to the browser
  the instant the microphone closes). The Chrome row collapses to `×N` four seconds after the
  newest pick, clock restarted on every pick. `⤢` after the count means one of the queue was
  dragged (`publishPicks` asks `contains { $0.move != nil }`) — typed, in the row's own font, so it
  reads as punctuation. → journal: *The tally: what this dictation is carrying, read down the icon column (2026-09-09)*
- **The shots row shows only `📸 ×N`** (2026-09-09). The drawn mouse and `+ selection` are behind
  `showsGestureHints` and *replace* the count rather than sharing the line.
  → journal: *The chip teaches nothing; the menu does*
- **The count says `×1` from the instant the row opens**, before `screencapture` has returned
  (`AppDelegate.contextShotPending`). It said `×0` for the best part of a second — a clipboard probe
  that sleeps up to 400 ms plus a subprocess — in the one moment he looks at the row. Zero only if
  the capture genuinely fails. **`captureContext` runs before `overlay.setListening(true)`** in
  `dictation.onChange`: it books the shot synchronously, and `setListening(true)` zeroes the
  count, so the other order publishes a `×1` into a row about to reset it.
  → journal: *The recording rows*
- **All glyphs share `glyphBox`, a fixed 17 pt square, each glyph fitted and centred in it** —
  images scaled proportionally, emoji at 15 pt. Measuring per glyph aligned the boxes and nothing
  else (*"iconurile nu sunt left-aliniate si au dimensiuni diferite"*): an emoji's ink sits a
  bearing in from the left, an app icon fills its box, the pin is 0.7 as wide as tall. Centring is
  what makes them *look* left-aligned. → journal: *The recording rows*
- **Both halves of a row are centred on the row's midline** (`centre(_:…)`). A 15 pt box at y=1
  clipped the 🔴 to an arc (*"bila rosie pulsanda e taiata jos"*), and a label filling the row
  drew its text high. Each half gets exactly its own font's height around the middle.
  → journal: *The recording rows*
- **Row heights: title 21, every other row 22, `rowGap` 2, `pad` 12 all round.** Idle chip is 40
  tall (bound the same, the folder is in the title row); dictating is 40 + 3 × 23, plus 21 more with
  a selection. The selection row's `“` mark sits in the **icon column** (2026-09-02, not a 28 pt
  row with a 26 pt mark 6 below the baseline) — *"rândurile trebuie să aibă distanță egală între
  ele în tooltip"*. → journal: *Size: minimal, per state*
- **`layoutContent()` hugs the current state, not the widest.** No room reserved for the longest
  title, the hidden legend, or a ✕ the chip does not have. Resizing on a state change is expected,
  and so is the hair of width the recording row gains at `×10`. → journal: *Size: minimal, per state*

- **`💻 Local now  ⌘⌃X`** (2026-09-28) — the key that has this Mac transcribe the take, up while
  `AppDelegate.localNowAvailability()` says there is one **and from one second into the
  transcription** (Victor, later that day: *"only displayed after 1 s after starting the
  transcribing, if any other engine is used"* — never while the microphone is open, never for a
  sentence a fast engine answers within the second; the key itself works from the first sample,
  `localNowRowDelay`), gone when the words land; `💻 Local now (loading)  ⌘⌃X` while the local
  weights are down (the key still works). Built like `📋 Re-paste ⌘V` (`installEmojiRow`,
  `layoutGlyphRow`, both halo branches), placed after `☠️ Kamikaze`; the paste row sits under the destination row since 2026-12-18. A
  0.25 s tick runs while a take is available, to keep the second and `(loading)` honest. States
  page: `transcribing-local-now`, `transcribing-local-now-loading`. → `mouse-gestures.md`, *⌘⌃X*
  **With *Backup Local Pre-Transcribe* ON the row is the countdown `💻 local in 3s / ⌘⌃X ...`**
  (2026-10-07 — Victor's wording, replacing 10-06's `⌘⌃X - 💻 fallback, auto in 3s...`: the `💻` back
  in the glyph column, the words after it; a plain `stringValue`, not an attributed one, and the states page shows it lit on the halo label; `AutoLocal.rowText` / `AutoLocal.row`, `setLocalNow(_:loading:countdown:)`): from
  one second into the wait to the budget, whole seconds rounded up, `local now / ⌘⌃X ...` at zero while the decode
  ahead finishes; at zero the local words go in (`dictation-source.md`). **No engine's name on it**
  (*"don't leak the name of any tool, only the icon"* — the logo on `Transcribing via` says which).
  No row when the local model gave nothing. It goes when the engine's words land or the local ones
  go in. A whole-second change is a relayout (once a second, this row only). Checkbox OFF, or a
  sentence never armed → `Local now` from one second into the wait. Gone: 09-29's `Use local  ⌘⌃X —
  <engine> over budget`. A sentence on Engine = Wispr with Wispr down flashes `💻 Local — Wispr Flow
  is starting`; with Wispr still on the last take, `💻 Local — the last take is still being
  transcribed`. States page: `transcribing-fallback-countdown`, `transcribing-fallback-now`,
  `listening-wispr-starting`.

- **A tally row whose value changed flashes amber behind its words** (2026-10-22, Victor: *"când se
  modifică vreo valoare, de exemplu o poză nouă sau un clipboard copiat sau o selecție … pune un fundal
  flashing … ceva ce să se vadă că se modifică ceva acolo"*). `ChangePulse` (drawn like `OverrunWash`:
  systemYellow 35 % to orange, α 0.6, radius 4) behind the icon and the words of `📸 ×N`
  (`setShotCount` going up) and the quote row (`setSelection` with new text or a higher count — a copy
  is `📋 …` there): **one short blink** —
  lit in 90 ms, faded by 0.45 s (`changePulseDuration`; 2026-10-23, *"o singură clipire scurtă, nu
  două"* — it was 2.5 blinks over 1.5 s). **Not the count booked for the automatic first frame** — a
  count rising inside `changePulseQuiet` (1 s) of the microphone opening is not news; **the frame
  landing on disk is** (same evening, *"să înțeleg că s-a făcut o poză"*): `captureContext` calls
  `RelayWindow.flashShots()` after `context screen captured`, still no flight for picture zero. A 30 Hz timer
  on `.common` moves only the washes' frames and alpha, never `layoutContent`; `layoutContent` re-places
  them (a row that moved takes its wash). Shot `listening-change-pulse` (`pinChangePulse`, cleared by
  `unpinChangePulse` in the catalogue's reset — a pin left up put the wash on every later picture).

- **`💻 Fell back to local` / `💻 Used local` — a 3 s flash once the local model's words have landed
  for another engine** (2026-10-16, Victor: *"the tooltip should display that thing for 2 or 3 seconds
  … If something else like Wispr was selected, fall back to local mode. I want to know that."*).
  `Fell back` for `via: local-fallback` (the engine failed) and `local-auto` (its budget ran out),
  `Used local` for `local-forced` (⌘⌃X). Fired from `AppDelegate.recordDelivery` — every route's
  landing (caret, bound terminal, spawn, ⚡) — hopped to main so it outlasts the same turn's
  `🎙️ sent`; not for `undelivered` (its own flash says where the prompt is). No engine's
  name. Shot `flash-local-fallback`.

- **`🌐 Foreign words fixed` — 3 s, once a sentence heard in another language has landed mended**
  (2026-11-04, `TranscriptGuard.notice`; `dictation-source.md`). Through `localNotice` for `via:
  local-guard`/`scribe-guard`, from `finishGuard` for a splice or a cut, which keep the engine's `via`. Shot
  `flash-foreign-words`.

## `Listening...` and `Transcribing...`

- **The live caption is not on the chip since 2026-09-26** — it is `LiveCaptionBand`, a click-through
  band across the top of **the Retina** (below the menu bar; since 2026-10-05, *"mereu pe retina,
  indiferent unde pornesc dictarea"* — the pointer's screen before, and still with the lid closed), white text with a black
  outline and shadow, like a film subtitle. Victor: *"îl scoți așadar din tooltip"*. **Never put it
  back on the chip.** → journal: *The live caption is a subtitle band (2026-09-26)*
- **Two lines that roll up, since 2026-09-28** (*"Not very happy with how they look, scrolling text
  to the left … when a full line is filled up, a second line should be written below … at the
  maximum of eighty percent of the screen width … when the second line gets full as well, it pushes
  up the first line"*). No horizontal scroll and **no eraser** any more. A line is at most
  `maxLineShare` 0.8 of the band; the word that would pass it starts line 2; when a third line is
  needed, **in this order** (*"când ar trebui să apară rândul 3, atunci rândul 1 iese în sus, și
  după ce rândul 2 devine 1, atunci începe să apară și rândul '3' pe poziția 2"*): line 1 starts
  leaving (glides up, fades crossing the top) the frame the overflow word arrives, line 2 glides to
  slot 0 (`lineGlide` τ 0.2, `landed` at 0.03 slot, ~0.7 s), and only then does the new line's entry
  front start — **a word not yet begun waits while its line, or one above it, is moving** (a word
  already half in finishes). Words said during the glide wait; none is dropped. **Each line is
  centred** (assumed, from the 07:50 rule), so a growing line still moves left by half its ink —
  the only horizontal motion. **Silence**: the top line rolls out after `readTime = max(readMin 3 s,
  readPerWord 0.3 s × its words)` without a new word (gentle corrections do not count); the clock
  restarts when a line has left, so the one that moved up gets its own read time; empty, the band
  stays open. **A new sentence starts a new line**: a commit whose last word ends in `.?!…` marks
  the next word (`breakBefore`); a commit without one does not. **Lines are sticky per word**
  (carried by the LCS alignment like the x); a correction's words take the line of the words they
  replace, an insertion the line of the word before — a batch correction merging two sentences
  leaves the second on line 2; a correction re-flows only inside its line (never re-wrapped).
  **Font 30.4 pt semibold** (38 bold before: *"slightly less bold and twenty percent smaller"*),
  outline and shadow kept; band = two line boxes (pitch 38) + 12 pt top and bottom = 97 pt.
- **Grey backdrop and the mouse dodge (2026-09-28)** (*"pune o margine de 10x … de fundal gri
  semitransparent în jurul textului subtitrării … câtă vreme mouse-ul este peste subtitrarea de
  sus, ea să fugă jos"*): a rounded rect (radius 8, white 0.15 at 45 %) 10 pt around the union of the
  lines' text boxes (*"10x"* read as 10 pt), following the ink frame by frame and easing jumps (a
  line added/gone), fading when the band empties. Pointer inside the backdrop at the top → the band
  **jumps** to the bottom of the same screen, in one frame (*"flip top/bottom should be without pan,
  sudden. no animation"*), backdrop `edgeGap` 2 pt from the bottom edge (the block grows upward
  there); back up once the pointer has been out of the top backdrop + 12 pt for 0.25 s. The pointer
  is `NSEvent.mouseLocation` each frame; `POST /test/live-caption {"pointer": {x, y}}` stands in for
  it (`null` gives it back; closing the band clears it).
- **Corrections keep their swap** (ghost fade-out, reflow inside the line, faded yellow fade-in;
  gentle = paler); **words enter letter by letter** (2026-09-27: an entry front with a 160 pt soft
  edge, `revealSpeed` 320 pt/s, catch-up within 0.8 s ≤ 0.7 `vMax`, one opacity per glyph through a
  `destinationIn` mask inside the word's one transparency layer — never a layer per glyph, a
  glyph's outline would bite its neighbour); a line makes room only as far as the ink has come in
  (`appear`), so its re-centring moves with the letters. The provisional tail is drawn 0.4…1
  (`fadeIn` 0.22). **The band opens only when the sentence's live session is up**
  (`DictationSource.didOpenLive`/`liveOpen`). `RelayWindow` keeps only
  `setLiveCaptionOpen`/`setLiveCaption` as forwarders. `GET /test/state.liveCaption`: `lines[]` (`id`,
  `slot`, `slotTarget`, `landed`, `first`, `words`, `text`, `anchor`, `velocity`, `width`,
  `visibleWidth`, `centre`, `readTime`, `reason` first|full|sentence), `lineOf`, `leaving`, `lifts`,
  `breakBefore`, `silentFor`, `liftIn`, `opacity` (solidity × ink), `appear`, `reveal`, `widths`,
  `backdrop`/`lineBoxes`/`frame`/`screen` (screen points), `position` top|bottom, `flipLagMs`,
  `frameMs`/`drawMs`. The eraser's `eraseFront`/`eraseAfter` and the single `anchor` are gone.
  → journal: *Two lines that roll up (2026-09-28)*

- **The walkie beside the pointer is the menu bar's, monochrome** (2026-11-21, Victor: *"exact iconița
  din meniu … cu un border negru mic în jurul lui, ca să se vadă și pe alb … vreau una monocromă"*):
  `walkieIdleGlyph` / `walkieLiveGlyph` are `Glyphs.walkieOutlined` — `Glyphs.walkie` in white with a
  1 pt black rim (16 offset copies), the slots dark. The PNGs (`walkie-idle`, `walkie-bound`) stay for
  the Dock tile, the reply pop-up, `MicAnnouncer` and the yellow Wispr ring.
- **The bound project's logo stands right of the resting walkie** (2026-11-22, Victor: *"când sunt bound
  la un proiect, lângă iconița walkie să apară logoul proiectului (de ex. cat pt petclinic)"* — the walkie
  of the chip, not the menu bar's). Only on the `collapsed` chip, the one state that draws the walkie (the
  yellow Wispr ring included); a sentence in flight keeps the terminal's icon and `folder@branch`.
  `RelayWindow.setProjectLogo` / `projectGlyph`, at `glyphColumn + recordDotGap`, so the walkie never moves;
  in its colours, **as tall as the walkie glyph and centred on its midline** (2026-11-23, Victor: *"v-centered și dimensionat cu aceeași înălțime ca iconul walkie"* — 18 pt centred on the 21 pt row sat half a point low and read smaller; `ProjectLogo.side` 19), no rim, no shadow; dropped by `setBound(label: nil)`. `ProjectLogo` finds it: the
  project is the repo root of the directory the binding's label was read from
  (`TerminalBinding.label(forDirectory:)` notes it — no second lookup; an IDE panel with no folder has no
  logo). **Monochrome since 2026-11-26** (Victor: *"all the logos … displayed in the tooltip are
  monochrome"*): a colour mark or a `.walkie/logo.*` file is drawn in its greys (`ProjectIcons.grey`).
  **And while a sentence is in flight to the bound terminal, the logo replaces the app's icon on the
  destination row** (same day: *"just replace the terminal icon with the application icon"*) — the
  terminal's name stays beside it (`boundFlightLogo`); a picked new session reads `✨ <logo> folder`
  (`setSpawnDestination(logo:)`, `spawnFlightLogo`), so the ✨ alone tells new from existing. Shots
  `listening-logo`, `spawn-folder-logo`. **First hit wins:** `ProjectIcons`' colour mark for the folder name, greyed (🐱 petclinic) →
  `ProjectIcons`' monochrome mark, white with the walkie's black rim → `<root>/.walkie/logo.{png,svg,pdf,jpg,jpeg,icns,ico}`
  — **the spawn menu's mark beats the file since 2026-11-26** (Victor: *"the icon you used in the tooltip, is this
  one the one used in Starting a new session … unify those icons"*: walkie-talkie's chip drew its Dock disc from
  `.walkie/logo.png`, the menu the bare walkie). One project, one picture on both. **Nothing else — the project's files are never searched**
  (2026-11-23, Victor: *"să nu caute … doar proiectele cu logo stabilit hard-codat să aibă logo"*): bound to
  `~/workspace` (no repo, every sub-folder another project) the favicon search had drawn a course repo's
  logo. Nothing found, nothing drawn. Transparent margins are cut, a full
  square gets 22 % corners. Off main, cached per root for 60 s; a cached
  answer is given in the same turn as the bind, so re-binding does not blink. This repo's is
  `.walkie/logo.png`, a link to `assets/walkie-bound.png`. Shots `bound-idle-logo`,
  `bound-idle-logo-file`; `WT_SHOOT_PROJECT_LOGO=<dir> WT_SHOOT_PROJECT_LOGO_FOLDERS=a:b` renders walkie +
  logo on dark and light; `ProjectLogoTests`.
- **The microphone breathes in front of the word, where the walkie did** (2026-10-04, Victor: *"în
  loc de simbolul de Walkie Talkie care clipește lent când dictez, pune simbolul microfonului"*, *"muta
  simbolul microfonului in fata, inainte de Dictating/Prompting"*, then *"nu trebuie înconjurat cu
  cerc portocaliu, ci doar … emoji-ul normal"* — **no disc**). `AppDelegate.pushMicMark` sends the
  device to `RelayWindow.setRecordDevice` (the bare emoji at `iconInk`) and only `→ <logo>` to
  `setMicMark`; an unknown device keeps the walkie. The row reads `🎤 Prompting → ⬮...`. **The local model's mark is 💻 (the Apple mark until 2026-10-04), bare whatever the weights** —
  the subscript `ᵥ` (`Glyphs.loraMark`) for his LoRA, 2026-10-04, went on 2026-11-22 (Victor: *"scoate de
  după laptop V-ul mic … pune doar laptop, fără V"*), with the `transcribing-lora` shot. The film row's icon is a drawn red dot (2026-10-16; 🎞️ from 2026-10-04, 📹 before), glowing three dots across while recording (`filmGlow`), and the trailing 🔴 is gone.
- **`Listening to 🎤 → ⬮...` since 2026-09-24** (the device moved into the disc on 2026-10-04, above) — the listening row names the recogniser too, after an
  arrow (*"place an arrow and then specify as well the transcription engine"*). Wispr's five bars
  whenever Wispr holds the mic, whatever `Engine` says, and the device glyph is then Wispr's own
  `History.micDevice` (`AppDelegate.currentMicMark`) — **`From Walkie` reads as the relay's own
  device** (2026-10-01: the bridge is Wispr's mic on nearly every row, and it fell through to *no
  glyph*, so every Wispr prompt lost its microphone). The `→` is a letter, not a picture. **The
  logo fills with the bar** (2026-10-01, *"iconița Wispr-ului să fie și ea gri și apoi să se
  aprindă"*): drawn in the row's ink, it takes the letters' opaque `dim` until its step lights —
  on both rows. The device emoji stays always lit. The two
  facts rode one row as `Listening(🎙️/E)...` from 2026-09-19 to 09-22 and should not have: while
  the mic is open nothing is transcribed yet.

- **A plain dictation's row is `<device> Dictating → <logo>...` for every engine, the local 💻
  included** (2026-11-22, Victor: *"Și Dictating ar trebui să arate dacă se face local sau prin
  servicii online. Transcribing... Redacting... rămân însă curate"*). It already was: `Prompting` /
  `Dictating` / `Asking` are one string (`RelayWindow.listeningWord(asking:prompting:micMark:)`) and
  `AppDelegate.micMark(engine:)` never answers empty — do not strip the 💻 here because the
  `Transcribing...` row lost it. Shot `listening-plain-local`; pinned by
  `DictationEditorTests.testTheDictatingRowSaysWhereItWillBeTranscribed`.

- **`Listening...` is a progress bar drawn one character at a time** — twelve steps
  (`RelayWindow.listeningWord`), **three full stops rather than `…`** so the tail is three steps,
  not one glyph taking a quarter of the bar. Binary per character, not a gradient — a gradient
  would be *"nu înțeleg când e aprins complet"* in twelve places. It is a forecast about the
  transcript, not a measurement of the recording.
  → journal: *`Listening...` is a progress bar, and it fills on speech (2026-09-07)*
- **It counts `MicRecorder.voicedSeconds`, not wall clock.** The median dictation is only 38 %
  voiced (p10 14 %); a clock-driven bar filled while he was thinking. The local model's own
  language picks, re-decoding 803 clips (`evals/short-clip-lid.md`):

  | voiced | decoded into a language Victor does not speak |
  |---|---|
  | 0–1s | **42%** |
  | 1–2s | **15%** |
  | 2–3s | **1%** |
  | 3–4s | 2% |
  | 4s+ | **0%** |

  The first version of this table read `detectedLanguage` from `corpus.jsonl`, which is **Wispr
  Flow's** pick (`corpus_harvest.py` copies Wispr's row wholesale) and understated every figure
  about three times; `asr` is not a second opinion to score against. The `{ro, en}` pin has since
  taken the wrong-language mode to 0 % in every bucket; the bar stays because a two-word clip is
  still a clip with no context in it. → journal: *It counts voiced seconds, not elapsed ones*
- **Full at three voiced seconds** (`RelayWindow.enoughSpeech`) — the first bucket where both
  failure modes are at their floor; ~15 words at 5.1 words per voiced second, ~8 s of ordinary
  talking (*"dacă vorbesc peste 5–7 secunde, transcripția e mult mai calitativă"*).
  → journal: *And then the minutes, in brackets (2026-09-09)*
- **The `HQ` tag: blue, drawn (`Glyphs.tag`), `0.8 ×` the icon column, an `NSImageView`, popped
  once on the edge, measured into the width.** Never ⭐, never ✨ (the sparkles are the spawn's
  mark and sit on this very row — checked in `docs/states/spawn.png`). Drawn because a raw glyph in
  an attributed string on a halo label turns every other character transparent
  (`applyTitleText`). `0.8 ×` because the capsule fills its box corner to corner. An `NSImageView`
  because a text attachment has no layer to animate and re-rasterising per frame would put a
  relayout in the one loop that must not have one. Pop 0.15 → 1.45 → 0.85 → 1.08 → 1.0 over
  0.42 s with a quarter turn *to* zero (`placeListenExtras`) — not `CursorMarker`'s bloom, whose
  job is to get out of the way. **Edge-triggered**: the tag is a function of the bar being full,
  the pop only the edge; `applyEngineText` runs on every relayout and `refreshChrome`, so a replayed
  pop would flash at the corner of his eye for the rest of the sentence. `listenExtrasWidth` makes
  its arrival **the one tick in a sentence allowed a relayout**.
  → journal: *A tag pops out when it fills (2026-09-08; it said `HQ` from 2026-09-09)*
- **The minutes `(2m)`: wall clock, nothing under a minute, a label of its own, relayout at most
  once a minute.** Wall clock because this answers *how long have I been at this*; `(0m)` is a
  readout saying only that a clock exists. Its own label because a run in `engineInfo` would land
  *before* the tag. `startElapsed` ticks once a second and does nothing on 59 ticks in 60 — the
  ramp's timer cannot carry it, it stops at three voiced seconds. `pinListenElapsed` freezes it for
  `OverlayStates`. → journal: *And then the minutes, in brackets (2026-09-09)*
- **The last two minutes are washed brick, and at ten the dictation is over** (2026-09-20). Eight
  minutes in, a translucent brick background creeps left to right across the whole `Listening...`
  row over the ninth minute; through the tenth it is full width and breathes about once a second;
  at ten `AppDelegate` calls `source.stop()` — a **stop, never a cancel**, so the words go to the
  destination the sentence already had (a relay `listening` with no microphone behind it falls
  through to `cancelDictationInFlight`, which is the ✕'s escape hatch). **Behind the text, never
  in it**: the ink on that row is spoken for three times over (the ramp, the `HQ` capsule, the
  grey), and a background overwrites no meaning already there and draws no glyph, so it cannot
  re-run the halo failure. Width rather than deepening colour, for the ramp's reason — an edge
  crossing the words is a position on the row; a colour over an unknown backdrop is not. The
  **words** never flicker, only the ground. `RelayWindow.overrunCeiling` is the one constant in
  that file read from outside it, so the warning and the stop are about the same minute; the
  fifteen-a-second tick exists only in those two minutes and, like the ramp, never reaches
  `layoutContent`. → journal: *Ten minutes is the end of a sentence, and the row says so from the eighth (2026-09-20)*
- **`Transcribing via <logo>...` names the recogniser** (2026-09-22 evening), and the logo is a
  picture in the word exactly as the microphone is one row up. The mark rides `engineMark`, which
  until that evening lived on the `Listening` row: the two facts are true at two different moments
  — while the microphone is open nothing has been transcribed, and when something is, the
  microphone is shut — so saying both at once meant one of them was always a forecast. The bar's
  step count is `transcribeWord.count`, so the mark lengthens the ramp rather than sitting outside
  it, and the logo **fills with it** since 2026-10-01 (it was always lit until then). The 💻, a colour
  emoji with no ink to take, is drawn at 35 % alpha until its step lights (`wordGlyph(lit:)`,
  2026-10-07, Victor: *"the laptop … should have a faded form and then it turns bright"*).
- **The local model's row is the plain `Transcribing...` — no `via`, no 💻** (2026-11-22, Victor:
  *"Vreau in tooltip doar Transcribing... Fără emoji de laptop și fără via. Să pară via doar dacă
  folosim serviciile cloud, gen [Wispr] Flow sau ElevenLabs. Altfel să stea doar simplificat"*).
  `AppDelegate.mark(engine:)` answers `""` for `whisper`, so the chip still does not know which
  engine it is. **Only this row**: `Prompting → 💻`, the `💻 Fell back to local` / `Used local`
  flashes, `💻 local in 3s` and the grey `— ⌘⌃X` tail keep theirs. A cloud sentence the local model
  takes over mid-wait (the budget's `now`, ⌘⌃X, a failure) loses its `via <logo>` and nothing takes
  its place; the bar keeps its **fraction** (`steps = count × warmth`, recomputed at the relayout),
  so fewer letters are lit on the shorter word but the edge does not move back. Shots
  `transcribing-ready`, `transcribing-fallback-now`; pinned by
  `DictationEditorTests.testTheWaitRowsThreeStrings`.
- **`✍️ Redacting...` is the wait row's second phase** (2026-11-22, Victor: *"e mult text acolo … pe
  durata redacting-ului, îmi scrii «redacting» și-l colorezi iarăși"*; `Transcribing and redacting`
  for an hour before — never put it back). `Transcribing via <logo>...` is unchanged, Redactor on or
  off. When the transcript of a plain dictation goes to `DictationEditor` (`applies` + `asksModel`:
  not Wispr Flow's words, three words or more), `RelayWindow.setRedacting(true, span:)` swaps the
  word and the ⏳ for ✍️ in **one relayout** and the bar starts from zero over
  `DictationEditor.typical` = 2 s (402 logged edits: median 1.36 s, p90 2.1 s, max 3.4 s, budget 4 s);
  the fill is the transcribing ticker's ink, never `layoutContent`. **No mark after the word** — no
  tool's name on the chip. It goes up after `edit` has sent the request and down **after** the paste
  (edited, or raw on a refusal / the budget), so it costs the paste nothing. While it is up an
  outside `setTranscribing(false)` is ignored (the sentence's own late one) and a
  `setTranscribing(true)` takes the row for the next sentence. Shot `redacting`; strings pinned in
  `DictationEditorTests`; at a desk `POST /test/editor {"words", "chip": true}` + `state.chip`.
- **No overdue note on the `Transcribing` row since 2026-10-06** — the `  🤔⏱️` appended past 150 %
  of the estimate (2026-09-22/23) is gone (Victor: *"remove the thinking face from the tooltip …
  when the transcribing tool exceeds its time budget"*); the ⌘⌃X row's countdown says how long is
  left instead. `pinTranscribeOverdue` and the `transcribing-overdue` shot went with it. The row's
  only relayouts during a decode are now none. → journal: *The countdown to the local words (2026-10-06)*
- **`Transcribing...` fills from `DecodeRate`'s deadline and carries no digits** (2026-09-08).
  `transcribeDeadline`, `transcribeSpan` and the fitted line are what the bar is drawn from; the
  `4s` countdown went the same day (*"e doar stresant. Lasă să se sugereze progressbar-ul prin
  culoarea textului"*). Three full stops, for `Listening...`'s reason. Fifteen ticks a second and
  **nothing relayouts at all** — the row is a fixed string whose ink changes; taking the number
  off *removed* a relayout. → journal: *The wait fills too (2026-09-08)*
- **The bar's unlit letters are grey 0.70 on the chip, not 0.45** (2026-10-30, Victor: *"o latență
  de câteva secunde între momentul când închid dictarea și momentul în care văd transcribing"*).
  The row was up in the same main-thread pass as the stop; at that instant every letter is unlit,
  and 0.45 on the 30 % black band read as *no row* until the bar had lit a few letters, 1–3 s in.
  The `— ⌘⌃X` tail went to 0.55 so it stays a grey apart from the letters. `Listening...` keeps
  `applyEngineText`'s 0.45 — it starts at the stop of nothing, so nobody is waiting to read it.
- **`Transcribing` goes up at the stop press, not at the close** (2026-11-04, Victor: *"un lag între
  apăsarea pe butonul … și momentul când se vede … că trece în transcribing în tooltip"*). The
  2026-10-30 note above measured from the close; on Wispr the close waits for the bridge to drain
  (`WisprFlowSource.stopMachine`: 171 ms at the median of the last 300 stops, 925 ms p90, 2.4 s p99,
  6.5 s max), and his voice is cut at the press. `AppDelegate.endDictation` is the one door every
  stop goes through; it moves **only the chip** (`setListening(false)` + `setTranscribing(true)`) —
  the recipient, the ring and the budget still belong to `dictationStoppedListening`, whose two chip
  calls are then no-ops. A sentence that ends with no close takes the row down at
  `dictationEndedForGood`'s tail, since no settle exists for `endSettling` to do it. Log: `⏳ the chip
  said Transcribing N ms before the microphone closed`.
- **The stop press sends a wave across the screen** (2026-11-05, Victor: *"un fel de inel gros care să
  se ducă din locul în care e mouse-ul în jur radial, semitransparent alb, abia vizibil … până iese din
  ecran"*). `StopWave.fire` from `endDictation`, beside the chip's `Transcribing`, once a sentence
  (`chipStoppedAt`): a second press during the bridge's drain sends none. A cancel sends none. 480 pt
  thick (240 until the same evening: *"de două ori mai gros"*), white 14 % at the crest, ~1600 pt/s from the pointer until the inner edge has passed the
  farthest corner of the pointer's screen. A radial `CAGradientLayer` whose `locations` move, so the
  thickness holds and main stays free. White on a white page cannot be seen. Not on the states page, it is a
  transition. `sharingType = .none`: review with `WT_SHOOT_WAVE=<png>`, or `POST /test/stop-wave
  {"capturable": true}` and a screenshot. `GET /test/state.stopWave {fired, up, last, wiped, lastWipe}`.
- **Above Victor Mac' ⌥⇧ zoom's glass ⇒ out of its film** (2026-12-04, Victor: *"în zoom sintetic …
  văd animația dublată. De exemplu cea de val"*). The glass is an opaque window at `maximumWindow + 3`
  showing a film of the display. The wave, the shot's flight (`CaptureFlash.flightLevel`, + 4) and an
  anchored halo (`CaretHalo.restLevel`) are put above it to be drawn unmagnified, and relied on
  `sharingType = .none` to stay out of the film; `RoomShare`'s swizzle (2026-11-20) wrote `.readOnly`,
  so each showed twice — on top, and magnified under it. `RoomShare.staysOut(level:zoomOn:)` in the
  swizzled setter writes a real `.none` for a window above `glassLevel` while the zoom is on (the room
  does not see those three during a zoom); `RoomShare.resync` after any level change across the glass
  and on the zoom's on/off. **A new window above the glass needs nothing; one that changes level calls
  `resync`.** Everything under the glass is filmed once, magnified. Not seen live yet — unit test only.

- **The wave wipes what froze** (2026-11-06, Victor: *"ringul acela să curețe orice animație care a
  înghețat pe ecran la momentul opririi dictării … un fel de ștergere a ecranului"*). `StopWave.wipe`
  puts on a view a radial mask with the ring's stops, geometry and `beginTime`, built by the same
  `travel`, so the two cannot drift: the picture is gone behind the crest and whole at the outer edge,
  86 pt of soft edge under the brightest line. The one thing that freezes is `CaretHalo`'s effect
  (`replace-wispr-and-halo.md`); the subtitle band closes with the microphone. The chip, the red
  outline and the heads are information and are not wiped.
- **The meter constants come from the corpus replay and are transferable only because
  `MicRecorder.meter` runs on the converted 16 kHz mono buffer** (`evals/voiced-seconds.py`). Per
  1024 frames (64 ms): RMS against an adaptive noise floor, 9 dB over it to count as speech,
  absolute floor 180 underneath; instant attack down, 2 % release up; both reset per recording.
  Adaptive because the DJI receiver peaks at 16552 where the built-in microphone manages 855.
  → journal: *The meter*

### Two implementation traps, both paid for

- **A timer, not a layer animation, twice over.** `textColor` is not animatable —
  an `NSTextField` draws its string through the view, not a `CATextLayer`, so
  Core Animation has nothing to interpolate and `NSAnimationContext` silently
  does nothing. And there is nothing to interpolate *toward*: the bar is driven
  by audio that has not arrived, so its length is polled, never scheduled. 15
  ticks a second on `.common` (the wheel chord is a held mouse button, i.e. a
  tracking loop), each reading one `Double` under a lock and **doing nothing at
  all unless the count of lit characters changed** — twelve steps against fifteen
  ticks a second means the overwhelming majority are a no-op. It must never reach
  `layoutContent`, which would re-measure every row of the chip on every frame.
- **The ✨ goes in as a picture, not as a character** (`Glyphs.emoji` through
  `inline`). A raw emoji inside an attributed string on a label carrying a halo
  is the failure `applyTitleText` has warned about for weeks: the emoji draws and
  **every other glyph comes out fully transparent**. It cost the spawn row its
  entire word for one build — the chip read `🔴 ✨` and nothing else — and it is
  close to invisible in review, because the *other* spawn state (a picked folder,
  wider chip) drew correctly and looked like proof the row was fine. Caught by
  `docs/overlay-states.html`, which is the whole argument for that page: a
  regression in a state that lasts two seconds, found by looking at all of them
  at once. The `Transcribing...` row had the same bug — a *spawn* dictation's wait was one mark
  and no word — fixed with the same `inline(Glyphs.emoji(…))`.
  → journal: *Two implementation traps, both paid for*; *The wait fills too (2026-09-08)*

### Three changes of 2026-10-22, evening

- **`📻 Ready for more` is plain ink**, not green, and flashes the yellow `ChangePulse` when it comes
  up (`readyPulse`, in `placeChangePulses`' list) — **over the word `Ready` alone** since 2026-10-23
  (`readyLead`; *"cuvântul ready, nu și ready for more"*), and **stays at least 2 s once shown** (`readyMinimum`,
  Victor: *"să se vadă minim 2 s"* — two showings in three lasted ≤ 1 s).
- **The local fallback's shortcut is on the `Transcribing` line** while there is one: `Transcribing via <mark>...
  — ⌘⌃X` (`localNowInline`, `AutoLocal.inlineText`, grey — not part of the bar); the
  `localNowRow` only while the sentence records. At `now` AppDelegate sets the engine mark to the local model's — 💻 until 2026-11-22, empty since (the plain `Transcribing...`).
  **No 💻 and no seconds on that line since 2026-10-27** (Victor: *"să nu mai spui emoji-ul de laptop,
  … nici câte secunde, că e stresant, ci doar progress bar-ul … lasă scurtătura cu gri la final, după
  un MDash"*) — `💻 in 3s ⌘⌃X` before; the bar is the countdown. Never put the digits back.
- **`»` on the held sent-prompt dialog** (`HeldPromptSkip`, its own panel over the bottom-right corner (top-right until 2026-10-27),
  because the held dialog ignores the mouse): fades the dialog now, the delivery goes on.

## Type, ink, and drawn glyphs

- **One face, one size, one weight: every word on the chip is `hintFont` — system 17, regular.**
  *"toate textele care apar în tooltipul de lângă maus trebuie să aibă aceeași mărime de font și
  font face"* (2026-09-01). The title was semibold, the selection row 14, the waits semibold 20 —
  all three are 17 regular now. Emphasis is the glyph column's job. The **panel is exempt**
  (`promptFont` — JetBrains Mono 12.5 pt since 2026-10-08 (30, then 25 the same morning; *"fifty percent smaller"*), the quote mark 22 in a 22 pt row —; the panel is capped at 1.3 × a third of the screen and has no "Active window" row since 2026-10-07). → journal: *One face, one size, one weight — everywhere on the chip*
- **The waits are `iconInk`, white-plus-halo.** The hourglass was 30 pt `hintInk` for two days and
  went back to icon size on 2026-09-02 (*"clepsidra este prea mare"*); the fix that mattered was
  joining `refreshChrome`'s white-plus-halo list, the one place a row becomes legible on a bare
  chip. **Three rows have now been left off that list** (the selection row, then the waits) —
  check it for any new row. `hintInk` survives only for the two dormant hint rows that draw the
  mouse at 30 pt. → journal: *The wait is icon-sized, and it was the colour that mattered*
- **Wherever the UI has to show the mouse, draw his mouse — never an emoji** (2026-08-29).
  `Glyphs.mouse(height:pressed:)` takes a `Buttons` option set (`.left`, `.right`, `.wheel`,
  `.back`, `.forward`) and fills those regions in `.systemRed`. The silhouette is traced from the
  Logitech Signature M650 L wireframe (33 `(v, left, right)` samples in `mouseOutline`, aspect
  0.568, notch at v 0.34…0.47 interpolated, 3-tap smoothed); the wheel island spans u 0.382…0.620,
  the wheel 0.456…0.548. Learned by rendering to PNG: **a pressed part is outlined in its own
  colour, not the body's** (a grey ring round a red wheel renders at 16 pt as a grey wheel); **thumb
  buttons are drawn only when one of them is the button being named**; a 0.16-alpha wash fills the
  silhouette because an unfilled outline over a terminal is a few grey strokes with code showing
  through. The two dormant hint rows (`statusLines`, `hintRows`) draw it at 30 pt (`hintInk`),
  34 tall, no arrow between the two presses; `hintRowHeight` turns ink size into height so the same
  views also render 16 pt rows at 22. → journal: *The mouse is drawn, and the buttons the gesture presses are red*
- **`Glyphs.pin` and the folder are drawn by proportion, rasterised once.** Pin head tangent to the
  top with radius `0.348 × height`, sides are the **tangents** from the tip, hole punched `.clear`
  so the backdrop shows through; folder `1.25 ×` as wide as tall, tab diagonal at `0.44 × width`.
  `pinGlyph`/`folderGlyphImage` are rasterised once because the chip relayouts as it follows the
  cursor. **An inline drawn glyph IS possible** (measured 2026-08-29 with an `NSTextAttachment` in
  a fresh `NSTextField(labelWithString:)`): the "everything but the emoji comes out transparent"
  failure is the **title** label's, which carries a halo (`refreshChrome`) — `applyTitleText` is
  where that warning belongs. `RelayWindow.inline(_:font:)` is the helper; rows needing a glyph
  *between* words use it, rows whose glyph is what the row is *about* put it in the icon column.
  → journal: *What the chip says when bound: one row, and the destination app's own icon*

## The chip teaches nothing

- **`showsGestureHints` is off (2026-08-30) and the rows are still built and measured.**
  `shotHintText`, `rebindText` and their glyphs exist; flipping the flag is the way
  back, and they must stay English. What is on the chip is *state*: the pulse, `Listening...`,
  `Transcribing...`, the destination, the tally. The model id lives in the menu's engine row
  (`StatusItem.applyWhisperTitle`), not on the chip. → journal: *The chip teaches nothing; the menu does*

## Two shapes, and the pointer is clean

- **`anchored` is the switch: chip (rest and dictating) vs panel (the message, and only the
  message).** Anchored = bare text, no blur, no rounded rect, no shadow, alpha 0.80, trailing the
  cursor. Panel = top-left of the current screen, blur, ✕ on hover, **not on screen until the hand reaches the atom** (below), entered by a
  prompt and **by nothing else since 2026-09-02**. → journal: *Two shapes: the chip and the panel*
- **⚠️ No atom and no hover reveal: the dust wheel under the pointer is the held prompt; the dialog only with
  `Prompt Preview` ticked** (2026-12-16, Victor: *"the loading wheel with dust in the corner should appear right
  under the mouse … that means that the hovering it should no longer show the prompt preview window. That
  should be under a checkbox, which if checked displays it in the corner, faded a bit. And then the spinning
  wheel once done, it's gonna have this square around it moving to wherever that window goes"*). **Supersedes
  the atom bullet below.** `RelayWindow.showsPreview` (defaults `promptPreview`, off; `WT_PROMPT_PREVIEW=0|1`
  for a run; menu tick `Prompt Preview` under Autosend): off → the panel stays at alpha 0, click-through, and
  `promptZone` is empty, so no reach reveals it or pauses Autosend (the spawn's held dialog too); on → it rests
  at `previewRestAlpha` 0.75 and is solid under the hand as before. `syncPromptAtom` never shows the atom; it
  holds the wheel (`CornerTunnel.hold`) for as long as a prompt is owned, a hand on the dialog included.
  **The send's outline and the halo's dock leave from `restingFrame`**: the wheel's square
  (`CornerTunnel.wheelFrame`), else the faded preview, else a wheel-sized square on the pointer.
  `GET /test/state.prompt.preview`. The `prompt-atom` shot is gone; `PromptAtom` stays in the file.
- **~~The prompt at rest is an atom in the corner; the dialog comes only under the hand~~** (2026-11-06,
  Victor: *"în loc de panoul acela din stânga sus semitransparent care mai mult îmi obscurează privirea,
  vreau să pui în loc o animație … elipse … suprapuse, albastru și albastru și roz … dacă dau cu mouse-ul
  pe el apare abia atunci … dialogul acela opac … el stă acolo atâta cât ar fi stat … dialogul"*).
  `PromptAtom`: three comet rings (blue, sky, pink), tilted so they read as ellipses, a little off
  centre (*"nu concentrice"*), 170 pt at (28, 44) from the `visibleFrame`'s corner, his drawn box.
  Core Animation only, nothing per frame on the app's side. It **ignores the mouse**, and so does the
  panel at rest (`ignoresMouseEvents`, an alpha-0 window still takes clicks): the page under the corner
  stays clickable, and the hover is geometry. `panelRestAlpha` is 0; `syncPromptAtom` is the one place
  that decides. **Hover zone**: the atom at rest, atom ∪ panel when revealed (`PromptAtom.zone`), or a
  one-line dialog would flicker under the pointer that brought it. Up as long as the dialog would have
  been, the hold after the send included. **The send's outline leaves the atom** (`promptFarewell`),
  **the effect docks on the atom** (`sentPromptFrame`), **the `»` shows only on a revealed dialog** (alone
  in the air it means nothing). The chip's fade is cut in one frame at the show, or it crosses the
  screen as a ghost on the panel's slide. Autosend's rule below is unchanged: only a moved pointer counts,
  and leaving restarts the hold. Under Autosend the hold is 1 s, so the atom is that short unless the
  delivery holds it. `PromptAtom.still()` is the picture for the page (`shape: "atom"`) because a
  flat render of the layers loses the tilt. `POST /test/prompt {"do": "show", "capturable": true}` shows
  it for real with nothing behind it. The 30 % below stands as history.
- **~~The whole panel rests at 30 %~~, words and pictures too, and is solid under the hand** (2026-11-05:
  surface at 40 %, then 30 % *"abia schițat"* with the words solid, then Victor: *"să fie
  semi-transparent, dar și pozele dinăuntru să fie semi-transparente și textul. Întregul panel … dacă
  mut mouse-ul pe el … opaque complet"*). `panelRestAlpha` is `panel.alphaValue`; the blur view stays
  at 1. `panelOpacity` is the one answer, `refreshOpacity` applies it and `syncPanelOpacity` fades it
  in 0.12 s on every pointer move, hover edge and countdown tick, from the pointer's geometry
  (`pointerReachedPanel`, the autosend pause's rule: landed, and the pointer has moved since it
  appeared), so a pointer the panel unfolded over leaves it sketched. **Editing the transcript keeps it
  solid**, the hand is on the keyboard then. The spawn's held dialog answers with
  `pointerReadsSpawnPanel`: it stays inactive, and still comes up to be read. Its fade owns the alpha
  once released. `prompt.opacity` in `GET /test/state` is the target, `prompt.atom` whether it stands
  there. `snapshot` cannot carry a window's alpha, so the page shows it in CSS through `Shot.alpha`.
  The real value is `kCGWindowAlpha` from `CGWindowList`, which
  sees this window although no capture can.
- **There is never a ✕ beside the pointer, in any state**: `anchored || !hovering`, not
  `bare || !hovering` — the old test put a ✕ on a flash riding the cursor (*"n-am cum să apăs pe
  el din moment ce acel tooltip se plimbă cu mouse-ul"*). The menu bar item is the ✕ that stays
  put. → journal: *Two shapes: the chip and the panel*
- **Autosend's panel pauses only for a pointer that moves onto it** (2026-09-26, batch 4; TD20,
  TL25). `syncHoverPause` reads the pointer against `panel.frame`, and a long prompt's panel unfolds
  over most of the screen — a pointer merely resting where it landed read as a reach, autosend held
  forever, the relay busy until ⎋ by hand. The pointer is taken at `showSentPrompt`
  (`promptPointerAtShow`); until it has moved more than `promptPointerSlack` (2 pt) being inside is not
  a hover. **The held panel's words can be replaced from outside** (`replacePromptWords`: 🔼 ↓ marking
  it kamikaze, `POST /test/prompt {"do":"edit"}`), and `promptState` is `GET /test/state.prompt`.
- **The panel's first line says who the words go to** (2026-10-17, Victor: *"the first line should
  say to who it goes … similar to what I've picked in the session list if I send to a new session"*).
  `RelayWindow.panelRecipient`, panel only (`sentPrompt != nil`): a spawn is `✨ <folder> — new
  session` (the picked folder as its menu row spells it, `workspace` unpicked; the ✨ is the row's
  icon either way — `panelSpawning`), a bound terminal `<folder@branch> — <task>` (`ActiveTerminals.task`
  off the tab title, the reply pop-up's header wording; the folder alone with no task). Caret, ⚡ and
  keep their rows. The chip beside the pointer is unchanged. Shots `prompt-recipient`,
  `prompt-spawn`. **The spawn's folder is handed to `showSentPrompt(spawnFolder:)`, never read off
  `spawnLabel`** (2026-10-20, Victor: *"a robot icon and a slash that made no sense"*): the spawn is
  consumed as the words leave, the chip lets its label go, and the panel fell through to the
  unbound `🤖 /`. The shot sets no spawn label, as in the app.
- **The panel's recipient is the footer's last line, 📸0 leads the words, quotes are flush**
  (2026-10-23, Victor: *"în poza originală … nu se vede bula galbenă … mută acea poză deasupra
  dictării efective … Terminalul destinat … în footer-ul de jos după Microfon, Engine … același font
  … citatul … nu lăsa spațiu gol în fața lui"*). No title row on the panel: `To: <icon> <recipient>`
  is the third line of the `Mic:`/`Engine:` label (`recipientText`, one label so one ink and pitch —
  a separate label drew lighter and 6 pt lower). The automatic frame is drawn above the words at
  130 pt tall with the yellow dot (`contextPicture`, the 800 px copy) and leaves the strip. The
  highlight's `“` and the `[copied:]` / `[chrome-selection-N:]` blocks start at the words' left
  edge (were indented 28 / 14). Supersedes *the panel's first line says who the words go to* above.
  A missing 📸0 pointer logs `🖼️ 📸0 has no pointer for the panel's dot`.
- **The words scroll when they would not fit the screen** (2026-10-26, Victor: *"dacă prompt preview
  panel devine prea înalt, să-i apară scrollbar"*). `promptLabel` is inside `promptScroll` (an
  `NSScrollView`, no border, no background, overlay scroller re-asserted every layout — a legacy one
  takes 15 pt off the clip and cut the words mid-word); its document is `promptDoc`, a **flipped**
  box, so the top of the words is the anchor: the panel opens on the first word and a relayout (the
  countdown ticks once a second) keeps his scroll position — a text field as the document anchored
  the *last* line and reopened on the end each tick. The row is `min(words, room)`; on the edge
  where the words outgrow it the scroller flashes once (`promptScrolls`). The field used to clip the
  tail silently. `GET /test/state.prompt.scrolls` / `.scrollGeometry`. Shot `prompt-scrolling`.
- **Every dictated prompt panel ends with `Mic: <glyph> <device>` over `Engine: <name>`** (2026-10-06,
  Victor: *"clearly mention the engine that was used and the microphone that was used"*), right above
  the buttons. `AppDelegate.heardLine` builds it from the sentence's `via` (a local fallback, ⌘⌃X or
  the auto countdown says so) and the device actually opened (`MicRecorder.lastOpened`) or Wispr's own
  (`InputDevice.label(wisprName:)`); the panel only renders it. `GET /test/state.prompt.heard`.
  Two rows, never one line (same evening, Victor: *"should be one below the other"*).
- **The panel draws what the words point at, where they point** (2026-10-07, Victor: *"if a picture
  is inserted in text … the picture interrupts the paragraph … left aligned and then more text … the
  same for selections and for drags … so that I can visually check the quality of your annotation"*).
  `RelayWindow.richPrompt`: a `[📸N…]` token ends its paragraph and its picture is drawn in its place,
  left-aligned, **with no `[📸N…]` caption** (2026-10-24, Victor: *"nu vreau să mai pun între paranteze
  pătrate numărul pozei"*; the caption was teal monospaced 0.7× until then) (`NSTextAttachment`, ≤ 220 pt tall,
  ≤ 30 % of the panel's width — `inlineShotMaxWidthShare`, 2026-10-07) — the ✂️ cut-out, else the 800 px frame (`AppDelegate` hands `inlineShots:
  [N: path]`). `[selected: …]`, `[copied: …]` (2026-10-17 — it ran on as plain words until then;
  a copied image is already a `[📸N 📋 copied]` picture) and `[chrome-selection-N: …]` are their own
  indented paragraph; other tokens are coloured in place. **A highlight reads as a quote**
  (2026-10-19, Victor: *"without selected in a square bracket, same font size as the rest, grayed out
  italic and prefixed by a double quote … a bit indented"*): `RelayWindow.quotedSelection` draws
  `“ <words> — <app>` in `promptFont` italic, `secondaryLabelColor`, indented 28 with the wrap hanging
  under the words; `[chrome-selection-N: …]` keeps the teal token. **A copy leads with 📋, never `“`** (2026-10-23, Victor: *"atunci când iei clipboard-ul nu afișa citat … să fie iconița de clipboard … left most. Iar dacă iei selecție … lasă citat"*): `[copied: …]` is the same italic paragraph with a drawn 📋 where the mark stands (`quotedSelection(copied:)`), and on the chip a `📋 …` handed to `setSelection` puts `selectionCopyGlyph` in the icon column instead of `selectionGlyph`. **On the chip a copy wears the Copy icon** (SF Symbol `doc.on.doc`, the Edit menu's two sheets — 2026-10-29, *"use the copy icon, something similar to what PowerPoint has"*), tinted with the row's ink, and **a typed line (`⌨️ …`, the typing box) puts ⌨️ in the column** — the `“` is for a highlight only (*"Keep the quote only when I select text"*). Shots `prompt-copied`, `listening-typed`. A frame drawn in the words leaves the strip (`stripShots`, matched by **shot number** since
  2026-10-07 — by path the cut-out never equalled the frame, so every inlined picture came back in the strip); the
  automatic 📸0 is not in the preview's words, so it stays there. Editing swaps back to the plain
  words. Shot `prompt-inline`.
- **A copied GIF plays in the panel** (2026-10-30, Victor: *"Dacă îți copiezi un clip din GIF animat,
  îl rendez animat și în panoul de preview de prompturi"*). `AnimatedCopy`: Chrome's *Copy Image*
  puts only the first frame on the board (PNG/TIFF) plus `<img src>` as HTML, so a `src` that says
  `gif` (or `data:image/gif`) is fetched again (≤ 5 s, ≤ 20 MB, off main); Safari's
  `com.compuserve.gif` is taken as is; one frame is not kept. Saved as `screenshot-N.gif` beside the
  JPEG — the agent still gets the JPEG. In the words the attachment is an `NSImage` drawn from the
  clock (`cacheMode = .never`, frames decoded once at 2× the shown size, ≤ 200) and `gifTicker`
  repaints the label 25×/s while one is there — a repaint, never a relayout; in the strip an
  `NSImageView` with `animates`. Log `📋 copied image N is an animated GIF`. `AnimatedCopyTests`
  checks a label repaint shows the next frame; no `Shot` (a still cannot show it).
- **The pointer is a yellow dot on the picture, never pixels in its caption** (2026-10-17, Victor:
  *"pună o bulină galbenă pe captura ecranului acolo unde era mouse, în loc să îmi arate mouse cu
  pixel … e inutil pentru mine"*). `RelayWindow.withoutPointer` cuts `🖱️@x:y` out of every token the
  panel shows (`[📸2]`, `[📸0 auto]`); `RelayWindow.pointerDot` draws `systemYellow`, radius
  `max(4, 5 % of the shorter side)`, ringed black 60 % — on the inline frame (a whole frame only; an
  area's picture is its cut-out) and on every strip thumbnail, 📸0 included. `AppDelegate` hands
  `pointers: [N: fraction of the frame]` from `shotMice` / `shotSizes`, areas skipped. **Panel only**:
  the JPEGs stay clean, and since 2026-10-21 the envelope says no `🖱️@x:y` either (`screenshots-and-selection.md`); the dot is drawn on every whole frame (`!raw.contains("✂️")`), `withoutPointer` only tidies an old token. Shots `prompt-shots`, `prompt-inline`.
- **A ✂️ area brings the whole screen with it** (2026-10-15, Victor: *"put after them a picture of the
  entire screen … grayed out the rest and highlighting … the area that was selected … bordered in a
  bit of red rectangle, so it's clear that I'm sending also the entire screen"*). After the cut-out,
  on the same line, `RelayWindow.areaContext` draws the frame's 800 px copy greyed (`AreaContext`,
  black 62 %) with the box clear and ringed red, 2 pt; **a ⇧-drag move** clears both boxes, rings the
  destination green and draws a white arrow (dark halo) centre to centre — the live overlay's colours.
  The corners come out of the token itself (`AreaContext.corners`), scaled by the original's pixel
  width (`AppDelegate` hands `inlineFrames: [N: (800 px path, original pixels)]` for area frames
  only). Drawn, never written: the agent's files are unchanged. Same caps as every inline picture.
  **Two red lines join the cut to its box** (same evening, Victor: *"two lines that go from the corner
  of the cropped image to the circled red rectangle on the screen thumbnail"*): `AreaContext.callout`
  draws cut + screen as **one** attachment (`calloutGap` 32 pt between them, both on the bottom edge)
  so a line can cross from one to the other — the cut's right corners to the red box's left ones,
  1.5 pt, dark halo. Two attachments on a line cannot draw across each other.
  **The screen always left, the cut always right** (2026-10-24, Victor: *"mereu ecranul complet să fie
  în partea stângă atunci când fac un decupaj sau o mutare, iar mereu partea mărită … în partea
  dreaptă"*): the lines run from the red box's right corners to the cut's left ones. Supersedes
  2026-10-21's *the cut sits on its box's side* (`cutsOnRight` is gone) — the screens line up on the
  panel's left edge, and a cut that changed sides broke that column.
  **Every screen is 📸0's size, the cut as tall as its screen, every picture one shape** (2026-10-25,
  Victor: *"the initial screenshot … should have the same width as the screenshots of cropped areas …
  the zoomed cropped area … should never be taller … than the screenshot itself … zoomed in as large
  as the height of the screen"*, then *"there is a border … around the initial screenshot but not
  around the latter ones"*): `RelayWindow.screenPictureSize` (`contextShotHeight` 130 tall, ≤ the panel)
  sizes 📸0, the callout's screen and every whole frame in the words — the 30 % / 220 pt caps are left
  only for a 📋 copied image or a cut whose screen is not on disk. The cut is zoomed to the screen's
  height (narrower only if the line runs out), so a callout is never taller than its screen; the panel
  asks for screen + gap + cut. `AreaContext.framed` draws the 4 pt rounded corners and 1 pt hairline the
  strip's thumbnails wear onto every picture (📸0's layer border went; the cut's red ring is rounded the
  same), and 📸0 sits 2 pt in, on the words' column.
  **The cut wears the same red ring** (2026-10-16, Victor: *"the large image picked also surrounded
  by a red rectangle … the small box on the big screen becomes the large box at the side of it"*):
  `ringWidth` 2 pt, inside the cut's edge so the lines still leave from its outer corners.
  **No caption over an area** (2026-10-20, Victor: *"you don't need to specify the text part showing
  the crop … It's enough to show the images … Don't put that square bracket. Doesn't help."*): the
  `[📸N✂️…]` token is not written above the callout (nor, since 2026-10-24, over any picture). Panel only —
  the agent's words keep the token.
  Shots `prompt-area-context`, `prompt-move-context`; `AREA_CONTEXT_PNG=<dir> swift test --filter
  AreaContextTests` renders both drawings.
- **A screen recording rides the strip, last, as a picture** (2026-10-08, Victor: *"when I send the
  movie, it doesn't show up into the preview panel … show it … at the end, just like a picture, but
  with a red dot visible and a length displayed on top of it"*). `ScreenFilm.stop` writes
  `poster.jpg` (the middle frame, 800 px, `FilmSheet.poster`); `AppDelegate` hands `films: [(poster,
  seconds)]` to `showSentPrompt`; `stripShots` appends them after the screenshots. Red 1 pt rim and a
  `● 4.2s / 21 frames` pill (`filmBadge`, 9 pt; the frame count since 2026-10-20) where a screenshot
  carries its m:ss. Shot `prompt-film`. While recording, `FilmBorder` draws a camcorder `● REC` **top-right
  only for a whole display since 2026-12-10** (all four corners from 2026-10-20; an area's ring keeps its own): a 75 pt dot blinking slowly (1 s lit,
  1 s dark), `REC` 72 pt steady, all out of the frames (`sharingType = .none`; a 2026-10-08 film
  checked: no red in any frame). **A left click on any badge stops the recording** (2026-10-20,
  Victor: *"I always forget how to stop it"*): each badge is its own small non-activating panel
  (`RecBadgeView`, `FilmBorder.onClick` → `AppDelegate.toggleFilm`), the border stays click-through;
  under the pointer the dot stops blinking and the cursor is a hand. `FILM_BORDER_PNG=<dir> swift
  test --filter FilmBorderTests` renders the four.
- **Dictating is not a panel state.** The panel is for what the model heard while Cancel can still
  stop it; the shot receipt is a number in the recording row, not a `flash(_:)`, because a flash
  takes the chip over for 1.5 s and the count has to keep climbing.
  → journal: *Two shapes: the chip and the panel*
- **Pinned to the pointer on every mouse event; growth into the panel animated 0.22 s ease out,
  everything else instant.** **A prompt's panel sneaks in from the left edge** (2026-10-08, Victor:
  *"make the panel that shows the prompt sneak in from the left edge to appear"*): full size just past
  the screen's left edge in one frame, then `RelayWindow.sneakIn` 0.3 s ease-out to the top-left
  corner (it swelled out of the pointer until then); `hoverPauseSettle` follows it. → journal: *Two shapes: the chip and the panel*
- **Unbound and idle, there is no overlay window at all.** `layoutContent` omits the title row when
  there is no destination, and `refreshPresence` counts any row as a reason to be on screen (not
  `rowCount > 1`). **No exception since 2026-11-22**: the
  `📨 N waiting — bind to send` row (2026-09-26, `heldRow`) went with the hold for a bind. With nothing
  bound the chip only ever flashes: `📍 Nothing bound — hold Left, click Forward to bind the terminal in front` (a bound
  prompt refused, or 🔼 → mid-sentence with no terminal to flip to — Shot `flash-nothing-bound`) and
  `⚠️ Terminal closed — find the prompt in Prompt History or ⌘V` (a prompt that reached nobody — Shot
  `flash-undelivered`; one line holds ~60 characters, the first wording lost its end). Both strings are
  `BoundPromptGate`'s; rules in `destinations-and-outbox.md`, *Nothing bound*. The `🛞 bind` row was tried and reverted within the hour (*"mă încurcă, mă
  enervează"*); as a login item the launch directory is `/`, so the old chip read `🤖 /` beside the
  pointer every waking hour. → journal: *The pointer is clean when nothing is bound*
- **`orderOut`, not `alphaValue = 0`.** An invisible panel still sits 10 pt right and 22 pt below
  the cursor and takes mouse events; one following him all day would swallow clicks. `typing` may
  fade to zero — it lasts a keystroke. → journal: *The pointer is clean when nothing is bound*
- **The rows decide presence, not a list of states.** `layoutContent` hands its row count straight
  to `refreshPresence`; the one state that changes the *title* instead of adding a row — bound — is
  named there explicitly. Coming back, the chip is `reposition`ed first so it lands where the
  pointer is now. → journal: *The pointer is clean when nothing is bound*

## Chrome, colour, placement

- **`let bare = anchored`: no border, blur, shadow or ✕ beside the pointer** (2026-09-02, *"toate
  tooltip-urile din jurul mouse-ului … niciunul nu mai trebuie să aibă border în jur"*). Legibility
  is paid by `bare` itself — white text with a halo. `flash(_:duration:bare:)` lost its parameter.
  → journal: *Nothing beside the pointer draws a window*
- **A flash replaces the collapsed chip rather than sitting under it.** `layoutContent` drops the
  title row while a flash is up **and** the chip is collapsed (the lone 🎙️): under a message it
  read as a microphone with a caption, and `🎙️ sent + 2 📸` came out as two microphones stacked.
  Only then — with a folder name in the row, the glyph is that line's icon.
  → journal: *Nothing beside the pointer draws a window*
- **Never hardcode a literal colour on a variable backdrop.** Dynamic system colours
  (`labelColor`, `secondaryLabelColor`, `textBackgroundColor`, `systemRed`) or translucent
  white/black only; custom views resolve them against `effectiveAppearance` inside `draw(_:)`, no
  observers. The ✕ was a hardcoded white cross — nearly invisible on dark mode's light disc.
  → journal: *Dark mode*
- **Opacity:**

  | state | alpha |
  |---|---|
  | idle chip | 0.80 |
  | every panel state | 1.00 |

  → journal: *Opacity states*
- **Chip: below-right of the cursor (`anchorGap`), flipped at screen edges — never half off-screen,
  never under the pointer. Panel: top-left of whichever screen the cursor is on**, position on
  that screen left alone, top edge anchored so it grows downward, and **never teleports while a
  mouse button is down**. → journal: *Placement*

## Do not

- **Do not reintroduce a leash, a smoothing filter or a spring**: every one of them is lag by
  construction, and the thing they were meant to make reachable is not there. The 0.25 s settle /
  70 px leash was *"nu e lipit de mouse, ci ceva care se trage lângă mouse … vreo jumătate de
  secundă lag"* (gone 2026-09-07). → journal: *Two shapes: the chip and the panel*
- **Never edit `docs/overlay-states.html` by hand.** → journal: *The overlay's states are photographed, and the page is part of the change*
- **The ramp timer and the transcribe timer must never reach `layoutContent`.** The only relayouts
  a dictation is allowed are the `HQ` tag's arrival, the once-a-minute `(Nm)` tick and the ⌘⌃X
  countdown's whole-second digit (2026-10-06, from `syncLocalNow`, never from the ink ticker; the
  overdue note's edge went that day) — events in a sentence, each of which really does change the
  row's width, and none of which is per frame.
  → journal: *Two implementation traps, both paid for*
- **Never put a raw emoji into an attributed string on a label that carries a halo** — go through
  `inline(Glyphs.emoji(…))`. → journal: *Two implementation traps, both paid for*
- **The reward mark is the blue `HQ` tag, never ⭐ or ✨.** → journal: *A tag pops out when it fills (2026-09-08; it said `HQ` from 2026-09-09)*
- **Under Victor Mac' ⌥⇧ zoom the overlay is filmed, so it is magnified with the rest** (2026-10-30,
  Victor: *"să pot să fac zoom sintetic și pe dialogul de prompturi … el dispare cumva, că faci zoom pe
  ce e sub"*). The zoom is an opaque glass at `.maximumWindow + 3` filming the display with
  ScreenCaptureKit; the overlay at `.statusBar` + `sharingType = .none` was under the glass and out of
  the film, so the prompt dialog vanished. `RelayWindow.applySharing`: `.readOnly` while
  `ReplyPanel.shareZoomOn` (also in a Teams/Zoom share for that long), `.none` otherwise and during the
  shutter (`ReplyPanel.outOfShot` → `inShotChanged`, which waits two zoom frames, 80 ms, under the
  zoom). Measured: SCK display capture `including:` the chip — 0 lit px at `.none`, 178 at `.readOnly`;
  the 2026-07-31 "`.readOnly` captures transparent" note is about `screencapture`, not SCK.
