---
paths:
  - "Sources/WalkieTalkie/ScreenCapture.swift"
  - "Sources/WalkieTalkie/CaptureFlash.swift"
  - "Sources/WalkieTalkie/CaptureEffects.swift"
  - "Sources/WalkieTalkie/CursorMarker.swift"
  - "Sources/WalkieTalkie/WindowContext.swift"
  - "Sources/WalkieTalkie/SelectionCapture.swift"
  - "docs/pointer-line.md"
  - "evals/**"
---

# Screenshots and the selection

Covers the shutter: what a shot is named, what travels to the agent, the on-screen confirmation, where files live, and how the highlighted text is read (shutter and watcher). Full history and reasoning: docs/journal.md — see the sections named after each rule below.

## The shot's name (2026-09-19 — it says the number, and nothing else)

- **`screenshot-3-original.jpg`, `screenshot-3-800px.jpg`, and for a drag `screenshot-3.jpg`** (the region, unscaled). The digit is the picture's place in this dictation — 0 is the automatic context frame — and it is the same digit the sentence's token says (`📸3`). `ScreenCapture.stem` writes it, `ScreenCapture.number(of:)` reads it back, `sibling(of:)` computes the other two names from it. → journal: *The envelope becomes tokens where he made them (2026-09-19)*
- **Everything the name used to carry is a token in the words now** — the offset and the dragged rectangle (`[📸3✂️900,345→2594,574]`). Said once, where he said it, instead of twice in two notations.
- **No pointer in any shot token since 2026-10-21** (Victor, of `[📸1🖱️@1373:863]` ending a prompt:
  *"I want to get rid of this part in the image inserts"*). `ShotMarker.Token.caption` writes `📸N`
  (+ ` auto` / ` 📋 copied`) and nothing else — in the words, the leading `[📸0 auto]` and the
  footer's `[📸1 at 0:04]` alike, one vocabulary. Callers still pass `mouse:`; it only feeds the
  panel's yellow dot (`promptPointers`). The `walkie-inbox` mod counts `📸\d+` and hides a token-only
  first line — both still hold. `evals/envelope-*` measured the old shape and were not re-run.
- **The number is reserved at the gesture and is unconditional** (`AppDelegate.reservePicture`): two presses a third of a second apart can finish in the other order, and the name needs a number whether or not a marker can be placed. The cue is the optional half (`cueLocked`).
- **The disambiguating `-2` goes on the base, before the suffix** (`uniqueBase`): every dictation in a session folder produces a `screenshot-0`, and a `screenshot-0-original-2.jpg` would take its siblings into names nothing can compute.

## The footer folds the plain frames into one row (2026-09-20)

- **`[📸n = 📁/screenshot-n-800px.jpg …]`, once, instead of a row per frame.** Victor: *"Chiar e
  nevoie de astea? Nu inferă agentul singur că în loc de `1` trebuie să pună `2`?"* Measured before
  shipping — `evals/envelope-symbols/`, 36 runs, three plain frames in the scene: naming 📸2's
  full-resolution file from the templated row is **36/36** across both models, which means
  instantiating `n` *and* applying the `-original` rule to a frame no row mentions. −15% on the
  whole envelope. → journal: *The rows that differed by one digit*
- **Three conditions, all computed.** Two or more plain frames; the same resolution (`size(path)` is
  per frame and two displays disagree); a real `-800px` sibling, because `handover(for:)` falls back
  to the original and the row would otherwise promise a file that is not there; and ~~no clock on
  any of them~~ (dropped 2026-09-30, below). An area frame is never folded — it carries corners.
- **On Wispr the words come first and every frame follows them (2026-09-30).** No word timings, so
  no token can stand in the words — `leading` stands aside and 📸0 goes to the footer as
  `[📸0 auto at 0:00]` (`Message.wordsUntimed`, true for `WisprFlowSource.engineLabel`).
  Victor: *"Prompt-ul să înceapă direct cu ce am dictat eu și ulterior să fie pozele cu timpii"*.
- **A frame whose token is not in the words gets pointer + clock in the footer, and a clock folds**
  (2026-09-30, reverses *a row carrying `at 0:08` is never folded*): the template keeps the files,
  each such frame a short row `[📸1 at 0:04]`; a lone frame keeps its full row with the
  same caption. The pointer used to be dropped on this path. Measured (`evals/envelope-wispr/`):
  every question 6/6 on both models, 366 chars against 456. Spoken markers into Wispr's audio are
  the open alternative (`evals/wispr-markers/`, 2026-09-30 evening).
- **`auto` on 📸0 is what makes the fold safe** — `ShotMarker.Token.shot(_:mouse:auto:)`, true from
  `AppDelegate.leading` (and, on Wispr, its footer caption) and nowhere else. *Which frame was automatic* was always inferred, and both
  models said so in every run of both rounds; with the rows folded Sonnet started answering `none`
  (4/6), because every token now carries a 🖱️ and none of them looks different. Five characters,
  back to 78/78. → journal: same
- **`FoldedFrameRows` and `FrameList.test_rows_that_carry_a_clock_are_never_folded` are the two
  halves**, and neither is worth having without the other: one drives a dictation *with* word
  timings and asserts the fold, the other drives the route that has none and asserts its absence.

## What travels: the 800 px copy

- **Every capture writes two files; the `-800px.jpg` is what travels.** The original as `screencapture` produced it, and a sibling at `ScreenCapture.handoverWidth` (800) wide, used by `ScreenCapture.handover` / `AppDelegate.shotsClause`. The retina original is what Victor opens himself. → journal: *The agent gets an 800px copy, Victor keeps the retina frame*
- **An *area* frame writes three** (2026-09-19): the display, its 800 px copy, and `-zoom.jpg`, the dragged rectangle cut out of that frame **unscaled**. Rules and reasoning in `area-crop.md`, *The file and the envelope*. It does not contradict the 0.87 bullet below — that one is a crop at the **pointer**, added to every shutter shot with no box drawn; this is the region he framed himself, and `evals/pointing-proof/` measured 21/28 without it against 15/16 with it. → journal: *The region he framed travels at its own size (2026-09-19)*
- **Tokens are in the pixels, not in the JPEG bytes.** An image costs `width × height / 750` tokens once the reading tool has fitted it to 2000 px on the long edge, so a 3456×2234 desktop always lands at ~3450 tokens whatever the JPEG weighs — compressing harder buys nothing. At 1000 px ~860, at 800 px ~550. → journal: *The agent gets an 800px copy, Victor keeps the retina frame*
- **That the small copy is free was measured, not assumed** (`evals/`, 39 runs over two real dictations replayed off the outbox): seven-frame Gmail dictation, accuracy 0.95 either way, 29,349 tokens against 48,350, $0.38 against $0.56; on the "what was I pointing at" fixture the small frames produced byte-identical answers. `evals/text-vs-pixels.md` (2026-08-22, 33 runs) walked the ladder: 6/6 clean at 800, 6/6 at 700, no legibility failure even at 500 px. → journal: *The agent gets an 800px copy, Victor keeps the retina frame*
- **800 is deliberately one rung above what the evidence allows.** 700 is where the measurement points (−51 % a frame instead of −36 %), but three repeats a cell is thin and Victor reads these frames too. Do not take the rest of the saving without a harder fixture — the missing rung is the one that would find a cliff in production instead of in `evals/`. → journal: *The agent gets an 800px copy, Victor keeps the retina frame*
- **Say the width in one place.** `ScreenCapture.handoverWidth` is not private and `AppDelegate.shotsClause` interpolates it; a second literal is how the shipped sentence comes to disagree with the pixels. → journal: *The agent gets an 800px copy, Victor keeps the retina frame*
- **Scale through ImageIO's thumbnail path** (scales during the JPEG decode). The burned-in cursor mark was removed from this path partly because it cost ~100 ms of exactly the decode-and-re-encode this avoids. → journal: *The agent gets an 800px copy, Victor keeps the retina frame*
- **`prune()` counts frames, not files**, and drops the sibling with its frame; counting both would silently halve a cap expressed in pictures. → journal: *The agent gets an 800px copy, Victor keeps the retina frame*
- **The pointer line was measured and deliberately not built.** OCR at the recorded cursor, quoted in the shots clause, held accuracy at 1.00, cut the agent's turns from 12 to 5 and thinking from 3,109 to 1,323 output tokens, one run in three answering without opening a picture. Not here because Victor chose to keep the shutter path short. Read `docs/pointer-line.md` before either building it or re-deriving it. → journal: *The agent gets an 800px copy, Victor keeps the retina frame*
- **Order, not timestamps.** The name carries where in the sentence and where the pointer was; the line says the list is oldest first. That was enough for 7-item alignment at 0.95. → journal: *The agent gets an 800px copy, Victor keeps the retina frame*
- **`$WALKIE_SHOTS` is a real variable, exported from `~/.zshrc`, not a placeholder.** `AppDelegate.shotsRootAbbreviated` writes the shots root that way and a `Bash` call expands it — but the agent's `Read` tool does not, and an agent left to guess tried `~/.walkie-talkie/shots/` (2026-10-06), so `~/.claude/CLAUDE.md` spells the expansion out for every session; the app cannot set it, because the terminal was running before the relay bound to it. Do not "fix" it back to an absolute path — and on a fresh machine, add the export or the agent cannot open a single frame. → journal: *The shots clause becomes a list, and the folder becomes $WALKIE_SHOTS (2026-09-13)*
- **The clause is a `- ` list with the title in `'…'`**, not a `; `-joined sentence with `= title` (through 2026-09-12). Window titles carry their own punctuation; the line break and the quotes are what a title cannot forge. `evals/variants.py` deliberately still renders the old shape — its fixtures live in a temp dir where the variable resolves to nothing. → journal: *The shots clause becomes a list, and the folder becomes $WALKIE_SHOTS (2026-09-13)*

### Three things that sound like improvements and are not

- **Compacting the line saves nothing.** Factoring the directory out of seven paths (~90 characters a frame) measured *inside the noise* — 50,320 tokens against 48,350, i.e. slightly worse. The compact form was kept anyway for what it **says**, not what it saves: that the list is chronological and that the context frame may be skipped. Do not go looking for tokens in the wording again; they are in the pixels. → journal: *Three things that sound like improvements and are not*
- **Dropping the automatic context frame costs accuracy** (0.93 against 0.95). It is not a spare. He starts talking about what is *already on his screen*, so it is routinely **picture one of the enumeration** — in the Gmail dictation it is the first of the seven senders. It is offered cheaply with a hint that it can be skipped, never withheld. → journal: *Three things that sound like improvements and are not*
- **A native-resolution crop at the pointer, offered beside the small frame, scored 0.87** — worse than the small frame alone. Not because the crop is unreadable: because two pictures per shot make the **sequence** harder to hold, and one run came back with the first two shots swapped. Sequence is what these messages are made of. → journal: *Three things that sound like improvements and are not*

## Every frame says which window

- **Read the frontmost app and focused window title with `WindowContext.describe()` and name it beside the file in the line** (`shot-00:31(…)-small.jpg = Google Chrome — Gmail – Inbox (24,277)`). One Accessibility call replaces several hundred tokens of looking, and answers what pixels answer worst: two frames of the same IDE at the same zoom are two different files. → journal: *Every frame says which window it came from*
- **Sample it at the gesture, never inside the capture.** `screencapture` is a subprocess we wait on; a title read after it returns names the window he *ended up* in front of. Same rule as the cursor and the offset. → journal: *Every frame says which window it came from*
- **It goes in the line and the outbox, never in the file name.** A window title is arbitrary text with `/`, quotes, colons and eighty characters of headline; sanitising it strips exactly the characters that identify the page. In the outbox it is `sources`, keyed by **base name** (the folder is already in `paths` and `screen`). Truncated from the head at 80 characters (`fitHead`): a title puts its subject first. → journal: *Every frame says which window it came from*
- **The AX read is duplicated from `TerminalBinding.focusedWindow` on purpose.** That one is about binding (resolves a target, answers with a frame to fly a rectangle from); folding provenance into it would tie two unrelated features to one signature. → journal: *Every frame says which window it came from*
- **`NSWorkspace.frontmostApplication` is a main-thread question; the hop is `main.sync` guarded by `Thread.isMainThread`.** Every caller is an event tap, a CoreAudio callback or an HTTP listener, and a deadlock in the shutter path is not a bug anyone would enjoy finding later. → journal: *Every frame says which window it came from*

## Capture order and the on-screen mark

- **The frame flies into the chip's `📸`; there is no vignette** (2026-09-23). Victor: *"takes that photo … and zooms it … into the icon that shows the number of photos. That can avoid you having to draw a yellow border around the screen."* Once `screencapture` returns (~150 ms), `AppDelegate.flyShotIntoChip` decodes the 800 px copy (for an area, the cut-out) and `CaptureFlash.flyIntoChip` shrinks it — white 4 pt edge thinning to 1, 0.5 s, below the chip's level — from the display (or the dragged box) onto `RelayWindow.shotLanding`, the glyph of the `📸 ×N` row it has just incremented. Main-queue order puts it behind `publishShotCount`, so the row is laid out first. No chip on screen, no flight. **Not for picture zero** (2026-09-23, Victor: *"poza inițială din gesturile de prompting nu o mai anima … pune doar bulina galbenă"*): the context shot taken by starting to talk gets only the tap ripple — no flight, no border. The flight is for shots he takes on purpose (⌃⌥P, the dragged area). **The dragged area flies its outline only** (2026-09-24, Victor: *"it's a bit distracting to see the image zooming in and collapsing inside, so just the border, the rectangle"*): `flyShotIntoChip(…, outlineOnly: true)` hands `flyIntoChip` a nil picture, so the white edge shrinks from the box into the `📸` with nothing inside it; the ⌃⌥P full-screen shot still carries its pixels. **Swapped 2026-10-23** (Victor: *"nu vreau doar chenarul, ci și poza efectivă care e capturată din crop-ul acela … Nu și când fac poză la tot ecranul, ci doar când fac poza unui crop. Să văd ce s-a luat efectiv"*): the area flies its **cut-out** (`ScreenCapture.zoom(for:)`) from the **source** box, a move included; the full-screen shutter flies its outline only. A copied image still carries its pixels. Reviewable from a desk with `POST /test/area`.
- **The full-screen shutter shows its picture back, 15 pt right and down, then gone** (2026-10-29,
  Victor: *"deasupra orice dialoge, meniuri deschise … să văd exact ecranul pe care l-am capturat
  mergând la dreapta și în jos 10 pixeli, la opacitate 100%, după care să dispară … dacă o să văd că
  ceea ce voiam să vezi se mișcă … asta va însemna că ai văzut ceea ce văd și eu"*). Supersedes its
  outline flying into the chip (above). `CaptureFlash.echo`: the **original** frame, opaque, laid on
  the screen it photographed (`screenFrame(at:)`), slides `echoShift` (15 pt since 2026-10-29 late, *"50% larger"*; 10 before) down-right in **0.6 s, linear** (0.3 s until the 2026-10-29 evening: *"foarte rapid … pune pe 600 de milisecunde"*),
  no hold, fades 0.15 s (same day: *"blând pe parcursul a trei sute de milisecunde … liniar,
  neaccelerat"* — 0.12 s eased out read as a jump) — at `flightLevel`, so over every menu, dialog and Addons' zoom glass;
  `sharingType = .none`, click-through. What moves was caught; what stays put was not. Attached or
  sent alone alike. Not for 📸0 (ripple only, 2026-09-23) nor the dragged area (its cut-out flies).
- **The shot is what he sees under any zoom, and the frame flies over all of it** (2026-10-28, Victor: *"draw the frame on top of the entire content of the screen, and be sure to capture everything on the screen according to the zoom level — accessibility or my own synthetic zoom"*). Two zooms, two problems. **Victor Mac' synthetic zoom** (`ShareZoom`) is an opaque window at `.maximumWindow + 3` that films the display; `screencapture` already takes its magnified picture, but the flight panel sat at `.maximumWindow` and is `sharingType = .none` — under the glass *and* out of its film, so it flew invisibly. It is at `CaptureFlash.flightLevel` (`+ 4`, `CaretHalo`'s level for the same glass) now. **The macOS full-screen magnifier** is applied at scanout, so `screencapture -D` returned the whole *unmagnified* display (measured: ASUS at 2× on its top-left quarter, a full 1920×1080 frame came back). `MagnifierViewport` reads the visible rectangle from SkyLight's private `SLSGetZoomParametersForDisplay` (the **centre** and the factor per display; the centre comes back clamped so the view stays on the display — asked 2× around (−1900, 20), read (−1440, 270)), `ScreenCapture.grab` cuts the file to it in place before the 800 px copy (`🔍 magnifier ×2.0 — shot cut to the visible …` in the log; the pointer is measured against the same rectangle), and `screenFrame(at:)` starts the outline from it, which the magnifier then draws at the edges of the glass. The PiP lens needs neither: it is a composited window, already in the frame. The wheel-drag area under the magnifier was not touched.
- **The wheel-drag box under the ⌥⇧ zoom is carried onto the glass** (2026-11-27, Victor: *"If I take a screenshot while I'm doing synthetic zoom, the picture that got cropped, it doesn't respect the synthetic zoom"*). `ShareZoom` never remaps input, so the box he drags is in **desktop** points while the frame is of the **glass**: laid on it as if it were the desktop, the cut-out was the wrong place at the wrong size. Victor Mac now publishes the glass's desktop slice (`vx vy vw vh`, global Cocoa points) with the drawn cursor on `ro.victorrentea.share-zoom.cursor`; `ShareZoomView` keeps it (stale after 1.5 s, like `shareZoomOn`) and `grabArea` maps the box — and a ⇧-move's second box — through `ShareZoomView.carry` before measuring it (`🔎 ⌥⇧ zoom ×N — area … carried onto the glass` in the log). What scrolled off the glass during the drag is cut; a zoom on another screen, or a Victor Mac too old to send the slice, leaves the box alone. The cut-out is therefore the magnified pixels, slightly soft — chosen over a second, zoom-excluded capture (~100 ms, and no longer the same instant as the frame). **The macOS magnifier's area still needs nothing**: its box and its frame are both the unmagnified desktop. Still open: the ghost of a ⇧-moved box (`CropSelectionOverlay.grab`, victor-mac-kit) is captured at desktop points too.
- **Mark first.** `CaptureFlash.announce()` at the top of `captureContext` / `plusOneShot`, before the selection probe and before `screencapture`, with the slow work on a background queue. (It fired the vignette too, until 2026-09-23.) Fired from inside `ScreenCapture.grab` it landed after a clipboard probe that sleeps up to 400 ms and a subprocess — a receipt that far behind the gesture no longer says *now*. Its panel is `sharingType = .none`, so firing first cannot put it in the shot. → journal: *Capture order: flash first*
- **The cursor mark is on the screen, never in the picture.** `CaptureFlash.markCursor` drops the red target on the desktop for ~2 s on the automatic capture and every back-button shot (both via `announce(cursor:)`). **`CursorMarker` no longer touches the file**: a mark painted into the frame covers the thing being pointed at, an agent cannot know the red circle is not UI, and the burn-in was a second JPEG pass (~100 ms; at quality 1.0 the file came back *larger*). Verified: zero `systemRed` pixels in a 312×312 box around the recorded position, against 949 before. → journal: *The cursor mark is on the screen, never in the picture*
- **The mark blooms: 0.5× → 3.6×, fading 0.5 → 0, inside half a second** (2026-08-29), and turns a quarter as it does (2026-08-31; the mark is four-fold symmetric, so 90° lands on its own drawing). Scale and rotation travel as **one animation on `transform`**, not `transform.scale` beside `transform.rotation.z` — two animations each rebuild the matrix from the model value and overwrite instead of composing. It runs −90° to 0 so the resting transform stays the plain scale. → journal: *The cursor mark is on the screen, never in the picture*
- **Size the panel to the mark at its largest**, or the bloom is clipped by its own window a third of the way out. → journal: *The cursor mark is on the screen, never in the picture*
- **`sharingType = .none`, so it cannot be verified with a screenshot** — the only checks are the drawing itself and Victor's eyes. That the *file* is clean is the checkable half. → journal: *The cursor mark is on the screen, never in the picture*
- **The 🔴 pulses 1.0 → 0.25 and back, 1.1 s each way — slow on purpose.** Anything brisker is something blinking next to the cursor while he is trying to think. Only the dot animates; the count must stay readable at every instant. → journal: *The cursor mark is on the screen, never in the picture*

## Where shots live

- **Shots go to `~/Library/Caches/ro.victorrentea.wispr-relay/shots/<session-stamp>/`; `--home` does not move them** (it still moves the outbox). Caches is a staging area, never an archive: each retina JPG is a megabyte or two and macOS may purge it under disk pressure — welcome. `/tmp` clears on reboot and a 3-day sweep, neither of which is "when the disk is full". The outbox stays in `~/.walkie-talkie`: a log the system may delete is not a log. → journal: *Shots live in Caches, one folder per relay session*
- **The pre-Caches pile goes to the Trash on launch, not to `rm`** (`Outbox.retireLegacyShots`). `prune()` walks `cacheRoot` only, so the 300 cap never applied to `~/.walkie-talkie/shots` — 382 MB in 209 retina JPGs when measured. Old outbox lines still name those files; they go when he empties the Trash. → journal: *Shots live in Caches, one folder per relay session*
- **The per-session folder is what makes the names safe.** Every session produces `shot-00:00(…)` again; the pointer position separates same-offset shots in almost every real case and `unique()` appends `-2` for the rest — "dictate twice without moving the mouse" is not exotic. → journal: *Shots live in Caches, one folder per relay session*
- **`prune()` keeps the newest 300 across all session folders**, not per folder — a per-folder cap would keep 300 per restart and bound nothing. Emptied session folders are removed; the current one never is. → journal: *Shots live in Caches, one folder per relay session*
- **Sample the position at the gesture and carry it into `ScreenCapture.grab(cursor:)`; never read it inside.** By the time the capture runs — a clipboard probe and a subprocess later — the hand has moved on. → journal: *Shots live in Caches, one folder per relay session*

## The selection: shutter

- **The shutter files what is highlighted at that moment, stamped with its offset** (`stashExtraSelection`, into `pendingExtraSelections`). `pendingSelection` is unchanged: the subject, frozen at the first non-empty read, never overwritten. Three cases are skipped as noise: nothing highlighted; the same text the frozen slot holds (the common case); the same text as the previous extra. Exception: a dictation that opened with nothing highlighted takes the first mid-sentence highlight into the frozen slot — the subject arriving late. → journal: *The shutter also takes the selection*
- **The shutter takes the picture and posts nothing into the front app — Accessibility only (`readQuiet`)** (2026-10-16, reverses the bullet below). Victor: *"Facă poză și atât … îmi dispar dialogele, se închid tooltip-urile."* The ⌘C fallback was a keystroke into the app under his hand even with nothing selected, and a key event closes a tooltip, a popover or a hover menu — the thing he was photographing (Chrome's window-tile popover, 14:59:47). A Chrome page's highlight now rides *Anything I Copy* (his own ⌘C) or ⌘⇧-click. → journal: *2026-10-16 — the shutter takes the picture and nothing else*
- ~~**The shutter reads with `SelectionCapture.read()`: Accessibility, then a synthetic ⌘C with the clipboard snapshotted and restored.**~~ (until 2026-10-16) It was AX-only (`readQuiet`) until 2026-08-31 and the result was that the feature did not work where he actually uses it: a highlight in a Chrome *page* is exactly the case AX cannot see, so every shot over one filed nothing, silently. The ⌘C is a price he asked to pay; with nothing selected the probe is a no-op. → journal: *The shutter also takes the selection*
- **Extras ride the outbox as `selections`** (`[{at: "0:31", seconds: 31, text: …, in: "<window>"}]`) while `selection` keeps carrying the first one, so nothing reading the queue has to learn a key. `at` keeps the `m:ss` it shipped with and `seconds`/`in` were added on 2026-09-13. → journal: *The shutter also takes the selection*
- **`fileSelection(announceOnRepeat:)` is shared with the watcher.** A **press** that found a highlight already carried still earns the `“ selecting …` receipt (a shutter that says nothing reads as one that missed); a **poll** that finds the same text has found nothing. The chip shows `“ ×N` (the words for four seconds until 2026-12-16). → journal: *The shutter also takes the selection*

- **Every touch of the general pasteboard goes through `Clipboard`'s lock** (2026-10-09). The crash at 14:24:51 that day was `-[NSPasteboard changeCount]` → `_NSPasteboardOwnersCollection handleOwnershipChange` faulting on main (`PasteboardTimeline.tick`) while the drag-release probe's ⌘C wait loop called the same thing on `selectionQueue`: `changeCount` prunes the owners set after another app takes the board, and two threads did it at once. NSPasteboard is not thread-safe and this app reaches it from four kinds of thread; never call `NSPasteboard.general` directly, and never hold the lock across a sleep or a keystroke. Lock order: `Clipboard` before `PasteboardTimeline`'s own lock.

- **A read of the board's contents goes through `Clipboard.read`, which runs it on main** (2026-12-18). The crash at 15:57:31 was `SelectionCapture.snapshotClipboard` on `selectionQueue` → `-[NSPasteboard dataForType:]` → `-[_CFPasteboardEntry requestDataForPasteboard:…]` → `_CFXPCCreateXPCObjectFromCFObject` → `CFGetTypeID` on freed memory, with no other thread of ours in pasteboard code. AppKit swaps a *paste telemetry* dictionary into the general pasteboard for **every event main dequeues** (`_nextEventMatchingEventMask:` → `_NS_SetBasicPasteTelemetry` → `CFPasteboardSetTelemetry`, unlocked), and a read that has to ask the pasteboard daemon for the bytes serialises that dictionary unretained — a background read racing one event is a use-after-free inside macOS 26.7.3. `data(forType:)`, `string(forType:)`, `types`, `readObjects` → `Clipboard.read`; `changeCount` and the writes stay on the caller's thread under the lock (`Clipboard.with`). Never `Clipboard.read` from inside `Clipboard.with` off main (the lock main needs is held).

## The highlight flies into the `“` (2026-12-16, `SelectionFlight`)

Victor: *"când selectez text și textul ajunge în tooltip … să se vadă o animație cum se vede când tai
o poză … iei bucata aia de ecran unde este selecția … și mi-l tragi ca pătrat … să se vadă clar că
l-ai luat"*. Every highlight `fileSelection` announces (new, or a shutter press over one already
carried) and every copied text `fileCopiedText` files → `AppDelegate.flySelectionIntoChip`: the box is
the app's own `AXBoundsForRange` of `AXSelectedTextRange` (`SelectionCapture.selectionBounds`), else
the drag or double click that made it in the last 10 s (`HotkeyTap.recentSelectionArea`, Quartz
points), else a 160×28 box at the pointer; padded 4 pt, cut to its screen; its pixels taken once
(`CGDisplayCreateImage(_:rect:)` inside `outOfShot`) and flown by `CaptureFlash.flyIntoChip` onto
`RelayWindow.selectionLanding`. No chip, no flight; none while a film runs. Log `“ the highlight flies
into the chip from its own bounds|the drag|the pointer`. The chip's row is `“ ×N` alone
(`overlay-chip.md`). **Not seen on his screen yet; which apps answer `AXBoundsForRange` (PowerPoint?)
is unmeasured.** Tests `SelectionFlightTests` (the order and the flip).

## The selection: watcher (2026-09-09)

- **While a dictation runs, the highlight is read on a 1 s tick with `SelectionCapture.readQuiet` — Accessibility only, never ⌘C.** `AppDelegate.pollSelection`. A synthetic ⌘C once a second, all sentence, would fight his own copying, spend 400 ms of pasteboard wait per tick, and race its own clipboard restore. ~~A Chrome page therefore remains the shutter's job~~ — since 2026-10-16 a Chrome page's highlight is his own ⌘C (*Anything I Copy*) or ⌘⇧-click. → journal: *A highlight is picked up on its own (2026-09-09)*
- **File only after three identical reads in a row** — *"3 selecții identice = m-am oprit"*. Dragging grows a selection (`Hel`, `Hello wor`, `Hello world`); filing the first thing seen puts a fragment in the message *and* the whole line beside it. The tick is one second (*"pune 1s în loc de 0,6, să nu fie grabă"*; it shipped at 0.6 for an hour). → journal: *A highlight is picked up on its own (2026-09-09)*
- **Stamp when first seen, not when confirmed.** Measured: a ⌘A two seconds into a dictation comes out `0:02`, not `0:04`. → journal: *A highlight is picked up on its own (2026-09-09)*
- **One final read when the microphone closes, with no settling** (`finalSelectionRead`, posted to the same serial queue so it lands after any read in flight). A highlight made in the last two seconds never gets its three reads, and that is precisely when he selects the thing he just described. `polledSeen` still applies. `/test/dictation` makes the same call with the send hung off it, so the close-only path is reachable from a desk. → journal: *A highlight is picked up on its own (2026-09-09)*
- **`polledSeen` is a set, not a last-value check** — once each per dictation; going back to something selected earlier is not a second entry. Losing the highlight clears what was settling, so re-selecting the same text must settle again. → journal: *A highlight is picked up on its own (2026-09-09)*
- **Half a second of AX messaging timeout** on both the system-wide element and the focused one; the default allowance is seconds and an app mid-beachball would stall the queue. A serial `DispatchQueue` is the other half: a read that outran its interval delays the next instead of overlapping. → journal: *A highlight is picked up on its own (2026-09-09)*
- **Drive it from `syncBorrowedGestures` (bare `live`, Replace Wispr included) and log both edges** (`👁 selection watcher on/off`) — *"why did it not pick up my selection"* has to be answerable from the log. → journal: *A highlight is picked up on its own (2026-09-09)*

## The selection in the envelope: one stamped list (2026-09-13)

- **Every highlight is one `- ` line, in the shots clause's shape**, under `text selected during dictation:` — `- 00:08 in 'Terminal — ✳ walkie-talkie': "…"`. `AppDelegate.selectionsClause`, shared by `terminalLine` and `caretLine`. The two pre-2026-09-13 shapes (`[selected: …]` for the subject, `[selected 0:31: …]` per extra) are gone; do not put either back. → journal: *Every selection and every pick says when, and a pick says what it said (2026-09-13)*
- **The frozen selection is line one of that list, not a clause of its own**, and it carries an offset like the rest (`pendingSelectionAt`, `Message.selectionAt`, outbox `selectionAt`). It is `00:00` in the ordinary case and is *not* zero for the one case the old shape could not express: a dictation that opened with nothing highlighted, where the subject arrives mid-sentence through `fillsTheBlank`. → journal: *Every selection and every pick says when, and a pick says what it said (2026-09-13)*
- **The window is read when the highlight is filed, never at delivery** (`WindowContext.describe()` in `fileSelection`; outbox `selectionIn` / `selections[].in`). The envelope is built seconds later behind the held panel, and a title read then names the window he ended up in front of — the same rule the shot's own window reading follows. → journal: *Every selection and every pick says when, and a pick says what it said (2026-09-13)*
- **Read it *before* `stateLock` is taken, never under it.** `WindowContext` hops to the main queue and waits there; everything that publishes to the chip takes `stateLock` *from* the main queue. The two together are a deadlock with a highlight on one side of it. → journal: *Every selection and every pick says when, and a pick says what it said (2026-09-13)*
- **`mm:ss` in the envelope, `m:ss` on the chip, one calculation** (`AppDelegate.clock(_:pad:)`, with `stamp` and `envelopeStamp` over it). The envelope already carries a clock — every frame is named `shot-00:05(…)` — and a highlight reading `0:05` beside a frame reading `00:05` is two readings to reconcile; the chip is a few characters wide beside the cursor and cannot spend the column. Never fork the arithmetic. → journal: *Every selection and every pick says when, and a pick says what it said (2026-09-13)*
- **`POST /test/selection {"text": …}` files a highlight as though he had made one**, entering at `fileSelection` so the offset, the window reading, the frozen-slot rule and the *already carried* skip all run. It fakes the **reading** and nothing else — it is the only desk-reachable route into the one attachment that is read off the screen. `evals/test_envelope.py` is what it exists for. → journal: *Every selection and every pick says when, and a pick says what it said (2026-09-13)*

## The highlight lands *inside* the sentence (2026-09-14)

- **Every highlight filed mid-dictation is announced to the recogniser as `selected text N`, and
  the words replace the marker at delivery.** The sentence comes back with the paragraph quoted
  where he said it instead of a line under it he has to align by its `mm:ss`. The mechanism, the
  vocabulary and the costs are `ShotMarker`'s — read `.claude/rules/dictation-source.md`, *The
  second kind*. → journal: *The highlight lands inside the sentence (2026-09-14)*
- **The list under the words is the fallback, and it is chosen by the absence of the marker.** A
  highlight whose marker was found is left out of `selectionsClause`; a highlight whose marker was
  lost — masked by continuous speech, filed after the microphone closed, past the tenth — keeps the
  line it always had. Victor: *"în cazul în care markerul nu este detectat în textul transcris, pui
  transcripția ca acum, la final"*. → journal: *The highlight lands inside the sentence (2026-09-14)*
- **Inline text is clamped at the same 400 characters the clause clamps at** (`clampForTerminal`),
  and the outbox still carries the whole of it, plus `selections[].marker` and
  `selections[].inlined` — the one place *why is this highlight not under the sentence* is
  answerable after the fact. → journal: *The highlight lands inside the sentence (2026-09-14)*

## Nothing this app draws is in the picture, and a test says so (2026-09-14)

- **…but all of it is in a Teams/Zoom share since 2026-11-20** (Victor: *"every thing that Walkie
  Talkie draws should be visible in Zoom and Teams screen share"*). `RoomShare` swizzles
  `setSharingType:` so a `.none` outside a shot is `.readOnly`; **every capture this app takes of
  the screen must run inside `ReplyPanel.outOfShot`**, which flips every window to `.none` for its
  length (`screencapture`, the film's `CGDisplayCreateImage`, the ripple's frame, the ChatGPT bar
  probe). A new capture path outside it puts the chip into his pictures. The bullets below describe
  `.none` as it was — today it means *out of my own pictures*. → journal: *📺 Everything Walkie
  Talkie draws is in a Teams/Zoom share*

- **The lightning ring, the drop arrow and the tap ripple are already invisible to every capture**
  — `sharingType = .none` on every panel, re-measured the day Victor asked for them to be hidden
  during the shutter: a control panel at `.readOnly` comes back in the frame and the same panel at
  `.none` does not (`screencapture -x -D`, both displays, macOS 15.7), every window this process
  owns reports `kCGWindowSharingState == 0`, and two real mid-dictation frames have no gold annulus
  at the recorded pointer. **Do not add a hide-and-restore around the capture**: it buys nothing and
  costs a blink of his own UI at the moment the shutter's confirmation is supposed to be drawn.
  → journal: *Nothing this app draws is in the picture (2026-09-14)*
- **`evals/test_capture_decorations.py` is the guard** — it counts the windows each file makes
  against the `sharingType` lines it sets, and `--self-test` proves it fails on a bare panel. A
  guarantee nobody can see is one that lapses silently. → journal: *Nothing this app draws is in the picture (2026-09-14)*
- **`evals/capture-proof/` is the same claim measured on files**, including the film — `ScreenFilm`
  takes its frames with `CGDisplayCreateImage`, a different capture client from
  `/usr/sbin/screencapture`, and until 2026-09-19 the flag had never been checked on that path. It
  holds: four scenes, bound and unbound, **0 ring / chevron / cursor-mark pixels** in a 1200 px box
  around the pointer, and the app's own shot differs from a control frame taken with nothing open
  in **0.0% of its pixels, 0 regions**. Re-run it after anything that moves a panel or the capture
  order; it needs the installed app on 8917. → journal: *The pictures are clean, and it is a
  measurement now (2026-09-19)*
- **What *is* in his frames comes from the other two apps.** Victor Mac and Victor Effects set no
  sharing type anywhere, so the hands-off 🔒 corners, the amber frame, the banners and any effect
  playing from the tablet do land in these pictures. That is deliberate there — an effect nobody can
  screen-share is an effect that is not on the projector — and changing it is a decision for those
  repos, not this one. → journal: *Nothing this app draws is in the picture (2026-09-14)*

## 👆 A wheel click points at the last picture (2026-12-18)

- **The wheel's, never the left button's** (the left click did it for one morning; Victor: *"orice click
  ai, orice mă plimb în aplicație … ajunge la prompt. Nu vreau. … click-ul pe rotiță"*). A prompt's held
  wheel press (Logi mode, `areaPressHeld`) that stays a click: `HotkeyTap.onPointClick`
  gets the press's point **and the click is still replayed to the app** (noon, Victor: *"I clicked … the
  wheel on the retina to close the tab, and you've blocked the event … let the click go through"*), and it is filed as `[📸n👆x,y]` where
  he clicked: `n` the newest picture of this prompt that shows that spot (`AppDelegate.pointedFrame`
  over `frameCoverage`, noted at each picture's **press**), x,y in `screenshot-n-original.jpg`'s pixels.
  It rides the selection slot (`clickSource`, like the typed note). No picture of that screen → nothing.
- Not in a plain dictation (the press passes, as at rest), a film (the click is replayed), Wheel mode
  (the wheel click is the dictation's stop there), or on this app's own windows. A
  second click within 0.5 s / 6 pt folds. Receipt: the shutter's yellow ripple at 0.55× (`markClick`).
- The coordinates stay in the **original's** pixels: 35/35 against 34/35 for the 800 px copy's
  (`evals/click-proof/`). No cut-out per click — it bought nothing.
- **A repeat highlight is only the one filed last** (2026-12-18, `isNovelHighlight`): A → B → A files A again.

## The selection: frozen, and not outliving the dictation

- **No *unconditional* probe at the gesture — reverted the same day it shipped** (2026-09-16). `stashSelection` briefly stashed whatever was already highlighted as the subject, on every destination, and is deleted. Victor: *"să nu mai preia automat selecția la începutul dictării, pentru că deseori rămâne selectat textul care nu are treabă cu ce am spus. Să preia doar textul selectat în timpul dictării."* A highlight left over from something else is not the subject just because it is still on screen.
- **…but a highlight he made five seconds ago is** (2026-09-18). `AppDelegate.probeRecentSelection`, from `dictationBegan`: the probe is back, gated not on what is on screen but on **when he selected it**. `HotkeyTap.secondsSinceSelectionGesture` against `recentSelectionSeconds` (**5**, his number: *"more than let's say ten seconds ago or five seconds ago, five, then not to pick selection"*). A stale highlight leaves no stamp and is exactly as invisible as it has been since 2026-09-16.
- **The recency is measured, never polled.** Three gestures stamp `HotkeyTap.lastSelectionGestureAt`, all in code that already runs on every event: a **left-button release after a >4 pt drag** (already computed for `onSelectionDragEnded`, stamped *above* its `dictating` gate), a **left-up with `mouseEventClickState ≥ 2`** (double/triple click, which selects without moving and so fails the slop test), and **⇧ + arrow / Home / End / Page**, or **⌘A**, on the `keyDown` path. Cost while idle: nothing — no timer, no thread, no AX call.
- **Do not replace it with `AXObserver` / `kAXSelectedTextChangedNotification`.** It is the textbook push answer and it is worse on all three axes: an observer per pid, re-registered on every app switch; a callback on plain **caret moves** in most text views, i.e. once per keystroke all day; and the same blind spot `readQuiet` has — IntelliJ's editor, WhatsApp and Chrome page content do not answer `AXSelectedText`, so they never post the notification either.
- **The probe reads loud (`read()`, ⌘C fallback), on `selectionQueue`, on every destination including the caret.** The stamp has already proved he made the gesture with his own hand, which is the deliberateness the shutter and the drag-release probe pay their ⌘C under; `readQuiet()` alone would miss precisely IntelliJ and WhatsApp, the 2026-09-14 complaint. Nothing waits on the 400 ms — the selection is not read again until the envelope is built.
- **The drag stamp's one false positive is accepted and named:** it says *a drag happened*, not *text was selected*, so dragging a window, a file or a scrollbar within five seconds of starting a dictation can still pick up a stale highlight. The double-click and ⇧-arrow stamps cannot. It is the 2026-09-16 complaint at a small fraction of its old rate, not its elimination.
- **`polledSeen` is reset by `resetPolledForDictation`, not by the watcher's seeding assignment** (2026-09-18). The seed used to be both the reset and the seed (`polledSeen = readQuiet().map { [$0] } ?? []`), which breaks the moment anything else on `selectionQueue` files a highlight before the watcher arms: the assignment drops what the gesture probe just took, and the watcher files the same text again three ticks later — second marker, second line in the envelope, second chip receipt. The reset is keyed to `dictationStartedAt`, so whichever of the probe and the seed reaches the queue first performs it and the other adds to what it found; the seed now **inserts**.
- **The first non-empty read still wins for the whole dictation — it is just never taken at the gesture any more.** `fileSelection`'s `fillsTheBlank` rule (only writes `pendingSelection` while it is still nil) is now the *only* way the slot is filled; `captureContext` still clears it only when a *new* dictation opens. Later probes exist only to fill a blank the first one left.
- **The watcher is seeded with the baseline highlight, or it silently reintroduces the same bug.** `syncSelectionWatch` reads whatever is selected the moment it arms and puts it straight into `polledSeen` (`SelectionCapture.readQuiet()`, off the caller's thread). Without this, a stale highlight held unchanged for `selectionSettleReads` polls "settles" and gets filed exactly as if it had been grabbed at the gesture — the watcher's own 1 s tick would have re-created the complaint on its own. Only a highlight that *changes* during the sentence is ever filed by the poll or the drag-release probe now.
- **Cancel must call `overlay.clearSelection()`** (2026-09-04). `cancelLocalRecording` cleared `pendingSelection` under the lock, but the row is the overlay's own copy and the `🗑️ Cancelled` flash draws *over* the chip; the last highlight sat beside the cursor with no dictation behind it. → journal: *…but it must not outlive it (2026-09-04)*
- **Probes capture `dictationStartedAt` before probing and drop the result if it changed.** `read()`'s ⌘C polls the pasteboard up to 400 ms; the wheel held through those 400 ms is a cancel, and the probe wrote everything the cancel had cleared straight back — a `pendingSelection` riding the *next* sentence. Nil means the sentence ended, a different instant means a new one began; both `fileSelection` and `stashExtraSelection` check. → journal: *…but it must not outlive it (2026-09-04)*

## Do not

- Do not reintroduce the denominator without asking.
- Do not widen the gesture probe back to *whatever is highlighted* — the recency stamp is the whole of why it is allowed back (2026-09-18).
- Do not swap the gesture stamp for an `AXObserver`; it costs more and sees less.
- Do not make the watcher's seed assign to `polledSeen` again.
- Do not port either convention onto the other (image pixels here, global CG points in Victor Mac).
- Do not take the rest of the saving without a harder fixture.
- Do not go looking for tokens in the wording again; they are in the pixels.
- Do not put `[selected: …]` / `[selected 0:31: …]` back, and do not fork the stamp arithmetic between the chip and the envelope.
- Do not call `WindowContext.describe()` while holding `stateLock`.
- Do not hide the overlay's own decorations around a capture — they are not in it (`sharingType`).
- Read `docs/pointer-line.md` before either building the pointer line or re-deriving it.
- Do not post a key into the front app from the shutter (no ⌘C probe) — it closes the tooltip or popover being photographed (2026-10-16).

## Auto-attach: three switches, and the clipboard (2026-10-15, `AutoAttach.swift`)

- **Menu, top level since 2026-12-04: `Capture: anything copied to clipboard`, `Capture: Text Selection`, `Capture: Screen at Start`
  (were `Auto-attach ›` `Anything I Select` / `Anything I Copy` / `Screenshot at Start`, 2026-10-20) — all on by default.** Off means *nothing automatic*: Anything I Select off gates `probeRecentSelection`, the
  watcher, the drag-release probe and `finalSelectionRead`; Screenshot off skips 📸0 (and its ripple)
  but keeps `captureContext`'s booking. **The shutter is never gated** — a press is deliberate.
- **A plain dictation gathers no copies since 2026-11-22** — it can no longer become a prompt (⌃P, 🔼 →
  and 🔼 ↑ do nothing over it: `mouse-gestures.md`, *A plain dictation has a cancel and a stop*), so the
  watcher rides `attachable` again and the bullet below is history.
- ~~**A plain dictation gathers copies too**~~ (2026-10-22 → 2026-11-22, Victor: *"când fac o dictare curată, să preiei
  totuși orice clipboard adun"*) — the one exception to *a plain dictation attaches nothing*: the
  watcher runs on `live`, `fileCopied` asks no `refusesAttachment`. Plain words still go out alone
  (`cleanLine`); the copies ride the sentence once it becomes a prompt (⌃P, 🔼 →, 🔼 ↑), and they
  count as attachments for `aimAtCaret`'s one-way rule. **A copied text lands on the quote row**
  (`setSelection("📋 …")`, flashing yellow) instead of the 1.5 s `📋 …` flash over the whole chip.
- **Anything I Copy polls the change count every 250 ms while `attachable`** (`live` from 2026-10-22 to 2026-11-22; `syncClipboardWatch`,
  `clipboardQueue`), never the ⌘C key — *Copy Image* has none. Skip the relay's own writes
  (`PasteboardTimeline.lastOwnCount`) and its probe's ⌘C (`SelectionCapture.probedRecently`); a new
  synthetic ⌘C anywhere must set that flag too, or its copy files as his. Read only through
  `CopiedItem.read` (off main, `Clipboard` lock, types first, change-count sandwich).
- **Text and files → `[copied at m:ss: "…" from app X]`** (`ShotMarker.Token.copied`, rows in
  `pendingExtraSelections` with source `📋 copied — <window>`, `AppDelegate.copiedWindow`); text
  already carried as a highlight is not filed again. **An image → `screenshot-N`** via
  `ScreenCapture.fileImage`, token `📸N 📋 copied` (`ScreenCapture.isCopied`). Journal: *2026-10-15 —
  📎 Auto-attach*.

## The film's red border (2026-10-08, `FilmBorder` in `ScreenFilm.swift`)

Victor: *"a red border, not any fade, just a plain red border, a few pixels solid, around the screen
recorded, and blinking 50% transparent to 100% opaque"*. 5 pt `systemRed` round the filmed display
(**the one under the pointer, re-resolved every frame since 2026-10-16** — `followPointer`; the border
moves with it via `FilmBorder.move`, and `FilmSheet` aspect-fits frames of different displays), a **hard step** 100 % ↔ 50 % every 0.5 s (discrete keyframes — no
ease), click-through, `sharingType = .none`. Up at `ScreenFilm.start`, down at `stop`, at `discard`
(a cancelled dictation — it stayed up until 2026-10-16) and at the 30 s ceiling.
**A discrete blink needs `keyTimes` = values + 1** (`[0, 0.5, 1]`): with `[0, 0.5]` CA ignores the
animation silently, and neither the border nor the dot blinked until 2026-10-16 (`FilmBorderTests`). Not yet seen in a frame — if `CGDisplayCreateImage` ever draws it, that is the bug to chase.

**`● REC` top-right, like a camcorder** (2026-10-13, Victor: *"the record circles in the corners should
be like three x large and be blinking slowly … say REC … only appear in the top right. To resemble a
VCR camera"*). One 50 pt red dot (42 → 50 on 2026-10-16, *"20% larger"*), a hard step 1 s lit /
1 s dark (`slowBlink` 2 s), `REC` (48 pt monospaced heavy, red, 40 → 48 the same day) steady to its right, a dark 3 pt halo
on both, under the menu bar. The border blinks on its own layer at its old pace. Review:
`FILM_BORDER_PNG=<dir> swift test --filter FilmBorderTests`.

## 🔽 ↑ inside a wheel drag films that box (2026-11-22)

Victor: *"chiar nu se poate să pornesc înregistrarea video localizată așa: dau drag cu wheel la un chenar
și la final, înainte de a ridica wheel-ul, fac gestul de back + swipe up — aceeași combinație ca atunci
când, pe curat în prompting, dau record la tot ecranul. … e complicat să știu că rămân cu record pe zona
PRECEDENT cropuită."* **Supersedes *🔽 ↑ after a wheel crop films that area alone* (2026-11-21)**:
`AppDelegate.filmArea`, `RelayWindow.setAreaFilm`, `GestureHintBar.Stage.areaFilm` and the
`🔴 ✂️` badge are deleted; **outside a live drag 🔽 ↑ films the whole display, always.**

- **The bare 🔽 click does it too, and is the one to use** (2026-12-10, Victor: *"just drag the picture and
  then click the back button … without any gestures to pull up, it's complicated"*): ⌃⌥⌘F6 with the wheel
  still down → `areaFilmFlick(click: true)`, ahead of every other F6 branch (the shutter included). A click
  moves no pointer, so the box ends where the pointer is — no `FilmCorner`. The crop's palm reads `🔽 🔴`
  (`GestureHintBar.filmTheBox`). Log `🎬 🔽 with the wheel down — the box is frozen at …`.
  `HotkeyTapGestureTests.testTheBackClickWithTheWheelDownFilmsTheBox`. **Not made with the real mouse yet.**
- **The countdown** (2026-12-10, Victor: *"show when it's just a few seconds until it automatically stops.
  Count down the seconds"* — his 15:32:10 area film hit the 30 s ceiling unannounced): the last
  `ScreenFilm.countdownSeconds` (5) before `maxSeconds`, every `● REC` (area or display) reads ` 5s` … ` 1s`
  instead of `REC` — three monospaced characters, the badge does not move — and its dot blinks at
  `fastBlink` (0.5 s). `ScreenFilm.tick` → `FilmBorder.countdown` → `RecBadgeView.count`; log `🎬 5s left
  before the ceiling — counting down on ● REC`. `FILM_BORDER_PNG` writes `film-countdown-*.png`.
- **The gesture**: wheel down, drag the box, and with the wheel still down 🔽 (since 2026-12-10, above) or 🔽 ↑ (⌃⌥⌘F4; ✌️ ↑ is the same
  chord). The box ends there and `ScreenFilm.start(area:on:)` films it. **The film only — the box is not
  filed as a picture** (Victor: *"doar filmul"*): no `fileArea`, no `📸`, no cut-out flight. Letting the
  wheel go afterwards does nothing (`area-crop.md`, *The gesture*). A film already running is stopped and
  kept, and the box's starts.
- **Where the box is frozen — `FilmCorner`** (pure, `FilmCornerTests`). The side button reaches no tap,
  only the F4 Options+ posts once it has recognised the swipe, so *when 🔽 went down* cannot be seen. If
  the pointer follows the swipe, the drag's last events are the swipe itself and have been shrinking or
  growing the box upwards. The tap keeps 1.5 s of the drag's points (`areaTrail`); at the chord the corner
  is where the pointer was **before the last upward run**: walking back while the samples go up, within
  1 s, as far as the sample the hand rested on (a gap over 0.12 s). Only a run of ≥ 24 pt, more up than
  sideways, is taken back; a pointer that stood still (the last sample older than 0.12 s) or any other
  shape leaves the box at the pointer. Log `🎬 🔽 ↑ with the wheel down — the box is frozen at x,y (the
  pointer is at x,y; N drag samples)`.
- **A box under 6 pt** (the kit's floor) films nothing: flash `🎬 The box was too small to film`.
  `cropEndsAsFilmUntil` is a 2 s deadline, not a flag, so a crop that never comes back cannot turn the
  next one into a film.
- **The corner hints say it**: while the box is dragged the crop's mouse carries `🔽↑ 🔴` on its body
  (`GestureHintBar.filmTheBox`; not once locked, not over a ⚡ question, not without the mouse); the
  README's *Prompt after a crop* column is gone.
- **`ScreenFilm.start(area:on:)`** is unchanged: the frames are `CGDisplayCreateImage(_:rect:)` of the box
  (the display's own points, top-left origin — `ScreenFilm.displayRect`), the video
  `SCStreamConfiguration.sourceRect` at the box's pixels (even sizes, HEVC), and **an area does not
  follow the pointer** to another display. Log `🎬 recording the area x1,y1→x2,y2 px of display N`.
- **The ring is round the box, not the screen**: `FilmBorder.show(around:on:)` — the same blinking
  5 pt border just outside the box (never over what is filmed), and **one** `● REC` at half size
  (`areaBadgeScale`, `areaBadgeFrame` — 2026-12-10, Victor: *"only display a single REC … if I'm on the
  edge, make it visible somewhere that it fits inside the screen"*; four, or two, until then): above the
  box's top-right corner, else below its bottom-right, else inside it; slid into the visible frame;
  clickable to stop, as ever. `FILM_BORDER_PNG=<dir> swift test --filter FilmBorderTests` writes `film-area.png`.
- **An area film also takes the whole display, once** (2026-12-10, Victor: *"make sure the entire screen
  is also screenshotted once … where exactly am I looking, for more context"*): `startFilm(area:)` fires
  `plusOneShot(cursor: <box centre>, quiet: true)` before the ring goes up — a numbered `📸n` like the
  shutter's, no flash and no echo (`FxHold`). Log `🎬 📸 the whole display beside the area film`.
- **Proven on the app's side only**: `HotkeyTapGestureTests` feeds the tap's own `handle` a wheel drag,
  a pause, 90 pt of swipe, ⌃⌥⌘F4, more drag and the release — the corner is the paused one, no
  `onAreaEnd`, no whole-display film, the release swallowed. **Not proven: the real mouse** — whether
  Options+ emits ⌃⌥⌘F4 at all while the middle button is held, and whether the pointer moves during
  that swipe. No desk route drives the kit's overlay through it either.
- **While any film runs, nothing else is drawn** — `replace-wispr-and-halo.md`, *No effect while the
  screen is filmed*.
- **The envelope names the box**: `Result.area` (display pixels); the short row gains `only the area
  ✂️x1,y1→x2,y2`, the long form a `[The recording is only the area … not the whole display]` row.
- Checked on the desk: `WT_SHOOT_FILM=2 WT_SHOOT_FILM_AREA=1828,437,400,300` (AppKit global points)
  on a secondary DELL — frame 5, the video's frame at 0.5 s and `screencapture -D 2` cropped at
  (100, 380) are the same 400×300 picture.
- **The film's grab no longer deadlocks its stop** (found the same evening): `grab` hops to main
  through `ReplyPanel.outOfShot` (2026-11-20) and `stop()` waits on main for the encoder slots, so a
  tick that took a slot and then waited for main hung both — every `WT_SHOOT_FILM` run, and the app
  whenever a stop landed mid-grab. The tick grabs first, then takes a slot, and drops its frame once
  `ended` is set; the harness runs the main run loop instead of `Thread.sleep`.
- **A stop is finished off main** (2026-11-25, the Fable review): `stopFilm` (🔽 ↑, the badge, the
  shutter, the 30 s ceiling via `ScreenFilm.onCeiling`) ends the film on main at once — `film` nil, the
  border down, `FxHold` released — and `ScreenFilm.stop(completion:)` waits for the video (≤ 2 s), the
  encoder and the sheet on a utility queue; `filmFinished` then files it (row, `🎥` flash). Until then it
  sits in `filmsStopping`, which counts as an attachment, holds the restart and refuses a park.
  **`takeFilms` waits for every film still being finished** before the envelope is built — a film is
  never delivered half-written nor left to land on the next sentence. A film still *running* at the
  sentence's end is stopped there synchronously, as before (the delivery needs it whole either way).

## The film's full-rate video (2026-10-27, `FilmVideo.swift`)

Victor: *"besides the frames, five frames per second, I want also to have an actual video recorded at
full frame per seconds, at the refresh rate of the monitor … a blinking line that didn't show up in
the five frames per second … the agent should be instructed not to open the video … except absolutely
necessary, and prefer to rely on the screenshots or the series of photos"*.

- **`film-<stamp>/video.mov`, HEVC, `minimumFrameInterval` = 1 / `NSScreen.maximumFramesPerSecond`**,
  cursor shown, at the display's pixel size — ScreenCaptureKit's own `SCRecordingOutput` (macOS 15+;
  below it, no video and nothing else changes). Started beside the 5 fps loop in `ScreenFilm.start`,
  follows the pointer with `updateContentFilter` (output size stays the first display's), stopped in
  `stop()` with a ≤ 2 s wait for the file to finalise, dropped with the folder on `discard`, pruned
  with the film (`pruneFilms`).
- **Variable frame rate:** SCK emits a frame only when the screen changes — a still desk at 60 Hz gave
  64 frames in 2.85 s (avg 22 fps). The stream comes up ~0.35 s after frame 1.
- **This app is excluded by the filter** (`excludingApplications: [own pid]`), not by `sharingType`,
  which SCK does not reliably honour: checked on a frame of the first test video, no border, no badge.
- **The envelope names it with a refusal attached** (`AppDelegate.videoNote`, in `filmClause` and the
  footer row): *do NOT open it unless the sheet and the frames cannot answer — something shorter than
  their 0.2 s; then cut only the moment you need with ffmpeg*. The frames stay the film.
- Desk check: `WT_SHOOT_FILM=3 .build/debug/WalkieTalkie`, then `ffprobe` the `video.mov`.

## ⌨️ The keys pressed while a film runs (2026-12-10, `FilmKeys.swift`)

Victor: *"când înregistrezi ecranul video, să preiei și orice tastă apăs … am apăsat Control Spațiu de
câteva ori și pe ecran nu apărea nimica. Agentul trebuie să vadă că eu am încercat să apăs Control
Spațiu."* → journal: *⌨️ The keys pressed during a film travel with it*

- **`HotkeyTap.handle` hands every key-down to `FilmKeys.note` while `FilmKeys.recording`** (from
  `ScreenFilm.start` to its stop / discard / ceiling), before any branch decides the key — a key
  another app takes, or that does nothing, is still listed; while failing open too. Not listed: this
  app's own posts (`backButtonStamp`, `trackpadStamp`, `replayStamp`), the side buttons' ⌃⌥⌘F3…F12,
  bare modifiers, key-ups; an autorepeat marks the press `(held)`. **Under Secure Input no tap sees
  keys**, so a password field's are never there.
- **Named by key cap for a chord** (`⌃Space`, `⇧⌘P`, `⌃C` — US layout table), **by what it produced
  for typing**; typed characters < 1 s apart are one `typed "…"` entry. Times are `m:ss.t` from the
  film's first frame, the sheet's clock.
- **Four places, one list** (`ScreenFilm.Result.keys`): the envelope row — short
  `[🎦1 keys I pressed, at m:ss.t of the recording: 0:01.2 ⌃Space · 0:01.9 ⌃Space]`, long
  `[Keys I pressed during the recording, …]` (≤ 40 entries, then `+N more in keys.txt`); **yellow
  `keys: ⌃Space ×2` in the label strip of the sheet's cell the key led to** (`FilmSheet.write(keys:)`,
  `FilmKeys.perCell`); `keys.txt` beside the frames; and a `mov_text` subtitle track in `video.mov`
  (`keys.srt` muxed by ffmpeg off-thread into a temporary file, swapped in on success — no ffmpeg, no
  track). No keys → no row, no file. **The row is data and self-describing: `AgentRules` is unchanged.**
- **Measured, `evals/film-keys/`** — which channel an agent reads; the numbers are in its README.
- Desk: `WT_SHOOT_FILM=3 WT_SHOOT_FILM_KEYS=1 .build/debug/WalkieTalkie` (⌃⌥J ×3 + `hi`, handed to
  `FilmKeys` — no key is posted). Tests: `FilmKeysTests` (the tap's own `handle` included).
- **Not proven: his real keyboard through the installed tap during a real film**, and whether a
  shortcut another app registered system-wide (⌃Space as macOS's input-source switch) reaches the tap.

### 🖱️ …and the clicks, with where they landed (2026-12-16)

Victor: *"not only record the keystrokes, but the clicks on the mouse, and on what position did I
click, at what point in time … I was clicking right now in a screen and I wanted to tell the agent
that I've clicked here and there and nothing happened."* → journal: *🖱️ A film carries the clicks too*

- **`HotkeyTap.handle` hands left down/up and right down to `FilmKeys.noteMouse`** while a film runs,
  next to the key hook — watched, never taken (`FilmKeysTests.testTheTapNotesClicksAndLetsThemThrough`).
  Not noted: this app's stamped posts, clicks under the trackpad's left ⌃⌥⌘ (`padChordDown` / the
  three flags — gestures), the middle button (the wheel's crop and film gestures), the side buttons.
- **One list with the keys** (`Press.click`, `point`, `end`, `kind`): `left click at 812,440`,
  `⌘ right click at …`, `double-click at …` (a press with `clickState` ≥ 2 folds into the one before,
  same button, < 1 s), `left drag 812,440→900,500` (a left press whose release is ≥ `dragFloor` 5 pt
  away), `left click outside the filmed area` (an area film, the press off its box or display).
- **x,y are the pixels of the `frame-NNNN.jpg` it fell on**, top-left origin (`FilmKeys.framePixel`,
  pure): the display under the press in its own pixels (`CGDisplayCopyDisplayMode` pixel/point ratio),
  or for an area film the box's pixels (`begin(display:crop:)`). Measured at the press, on the tap
  thread — the frame a beat later is the same display, since a whole-display film follows the pointer.
- **Where it shows**: the same row as the keys, worded `keys I pressed and where I clicked (x,y = pixels
  of that frame)` when there is a click (`AppDelegate.filmKeysRow` / `filmKeysNote`); `keys.txt` (its
  header says the coordinates); the video's subtitle track; **the sheet's cell strip** (`clicks: left
  click`, or mixed with keys without a prefix) **and a ring on the cell's thumbnail** where it landed —
  yellow (orange for a right click), a line and a dot to a drag's end (`FilmSheet.write`).
  `AgentRules` unchanged: the row says what it is.
- Desk: `WT_SHOOT_FILM=3 WT_SHOOT_FILM_KEYS=1 .build/debug/WalkieTalkie` adds a left click (1.0 s), a
  right click (1.4 s) and a 120 pt left drag (2.0 s) at the pointer — handed to `FilmKeys`, nothing posted.
- **Not proven: his real mouse through the installed tap during a real film**; no agent eval like
  `evals/film-keys/` for clicks.

## The whole display's `● REC` is top-right only (2026-12-10)

Victor: *"bula aia de rec doar în colțul dreapta sus, nu pe toate patru colțurile. Când înregistrez
ecranul din modul de promptare."* `FilmBorder.badgeOrigins` answers one origin (2026-10-13's place,
2026-10-20's size and click-to-stop). **Supersedes *in all four corners* (2026-10-20) above.** An area's
ring keeps its half-size badges.

## The film's frames wait for the window server (2026-12-10)

`ReplyPanel.outOfShot` set every window `.none` on main and the grab ran the moment it returned, before
the change was committed: the REC border was in **2 of 45** frames of three 3 s desk films
(`WT_SHOOT_FILM=3`, the border's left edge sampled per frame). `CATransaction.flush()` after the flip:
**0 of 75**. This is the *if `CGDisplayCreateImage` ever draws it* of *The film's red border*.
