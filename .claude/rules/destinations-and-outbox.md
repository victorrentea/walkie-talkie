---
paths:
  - "Sources/WalkieTalkie/AppDelegate.swift"
  - "Sources/WalkieTalkie/Outbox.swift"
  - "Sources/WalkieTalkie/SessionLabel.swift"
---

# Destinations and the outbox

Rules for where a dictation goes and when it is written: the held prompt, the outbox line, what happens with nothing bound (no bound prompt; an undelivered prompt is kept — 2026-11-22), the home folder, the clipboard, the send flight and the prompt panel's keys. Full history and reasoning: docs/journal.md — see the sections named after each rule below.

## When the outbox is written

- **Write the JSONL line at delivery, never before — or when the prompt is kept undelivered** (2026-11-22, below: `delivery.to = undelivered`, so it is never a receipt). A relay left unbound all day still leaves no log behind it: a bound prompt does not start unbound, and a caret or plain sentence writes no line. Victor's 2026-08-27 choice stands: *"an outbox filled all day for a watcher that is usually not there is not a feature, it is a log of his private dictation."* → journal: *The outbox half of the 2026-08-27 decision stands*
- **A bound terminal's line is written after the keystrokes, on `.delivered` only** (2026-09-26): `commit` hands the message to `deliverToTerminal`, which writes the row and `lastDelivery` when `TerminalBinding.deliver` answers `.delivered`. A refusal, a dead tab or a failed send leaves no receipt (TR21, TD15, TD16 used to). `session_end` and an unbound non-dictation message still write at `commit` — the outbox is their delivery. **A spawn writes its `spawn:` row when its window is bound** (2026-09-26, TR22: `spawnClaude` → `adoptSpawnedWindow(tty:adopted:)`), and a failed spawn writes none; from the launch to that bind `busy` says `spawning` (`spawnsInFlight`, TD25). Deliveries run on one serial queue, in order. → journal: *Fixes to the test plan's findings, batch 1*
- **The recipient is the terminal latched when the microphone closed** (Victor's Q2, 2026-09-26: *"vechi, ca poate vreau să deschid altă dictare deja"*). `dictationStoppedListening` sets `latch` beside `latchedAtCaret`; `deliver` takes it, `send` puts it on `Message.target`, `commit` hands it to `deliverToTerminal(_:line:to:)`. A bind to B in the settle or under the panel no longer sends A's sentence to B (TD4, TR24, TG19); an unbind does not stop it (TD29) — it goes to A while A lives, else it is kept undelivered (below; *to the caret* until 2026-11-22). `target == nil` (nothing bound at the close — unbound while he spoke) takes the binding at `commit` if one has landed, else it is kept undelivered (*held for the next bind* until 2026-11-22). A sentence with no close on this side (`POST /test/dictation`) is addressed at `send`. `GET /test/state.latchedTarget` shows it (`latchedTargetPending` when it is *the next bind*). → journal: *Fixes to the test plan's findings, batch 2*
- ~~**A terminal gone at delivery → the words are pasted at the caret**~~ (Victor's Q4, 2026-09-26) — **superseded 2026-11-22: kept undelivered, never the caret** (*Nothing bound*, below). The binding still goes. → journal: *A bound prompt needs a bound terminal (2026-11-22)*
- **Shots with no transcript go out alone after 120 s — counted from the stop** (2026-09-26, TL1, TD8). The orphan timer (`orphanTimerFired`) does nothing while the sentence is open, settling or its words are in flight, and re-arms; `dictationStoppedListening` re-arms it from the close. It used to fire 120 s after the *start* and wipe a long sentence's envelope under him (context, selection, markers, `dictationStartedAt`), sending its shots on their own. → journal: *Fixes to the test plan's findings, batch 3*
- **`session_end` is not delivered to terminals.** It is addressed to a watcher and means nothing to a terminal; quitting (✕, menu **Quit**) still writes it, unbinding does not. → journal: *Bound to a terminal: the second destination*
- **Only `commit()` writes the held prompt** — on the countdown running out, a click on the overlay body, or quit. The agent polls the outbox every couple of seconds, so a line already written may already be a tool call in flight; Cancel can only mean something while nothing has been written. → journal: *The prompt is held, not sent*

## Nothing bound: no bound prompt, and an undelivered prompt is kept (2026-11-22)

Victor: *"Dacă n-am niciun terminal legat … nu pot să pornesc o dictare bound. Ideea asta de «bind to send/paste» e stupidă. Să nici nu pornească în modul de bound dacă n-am terminal legat. Și când mi s-a închis terminalul legat în timp ce vorbeam, pot oricum să fac Recover Dictation … dacă mi se închide terminalul legat în timp ce vorbesc, nu trebuie să mi se oprească dictarea, dar când o închid, să mi se spună: terminalul a murit, o poți recupera din istorie."* → journal: *A bound prompt needs a bound terminal (2026-11-22)*. **Supersedes** `holdsForBind` (2026-09-11), Q1 / Q3 (2026-09-26: *held 5 min for the next bind*, a queue, the `📨 N waiting — bind to send` row) and Q4 (2026-09-26: *a dead terminal at delivery → pasted at the caret*). The decisions and strings are `BoundPromptGate` (pure, `BoundPromptGateTests`); `evals/test_gesture_spec.py` pins the wiring.

- **A bound prompt with nothing bound does not start** — `startDictation` asks `BoundPromptGate.start` before anything is parked, flagged or opened: no microphone, no ring, no edge; flash `📍 Nothing bound — hold Left, click Forward to bind the terminal in front` (3 s), log `🚫 bound prompt not started — nothing is bound`. Every route to a bound prompt goes through it: 🔼 → at rest, the wheel (Gestures: Wheel), `POST /test/gesture forward-right`. **A bind still resolving banks the press** (`recordWhenBound`; the bind's landing opens the microphone, its failure drops it with *nothing bindable in front*). ◀️ + 🔼 → and 🔼 → over a reply pop-up bind first, then start — unchanged.
- **What never asks:** the caret prompt (🔼), the new session (🔼 ↑, the wake word), the plain dictation (🔽, right ⌘ ×2), the ⚡ question (🔼 ←), a sentence Wispr's own chord opened (`noteHandStartedAtCaret` → caret). Shutter, area, film and auto-attach run for any open sentence (`hasDestination` is gone — the question is asked once, at the start).
- **🔼 → mid-sentence with nothing bound keeps a caret sentence where it is** — `BoundPromptGate.flip` → `.stay`: same flash, no flip, no stop (it re-bound the terminal bound last from 2026-10-01, `aimAtPreviousTerminal`, and ended the sentence when there was none — both gone). ⌘⌃B mid-sentence still redirects it. A sentence aimed at a terminal goes to the caret on 🔼 → **whether or not that terminal is still bound**.
- **The bound terminal closes (or is unbound) while he dictates: the dictation is not stopped.** Liveness is never polled while a sentence is in the air; shots keep attaching; he ends it himself. Then `commit` → `deliverToTerminal` → `.targetGone` (or, unbound mid-sentence, nobody latched and nothing bound at `commit`) → **`AppDelegate.keepUndelivered`**: the envelope is written to the outbox with `delivery {to: "undelivered", wanted: "terminal:ttysNNN", why}` — so `Prompt History` shows it with its pictures and Copy, and `Paste last prompt` finds it after a restart —, put on the clipboard **again**, and the chip says for 6 s `⚠️ Terminal closed — find the prompt in Prompt History or ⌘V` (`Nothing bound — …` when it was unbound; `No new session — …` when a spawn failed to open). `lastDelivery.to == "undelivered"`. **Never the caret, never a wait for the next bind.** Same ending when the terminal was already dead at delivery. The binding is let go as before (`report`, no second flash).
- **The words are not transcribed again from the menu's `Recover Dictation`** — that row is the *cancelled* take's audio; an undelivered prompt has its words, so its doors are Prompt History, `Paste last prompt` and ⌘V.
- **`.wouldRunAsShell` and `.failed` are unchanged** (their own flash, no row; the binding kept; ⌘V has the prompt).
- **The one wait left for a binding is an *Active Terminals* pick still resolving** (`spawnPickInFlight`, 1–2 s of `osascript`): words that arrive inside it sit in `pickWaiting` and `redirectSpawn`'s answer sends them to the pick, or opens the session they were when the pick fails. No clock, no chip row, `busyWhy` says `waiting for a picked terminal's bind`.
- **Gone:** `holdsForBind`, `hasDestination`, `awaitingBind` / `Held` / `holdForBind` / `releaseAwaitingBind` (and its call in `showBound`), the five-minute expiry and `⏳ held dictation expired`, `📨 held — bind a terminal to send it`, `🎙️ sent — the sentence you were holding`, the chip's `bind to send` destination row and `📨 N waiting` (`heldRow`, `setHeldCount`), 🔼 ↓ on a held sentence (`☠️ Kamikaze — goes with it at the bind`), `GET /test/state.awaitingBind` / `awaitingBindCount`, `lastDelivery.to == "held"`, `aimAtPreviousTerminal`. A restart's `/bind` restore re-binds and nothing more — no sentence can be waiting for it.
- **`syncLocalCapture`'s cost is outside this app** (unchanged): with **Gestures: Wheel** the wheel is the relay's for as long as the relay runs. Unbound, its first click now opens nothing and its double click still opens the new session (`onWheelDoubleSpawn`).
- **Pause never comes back**, and neither does the hold under another name. *"nu mai vreau să am conceptul de pauză"* (2026-09-01). Disconnect is the "hand the mouse back" gesture. → journal: *Pause still does not come back*, *Pause is gone*

## Sentences queue: max 2 in flight, delivered in order (Q12, 2026-09-26 batch 6)

- **A start while the last sentence's words are in flight is queued, not refused** — `startBlocker`
  asks `queueRefusal()`: refused only with **two already in flight** (flash *⏳ Two sentences in
  flight — wait for one to land*, log `start refused — two sentences are already in flight`), an
  engine that is not `queuesSentences` (ElevenLabs, the local model since 2026-10-21 — `whisper-and-corpus.md` — and Wispr Flow since 2026-10-21, its next take recorded by the relay and handed to Wispr when it is free — `dictation-source.md`, *Wispr queues sentences*; unit-tested only),
  a spawn or a film in flight, or within **0.8 s of the stop** (the same click twice).
  `WT_SENTENCE_QUEUE=0` (env / `elevenlabs.env`) puts the old rule back.
- **A sentence the local model is decoding is parked on every engine** (D, 2026-09-28 wave 3 —
  two Wispr Q14 answers were dropped silently when the next sentence closed them): `startBlocker`
  lets the start through when `fallingBack` and `fallbackParkRefusal()` is nil, `startDictation`
  parks it (`queuesSentences || fallingBack`), and `dictationBegan` parks instead of closing (a raw
  chord that skipped `startDictation`). Not parkable (a second one parked, a spawn, a film) → refused
  with the flash *⏳ The previous sentence is still being transcribed locally*. Cases TN4 (Scribe 401),
  TW33 (Wispr NULL row).
- **The mechanism is a swap, not a rewrite.** Every per-sentence field stays where `deliver` / `send`
  read it; `parkLiveSentence()` moves them into the in-flight `Sentence` (`Envelope`:
  `takeEnvelope` / `putEnvelope`, the shutter's under `stateLock`), the new sentence starts fresh,
  and the parked one's answer runs with its envelope swapped back in (`run`, `answeringInBackground`
  — the microphone, the chip's live rows, the halo, the film, `settleGiveUp` and `orphanFlush` stay
  the live sentence's). A new per-sentence field **must be added to `Envelope`**, or the second
  sentence inherits it.
- **Answers find their sentence by take** (`DictationSource.take` / `answeringTake`, set around each
  `didTranscribe` / `didEnd`); the fallback's by `contextSentence`. **Order:** an answer waits
  (`Sentence.waiting`) behind an older sentence in flight and behind a held prompt panel —
  `drainSentences()` at every answer and at `releaseHeld`. A cancel never waits.
- **🔼← = the live sentence**: recording, else the newest in flight — `source.cancelTake(live.take)`,
  not the source's newest upload. When the live one ends, the parked one becomes live again
  (`unparkIfIdle`: its fields, its `Transcribing…` row, its give-up).
- `GET /test/state.sentences` (`{id, state, target, startedAt, take, waiting}`, oldest first),
  `state.sentenceQueue`; cases `evals/plan/cases_queue.py` Q1–Q6. → journal: *batch 6, item 5*

## The envelope: tokens where he made them, a legend under the words (2026-09-19)

Victor's own template, and the shape that ships. Full reasoning: journal, *The envelope becomes
tokens where he made them (2026-09-19)*.

- **Every attachment is a bracket in the sentence**, built by `ShotMarker.Token` and nowhere else: `[📸1]`, `[📸3✂️900,345→2594,574]`, `[selected: "…" from app Chrome]`, `[chrome-selection-1: <its text>]`. `ShotMarker.render` is a lookup into prepared tokens — it decides *where* they go and never what they say.
- **The footer is a legend keyed by those tokens** (`AppDelegate.artifactsClause`): `[📁=<folder>]` once and only when something is in it — the line that *defines* `📁` carries it (2026-09-20) — then a row per artifact. **The plain frames share one `[📸n = 📁/screenshot-n-800px.jpg, or -original.jpg at 3456x2234px]`** since 2026-09-20, measured at 36/36 on naming a frame no row mentions (`at 800px width` dropped 2026-09-29: 12/12 fresh Sonnet/Opus runs still read 800 as the width and derived 450, `evals/envelope-width/`); the `auto` token has a line of its own with **no blank line** under it (2026-09-29); the conditions and the two tests are in `screenshots-and-selection.md`, *The footer folds the plain frames into one row*. A row that carries a clock never folds.
- **An area whose token is in the words keeps its corners there only** (2026-10-07, Victor: *"only the
  first scissors should say [it] … the whole thing is inferable from just the number"*). Its row reads
  `[📸1✂️ = user-selected area between corners (x,y) given in its token, cut out at 📁/screenshot-1.jpg;
  …]`, and two or more such areas (same screen size, no ⇧-drag, `screenshot-n-original.jpg` names) fold
  into one `[📸n✂️ = … cut out at 📁/screenshot-n.jpg; …]`. An area not placed in the words (Wispr) keeps
  the full row with its corners. Not re-measured with `evals/envelope-symbols/`.
- **`auto` marks the frame he did not press for** — `[📸0 auto]`, from `AppDelegate.leading` only. It was the last thing in the envelope a reader had to guess.
- **A token the words could not carry keeps its row and gains `at m:ss`.** Placement needs word timings, so on Wispr Flow (no timings; spoken markers aside — `dictation-source.md`, *Markers*) nothing is inline and the footer is the whole envelope. That is not a degradation; it is the addressing the tokens are an optimisation over.
- **The context frame leads the words and has no cue.** He took it by starting to talk. At the caret there is none at all — that mode takes no context shot, and Victor confirmed it stays that way (2026-09-19). **Superseded 2026-09-23 for the forward click**: its caret sentence is a prompt and carries the whole `terminalLine` envelope, context frame included (`AppDelegate.caretPrompt`); the back click's is the words alone (`cleanSentence`). → journal: *Forward is a prompt, back is plain words*
- **`[Focused window: …]` and `picksClause` are gone**; the application survives only inside a highlight's token, where it says which app the text came *from*. The hint is `[Transcribed in RO or EN by <engine>]` since 2026-10-12 (*"let's call it transcribed in RO or EN, and then you place the name of the engine"* — `AppDelegate.engineName`, the panel's `Engine:` row; it was `[Dictated in RO or EN]`, engine cut for cost on 2026-09-19, back now that the `walkie-inbox` mod hides the footer from the transcript).
- **Measured before shipping** — `evals/envelope-symbols/`, 18 runs, 11 comprehension questions: **Sonnet 33/33 and Opus 33/33** on Victor's template against 30/33 and 32/33 on the envelope it replaces, at **925 characters against 1810**. **Round two, 2026-09-20**, 36 runs over a scene with three plain frames: folding those rows is free (36/36 on naming 📸2's full-resolution file) and costs only the inferred *which frame was automatic*, which ` auto` then answers outright — 78/78 both models, 155 characters less.
- **Number the pictures consecutively as they attach.** Every run of the eval remarked on the gap in the sketch's `📸1 … 📸3`; a hole reads as a picture that was lost.

## What the envelope enumerates (2026-09-13)

- **Three lists, one shape, one clock.** The frames (`shotsClause`), the highlights (`selectionsClause`) and the picked elements (`picksClause`) are each a heading followed by `- ` lines, and every line starts with `mm:ss` from the moment the dictation opened — the same reading a frame already carries in its name. Victor's reason is one sentence: the agent should know *when* in the dictation each thing happened, relative to what he was saying. → journal: *Every selection and every pick says when, and a pick says what it said (2026-09-13)*
- **`Message` carries `selectionAt` and `selectionSource` beside `selection`**, and `extraSelections` is a `SelectionRecord` (`at`, `text`, `source`). New fields beside the old ones, never a new meaning for an old one: `selection`, `selections[].at` and `elements[].text` are documented by name in the `relay` skill and still say exactly what they said. → journal: *Every selection and every pick says when, and a pick says what it said (2026-09-13)*
- **The outbox gained `selectionAt` / `selectionIn`, `selections[].seconds` / `.in`, and `elements[].at` / `.textChars`.** Offsets in the JSON are **numbers**; `m:ss` is for reading, and anything comparing two of them would otherwise be parsing a clock back. → journal: *Every selection and every pick says when, and a pick says what it said (2026-09-13)*

## Scope and focus

- **No typing affordance on the overlay's own surface.** `canBecomeKey` is false (except `RelayPanel.wantsKey` while the transcript is edited) precisely so the overlay can never steal the caret from the app Victor is working in. Delivering into a bound terminal is the opposite gesture: words go somewhere else without the overlay becoming key; `.keystroke` is the one place focus moves, to the target and straight back. → journal: *Scope: dictation helper only*
- **`captureContext` runs before `overlay.setListening(true)` in `dictation.onChange`.** It books the context shot synchronously (`contextShotPending`, so the row says `×1` from the instant it opens, not `×0` for the ~400ms clipboard probe plus a subprocess), and `setListening(true)` zeroes the count — the other order publishes a `×1` into a row about to reset it. → journal: *The recording rows*
- **Every AppKit call in an `ElementPicker` callback needs its own hop to main.** The callbacks run on the listener thread; `overlay.setSpawnDestination` called directly set a window frame off the main queue and took the app down with a `SIGTRAP` inside `NSWMWindowCoordinator`. `captureContext` never had the problem because it already hops. → journal: *What a caret dictation carries (2026-09-08)*

## Home folder (`Outbox.adoptLegacyHome`)

- **`~/.wispr-relay` is merged into `~/.walkie-talkie` on first launch — a merge, not a rename.** It holds the voice corpus, 300 MB of Victor's own speech paired with transcripts. The VS Code extension and the skill's `install.sh` create `~/.walkie-talkie/ide/` with `mkdir -p` before the first renamed relay runs, so a rename-if-absent would have skipped itself forever. Each entry moves only when the destination has none of that name, directories on both sides merge one level down, nothing is overwritten. → journal: *The rename, and the two places the old name survives*
- **`--home` skips the merge, checked rather than assumed** — without the guard a test instance drags the real corpus into a scratch directory. → journal: *The rename, and the two places the old name survives*
- **`IDEBridge` reads both registries** (`~/.wispr-relay/ide/` and `~/.walkie-talkie/ide/`): an extension host keeps the code loaded when its window opened, and a window not yet reloaded would fall back to a blind paste. → journal: *The rename, and the two places the old name survives*
- **The bundle id stays `ro.victorrentea.wispr-relay`** (with it the Caches path and queue labels): macOS keys Accessibility, Screen Recording and the microphone to it. → journal: *The rename, and the two places the old name survives*

## The clipboard holds the finished sentence (Q17, 2026-09-28)

Victor: *"întotdeauna la finalul dictării cu walkie-talkie să rămână în clipboard ce s-a dictat …
scriem în clipboard la final promptul sau dictarea curată, indiferent ce și cum."* → journal:
*Wispr as engine: decisions Q14–Q23*.

- **At the end of every dictation the final text is written to the pasteboard** — whatever the
  engine (Wispr, ElevenLabs, local, the local fallback) and wherever it went (bound terminal, spawn,
  caret, a prompt kept undelivered, a panel sent after an edit): the **prompt envelope**
  (`terminalLine`, byte for byte what the agent received) for a relay sentence, **the clean words**
  for a plain one (the back click, right ⌘⌥ held). One call site at the end of delivery, never
  per destination.
- **The previous clipboard is never restored.** The sentence is always one ⌘V away; that is the
  feature (W5 argued the other way and was overruled).
- **Wispr's own clipboard dance comes after ours** (W8: Wispr writes its text ~30 ms before
  `formatted` and restores the old clipboard ~250 ms later, even when its ⌘V is dropped), so on a
  Wispr sentence the write is re-asserted once Wispr's restore has passed.
- **⌘⇧P is gone** (and ⌘⌃P before it). Nothing re-pastes: ⌘V does. The chip's row after a delivery
  names **⌘V** (`PasteHint`). Do not bring a re-paste key back — the clipboard holds the sentence.
- **A cancelled dictation writes nothing** — there is no finished text; *Recover Cancelled
  Dictation* is that case's door. **A cancelled prompt panel does** (its words are finished text):
  the envelope goes on the clipboard and the hint follows.
- **One door: `AppDelegate.holdOnClipboard(_:why:)`** — called from `commit` (every relay sentence,
  bound, spawned or about to be kept undelivered — `keepUndelivered` writes it **again** at the
  failure, since a newer sentence may have replaced it), `pasteText` (every caret sentence), the two *the source
  inserted it itself* branches of `deliver`, and a cancelled panel. Log line `📋 N chars on the
  clipboard — <why> (Q17)`; `GET /test/state.pasteboard` shows the write as `writer: walkie`.

## The held prompt

- **Hold for `minHold`–`maxHold`, scaled by word count** (the journal records 3–5 s; `AppDelegate` currently reads `minHold = 4.0`, `maxHold = 7.0` — the constants are the source of truth), behind a **Cancel** button bottom-right. → journal: *The prompt is held, not sent*
- **Stamps are m:ss from the moment the dictation opened, drawn on the frames** (`AppDelegate.shotStamps`, `RelayWindow.layoutShots`, since 2026-09-02) — a dark pill in the thumbnail's left corner, 10pt semibold monospaced digits. Wall-clock does not locate a moment *inside* the message. → journal: *The prompt is held, not sent*
- **The context screen is counted but not stamped**: `shotStamps` gives it an empty string, not a missing entry, so stamps stay index-aligned with the frames. → journal: *The prompt is held, not sent*
- **Count from `pendingScreen` + `pendingShotOffsets`, never from `attached`** — the screen travels in its own outbox field, so `attached` prints a total one lower than the `📸 ×N` he watched climb. The `🎙️ sent + N 📸` flash counts the same way. → journal: *The prompt is held, not sent*
- **Sample offsets at the gesture** (`plusOneShot`'s `takenAt`): `screencapture` returns a subprocess later, and a second of drift is a whole sentence. → journal: *The prompt is held, not sent*
- **Ordering is preserved**: a second dictation arriving mid-countdown releases the first before displaying itself. → journal: *The prompt is held, not sent*
- **Under Autosend, the pointer on the panel stops the clock** (2026-09-23, *"să se oprească din trimitere până când iau mouse-ul de pe el"*): `RelayWindow.syncHoverPause`, autosend only, and **leaving restarts the hold whole** — resumed, a hover begun at 0.9 s would send the instant he let go. Read from `panel.frame` vs `NSEvent.mouseLocation` on every hover edge and countdown tick, ignored for the 0.25 s unfold (the panel swells out of the cursor). The hint row says `⏸ Paused — ⏎ to send, ⎋ to cancel`; shot `prompt-autosend-paused`.

## The send flight

- **A plain white outline, from the panel onto the terminal, 0.55 s** (2026-09-23, evening). The destination terminal's own picture rode this flight for one morning (`BindFlight.windowPicture`, a window-id grab) and was taken out the same day — Victor: *"shouldn't be an image. It should just be a plain border because taking screenshots of the screen is not robust … Move from that panel into the terminal"*. The **spawn** flight is the same outline, from the panel to the new window (`outlined: true`, no `picturing:`); with no panel it grows out of the chip. Do not put a picture back on either.
- **Re-resolve the destination, never remember it.** `Target.sourceFrame` is stale after any drag; ask `terminalWindowFrame(tty:)` for the window showing the bound tty *now*. → journal: *The send flight (2026-09-04)*
- **No flight for IDE and keystroke targets** — nothing outside those apps can name their window's frame honestly. → journal: *The send flight (2026-09-04)*
- **Hold the dialog for the flight, and release it at once on every path with no flight.** `resolvePrompt` holds the panel on every send, `sendFlight` schedules the fade `spawnPanelFadeDelay` later; an IDE or keystroke target, a window that could not be found, a send with no panel behind it must release immediately — a dialog waiting for a flight that never comes is a dialog that never closes. A cancel (the 🗑️ row) does not fly; Replace Wispr holds no prompt. → journal: *The send flight (2026-09-04)*

## ⏎ and click-to-edit

- **⏎ sends, swallowed in `HotkeyTap` (`promptHeld`, `onPromptEnter`), bare only, and only while a prompt is up.** ⌘⏎ and ⇧⏎ belong to other people; outside the hold window the key is untouched. → journal: *⏎ sends it, and clicking the words edits them*
- **Only the words are editable** (`promptWords` / `promptExtras`, `showSentPrompt` takes raw `words:`); if the two do not agree the text is not editable. → journal: *⏎ sends it, and clicking the words edits them*
- **The clock stops in the field and restarts whole on leaving.** Clicking outside the panel counts (a global mouse monitor armed only while editing). → journal: *⏎ sends it, and clicking the words edits them*
- **`RelayPanel.wantsKey` gates `canBecomeKey`, and `.nonactivatingPanel` keeps the terminal frontmost.** Handing the keyboard back is `orderOut` + `orderFrontRegardless`. → journal: *⏎ sends it, and clicking the words edits them*
- **`PromptField` is one view, not a label swapped for a field, and its `mouseDown` override is load-bearing** — a label swallows the click, so before it clicking the words reached nothing. → journal: *⏎ sends it, and clicking the words edits them*

## Do not

- **Do not reintroduce pause**, nor the hold for a bind (`holdsForBind` / `awaitingBind`, removed 2026-11-22) under any name or tick. → journal: *Pause still does not come back*, *A bound prompt needs a bound terminal (2026-11-22)*
- **Do not reintroduce a typing affordance** on the overlay's surface. → journal: *Scope: dictation helper only*
- Do not write the outbox line before delivery (the `undelivered` row is written when delivery has failed), do not paste an agent's envelope at the caret as a fallback, and do not hold a sentence for a later bind.

## The agent answers a dictated question beside the pointer (2026-10-07, `ReplyPanel`)

**Its name is the reply pop-up** (2026-10-08, Victor: *"Let's call it reply pop-up. Make sure we align
the terms on this"*) — not *answer panel*; logs say `💬 the reply pop-up's …`.

- **Name = in front, 📍 = bind** (2026-10-08, *"if I click the name … it's not rebind … it brings in
  front the wrong terminal … the new icon … next to the death face … would rebind me, but it only
  displays if I'm not already bound to that terminal … the [pin] that shows caret"*). A click on the
  name brings that terminal forward where it is (`ReplyPanel.onRaise` → `resolve(tty:)` →
  `bringToFront`), binds nothing. **📍** (`Glyphs.mapPin`, drawn) sits left of ☠️, only when Walkie is
  not bound to that tty (`ReplyPanel.isBound`); it binds with the border flight (`onBind` →
  `rebindFromMenu(fly:)`). The bullets below that say the name binds are superseded.
- **Name and walkie both bring the terminal to the pointer** (2026-10-29, Victor: *"mi-aduce
  terminalul fix unde e mouse-ul … topmost și exact unde este mouse-ul meu"*). Supersedes the name's
  *where it is* above and the walkie's *centred on the Retina* below: both clicks →
  `ReplyPanel.onPresent` → `TerminalBinding.presentAtPointer` — the Terminal.app window centred on
  the pointer, size kept (shrunk to the pointer's screen), slid back inside its visible frame, raised
  at once, nothing bound. Not a Terminal.app tab (IDE, tmux) → `bringToFront` where it is.
  `ReplyPanel.onRaise` is gone. Log `🪟 ttysNNN centred on the pointer (x, y) on <screen> …`.
- **The pop-ups survive a restart** (2026-11-21, Victor: *"în momentul în care restartez Walkie
  Talkie, trebuie să restabilești coada de mesaje de pop-up … Tocmai am pierdut un mesaj"* — an answer
  shown 3 s before `relay-restart.sh` went with the process). The agent answer on screen and the queue
  behind it are `~/.walkie-talkie/reply-queue.json`, rewritten at every change (`ReplyPanel.saveQueue`);
  2 s after launch `ReplyPanel.restore()` shows them again, in order. ⚡ quick answers are never kept.
  Log `💬 N reply pop-up(s) from before the restart — shown again`.
- **…and the reply pop-up's terminal slides there, linear, 0.5 s** (2026-12-16, Victor: *"slide over fast in
  less than a second from whatever it is on the other monitor into the screen without any acceleration, just
  linear, half a second, get under my mouse"*). `presentAtPointer(tty:slide: true)` — the pop-up's name and
  walkie only (`ReplyPanel.onPresent`); the folder menu's 🤲 and the 💀 resume still jump. The AppleScript
  shrinks it in place if it must, selects the tab and raises it where it is, answering `ok ox oy x y`; then
  `slide` moves the AX window (`kAXPosition`, picked by its old top-left) at ~60 Hz, each step's place read
  off the clock (`slideSeconds` 0.5), the last step exact. AX refusing a move → `set bounds` at once. Log
  `🪟 ttysNNN centred on the pointer …, slid from (x, y) in 0.5 s, …`.
- **That click drops the same terminal's waiting answers** (2026-11-13, Victor: *"the terminal did
  come forward. The reply did remain on the screen. It should hide once the respective terminal pops
  under the mouse"*). The pop-up had closed; the session's second answer, queued behind it, opened
  over the terminal he had just brought up (log 18:26:13). `ReplyPanel.forget(tty)` before `close()`,
  on the name and the walkie; other sessions' answers still come up. ✕, 📍, ☠️ and 🔼 → keep the
  queue. Log `💬 N waiting answer(s) from ttysNNN dropped — its terminal is in front`.
- **The name, the 📍 and the ☠️ say what they do, above them, on hover** (2026-11-03, Victor: *"la hover pe numele titlului sesiunii să-mi apară un tooltip mic: Bring forward"*, *"pe iconița roșie să zică tooltip Bind"*, *"tooltipurile să apară deasupra buton/titlu, ca altfel vin sub mouse"*, *"tooltip pe rip: kill session"*). `Bring forward`, `Bind`, `Kill session` (`The terminal died already` on a 🪦, drawn under it until this day). Drawn, because an `NSView.toolTip` never shows on a panel of an inactive app; in a child window of the pop-up (`ReplyPanel.hintWindow`, never hit), because the header sits at the top edge and a label inside the pop-up could only go under it, where the pointer's arrow covers it. Under the control only when the screen ends above it. The walkie and the ✕ have none. Desk: `POST /test/quick {"hint": {"on": "name" | "pin" | "skull", "hold": true}}` runs the control's own `mouseEntered` (and `mouseExited` without `hold`); the real mouse is not moved.
- **🔼 → over the pop-up answers its sender** (2026-10-09, Victor: *"If I do the gesture for … bound
  prompting while my mouse is over the tooltip with the reply … close the bubble … first rebind me to
  the sender terminal, just like if I would press the pin button … an easy way to chat back with the
  agent"*). `onForwardRight` at rest (nothing listening or recording) with the pointer over the pop-up
  (`ReplyPanel.ttyUnderPointer`, frame + 8 pt) → `AppDelegate.replyBack`: the pop-up closes, the 📍's
  bind runs (`rebindFromMenu(fly: true, then:)`; skipped when already bound to that tty) and the bound
  prompt opens once the bind lands. A sender gone → `⚠️ no terminal on …`, nothing opened.
  Mid-sentence the gesture keeps its flip. Log `💬 🔼 → over the reply pop-up — …`.
- **🔼 → over the pop-up dissolves it to the right** (2026-10-09, Victor: *"swipe to right, fade out,
  and then in the same time turn into pieces … something to suggest that I took my focus and send it
  to it"*; then, over a 9-column burst that flew 320 pt with spin: *"I don't want to make it an
  explosion, more of a dissolve effect, in smaller pieces"*). `ReplyPanel.shatter` renders the
  pop-up's layer into an image; `ReplyBurst` cuts it into 8 pt grains (pixel-snapped, no edge
  antialiasing — fractional edges drew a grid), each starting at its own moment (left edge first plus
  a random scatter, ≤ 0.3 s), easing in, drifting ≤ 70 pt right and a little up, shrinking to 0.3 and
  fading, 0.75 s in all. Timer-driven (`apply(u)`), so `REPLY_BURST_PNG=<dir> swift test --filter
  ReplyBurstTests` renders it at six moments. Only `replyBack` dissolves; ✕, 📍 and the name still
  just close.
- **The ⚡ follow-up dissolves into the left edge's question marks; a session's pop-up goes in TV snow**
  (2026-12-03, Victor: *"nu niște semne de întrebare roșii, ci același semn … din efectul de edge din
  partea stângă … să se dizolve în semne de întrebare"*; and for an agent's pop-up *"purici albi și
  negri, ca un televizor vechi când pierde semnalul … să meargă cu sunetul"* of the bound start).
  `ReplyBurst.Style.questions` (1.45 s): the grains shrink in place while CALayer dots in
  `v7_palette`'s colours leave from them (≤ 70 pt away, left first) and gather into `markCount` marks
  (one per ~140 pt, 2…7, ~85 % of the pop-up's height) drawn with `v7_qmark` and its five cuts —
  `ReplyBurst.qmark` is the shader's SDF in Swift, keep them in step; ≤ ~1600 dots, ~3 pt apart; the
  marks ride right/up and drop their dots one by one. `.snow` (0.65 s, `replyBack`): the picture in
  ~6 pt lines torn sideways (≤ 16 pt, in runs), snow (8 pre-rendered frames, ~1.5 pt fleas, the
  pop-up's own alpha, a band or two lighter/darker each) over it from 0.03 s, full by 0.23 s,
  fading from 0.42 s — about the bound squelch (`chat-voice-on.wav`) that plays as the mic opens.
  The red ❓ emoji (2026-10-22) is gone; `.dissolve` is now unused by the app.
- **⚡ The answer opens under the pointer and glides to the top-right only when the web is searched**
  (2026-12-04, Victor: *"când întreb întrebarea, dialogul să rămână unde e mouse-ul, în față, vizibil …
  dacă modelul hotărăște să dea pe Google căutare, atunci să gliseze … în colțul dreapta sus, unde
  rămâne până răspunde … când e o întrebare pe care răspunde din training data, să nu alerg după
  ea"*). **Supersedes *opens at the top-right* in the next bullet**; `corner`, *always on the Retina*
  and `homeQuick` (a link clicked) stand. `present` puts a ⚡ pop-up at `origin(for:at:)` like an
  agent's; `askQuick`'s `Checks.step` — the first `WebSearch` / `WebFetch` / transcript read any
  check or 🪏 researcher takes — calls `ReplyPanel.glideToCorner(question:)` **once a question**
  (`glided`): size kept, the pop-up's picture slides to `corner` in `glideSeconds` 0.45 s, ease
  in-out (`flyHome`). Not now, asked again at the next step: the button is down on its words, or
  its ⌨️ field has text. Never: zoomed by the wheel, already there, another question's pop-up. A
  process started is not a search: the web worker is up from the question on, and nothing moves
  until it calls a tool. The one a restart puts back still opens at the corner
  (`quickOpensAtCorner`). Log `💬 ⚡ the web is searched — the pop-up glides to the top-right`.
  **Not seen on a screen yet** — built and unit-tested only (`QuickStopTests.testTheCornerIsTheTopRight`).
- **⏹ stops the web search and the review, the answer stays; 🪏 more goes on** (2026-12-04, Victor:
  *"să pot să dau stop și să opresc și căutarea în curs și review adversarial, când îmi e suficient
  răspunsul din training data-ul lui. Apoi să pot să apăs Dig more ca să continue căutările"*).
  `ReplyPanel.stop` — a `⏹️` link (`walkie-quick:stop`) at the end of the footer while a step
  still has its running dots (`compose`'s `running`), the glyph alone (the footer has no room for
  a word), tip `Stop the web search and the review — the answer stays`. `onStop` →
  `QuickAsk.cancel`, the running steps read `stopped` (`QuickAsk.stopped`, pure, `QuickStopTests`),
  `finishLive` (the left edge's marks drain). **What 🪏 more does next depends on when he stopped**:
  before this round's web answer (`resumable`) it runs **the same round again** — round 1:
  `QuickAsk.recheck` (a cold web check, then the review); a dig round: the same team — offered
  whatever `lastRound` says, tip `Continue the web search`; after the web's answer (only the review
  cut) it is the next round as before, none after the last. `runID` (raised by every ⏹ and 🪏 more,
  it replaces `mine == round`) keeps a stopped run's late callbacks from painting. The ✕ and 🔼 ←
  still stop *and* close. **No desk route clicks it by name** — `POST /test/quick {"link": {"index",
  "click": true}}` on the footer's last link does. Not seen on a screen yet.
- **⚡ The answer opens at the top-right, not under the pointer** (top-left for its first hour; 19:26 Victor: *"în colțul dreapta sus, nu stânga sus și tot acolo să se contragă"*) (2026-12-03, Victor: *"să apară
  ordonat stânga sus, pentru că atunci când caut pe Google să nu fie nevoie să-l mut eu acolo. Și să
  curgă după aia natural în jos"*): `ReplyPanel.corner` — 24 pt in from the right, 20 pt under the top, **always on
  the Retina** (`CaretHalo.retina`; the pointer's screen only with the lid closed — same evening, *"să
  fie mereu cumva pe retina"*); `live` keeps the top edge, so it grows down. It zooms in from that corner.
  Agents' pop-ups still open under the pointer. **A link clicked on it sends it home** (same evening,
  *"să se micșoreze la loc la dimensiunea inițială cu fontul mic, în colțul de unde a venit"*):
  `homeQuick` — the wheel's zoom undone (first notch's scale), back to `corner`, a snapshot flying
  there in 0.28 s over the rebuilt pop-up; already home at its size → nothing.
- **The ⚡ thread survives a restart** (2026-12-03 — a deploy wiped a 4-turn thread 16 s after its
  answer: the restart gate waits for dictation, not for reading). `<home>/quick-thread.json` holds the
  turns (`QuickAsk.Turn` is `Codable`, with its pop-up `label`), saved 0.5 s after each change and at
  quit with `shownAtQuit`; at launch the turns come back and, if the ⚡ pop-up was up at quit ≤ 30 min
  ago, it reopens on the last answer — so 🔼 → over it follows up with the whole thread. **An agent must
  never `POST /test/quick` while Victor is using ⚡** — it replaces his pop-up and starts a new thread.
- **☠️ blows the pop-up up from the skull** (2026-10-14, Victor: *"the dialogue should explode …
  breaking down into pieces and exploding out"* — the explosion he refused for 🔼 → is what he wants
  for a kill). `ReplyPanel.shatter(.explode(from: skull centre))` → `ReplyBurst.Style.explode`: the
  picture cracks into triangles on a jittered grid (cell ≥ 30 pt, ≤ ~90 cells; each shard its own
  clipped image grown ½ pt so no seam shows — a layer mask would not survive `render(in:)`); a
  radial white→orange flash at the skull (~0.22 s); each shard leaves when the blast front reaches it
  (dist / 2600 pt/s), ≤ 1900 pt/s nearest fastest, ±0.6 rad off its ray, drag 1.9/s, gravity
  900 pt/s², spin ≤ 12 rad/s, 1 → 1.25 scale, fading over the second half of 0.9 s. Its window
  overhangs the pop-up 520 pt each side, 320 above, 720 below. A 🪦 (dead) click does nothing, so
  never explodes. `REPLY_BURST_PNG` renders it too (`blast-*.png`).
- **The wrong terminal came forward because AX's focused window was stale**: `raise(pid:)` raised
  `kAXFocusedWindow` right after AppleScript put the tab's window at index 1, which can still be the
  previous key window. `bringToFront` and `presentOnRetina` now answer the window's top-left and
  `raise(pid:windowAt:)` raises the AX window at that `kAXPosition` (focused one only when none matches;
  log `🪟 no window of pid … at (x, y)`).

Victor: *"when I am asking directly a question … the agent is able to reach me back … a bit of a
panel that appears next to the mouse carrying the response … super important to be brief"*, then
*"if my mouse doesn't move, that should don't start any timer … having an X icon in the corner for
me to dismiss it explicitly"*.

- **Only a prompt with a `?` asks for it** — `terminalLine` adds `AppDelegate.questionHint`,
  `[If I asked you a question, also run: walkie-reply "<the answer in ≤2 short sentences>" [--image <path> when a small picture says it better]. Only to answer me — never to ask me something, never to report work done.]`, after
  `[Dictated in RO or EN]`. Every other prompt pays nothing. **Narrowed 2026-10-08**: an agent
  answered *"E oare posibil?"* (a request) by doing it, then `walkie-reply "Gata: …"` — Victor: *"nu
  că au terminat … un pic abuz"*. Then, the same night: *"exclusiv când eu întreb ceva. Atât … Niciodată
  să nu fie folosit ca să mă întrebe Claude pe mine ceva"* — **only the answer to his question; never
  a question for him, never a completion notice.**
- **Since 2026-11-12 both hints ride only to an agent that does not hold `AgentRules`** (Victor:
  *"you're shoveling a lot of tokens in every of your injected text … Everyone should know this
  instruction … Walkie Talkie should have an installation process"*). `AgentRules.install()` (launch)
  writes `~/.walkie-talkie/agent-rules.md` and a marked block into `~/.codex/AGENTS.md` and
  `~/.copilot/copilot-instructions.md`; the `walkie-inbox` mod adds the file as a system-prompt
  section (`prompt.compose`) and reports `rules: N` in its `.alive` beat. `commit` asks
  `AgentRules.known(onTTY:)` (a spawn: `knownForSpawn`, the mod's `agent-rules.claude` stamp) and
  `terminalLine(m, rulesKnown: true)` leaves `questionHint` and `dictionaryHint` out; log `📜 short
  envelope`. Unproven (caret, IDE chat, held, older mod, other program) → the clauses below, as before.
  A change to the rules' text raises `AgentRules.version`. Tests: `AgentRulesTests`, the mod's `split.test.ts`.
  **v2, the same evening** (Victor: *"se mai poate scurta ceva?"*): with `rulesKnown`, `dictatedHint(short:)`
  writes `[dictated 💻 · 🎤]` (the engine name's leading icon, the mic's glyph; `[dictated]` with neither)
  and `artifactsClause(short:)` writes no row for a plain frame under its standard name — the rules
  say `📸n` = `📁/screenshot-n-800px.jpg`. Caption rows (`[📸1 at 0:04]`), areas, picks, films: unchanged.
  The mod reads both rows (`WALKIE_CLAUSE`, `engineIcon`, `micIcon`). Eval: `evals/agent-rules/`.
  **v3, 2026-11-13** (Victor: *"compress the suffix … eval it trying to minimize its length after adding
  stuff to global rules"*): the rules explain `📸n✂️` (corners in `-original.jpg` pixels, cut-out
  `screenshot-n.jpg`, `moved to`), `🎦n` (sheet, `frame-NNNN.jpg`, the video refusal) and the
  selected/copied/typed rows; `artifactsClause(short:)` writes **no row** for an area whose token is in
  the words and the **bare token** for one that is not, one `[🎦1 = <dir>/<sheet>, 12s, 60 frames, video
  x.mov]` row per film, and `terminalLine` drops `filmClause`. `rulesNeeded(m)` asks v3 only of a message
  with an area or a film (`AgentRules.needed`), v2 otherwise. **The caret prompt gets it too**:
  `caretPromptLines` renders both, `deliverCaretPrompt` picks after finding the tty (Claude prompt in
  Terminal / VS Code, else `focusedTTY()` — a Codex/Copilot tab); log `📜 short envelope at the caret`.
  **Copilot gets `AgentRules.replyNudge`** (`[a question → walkie-reply]`) as the last row under a `?`,
  bound or at the caret (`nudgesReply(onTTY:)`): 29/30 with it, its picture questions 1/9 without.
- **Every dictation also carries `AppDelegate.dictionaryHint`** (2026-11-09, Victor: *"când modelul
  este 100% sigur … că mesajul dictat conține un cuvânt greșit … Claude să poată adăuga în
  dicționarul folosit de Walkie Talkie … inclusiv în Wispr Flow Dictionary … să fie în sync"* —
  "Wispr Flow" had come out "Whisperflow"): the agent runs `walkie-dict add "<right>" --heard "<as
  transcribed>"` (`helpers/walkie-dict`, linked into `~/.local/bin`), silently. It writes
  `~/.walkie-talkie/vocabulary.txt` (the ✍️ editor, at once) and Wispr's `Dictionary` table
  (personal team id, `source = manual`) — Wispr's own `syncDictionary` pushes a row its server lacks,
  at Wispr's start or a Hub dictionary action, and only then does the running Wispr use it. `walkie-dict
  sync` is a three-way merge against `~/.walkie-talkie/vocabulary-sync.json` (adds and deletes travel
  both ways; Wispr's auto-learned `user_edits` rows and snippets are never pulled);
  Victor Mac runs it every 10 min (`WalkieDictSync`, its `docs/walkie-dict-sync.md`; a LaunchAgent for one hour before that) — the dependency points that way only. Writing that table is not
  the forbidden *Wispr database as a recogniser* (`whisper-and-corpus.md`): nothing is read back as
  words. The ⚡ quick question drops the hint with `questionHint` (no tools there).
- **Not when the sender is the terminal in front** (2026-10-13, Victor: *"if I'm focusing the window,
  don't use the reply pop-up"*): `POST /reply` asks `TerminalBinding.focusedTTY()` (Terminal.app's
  focused tab when Terminal is frontmost, or VS Code's terminal holding the caret) and, when it is the
  answer's tty, shows nothing — the agent's answer is already on screen there. Answers `200 {shown:
  false, reason: "sender in front"}`; log `💬 answer from … not shown — ttysNNN is the terminal in front`.
- **Every corner resizes it** (2026-10-09, Victor: *"make the dialog window … resizable by the right
  or left bottom corner? Actually all the corners … in case there's a longer response"*): a press
  within 12 pt of a corner (`ReplyRoot.Grip`, the system's diagonal resize cursor there — macOS 15's
  `NSCursor.frameResize`) is tracked by the window (`trackEvents`, the content is rebuilt at every
  step) and the opposite corner stays put; ≥ 240 × 90 pt. `maxChars` 400 → 4000. *Superseded
  2026-10-23: no corner resizes it, the size is the words' — below.*
- **Never cut, never resized by hand: the pop-up is always its words' fitted size** (2026-10-23,
  Victor: *"niciodată să nu poți să dimensionezi dialogul în așa fel încât să trunchezi răspunsul.
  Mereu să facă fit"*, then the same evening: *"nici nu nevoie de redimensionare acelui dialog. Nu
  are sens … dau scroll wheel și ăsta mărește cu tot fereastra, cu tot cu text … fereastra trebuie
  să conțină întregul răspuns … să facă mai lungă fereastra în jos"*). **The corner drag is gone**
  (and `POST /test/quick {"resize"}` with it). The size is `baseWidth × scale` wide and exactly as
  tall as the words wrap to (`ReplyPanel.build`), growing down; only the wheel changes `scale`.
  `ReplyPanel.fit` keeps it on the screen: wider than the visible frame → smaller; taller → smaller
  while zoomed, else `baseWidth` +15 % (from 428) — the 45 % height cap and its scroller are gone; a
  scroller is left only when the whole screen width cannot hold the answer. A streaming ⚡ answer is
  re-fitted at every word and moved, not cut, to stay on screen (`onScreen`). **Corners rounder**:
  radius 16 × `scale`, 10 until then.
- **🪏 dig more digs for new information, not a second confirmation** (2026-10-23, Victor: *"nu
  doar să îmi susții sau să-mi infirmi … ci să cauți cumva mai profund, mai multe surse, nu doar cu
  scopul de a valida informația, ci de a mai aduna alte informații noi"*). `QuickAsk.morePrompt`
  asks for what the answer does not say yet (details, numbers, causes, context, exceptions, recent
  changes) from sources other than the ones used, and both it and the review after it
  (`digReviewPrompt`) write at `digCiteFormat`'s length — the question in one sentence, then the new
  findings, at most six sentences — not the first round's one sentence + one fact.
- **🪏 more is a team: 4 Sonnets, then 8, then no more** (2026-11-19, Victor: *"when i click dig
  more, dispatch 4 sonnets agents to research this topic thoroughly then merge their results. If I
  click dig more again, dispatch 8. 3rd time is not possible"*). `QuickAsk.more(agents:)` starts
  `diggers(round:)` researchers (`WT_DIG_MODEL` `sonnet` at `WT_DIG_EFFORT` `medium`, ≤ `digTimeout`
  180 s), each in one `digAngles` direction (official, recent, the other side, own words; then
  numbers, practice, background, depth), all on the same brief; the quick model (medium effort)
  merges the reports that came back (`mergePrompt`, renumbering the sources), then 😠 reviews as
  before. The footer counts them back — `🌐 4 × Sonnet digging 2/4…` → `merging…` → `🌐 Internet ×2 ·
  4 × Sonnet`; the link is offered only while `round < QuickAsk.lastRound` (3). Measured on the desk
  (JWST cooling): 4/4 back in 39 s, 8/8 in 60 s, each round reviewed ~50 s later; every researcher's
  sites join the trail.
- **Pictures ride the answer** (2026-10-09, Victor: *"the reply bubble should be able to show
  images. As much as they fit that window, small, but when clicked, opened up"*):
  `walkie-reply "<answer>" --image <path>` (repeatable, ≤ 8; text optional with a picture) posts
  `images: [path]`; `ReplyPanel.keep` copies each readable one into
  `~/Library/Caches/ro.victorrentea.wispr-relay/replies/` (newest 100 kept), so a scratch file the
  agent deletes still opens. Under the words: one picture spans the width, ≤ 170 pt tall; several
  are one 72 pt row, aspect kept, cropped to fill, as many as fit, the last shown wearing `+N` for
  the rest (`thumbLayout`). A click opens it in Preview — the `+N` one opens itself and every
  hidden one; the pop-up stays; a press that moves drags it. `questionHint` mentions
  `[--image <path> when a small picture says it better]`.
- **A repeat is dropped, a slow confirm is not a failure** (2026-12-09): `ReplyPanel.show` drops the same
  words from the same sender within `repeatWindow` (300 s); `walkie-reply` waits 10 s and, timed out after
  sending, prints `sent — … do not send it again` and exits 0 — the 2 s wait had made an agent resend.
- **`helpers/walkie-reply`** (linked into `~/.local/bin`, which is on the sessions' PATH; `~/bin` is
  not) posts `{token, text, from: <git toplevel basename>}` to `POST /reply` on 8917–8919. The token is
  `~/.walkie-talkie/reply-token` (0600, made at launch): the port answers any web page (CORS `*`) and
  no page can know it — a wrong token is a 403 and `⚠️ 💬 POST /reply refused`.
- **`POST /ask {token, text, prompt?}`** (2026-10-15) is the other direction: another app *asks* a ⚡
  quick question for him — `askQuick(text, prompt:)`, so `text` is the pop-up's header and `prompt`
  (default `text`) what the model gets; the same answer, 🌐 search and 🧐 review as one he dictated.
  Same token, same 403 (`⚡ POST /ask refused`), answers 200 at once. Its caller until 2026-11-25
  was Victor Mac' 🔬 Fact-check rows (removed); it stays for desks and scripts.
- **🎙️ The room's last 15/30/60 s, offered as a ⚡ question opens** (2026-11-25, `RoomPick.swift`):
  🔼 ← at rest (and 🔼 → over an answer, a follow-up) asks Victor Mac
  `GET 127.0.0.1:55123/transcript/tail?seconds=15|30|60` (its `RecentSpeech`, loopback only) and, if a
  window has ≥ 5 words, shows a modal: *🎙️ Just heard* / *🎙️ Last 30 s* / *🎙️ Last 60 s* with their word counts
  (15 s added 2026-11-27, for a question about what was *just* said). **🎙️ Just heard** (the 15 s row, renamed
  the same evening) is read again *after* the click: `RoomSettle` re-asks `/transcript/tail?seconds=15` every
  0.35 s until whisper has caught up with the click — Victor Mac's ⌘⌃V rule, ≥ 8 s then 2.5 s without a new
  line, ≤ 18 s — and the question waits for it (flash *waiting for the room's last words…*). Its prompt takes
  **only the last topic** (question, idea, fact) at the very end and ignores what was discussed before it.
  **It is the spawn menu's twin** (2026-11-25, Victor: *"should look just like the one to open a new
  session. and should fade out at the same delay"*): built from `SpawnFolderMenu`'s own parts — HUD
  blur, 12 pt secondary header, 17 pt rows lit in the selection colour, hand cursor, down-right of
  the pointer — and its clock: `solidSeconds` (3.5 s) solid, `fadeSeconds` (1 s) linear fade, held
  while the pointer is on it. Never key; gone with the question if that ends first. **A click ends the
  question as 🔼 would** (`quickRoom` + `endDictation`): his words are the question, the window its
  topic (`RoomTranscript.prompt(question:)`, header `<words> · 🎙️ 30 s`); **said nothing** →
  `dictationEndedForGood` asks the window alone (header `🎙️ 30 s «…quote»`, find the question or the
  claims, ✅/❌/❓ a line). No click (faded out): nothing changes. Windows are fetched at the open, so they hold
  what was said *before* he spoke. `WT_ROOM_PICK=0` turns the offer off. Desk: `POST /test/quick
  {"room": 30}` clicks it; `{"roomShot": {"path": …}}` draws it into a PNG, never on a screen.
- **The panel**: **zooms in out of the pointer** (2026-10-08 afternoon, Victor: *"should not swipe in from the bottom, but zoom in … from small to its final size, by also increasing in opacity"* — the toast rising from the screen's bottom lived one build): scale 0.3 → 1 and alpha 0 → 1 over 0.3 s, ease-out cubic, no overshoot, around the edge's centre nearest the pointer; sitting **centred on the pointer's x, its top edge 14 pt under the pointer** (above it when there is no room) — below-right until that day; does not follow,
  `sharingType = .none`, ≤ 400 chars, header: the walkie icon, then `<folder> — <task from the tab title>` (else `<folder> · <tty>`; `walkie-reply` sends the tty of its first ancestor that has one). **The name is a link**: hand cursor + underline on hover, a click binds that terminal (`rebindFromMenu`, from "the answer panel", `fly: true` — bound, brought forward, and **its window's outline flies into the chip**, the mouse bind's receipt, outlined), **and closes the panel** (2026-10-08: *"it did not close the window. Should have"*). The header is the body's 15 pt (semibold, 60 % white), one line, `…` at the end. **The walkie (26 pt, 2026-10-08) is the other click**: hand cursor, and a click puts that terminal in front **centred on the Retina, at once, no flight** (`TerminalBinding.presentOnRetina` — size kept, shrunk to the visible frame; lid closed → the pointer's screen), closes the panel, **binds nothing** (Victor: *"pop in front … on the retina in the center of the screen … with no animation"*; log `💬 the answer's walkie clicked`). **It stays until the ✕** (drawn, as large as the walkie since 2026-10-08,
  first-mouse) or a click on the name — no clock, no bar**. **A newer answer queues behind it** and comes up at the pointer once it is closed (2026-10-08: *"să nu apară una peste alta … pe rând, stau la coadă"*); log `… queued behind the open one — N waiting` (Victor: *"NO PROGRESSBAR. i have to manually
  dismiss it"*; a countdown that started when the pointer moved lived for one build). Log `💬 answer
  from <from> — N chars; up until the ✕`, `💬 answer dismissed (✕)`.
- **☠️ left of the ✕ = kamikaze to that session** (2026-10-08, Victor: *"to the left of the X … an
  emoji with a skull … with a click, it sends kamikaze back to the session that sent this message"*):
  shown only when the answer names a tty; closes the panel, `TerminalBinding.resolve(tty:)` (bind's
  lookup without the binding) → `sendKamikaze` — the shell guard still stands; no tab → `kamikazeNotSent`.
  Log `💬 the answer's ☠️ clicked`, `☠️ kamikaze — sent from the answer panel to ttysNNN`.
- **A ☠️ that cannot kill is red, as if already pressed** (2026-10-13, Victor: *"if I fire the
  question, or if it's a Kamikaze session, the skull should show up red … so that I can't really kill
  an already killed session"*). Dead = a tty that was delivered `kamikaze` (`TerminalBinding.saysKamikaze` on a `.delivered` outcome →
  `ReplyPanel.doom`, kept ≤ 10 min or until seen dead), or a tty with no agent left
  (`TerminalBinding.agentRunning`: nothing on it, or only a shell in front) — asked when the pop-up
  opens and every 2 s while it stays; never back to alive. Red fill, arrow cursor, a click does
  nothing (a press still drags). Log `💬 no agent left on ttysNNN — the reply pop-up's ☠️ shows it
  dead`. Tests: `KamikazeWordTests`. **A ⚡ quick answer has no ☠️ at all** (2026-10-13 evening,
  Victor: *"you don't have to display the dead skull in red, because that's never meant to survive.
  It's a one shot question"*) — it had a red one for a few hours that morning.
  **Dead shows a 🪦, not a red ☠️** (2026-10-13 late, Victor: *"replace that emoji with a tombstone
  … saying to me: the terminal died already"*): same grey disc as the live ☠️; hovering it shows
  `The terminal died already` in a small drawn label (`ReplyPanel.deadHint`) — not an
  `NSView.toolTip`, which never shows on a panel of an inactive app. Log `… shows a 🪦`.
- **The panel is a surface, not a document** (2026-10-08, *"drag the little window … by clicking on the
  text and the text shouldn't be selectable"*): the words are an `InertLabel` (not selectable, no hit),
  a press anywhere off the four clickables is `performDrag`; `ReplyRoot` sets the **arrow** over the
  panel (*"the mouse has the icon from what's underneath"* — Chrome's I-beam won through), leaving
  the hand to the walkie, the name, ☠️ and ✕ (`ReplyRoot.hot`). **The clickables drag too** (same day, *"anything as long as I
  don't click it but drag it"*): a press that moves past 3 pt drags the panel and clicks nothing
  (`PressOrDrag`). **The name's label is never hit** — `ReplyRoot.link` takes its press (click or
  drag); the `NSTextField` with mouse overrides did not move the panel (*"even if I drag on the title"*).
- **The words are selectable; the rest drags** (2026-10-29, Victor: *"vreau să fac select la text. M-am
  terminat … drag e să meargă de restul"*) — reverses 2026-10-08's *"the text shouldn't be
  selectable"* for the words only. The body is always a `LinkedBody` (`NSTextView`, selectable,
  `darkAqua` so the inactive selection shows on the dark panel); it is hit except over a link, whose
  press stays `ReplyRoot`'s click-or-drag. The panel is never key, so **⌘C cannot reach it: letting
  go of a selection copies it** and shows `Copied` after it for 1 s (`ReplyRoot.showCopied`; log
  `💬 N chars selected in the reply pop-up — copied`). I-beam over the words, arrow elsewhere. The
  margin, header and pictures' gaps still `performDrag`. A selection is lost when the pop-up is
  rebuilt (a ⚡ answer still streaming, a wheel notch). Desk-checked with synthetic drags: 35 chars
  copied, frame unmoved; a drag on the bottom margin moved it 100 pt. **The transparent rounded
  corner does not take a press** — a drag there misses the panel.

## ⚡ Quick question (2026-10-09, `QuickAsk`)

Victor: *"a dumb mode or a quick fast mode to this walkie-talkie that will answer as fast as it
can"*, on his subscription; *"the key to bind it to. I think forward and left"*.

- **🔼 ← at rest opens it** (`onLocalCancel`): only when `cancelSentenceOrPanel` found nothing to
  cancel and no answer is coming (`QuickAsk.cancel`, which 🔼 ← also does). It is a **clean**
  sentence (`startDictation(paste: true, clean: true, quick: true)` — words only, no picture, no
  attachment) whose `deliver` sends the words to `askQuick` **before** any caret or terminal route:
  nothing is typed anywhere, no outbox line, the question goes on the clipboard (Q17),
  `lastDelivery.to = "quick"`. The chip's destination row says `quick answer — opus`, collapsed while dictating to the gold ❓ in front of `Asking...` (2026-10-12; a ⚡ before).
  **Its own halo** (2026-10-10, *"add menu: question with liquid cursor as default for now"*):
  `HaloDestination.quick`, the 𝓯𝔁 menu's `Question` row, **Question mark** unless picked
  (Liquid cursor until 2026-10-11 — `replace-wispr-and-halo.md`).
  `quickAsk` is an `Envelope` field.
- **The header reads `⚡ (BS detector) <the question>`** (2026-12-17, Victor: *"add in the top here … in parentheses, B uppercase, B S detector"*): `ReplyPanel.bsMark`, after `quickMark` and before the question (and a follow-up's `↳`), so the header's `…` never cuts it.
- **The answer streams into the reply pop-up** (`ReplyPanel.live`), header `⚡ <the question>` so
  he sees what was heard, no tty, so only the ✕. It opens at once — an agent's open pop-up steps
  back to the head of the queue, a finished ⚡ one is replaced — and rewrites in place, top edge
  fixed, ≤ 20 repaints a second. ✕ while it is coming drops the rest (`dismissedLive`).
- **One pre-started `claude -p` per question** (stream-json in and out), replaced the moment it has
  answered, started at launch: Victor, *"a conversation history over the day … will make it slower
  after a while"*. Lean: its own system prompt (≤ 3 short sentences, plain text, the question's
  language, mind the recognition mistakes), `--tools ""`, `--strict-mcp-config`,
  `--setting-sources ""`, cwd `~/.walkie-talkie/quick/`. `WT_QUICK_MODEL` (default `opus` since 2026-10-10, was `haiku`) and
  `WT_QUICK_EFFORT` (`low`), env or `elevenlabs.env`. `--bare` loses the subscription login. 45 s
  timeout; an idle process that dies is restarted, three times at most.
- **Measured** (`evals/quick-ask/`): in the app, first word **0.55 s** median, whole answer
  **1.03 s**; a cold `claude -p` 1.40 / 2.51 s; warm with Claude Code's own ~104k-token prompt
  1.52 / 3.15 s. Opus warm and lean reaches its first word as fast (0.58 s), finishes 0.5 s later.
- **Desk route:** `POST /test/quick {"text", "wait": true}` → `{answer, error, firstWordMs, totalMs,
  model}`; **`wait: "all"`** also waits for the checks → `web` and `review` (the 🔎 and 🧐 answers), `shown` (the pop-up's words).
  Log: `⚡ quick answer (Opus 5.5) — first word 0.73 s, whole 1.39 s, N chars`.
- **Opus, signed, then answered again twice** (2026-10-10, Victor: *"n-aș putea folosi ceva mai
  inteligent decât Haiku … un răspuns imediat, apoi unul căutat, apoi unul criticat … în funcție de
  cât timp îl las"*). **Each stage writes the whole answer again and replaces the one before**, so
  the ✕ at any moment leaves a complete answer: ⚡ from memory → 🔎 searched (corrected/completed,
  each claim with an inline exact quote) → 🧐 reviewed (an adversarial reviewer that opens the cited
  pages, checks every quote is there and means what is claimed, and writes it again fixed). **Only
  the proven facts, short, in his language — never a quote in the words** (same day, *"Islanda are
  aproximativ 396.500 de locuitori … aproape două treimi … Atât"*, *"nu vreau citat verbatim din
  site"*): one sentence plus at most one related fact, no bibliography, no word about the checking.
  The models write `claim [n: "quote"]` + `[n] url` lines + `CHANGED`; `QuickAsk.cited` turns each
  marker into ` ↗` — **a blue arrow, no underline, no site name** (*"doar o iconiță … săgeată … pe
  un albastru, fără subliniere"*; it was `(site)` for an hour), a hit area 4 pt wider (`ReplyPanel.link`, markers
  `\u{1}…\u{2}…\u{3}`) — to the page with the quote selected by a **text fragment** (`#:~:text=`,
  first/last 4 words when longer than 8): the quote lives only in the link. `CHANGED` → ✏️ on 🧐 only (*"scoate creionul din Search"*). A
  pop-up with links lays its words out in a `LinkedBody` (a text view, never hit): **hover** shows
  the full URL in a tip drawn by `ReplyRoot` (AppKit tool tips do not show for an app that is not
  frontmost; `refreshHover` puts it back after a repaint), **click** opens it in the browser and
  the pop-up stays, a press that moves still drags. **The footer is one line** (*"totul inline"*):
  `— Opus 5.5 · 🔎 searching…` → `· 🔎 searched · 🧐 reviewing…` → `· 🧐 reviewed`, ✏️ after a
  step that changed the answer, `failed` for one that failed; the running step's dots
  (`ReplyPanel.dots`, `\u{4}`) are three with one lit, moving every 0.4 s (`dotTimer`), so the
  line never shifts. Each check is its own lean `claude -p` with `--tools/--allowedTools
  WebSearch,WebFetch` (`QuickAsk.webPrompt`, `reviewPrompt`, `citeFormat`), started while the stage
  before it runs; 120 s each. **The ✕ — or 🔼 ← — stops everything** (`ReplyPanel.onLiveDismissed`
  → `QuickAsk.cancel`); the pop-up stays `liveOpen` until the review is done. Measured: answer
  ~2 s, 🔎 at ~11–19 s, 🧐 at ~20–38 s.

- **The pop-up opens the moment he has asked, already signed** (2026-10-14, Victor: *"immediately
  after asking a question … the reply window should immediately show … replying from training data
  placeholder until the response comes"*, then *"I don't know who's answering me"*): `Replying from
  training data` + the running dots (`AppDelegate.quickPlaceholder`), `— Opus 5.5` under it from the
  first frame (`QuickAsk.answererName`: the model the last process reported, kept in UserDefaults per
  `WT_QUICK_MODEL`; else `Opus`). Reverses 2026-10-09's *no pop-up until the answer starts*. The
  footer's steps read `🌐 searching…` / `🌐 searched` (*"put the globe to mean searching internet"*)
  and `🧐 adversarial reviewing…` / `🧐 adversarial reviewed` (*"instead of reviewed, say adversarial
  reviewed"*) — the 🔎 / `reviewed` wording above is superseded.

- **`+` between the footer's steps, and a 450 pt pop-up** (2026-10-15, Victor: *"make it just a bit
  wider so that adversarial review fits … replace the dot between them with a plus"*): `— Opus 5.5 +
  🌐 searched + 🧐 adversarial reviewed ✏️` measures ~391–403 pt at 15 pt (Opus/Sonnet); the body is
  `width − 42`, so 380 wrapped it and 450 holds it on one line. The `·` above is superseded.

- **A question is a prompt; it flashes open; it can be followed up** (2026-10-15, Victor: *"all the
  features available for prompting should be available as well for questioning … the outcome is …
  just an answer … the tooltip … should just say asking … if I do the gesture for forward … right …
  on the surface of the little panel, that would follow up a question … two or three such turns"*).
  Supersedes *clean sentence … words only, no picture* above: 🔼 ← opens `startDictation(paste: true,
  quick: true)` — the caret prompt's envelope (`caretLine(full: true)`, minus `questionHint`) goes to
  `QuickAsk` with every frame as a content block (800 px copy, a crop's cut-out; `📸n:` label before
  each, ≤ 8). 🔼 ends it, 🔽 is the shutter; ~~🔼 → / 🔼 ↑ mid-sentence make it a terminal / spawn
  prompt (`dropQuestion`)~~ (nothing since 2026-11-22: both are swallowed over a question — `mouse-gestures.md`). **🔼 → at rest over a ⚡ pop-up** (`ReplyPanel.quickUnderPointer`) →
  `askFollowUp`: the pop-up stays while he speaks, the answer replaces it under `⚡ ↳ <question>`;
  `quickThread` (≤ 4 turns, each with its pictures and best answer so far) rides as a transcript
  (`QuickAsk.framed`) to all three stages. Chip row: `Asking` (`AppDelegate.askingRow`). The ❓ film
  opens whole at `questionLoud` and fades over 0.3 s (`CaretHalo.flashQuestion`). Desk:
  `POST /test/quick {"images": [path], "followUp": true}`; log `⚡ asking with N picture(s) and M
  earlier turn(s)`. → journal: *2026-10-15 — ⚡ the question is a prompt*

- **Under Victor Mac' ⌥⇧ zoom the reply pop-up is magnified with the rest** (2026-10-15, Victor:
  *"You shouldn't keep the small one … I should zoom in it. The top most basically has to
  disappear."*). `ShareZoom` is an opaque `.screenSaver` window that films the display; at
  `maximumWindow + 1` the pop-up was drawn twice — flat above the glass, magnified in the film.
  `ReplyPanel.watchShareZoom` (from launch) reads Addons' `ro.victorrentea.share-zoom.cursor`
  distributed note (the feed victor-effects' `VisibleCursor` reads; empty = ended, 1.5 s silent =
  ended) and moves the open pop-up to `.screenSaver − 1` while the zoom is on, back to the top after.
  The ✕ and links still work: the glass ignores the mouse and its cursor is the same transform.
  Log `🔎 ⌥⇧ zoom on — the reply pop-up goes under it`. The overlay itself is filmed instead (2026-10-30, `overlay-chip.md`). Not done for Walkie's other top-level panels
  (`TypeInBox`, the spawn menu, the capture effects).

- **🤖 signs the ⚡ footer, an angry 🤖 reviews, `Internet` searches; 428 pt; a follow-up goes in ❓**
  (2026-10-22, Victor: *"în loc de minusul din fața numelui modelului … această poză [🤖] … în loc de
  fața cu thinking, cu monoclu … această poză … în loc de Search pune Internet. Lasă plusuri între …
  micșorează un pic lățimea ferestrei cu 5%"*). The footer reads `🤖 Opus 5.5 + 🌐 Internet… / 🌐
  Internet + <angry 🤖> adversarial reviewed ✏️`: `ReplyPanel.signed` (`\u{5}`, drawn 🤖, starts the
  footer, which is 14 pt from there — ~365 pt, the 386 pt body holds it) and `ReplyPanel.adversary`
  (`\u{6}`, `assets/robot-adversarial.png`, cut from his slide, white keyed out); `plain` reads them
  `🤖` / `😠`. The pop-up is 428 wide (450 before). **🔼 → over a ⚡ pop-up now dismisses it**
  (*"să apară semne de întrebare peste acest dialog pe măsură ce el dispare … gestul de tras în
  dreapta"*): `askFollowUp` → `ReplyPanel.shatter(.questions)` — the dissolve's grains plus 12 ❓
  (18–38 pt) popping in over the first 0.35 s with a small overshoot, riding right and up, gone at
  1.0 s; the close stops the old answer's checks. Supersedes *the pop-up stays while he speaks* above.
  `REPLY_BURST_PNG` renders it (`ask-*.png`).

- **`Dig more`, and the wheel grows the pop-up to the whole screen** (2026-10-23, Victor: *"să se
  cheamă linkul dig more … dacă sunt cu mouse-ul pe acest popup, când dau scroll … să se mărească
  dimensiunea acestei ferestre până când devine mare cât tot ecranul, dar dimensiunea inițială să
  rămână … când deschide un nou modal"*). The 🌐 footer link reads `Dig more` (`ReplyPanel.more`).
  Every wheel event over any reply pop-up goes first to `ReplyPanel.grow` (`ReplyWindow.sendEvent`):
  rolled up (zoom in; natural scrolling undone via `isDirectionInvertedFromDevice`) grows it, rolled
  down shrinks it back to the size it had at the first notch — size and centre slide linearly to the
  screen's visible frame, ~8 notches (0.12 each; a trackpad's points / 500). Past either end the
  wheel scrolls the words as before. A new pop-up always opens fitted (`present` clears `userSize`
  and `wheel`). Desk: `POST /test/quick {"wheel": n}`.

- **The wheel zooms it — words, icons, margins — and `🪏 dig more` comes with the web's answer**
  (2026-10-23, later, Victor: *"să se mărească și fereastra și textul … să se vadă pe tot ecranul
  centrat la maxim zoom … mărești tot, practic"*; *"link-ul de dig more trebuie să apară imediat după
  ce internet termină, în timp ce reviewer-ul lucrează și să întrerupă reviewer-ul … un emoji de
  lopată în fața lu D, d mic"*). `ReplyPanel.scale` multiplies every length `build` uses (fonts,
  `headerH`, `iconSide`, pad, gaps, thumbnails — laid out at 1× then magnified); `grow` keeps the
  proportions and goes 1 → `min(visible.w / w, visible.h / h)` geometrically over the same ~8
  notches, centre sliding to the screen's (measured: 428×127 → 1920×570 on a 1920 screen, and back
  to 428×127 where it was). `stretch` gives the words the one line a zoom may wrap them to instead
  of a scroller. **Rebuilds use `shownRaw`** — `shown` is the plain reading, and a resize from it
  dropped every link and the footer's robots. The link reads `🪏 dig more` and is in the footer from
  the web's answer on; a click while 😠 reviews stops it (`QuickAsk.more` → `cancelLocked`); a
  replaced round's late `web` / `review` paint nothing (`mine == round`). Desk: `POST /test/quick
  {"peek": true}` answers the words on screen.

- **The zoom magnifies the words, never re-wraps them; 30 % more line spacing; `🪏 more`** (2026-10-29,
  Victor: *"să nu mișboare cuvintele de pe un paragraf pe altul la zoom … mărește cu 30% spațiul între
  rânduri … în loc de dig more, lasă doar more"*). A font `scale` × larger is not exactly `scale` ×
  wider, so some notches moved a word to the next line. The body is now laid out once at 1×
  (`bodyFont` 15 pt, `footerFont` 14 pt, a `baseWidth − 42` column) and its view's bounds are set to
  frame ÷ `scale` — selection, links and hover go through `convert` and need nothing else. The
  header, icons and margins still scale by their own lengths. `lineSpacing` = 0.3 × the line's
  height (18 → 5.4 pt; TextKit 1 adds none under the last line, measured). The link reads `🪏 more`.
  Checked on the desk: the same answer at 1× and after `{"wheel": 3}` broke on the same words.

- **🔽 → over a question Googles it instead** (2026-10-25, Victor: *"dacă în timpul întrebării fac …
  butonul back și swipe la dreapta, se deschidă în loc de dialogul mic inline … Google Search cu …
  un query extras din ce am spus"*). `HotkeyTap.onQuickGoogle` → `quickGoogle` (an `Envelope` field)
  + `endDictation`; `deliver`'s quick branch calls `googleQuestion` instead of `askQuick`: the waiting
  `claude -p` gets `QuickAsk.searchOrder` + the envelope + its pictures (so *"what font is this"*
  names the font), answers one line in ≤ 8 s (`searchTimeout`), and `NSWorkspace.open` opens
  `https://www.google.com/search?q=…`; a failure Googles the words as said. Flash `🔎 Google`, the
  envelope still goes on the clipboard (Q17), no pop-up, no checks. Desk: `POST /test/quick {"text",
  "google": true, "open"?: true}` → `{query, url}`. Log `🔎 Google: "…"`.

- **The searches and sites, listed small under the ⚡ footer** (2026-11-09, Victor: *"după ce termini
  un search de internet … să-mi arăți … domeniile și căutările pe net, termenii pe care i-ai folosit
  într-o listă cu font mic … la jumătate de restul … cu scrollbar"*). `QuickAsk.Worker` reads each
  check's stream-json: an `assistant` `tool_use` gives a `WebSearch` query / a `WebFetch` URL, a
  `user` line's `tool_use_result {query, results}` the links a search found (`QuickAsk.WebStep`).
  `QuickAsk.Trail` lists them as `🔎 <query> — <domains>` / `📄 <domain>` (`srv1.worldometers.info` →
  `worldometers.info`); `askQuick` adds a stage's list under `🌐 Internet` / `😠 Review` (`×n` on a
  🪏 more round) **once that stage is done**, every round kept. It rides after `ReplyPanel.trailMark`
  (`\u{7}`): 7.5 pt at 60 % white under a hairline, ≤ 62 pt tall, a legacy mini scroller when longer;
  the wheel over it scrolls it (`overTrail`), never zooms. `plain` and `peek` read it after a blank
  line. Log `⚡ 🔎 🌐 Internet on the web: 🔎 … | 📄 …`.

- **Folded to `🌐 N sources ▸` until clicked** (2026-12-03, Victor: *"lista de site-uri … să fie
  colapsată întâi … Rar o citesc. Să zică doar câte surse și la click să-mi arate sursele efective în
  jos"*). The trail's first line is a link to `ReplyPanel.sourcesURL` (`walkie-quick:sources`, handled
  in `openLink` like 🪏 more, reached through `root.bodyLink`'s fallback to the trail view); a click
  flips `trailOpen` (reset by `present`) and `refold` rebuilds the pop-up, top edge kept, the new
  height rolled down by a layer mask in ~0.18 s. Unfolded, the domains below keep their hover tips and
  the head reads `▾` (a click folds it).
- **Only the sites, by domain, 🌐 before each; the pages on hover** (2026-11-09, later, Victor:
  *"vreau să apară doar numele domeniului … cu un glob în fața lor … review-urile nu mă
  interesează … doar la hover pe acele URL-uri să-mi arate ce URL-uri ai deschis … cu bule dacă
  sunt mai multe"*, then *"fontul de la URL mai mare cu 30%"*). Supersedes the queries, the
  `🌐 Internet` / `😠 Review` titles and 7.5 pt above. `QuickAsk.Trail` keeps domain → URLs (every
  link a search returned and every page fetched, first seen first) for the **web check only**, one
  trail merged over 🪏 more rounds; it travels as `<domain>\t<url>…` lines (`ReplyPanel.trailSites`).
  Drawn **one `🌐 domain` a line** (same afternoon: *"fiecare site pe linia lui … cu overflow vertical cu
  scrollbar"*), **9.75 pt**, in the ≤ 62 pt box that scrolls; hovering a domain shows its URL, or a `• `
  line each (≤ 8, then `+n more`), **whole, never cut by the pop-up's width** (*"tooltipul cât trebuie de mare să ai URL-urile complete"*):
  `ReplyPanel.showHint(lines: true)` — the hint window above the domain, left-aligned, as wide as the
  longest URL, wrapped only past the screen (`LinkedBody.tips`, `ReplyRoot.trailTip`). No click.
  Desk: `POST /test/quick {"link": {"index": i, "trail": true}}` → `tip`, `hint` (its frame). Log `⚡ 🌐 sites (round n): a.com, b.org`.

- **▶️ YouTube is a source, and 😠 is Fable** (2026-11-19, Victor: *"include in your research YouTube
  transcripts of videos … When someone comes out and speaks in front of a camera, they really mean
  what they're saying"*; *"Adversarial review this with the Fable is super important for me"*).
  Supersedes *`--tools/--allowedTools WebSearch,WebFetch` … 120 s each* above. The 🔎, 🪏 and 😠
  workers get `--tools WebSearch,WebFetch,Bash --allowedTools "WebSearch,WebFetch,Bash(<helper>:*)"`
  (`QuickAsk.webTools` / `webAllowed`): one command, `helpers/yt-transcript`, installed 0555 at
  `~/.walkie-talkie/tools/` (`QuickAsk.youTube`, from the bundle's Resources) — `search "<q>"`,
  `<url>` (pages ≤ 20 KB, `from <s>` for the next), `<url> find "<words>"`. **The page cap is
  load-bearing**: `claude -p` swaps a tool output over ~30 KB for a 2 KB preview of a file the worker
  cannot open (Fable's review found a 35-minute talk read only to 1:39). **Only a YouTube URL or an
  11-character id reaches yt-dlp, after `--`** — a page can steer the model, and `--exec=…` as "the URL"
  was an option. Any other command (`ls`, a redirect, `&& touch`) is denied, tested. A video is cited
  `watch?v=…&t=Ns`, its ↗ without a text fragment (`QuickAsk.isVideo`); a transcript read is a
  `youtube.com` site in the trail. No yt-dlp → web only, as before. **The review runs on
  `WT_QUICK_REVIEW_MODEL` (`fable`) at `WT_QUICK_REVIEW_EFFORT` (`medium`), 240 s**
  (`reviewTimeout`; one transcript question took 106 s). Measured on *"who said 'delete half of your
  markdowns once you switch to Opus 5.5'"*: the web check found a blog's paraphrase, Fable's review the
  YC interview with Boris Cherny at 6:58 (`&t=418s`).

- **Abroad, a ⚡ question says where and asks for English** (2026-11-19, Victor, in Portugal:
  *"Whenever I ask a question during a workshop which is done for a country different than
  Romania, you can tell the country I've selected in the tool here … answer me in English"*).
  "The tool" is Victor Mac' ☕️ Break country (`BreakTimer.country.tz` / `.day` in
  `ro.victorrentea.macos-addons`, today's pick only), read at each question by `WorkshopCountry`
  (zone → ISO through `/usr/share/zoneinfo/zone.tab`; Romania or no pick today → nothing). Its
  `clause` rides at the end of the question in `askQuick` and `googleQuestion` — every stage and
  the Google query read it — and the Google URL gains `hl=en&gl=<iso>` (Google's AI answer came
  in Romanian, the account's language). Log `⚡ 🌍 workshop in <country> today …`.
  Checked with `claude -p` (Opus): *"Care e cota de TVA standard?"* + the clause → Portugal's 23 %, in English.

- **What memory cannot know is not answered from memory: `Let me Google that…`** (2026-11-24, Victor:
  *"if my question flagrantly, obviously … requires recent data or forces an internet research, do not
  answer from your training data. Rather than saying you cannot research internet, because the second
  stage is deliberately spinning off agents to research internet … You could just say let me Google
  that"*). `QuickAsk.lookItUp`, the end of `systemPrompt`: the first stage is told a web search follows
  and replaces its answer, so for today's news, prices, scores, weather, versions it writes only that
  it is being looked up, in the question's language — never *I cannot browse / I don't know*.
  `webPrompt` says the quick answer may be only that. Checked with `claude -p` (Opus), the app's own
  prompt: weather today, F1 last weekend, latest Spring Boot → `Let me Google that…`; *"Cât e cursul
  euro azi?"* → `Caut imediat pe Google…`; Iceland's capital, mutex vs semaphore, Portugal's
  population → answered as before. A waiting process started before the upgrade has the old prompt
  for one question. **The left edge's marks end with the review** — `replace-wispr-and-halo.md`.


- **A selection in the pop-up survives its redraws; ⌃K copies it, ⌃⌥S sends it** (2026-11-23,
  Victor: *"I want to highlight part of the answer … to get people's attention on it. If the
  adversarial rewrites it or the internet research finishes, I'm okay with losing my selection, but
  not in between"*). Every repaint builds a new view — the running dots alone every 0.4 s — and the
  selection went with the old one. `ReplyPanel.swap` carries it whenever the selected characters are
  still the same at the same offset (a rewrite that moves them drops it); a repaint arriving while the
  button is down on the words waits for the release (`selecting` / `pendingLive`). **⌃K** puts the
  selection on the clipboard (the release already copies it); **⌃⌥S** delivers it, as is, with its
  Return, to the bound terminal (`TerminalBinding.deliver`; nothing bound → `BoundPromptGate.nothingBound`).
  Both are `HotkeyTap`'s **only while `ReplyPanel.hasSelection`** — ⌃K is the shell's kill-line the rest
  of the time. Desk: `POST /test/quick {"select": {from, length}}` answers `selected` and `held`.

## 💸 The turn's cost by the pointer (2026-11-19, still since 2026-11-20, `TurnCost`)

Victor: *"the amount of money paid for the last turn fired by the Walkie Talkie … followed by the
model name … in … the project … float up from the cursor … hover … stops … two seconds … twenty
percent of the height of the screen"*.

- **Every prompt Walkie puts into a Claude Code session arms `TurnCost.watch(tty:)`**: the bound
  delivery (`deliverToTerminal` on `.delivered`, dictation only), the spawn (`adoptSpawnedWindow`,
  `since` = launch), the caret prompt submitted into Claude Code (Terminal or VS Code). The session
  is Claude Code's own registry, `~/.claude/sessions/<pid>.json` of the processes on that tty (newest
  `kind: interactive` — a `claude -p` run from Bash shares the tty), else the mod's `.alive` beat;
  neither → nothing, one log line. **The watches survive a restart**: `~/.walkie-talkie/turn-watch.json`
  while one runs, `TurnCost.resume()` 3 s after launch; a turn that ended over 90 s before is logged only.
- **The trigger is Claude Code's `turn_duration` line**; the turn is everything since the previous
  one, so a prompt folded into a running turn is priced with it. Responses once per message id, at
  `week-spend.py`'s rates (`TurnCost.rates`, kept in step by hand), plus `subagents/*.jsonl` inside
  the turn. Log `💸 ttysNNN: the turn cost $x — N responses, S s · Model in folder — task`.
- **`CostFloat`**: `💰 $x · Opus 5.5 in <folder> — <task from the tab title>`; 18 pt above the pointer;
  **it does not move** (2026-11-20, Victor: *"it should not float up, but stay next to the mouse while
  fading out so that I can read it"* — the 20 %-of-the-screen rise made it unreadable); fades out in
  **6 s since 2026-12-04** (Victor: *"cu 50% mai mult timp"*; 4 s since 2026-11-20 (*"de două ori mai lent"*; on solid black, the type 13/12 pt — *"fundalul negru
  complet … fontul mai mic cu 20%"*)), ease-in (`1 − u²`); the pointer over it holds it at full opacity, leaving resumes the fade from
  full over what is left (≥ 0.5 s). **A float alone waits for the pointer to move** (2026-12-10, Victor:
  *"if it's a single one, that should stay … not hidden immediately, so that if I return from somewhere,
  I can see it still"*): full opacity, no clock, until the pointer moves ≥ 3 pt; then the 6 s fade
  (`CostFloat.waiting`, `GET /test/state` shows `waiting`). A turn of several requests fades as before.
  A second float while one shows goes under it. `ignoresMouseEvents`,
  `sharingType = .none`. Not part of the chip, so not on the states page; `POST /test/turn-cost
  {"png"}` renders the pill, `{"capturable": true}` lets a screenshot see a live one.
- **One float per turn, the total — not one per request** (2026-12-11, Victor: *"Afișează-mi costul doar la
  finalul turei. Nu mai afișa costul intermediar pentru fiecare cerere"*; supersedes 2026-12-09's one float per
  request with a Haiku label, `RequestLabel` removed). `TurnCost.Turn.requests` still cuts the turn at every human
  prompt (a typed `user` line, or an `attachment` `queued_command`); each request's share goes to the log only
  (`💸 <tty>: request at … cost $x`), and `POST /test/turn-cost` still answers `requests`. Float:
  `💰 $x · <model> in <folder> — <task>`.
- **The menu's `💸 Turn cost` tick turns it on/off** (2026-11-20, Victor: *"o opțiune pe care o pot activa sau dezactiva … din meniu"*): `UserDefaults` `turnCost`, default on, last of the top-level switch rows (`StatusItem.turnCostRow`); off stops new watches and drops the float of a turn already watched. `WT_TURN_COST=0|1` (env → `elevenlabs.env`) still wins for a test.
