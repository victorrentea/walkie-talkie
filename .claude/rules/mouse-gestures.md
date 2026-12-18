---
paths:
  - "Sources/WalkieTalkie/HotkeyTap.swift"
---
# Mouse gestures and the two global keys

What `HotkeyTap` may and may not do with the two keyboard chords and with the mouse, in both gesture modes (*Use Logi Gestures* ticked — the default — and unticked). Full history and reasoning: docs/journal.md — see the sections named after each rule below.

## The two global keys: ⌘⌃B binds, ⌘⌃D dictates

| key | call | note |
|---|---|---|
| **⌘⌃B** | `onBindHotkey` → `bindFrontmostTerminal` | was ⌘⌃D until 2026-09-01 |
| **⌘⌃D** | `onLocalToggle` → `toggleLocalRecording` | **gone 2026-10-25 — the key passes through, starts and stops nothing** (Victor: *"ctr-cmd-d sa nu mai porneasca dictarea"*, then *no stop either*); supersedes every ⌘⌃D bullet below |

- **Swallow both unconditionally, autorepeat included.** A held ⌘⌃D would open the microphone and shut it again on the next repeat; a held ⌘⌃B would bind and then immediately stop the session it started. → journal: *⌘⌃B binds, ⌘⌃D dictates (since 2026-09-01)*
- **⌘⌃D is ungated at the tap.** A key that sometimes falls through to macOS's "look up in dictionary" would be worse than one that never does; with nothing bound a bound prompt does not start and the chip says `📍 Nothing bound — ⌘⌃B binds the terminal in front` (2026-11-22; it was held for a bind from 2026-09-11). → journal: *⌘⌃B binds, ⌘⌃D dictates (since 2026-09-01)*
- **⌘⌃⌥D is Victor Mac' dark-mode toggle**, told apart by ⌥ alone. → journal: *⌘⌃B binds, ⌘⌃D dictates (since 2026-09-01)*
- **This app is the only owner of ⌘⌃B/⌘⌃D.** Two taps claiming one chord would both fire on one press; nothing about either key remains in Victor Mac (the cheat sheet lists it display-only). Both shadow the system-wide chord. → journal: *⌘⌃D is this app's own key (since 2026-08-26)*
- **⌘⌃B on the target already bound unbinds** (`bindFrontmostTerminal(toggle:)` defaults to the toggle); only the mouse chord passes `false`. → journal: *The wheel is the relay's; mouse 5 is nobody's (except in Replace Wispr)*
- **Both ride the menu as real key equivalents** (`StatusItem`): ⌘⌃B on **Connect Window**, ⌘⌃D on **Start Dictation** *and* **End Dictation** — only one of the two rows is ever enabled. → journal: *⌘⌃B binds, ⌘⌃D dictates (since 2026-09-01)*

## ⌘⌃X — the local model, now (2026-09-28)

Victor: *"To compensate as a backup for slow transcriptions, I want a local fallback that I can
access during the dictation, at any point, through a key combination displayed in the tooltip … I
know it automatically falls back to local, but I'd like to have this faster whenever I want."*

| state | ⌘⌃X does |
|---|---|
| recording (ElevenLabs, ElevenLabs + Live, Wispr) | the microphone closes as the stop closes it (destination latched), **nothing is uploaded** — `ElevenLabsSource` marks the take (`forcedTakes`), Wispr is dismissed with ⌃Escape and its row held owned (`watchLateRow`); the relay's WAV goes to `fallBackToLocal` |
| settling (waiting on Scribe's upload or Wispr's row) | the wait is abandoned: the upload goes on and its answer is **only logged** (`💻 ElevenLabs answered N s after ⌘⌃X … only logged`), Wispr's row/⌘V land in the discard; the same WAV goes to the local model |
| idle, the local engine, or the local model already standing in | swallowed; one flash — `Nothing to transcribe locally` (`💻 Already on the local model`, `💻 Already transcribing on this Mac`) |

- **Why X and not L:** ⌘⌃L is Victor Mac' Google Calendar (`EventTapManager`), ⌘⌃W is Wispr
  Flow's *paste last transcript* (`config.json`: `[13, 55, 59]`), ⌘⌃C is Addons' Claude terminal and
  Wispr's copy. X is free in all three and reads as his own word for it, *quick exit*.
- **One path with the automatic fallback**: `source.handToLocal()` ends the take
  `.failed(why: DictationEnd.localForced, audio:)`; `fallBackToLocal` reads that `why` as *asked
  for* — no `⚠️ … was unavailable` warning on the words, `lastFailure` untouched, `via: local-forced`.
  The Q13 floor still holds: under 1.5 s voiced it is `heardNothing` → Recover.
- **Cold model:** the key still works — the press starts `bringUpModel()` and `transcribeLocally`
  waits up to 90 s for the weights (the fallback's own bank). The chip says `(loading)`.
- **Swallowed always, autorepeat included, dropped while main is frozen** (`isOwnChordWhileFrozen`).
  Handed on `DispatchQueue.main`, not through `ToggleTicket` — it is not a toggle. Menu row
  **Transcribe Locally Now** (⌘⌃X in the shortcut column, enabled only when there is a take).
  `POST /test/local-now` is the action; `evals/plan/cases_localnow.py` TN1–TN3.

## Custom gestures: any trigger, the same chord (2026-11-22)

Victor: *"un meniu 'custom' în gestures … echivalente pentru tastele care mie acum îmi vin din logi gestures.
cu un picker de key shortcuts care să permită de ex. cmd wheel click, sau opt-cmd-left click … mouse with 3
buttons + special keys pressed"*, and *"eu nu voi folosi vreodată, dar vreau să ușurez viața altora care nu au
mouse Logi, fără a mi-o complica pe a mea"*.

- **A trigger is translated into its Logi chord at the tap's entrance, nothing else** (`CustomGestures.swift`;
  `HotkeyTap.customGestureTakes` → `dispatchChord`, the trackpad's door, so it works in Logi and in Wheel
  mode). No branch is copied and none was changed: the one concession is `leftIsHeld || customForcesBind` in
  `case VK_F7`, because *Bind and prompt* is ⌃⌥⌘F7 with the left button down and no trigger can hold it.
  **Never give a custom action a branch of its own.**
- **Off by default, and off the tap asks one thing** — `customGestures.live` (ticked, or a release still owed),
  right after `wheelPressSeen` and before the frozen check. Nothing in the hint bar, the guide or the Logi path
  knows about it.
- **A trigger** = a mouse button (left, right, wheel pressed — never the side buttons) with ≥ 1 of ⌃⌥⇧⌘, or a
  key with ≥ 1 of ⌃⌥⌘; modifiers match exactly. Shown `⌘ wheel click`, `⌥⌘ click`, `⌃⇧ right click`, `⌃⌥K`;
  kept as `mouse:2:8` / `key:40:3:K`. Refused: a bare click, a bare (or ⇧-only) key, the trigger of another
  row, and the app's own keys (⌘⌃B, ⌘⌃X, ⌃P, ⌃⌥⌘F3…F12).
- **The release matches the press** (`area-crop.md`): the press is swallowed and remembered (`held`), its
  release is swallowed whatever is held by then, and any press that passes forgets the button — so neither a
  passed press with a swallowed release nor the reverse. A key's autorepeat is swallowed with it. **Nothing is
  posted**, so no modifier is left standing in the session (the stale-⌘ rule has nothing to guard here); his
  own fingers are still on the modifiers when the branch runs, exactly as under the trackpad's left ⌃⌥⌘.
- **Not a trigger:** this app's own events (`trackpadStamp`, `backButtonStamp`, `replayStamp`), anything while
  main is frozen, while a field in the window records, under the trackpad chord, and while a crop is up
  (`areaCropping` / `areaPressHeld` / `areaAwaitingDestination` — ⌘ ⌥ ⇧ mean something inside the selection).
  **The bare wheel is never one**, so the wheel-drag crop and the click that closes a tab are untouched.
- `CustomGestureAction.keyCode` is a third copy of the F-key numbers; `CustomGesturesTests` holds every row to
  `HotkeyTap.gestureNames` (glyph included) and requires a row for every chord there — **a chord added to the
  tap needs its row**. The tests feed `HotkeyTap.handle` itself (`takesForTesting`): ⌘ wheel click →
  `onPasteToggle` once, down and up taken, the bare wheel passing, *Bind and prompt* → `onGestureBindAndDictate`,
  a key trigger in both modes, a crop with a wheel trigger bound.
- **Not made by hand**: no real modifier-click has gone through the installed tap, and nothing was measured
  about a branch that posts keys (a paste, a Return) while his fingers still hold the trigger's modifiers.

## Logi mode (default, ticked): the side buttons speak in function keys

In this mode the app takes **no mouse button at all**. Every mouse event is handed straight back one comparison later in `HotkeyTap.handle`; the side buttons arrive as ⌃⌥⌘F-key chords posted by Logi Options+.

| gesture | chord | what it does |
|---|---|---|
| 🔼 → | ⌃⌥⌘F10 | start the dictation (**over the reply pop-up: bind its sender first, close it** — 2026-10-09, `replyBack`; **over a ⚡ answer: a follow-up question**, the pop-up kept — 2026-10-15, `askFollowUp`); **mid-sentence it is a destination toggle** (2026-10-05, `onForwardRight`): a bound prompt goes to the caret (`aimAtCaret` — the 🔼 caret prompt, envelope and all), a caret one back to the bound terminal. Again = back, like kamikaze. **It no longer stops a bound sentence — 🔼 does**; it still ends a spawn. **With nothing bound (2026-11-22, `BoundPromptGate`, Victor: *"Să nici nu pornească în modul de bound dacă n-am terminal legat"*): at rest it starts nothing — flash `📍 Nothing bound — ⌘⌃B binds the terminal in front`; mid-sentence a caret sentence stays at the caret with the same flash** (from 2026-10-01 it re-bound the terminal bound last — `aimAtPreviousTerminal`, gone); a sentence aimed at a terminal that was unbound under him still goes to the caret. ⌘⌃D (`onLocalToggle`) never flips: it keeps its stop |
| 🔼 ← | ⌃⌥⌘F11 | cancel it — throw the audio away (a held prompt panel, a ⚡ answer still coming); **at rest — nothing to cancel — a ⚡ quick question** (2026-10-09, `QuickAsk`): a prompt (since 2026-10-15: pictures, crops, highlights) whose envelope goes to a fast model, the answer streaming into the reply pop-up (`destinations-and-outbox.md`, *⚡ Quick question*); ended like a prompt, by 🔼 |
| 🔼 ↑ | ⌃⌥⌘F8 | dictate at a session that does not exist yet |
| ◀️ held, then 🔼 | ⌃⌥⌘F7 | **bind** the terminal in front — no toggle — **and open the bound prompt at it** (2026-10-23, `onGestureBindAndDictate`, as ◀️ held + 🔼 →; Victor: *"bind-ul automat să pună la sfârșit dictarea … cât mai puține gesturi"* — 🔼 ← cancels it). **No 📸0 on that sentence** (2026-12-18, Victor: *"să nu facă și poza … că fac poza la terminal"* — it would only show the terminal just bound): `startDictation(noContext:)` → `noContextShot`, `captureContext` books the sentence without the frame (log `context screen skipped — the sentence was opened by the bind chord`); the shutter, crops and films still attach. The plain 🔼 over a Claude Code tab binds nothing again (00:25's `bindClaudeInFront(prompt:)` reverted the same night) |
| 🔼 | ⌃⌥⌘F7 | a **prompt at the caret** — in both engines, whatever is bound (2026-09-12): the context frame, `[Dictated in RO or EN]`, highlights, pictures — the terminal's envelope — and **submitted** when the caret is a Claude Code prompt (2026-09-23) |
| 🔽 ↓ | ⌃⌥⌘F12 | **during a prompt (relay's own engine): the typing box** (2026-10-07, `TypeInBox`, below); **during a plain dictation: stop it, the words alone, no Return** (2026-10-07 — 🔽 →'s own `plainToggle`; a plain sentence already in flight: swallowed, nothing unbound). Otherwise unbind — the menu's Disconnect |
| 🔽 → | ⌃⌥⌘F5 | **while a prompt records: 🧠 the session's model, round the ring Opus / high → Fable / medium → Sonnet / high → its own** (2026-11-21, three since 2026-11-22 — section *🧠 🔽 →* below); **over a ⚡ question: Google it** (2026-10-25, `onQuickGoogle` — the question ends as 🔼 ends it, `QuickAsk.searchQuery` makes a 3–8-word query of the envelope and its pictures on the waiting process, ≤ 8 s, else the words as said; the default browser opens `google.com/search?q=…`, no reply pop-up; the tap's re-fire clocks are set so the motion's echo opens nothing). **At rest: nothing, and over a plain dictation: nothing (2026-11-22 — section *A plain dictation has a cancel and a stop* below; the rest of this cell is history).** Until then **a plain dictation** (2026-09-28; the click's from 2026-09-23): start, or stop the one open — the Engine's own clean sentence on every Engine, Wispr included since 2026-10-20 (`onCleanToggle`; the hang guards and the local fallback — `dictation-source.md`), Wispr's chord only to stop a sentence his own Wispr chord started — **the words alone, at the caret even when bound**; **no attachment of any kind** — no picture, crop, ⌘⇧ pick, highlight, film or typing box (2026-10-08, below) —, no probe, no kamikaze; **its stop inserts the words and no Return** (2026-10-07; a Return after them 2026-10-05 → 10-07). Re-fires inside 0.6 s dropped (sliding, like F10), a second toggle inside 0.8 s dropped, a stop under 2 s after its start dropped; **the press after a refused start (≤ 60 s, nothing open) is that start's stop** — swallowed, flash *🔽 → — nothing was recording (the last start was refused)* (C, 2026-09-28 wave 3: TW11's "stop" opened stray sentences) |
| 🔽 | ⌃⌥⌘F6 | **with the wheel still down on a dragged box: film that box** (2026-12-10, `areaFilmFlick(click: true)` — first, ahead of the shutter); **at rest: starts the plain dictation** — 🔽 →'s own `plainToggle` (2026-10-05; Return from 2026-09-28 until then) — except: **the shutter while a prompt (🔼 / 🔼 → / 🔼 ↑) records**, refused out loud while a prompt's words are still in flight, and **during a plain dictation: stop it, insert the words, then Return** (on a plain sentence already in flight: Return after its words) |
| 🔼 ↓ | ⌃⌥⌘F9 | **over a ⚡ question: Google it AND answer it** (2026-11-11, `quickGoogleToo` — Victor: *"să deschidă Google în browser cu un search query succint … și în același timp … continui cu răspunsul tău din training data, apoi research pe net, adversarial"*): the question ends as 🔼 ends it (once the microphone has closed, the flick only marks it); `deliver` → `askQuick(google: true)` — the reply pop-up with its 🌐 + 🧐 as ever, and `QuickAsk.ask(search:)` makes the 3–8-word query on **a process of its own** (`spareSearch`, started at the flick while the words transcribe — the waiting one stays the answer's), never `current`, so a ✕ cannot keep the browser shut; the words as said if no query in 8 s (12 s cold). Hint bar `Ⓖ + ⚡` (Google's G, drawn); flash `🔎 Google + ⚡ answer`. Desk: `POST /test/quick {text, googleToo: true, wait: "all"}` → `query`, `url`, `queryMs` (opens only with `open: true`). Otherwise **kamikaze** (2026-09-23): while a sentence is open or settling, appends `kamikaze` on its own line to the delivered prompt — the agent's cue to close its terminal when done. Again = take it back. While on, the chip carries a `☠️ Kamikaze` row under the others (`RelayWindow.setKamikaze`, shot `listening-kamikaze`); no flash either way — the row is the receipt. Not in the corpus copy; cleared on cancel and at the next sentence **After a prompt landed in a terminal** (2026-10-07): `☠️ Kamikaze?` flashes beside the pointer for 3 s, and 🔼 ↓ sends `kamikaze` alone (then Return) to that session — **inside the 3 s or any time later** (2026-10-08), until the next prompt lands — see the bullet below. **No moment between a sentence's start and the next one's drops it** (2026-10-10): a prompt still on its way (spawn opening, bound delivery typing, caret Return retries) queues it, a sentence held for a bind takes the word, a plain sentence passes it to the last prompt — bullet *🔼 ↓ has an owner at every moment* |
| 🔽 ← | ⌃⌥⌘F3 | **nothing, any moment, since 2026-12-09 evening** (the 🛑 interrupt is the menu's tick — section *🛑 Every bound sentence is an interrupt by default*); ~~over a bound sentence: 🛑 interrupt (2026-11-22)~~; **any other microphone open: nothing** (2026-11-21 — 🔼 ← is the cancel; it cancelled, as 🔼 ←, from 2026-10-21, `onBackCancel`); **at rest: nothing, swallowed** (2026-12-04 — ChatGPT's voice from 2026-11-13 is removed; the Return it was from 2026-10-05 stays gone) |
| 🔽 ↑ | ⌃⌥⌘F4 | **with the wheel still down on a dragged box: film that box, the film only** (2026-11-22, `areaFilmFlick` — `screenshots-and-selection.md`); otherwise start or stop a screen recording of the whole display, while a prompt is open (nothing over a plain dictation) — **while one runs, the 🔽 click (and ⌃P) stops it instead of taking a picture** (2026-10-23, `onScreenshot` → `toggleFilm`; Victor: *"Trebuie să fie ușor să opresc … să fac poză în timpul unui film nu prea are tare sens"*) |

- **A plain dictation attaches nothing; 🔼 → / 🔼 ↑ make it a prompt, and an attachment makes that one-way** (2026-10-08; **⌃P too, and copies are gathered, since 2026-10-22** — below and `screenshots-and-selection.md`). Victor: *"If I am in plain dictation mode, there shouldn't be possible to take photos … Nor select text … Just plain dictation mode. However … I can switch into the prompting mode … once I'm in the prompting mode, then I have any of these attached … It will be unable for me to get back into the plain dictation mode."* One door, `AppDelegate.refusesAttachment` → `HotkeyTap.cleanSentenceOpen`: the shutter, `areaShot` (and the tap's crop arm — the wheel press passes as at rest), `fileSelection` (the watcher rides `attachable` too), `toggleFilm` (flash `AppDelegate.plainAttachesNothing`), `openTypeIn`. **The switch**: `syncBorrowedGestures` writes `hotkeys.relayPromptOpen = listening && !(cleanSentence && !cleanRedirected)`; it takes the sentence out of `cleanSentenceOpen` and out of F6/F12's plain branches (`promoted`), so after 🔼 → / 🔼 ↑ the back click is the **shutter**, 🔽 ↓ the typing box and 🔼 the stop — on Wispr too, where the 🔽 → arm stays up for the whole sentence. **The way back**: `aimAtCaret` (🔼 → again) returns it to plain words only while `hasAttachments` is false (pictures taken or reserved, a film, highlights, typed notes); otherwise it becomes the 🔼 caret prompt (`cleanSentence` off, `caretPrompt` on) and flashes *↩️ to the caret — still a prompt (it has attachments)*. No context frame is taken at the switch. Spec rows: `evals/test_gesture_spec.py`, *🔽 back · plain dictation, any moment*. **The app pushes its own *plain sentence open* too** (`hotkeys.relayPlainOpen = listening && cleanSentence && !cleanRedirected`, 2026-10-08): `cleanSentenceOpen` knew a Wispr plain sentence only through `backStopsWispr`, whose arm expires 12 s in when Wispr never opens its microphone — the sentence stayed open and two back clicks attached pictures to it (14:30:34/39).
- **The auto-bind over a Claude Code tab leaves the sentence plain to the hand** (2026-10-28). Victor: *"În timpul unei dictări normale, începută cu … butonul de back, nu … n-ar trebui să pot să fac poze. … Butonul de back ar trebui să opresc dictarea."* `bindClaudeInFront` (2026-10-22: a plain 🔽 over Terminal.app running Claude Code binds that tab) went through `aimAtBoundTerminal` → `cleanRedirected`, which is what 🔼 → sets — so the tap read a prompt and the next two back clicks were the shutter (`📸 attached to in-flight dictation` 15:13:45/52) instead of the stop. Now it also sets `cleanAutoBound`, and `plainToTheHand` (`cleanSentence && (!cleanRedirected || cleanAutoBound)`) feeds `relayPromptOpen` / `relayPlainOpen` and the hint bar: 🔽 stops it (the bound delivery submits), nothing attaches, the words still go to the tab. A gesture's redirect clears it (`retarget`, `aimAtCaret`, 🔼 ↑'s `convertDictationToSpawn`); ⌃P promotes it to the prompt **to that tab** (not the caret), then shoots. Spec row: *…but the auto-bind over a Claude Code tab keeps it plain to the hand*.
- **🔽 ↓ while a prompt records opens the typing box** (2026-10-07, `HotkeyTap.onTypeIn` → `AppDelegate.openTypeIn` → `TypeInBox`). Victor: *"the back button moved to the bottom … would open up a very tiny input text right next to the cursor, focused for me to type a few letters … expand the more I write … submitted by hitting enter … alt enter or shift enter … an empty line … annotated and inserted into the dictation."* Only `!wisprSentence && ownDictation && ownMicOpen` — a Wispr sentence has no clock; the plain sentence's branches come first and the unbind stays the answer at rest. The box: a non-activating panel that may become key (`TypeInPanel`, no `NSApp.activate`), below-right of the pointer, one line growing to 420 pt then wrapping, `sharingType = .none`. ⏎ files it, ⌥⏎/⇧⏎ a new line, Esc drops it; the microphone closing with it open commits what is typed (`listening`'s didSet). Filed **at the gesture's moment**, not the Return's: `fileTyped` takes a selection marker (`reserveMarkerLocked(.selection)`) and an extra row with `source == AppDelegate.typedSource`, so it lands inline as `[typed: "…"]` (`ShotMarker.Token.typed`, line breaks kept) or under the words as `[typed at 0:08: "…"]`. Submitted after the prompt was sent → dropped, flash `⌨️ Too late …`. **What he typed stays on the chip's quote row as `⌨️ …`** (2026-10-23, Victor: *"vreau să rămână acea tastare ce am tastat cu afișare în rând"*) — a copy's treatment, with its yellow blink; the 1.5 s flash that covered the chip is gone. Desk: `POST /test/type-in {text, submit}` inside `/test/dictation/start`. **Not the overlay typing affordance CLAUDE.md forbids** — that rule is about the chip. Spec row: `evals/test_gesture_spec.py`, *🔽 back · drag down during a prompt*.
- **🔼 ↓ after a prompt landed sends `kamikaze` alone** (2026-10-07). **No `☠️ Kamikaze?` flash since 2026-10-14** (Victor: *"you don't need to hint me … I know the drill … Don't show it up so visible"*) — the offer stands silently; the 3 s tooltip in the quote below is gone, shot `flash-kamikaze-offer` with it. Victor: *"At the moment that I've fired already a dictation and it's actually enacted in a terminal. For the following three seconds, there should be a tooltip next to the mouse saying «kamikaze» with question mark. And if I drag my mouse down holding the forward button, that should ship a kamikaze word alone … only after I have prompted, not clearly dictated."* `AppDelegate.offerKamikaze` arms it from the three prompt routes once the words are in — `deliverToTerminal`'s `.delivered` (🔼 →, a held sentence released), the spawn's `adoptSpawnedWindow` bind (🔼 ↑), `deliverCaretPrompt` submitted to Claude Code in Terminal.app or VS Code (🔼) — and `onGestureKamikaze` takes it (`takeKamikazeOffer`) only when no sentence is open or settling: a new sentence outranks the offer. Not armed for a plain sentence, a caret prompt pasted into a non-terminal, or a prompt that already ends in the word. The word goes by the same route the prompt took (`terminal.deliver` on `deliveryQueue`, `submitPrompt(toTTY:)`, VS Code's paste + Return, with the prompt put back on the clipboard after). Receipt: `☠️ Kamikaze sent`, 1.5 s. Shot `flash-kamikaze-offer`. **The offer outlives its flash** (2026-10-08) — Victor: *"the last terminal that has received a prompt would be sent a Kamikaze signal. Even if it's much later than the window allowed, the label disappears after a while, but then I can still."* `kamikazeOffer` has no clock: it stands until taken or replaced by the next prompt's; a next prompt that already ends in the word withdraws it. Because the flick may come long after, each route re-checks at the flick: the bound/spawn route goes through `terminal.deliver` (shell guard, `targetGone`), the Terminal.app caret route asks `TerminalBinding.claudePromptOn(tty:)` before `submitPrompt` (which has no shell guard), VS Code's asks `frontVSCodeClaudePromptTTY` is still the same tty (the word is pasted at the caret). Refused → `☠️ Kamikaze not sent — that session has ended`, 3 s.
- **🔼 ↓ has an owner at every moment from a sentence's start to the next one's** (2026-10-10). Victor: *"în timpul transcrierii am făcut simbolul de kamikaze, dar nu mi l-a preluat … de la începutul unei dictări … până la începutul unei alte dictări, trebuie să pot să fac semnul de kamikaze."* The lost flick (17:26:32, a 🔼 ↑) came after the panel had gone and before the spawned window was bound: `listening || settling` was false and no offer was armed yet → `ignored`. The same hole was ~4 s on **every bound delivery** (`terminal.deliver`'s Return watch — measured in TK1), up to ~6 s on a caret prompt's Return retries, and with an older offer standing the flick went to **that** terminal. `onGestureKamikaze` now resolves, in order: words still coming (`listening || settling || fallingBack || phase.isWaitingForWords`) and not a plain sentence → the sentence's `kamikaze`; the held panel → `toggleHeldKamikaze`; otherwise `kamikazeAfterTheWords`, which takes the **newest prompt by serial** (`promptSerial`) among (a) the prompt on its way (`leavingPrompt`, set by `promptLeaves()` in `deliverToTerminal` / `spawnClaude` / `deliverCaretPrompt`) — queued in `kamikazeQueued`, again = taken back, flash `☠️ Kamikaze — once it lands`; its `offerKamikaze(serial:)` takes it at once (VS Code after its own Return, `settle`), a route that answers with no offer calls `promptWentNowhere` → `☠️ Kamikaze not sent — …`, and 60 s with no answer (`leavingCeiling`) says the same; (b) the standing offer (a sentence held for a bind was a third owner until 2026-11-22 — nothing is held any more). **A plain sentence never takes the word** (it used to toggle the chip row and drop the word at `deliver`): its flick is the last prompt's. Desk cases `evals/plan/cases_kamikaze.py` TK1–TK4 (TK4 spawns, `WT_ALLOW_SPAWN=1`); shot `flash-kamikaze-queued`.
- **🔼 ↓ over a sentence that heard no words sends `kamikaze` alone** (2026-10-23). Victor: *"Dacă fac o dictare la caret sau legată de un terminal și nu vorbesc nimic, dar fac semnul de Kamikaze, trimite doar Kamikaze acelui terminal."* The sentence ended `No words heard` (`.failed(heardNothing)`, or `.silent`) and the flag went down with it — nothing sent (00:10:26). `dictationEndedForGood` → `kamikazeWithoutWords`: the terminal latched at the close (else the binding) gets it by `sendKamikaze` (shell guard); a caret prompt only into a Claude Code prompt in front (`submitPrompt` / VS Code paste + Return), else `☠️ Kamikaze not sent — no Claude Code prompt at the caret`. Never a plain, ⚡ or spawn sentence. The take still goes to Recover. Log `☠️ kamikaze — no words heard, …`.
- **Only the bare 🔽 submits; 🔽 → and 🔽 ↓ stop a plain dictation without a Return** (2026-10-07) — supersedes, for 🔽 →'s stop, *every plain dictation ends in a Return* (2026-10-05) below. Victor: *"when I dictate cleanly with back mouse and swipe to right, that shortcut should just insert the text, not hit the enter. The same with the back mouse and drag the mouse down at the same time. … However, the normal back should insert dictation and hit enter. Whereas at all points back plus left should mean new line wherever I am dictating or not."* `plainToggle` no longer calls `onBackSubmit` (so neither does the keyboard F5 nor right ⌥ ×2, which share it); `case VK_F6` keeps its own stops with `onBackSubmit`. F12 reads the same `wisprSentence` / `ownClean` as F6: an open plain sentence goes to `plainToggle`, one whose words are in flight is swallowed (a flick meant for it must not unbind), anything else unbinds as before — a prompt's settle included (TG20). `evals/test_gesture_spec.py --self-test` asserts the 10-05 tap (`9b2aa72`) fails the spec.
- **🔽 ← at rest does nothing: the ChatGPT shortcut is removed** (2026-12-04, Victor: *"scoate și scurtătura către ChatGPT"*, after *"automation-ul de integrare cu aplicația respectivă nu merge prea bine"*). `case VK_F3` at rest logs `🔽 ← back button flicked left at rest — nothing` and swallows the chord; over a bound sentence it is still 🛑 interrupt, with any other microphone open still nothing. **Gone**: `ChatGPTVoice.swift` (the Codex app's window driven from outside: full screen, new chat, its voice button, the side bars, the zoom), `AppMute.swift` and the *System Audio Recording Only* permission that muted that app's chime (`NSAudioCaptureUsageDescription`, `Permissions.Kind.systemAudio`), `onChatVoice`, the *he asks this app first* sentence (`chatAsk`, `startDictation(chat:)`, `watchChatSilence`, `WT_CHAT_QUESTION`), `chatVoiceEngine app` / `VoiceDialog.usesPanel`, the desk routes `POST /test/chat-voice`, `-zoom`, `-mini`, `-ax` and `state.chatVoice`. **Kept**: the voice panel (`VoiceDialog`, `codex app-server` — never the app's window), on the DJI Link button and the desk route; its two sounds are still `chat-voice-on/off.wav` (`VoiceDialog.chime`; the bound start's squelch is the first). A flick no longer ends the panel — Link, its ✕ or a stop phrase do. Victor Mac's `DjiLinkButton` comment still names `POST /test/chat-voice`; it has called `/question/toggle` since 2026-11-25. **Back with** `git revert` of the commit titled *🔽 ← at rest does nothing: the ChatGPT shortcut is removed*.
- **The DJI Link button opens this app's own voice panel** (2026-11-14, `VoiceDialog.swift`; 🔽 ← at rest opened it too until 2026-11-16, and nothing since 2026-12-04). Victor: *"chiar nu se poate face o modală flotantă doar cu răspunsul lui scris care apare cât vorbește, și căruia să-i pot vorbi?"*, then *"încearcă să implementezi în panoul nostru"*. The ChatGPT app gives its words to nobody while it speaks (the continuity file gets a reply whole, ~15 s after the question; no Accessibility tree). The same kind of voice is served by **`codex app-server`** on Codex's ChatGPT sign-in, no API key: `thread/start` (ephemeral, read-only) → `thread/realtime/start {version: "v2", outputModality: "audio"}` → microphone PCM16 24 kHz in via `thread/realtime/appendAudio`; back come `outputAudio/delta`, `transcript/delta {role, delta}` word by word for both sides, `transcript/done`, and `itemAdded input_audio_buffer.speech_started` (barge-in: playback cut, words all shown). **Compared 2026-11-14, three two-turn conversations each, synthetic speech:** own client 3/3 and the ChatGPT app 3/3, context kept in both (*"how many people live there"*, *"add ten to that"*); first sound 2.7–4.5 s after the question began here; the app's voice looked the population up (*"checking that now"*), v2 here answers on its own. **The words are shown at the pace of the voice** (`startPacer`: share of the reply's sound played × its letters, whole words, a little ahead) — sound and text both arrive faster than real time. **Echo cancellation = `inputNode.setVoiceProcessingEnabled(true)`, and then the player goes straight into `outputNode` in the output's own format** — through `mainMixerNode` `engine.start()` fails with −10875 (four variants, standalone script); the microphone arrives as 9 channels, the first is sent. The wake word is paused for the length of it. Panel: 640×230, bottom centre of the pointer's screen, movable, the reply in up to five wrapped lines with its head cut in code (`tail` — a wrapping label set to truncate its head draws one line). Desk: `POST /test/voice-dialog {action: start|stop|toggle|say, mic, silent, pcm}` (`mic: false, silent: true` = no microphone, no sound), `GET /test/state.voiceDialog`. **Proven:** the session, two-turn conversations, the pacing, the panel, the microphone opening with echo cancellation on. **Not proven: his real voice over the speakers** (whether the cancellation holds), a barge-in, how much of the plan a conversation uses.
- **The voice talks, a Claude behind it works** (2026-11-15, `VoiceBrain.swift`; Victor: *"pot să am un dialog folosind modul de voice-to-voice de la OpenAI, iar munca efectivă să i-o trimit unei instanțe de Claude din spate? Ăsta ar fi cel mai bun combo, că deja are toate memoriile"*). `fable_voice.py`'s route (2026-11-05) inside the panel: the realtime voice delegates to its background agent — the Codex thread, started with `developerInstructions` = a pure relay and `dynamicTools: [tell_claude {message, interrupt}]` (`item/tool/call` → answered `sent` at once) → one warm `claude -p` (stream-json both ways) for the length of the panel; every text block Claude writes is queued and read by the voice through `thread/realtime/appendSpeech` (one at a time; the next at the assistant's `transcript/done`, 120 s ceiling; a barge-in frees the queue, `interrupt` empties it and sends Claude a `control_request interrupt`). **Claude is his own Claude Code**: his settings, memory, skills, MCP servers, cwd `~/workspace`, `--dangerously-skip-permissions`, `--append-system-prompt` for the ear (`VoiceBrain.voicePrompt`); `WT_VOICE_BRAIN_MODEL` (**`opus`**), `WT_VOICE_BRAIN_EFFORT` (**`high`**) — *"un Opus Hi prepornit la momentul pornirii dialogului, care să rămână activ"*, same day; Fable at medium for the first hour —, **Claude holds the whole conversation** (*"se păstrează conversația cap-coadă"*): the turns it was not part of — his words the voice answered alone, and those answers (`aside`) — go in brackets ahead of the next `tell_claude` —, `WT_VOICE_RELAY_MODEL` (Codex's default); `ANTHROPIC_API_KEY` taken out of its environment. `defaults write … voiceDialogBrain off` = the voice alone, as before. **Pictures go to Claude as pixels** — the 800 px copies taken since his last words ride the next `tell_claude` (≤ 4); the voice still gets Sonnet's description. Status row `🧠 Claude: <tool>…`; the 60 s idle close waits while Claude works. **Do not give the voice a custom prompt** (it stopped delegating in `fable_voice.py`'s trials). Proven from the desk, no microphone, silent: *"ask Claude … the subject line of the latest git commit"* → `tell_claude` 18 s after the session came up → Claude answered 7 s later (a real `git log`) → read aloud word for word. Cold `claude -p` with his whole harness: ~7 s. **Not proven: his voice, Romanian, a long task with several spoken updates, an interrupt, how often the voice answers alone instead of delegating.**
  - **How the voice behaves is a file, not Claude's memory** (same day, *"există vreun mod de a-i strecura instrucțiuni modelului de voice-to-voice … vreau să pot ajusta din voce comportamentul nedorit … cum aș face să disting între memoria persistentă a lui Claude și instrucțiuni pentru modelul voice-to-voice?"*): `~/.walkie-talkie/voice-instructions.md` (`VoiceDialog.instructionsFile`) goes to the voice as a `user` text when the session comes up and again within 2 s of a change (mtime, `🗣️ 📜`), always with one fixed rule ahead of it: a request to change its own manner *for the future* is obeyed at once **and handed to the background agent**. `VoiceBrain.voicePrompt` tells Claude that such words — a "you" about how answers sound — go to that file, never its memory. Measured (synthetic speech): without the fixed rule the voice obeyed in the session (330 → 83 chars) but did not delegate, and the next session forgot; with it the request was delegated, **but Claude took "you yourself should answer…" as itself and rewrote his memory `feedback_voice_keep_replies_short.md`** (reverted) — hence the "you" sentence in the prompt (re-run: the same words now wrote the file, memory untouched); said as *"tell Claude to save this: the voice assistant must…"* the file was written, the voice was told 1 s later, and a new session answered in 76 chars against 375.
  - **The voice's own system prompt (`thread/realtime/start {prompt}`) works, and replaces the default one** (2026-11-15 evening, one scripted run each, relay thread, `includeStartupContext: false`): a style-only prompt (*pirate, ≤ 12 words*) was obeyed and **the voice stopped delegating** (*"I can't count files on yer machine"*); the same prompt **plus** *"for any request that needs the computer, files, the web, memory or real work, call the background_agent tool with the user's own words, then say only that you passed it on"* was obeyed **and delegated** (`tell_claude` 2.6 s after the question). The `background_agent` tool is there whatever the prompt (its description is in the codex binary). Not adopted: the instructions file still goes in as a `user` text (measured over more turns, and changeable mid-conversation, which a prompt is not). Same run, the **plain Codex voice** (no relay, startup context on): *"what car do I drive, check your memory"* → answered alone, *"I don't have any info"*; *"ask your background agent to look in my saved memory files…"* → the agent ran `cat …/assistant/memory/MEMORY.md`, then `user_car.md`, and the voice said the right car 11 s after the question — `~/.codex/AGENTS.md`'s shared-memory section is followed, but only when the voice delegates.
  - **Measured from the desk that day, synthetic speech, no microphone, silent** (`/tmp` drivers, not kept): Romanian asked and read back in Romanian (Ioana's voice transcribed *"Claude"* as *Clob/Clog*, the relay still passed it right); three results of one task spoken one by one, 2–3 s apart; `interrupt=true` stopped a `sleep 40` and answered the new question 5 s later; a web search (`WebSearch`, 11 s); a picture reached Claude as pixels; without *"ask Claude"* 3 of 3 work questions were delegated and 2 of 2 small-talk ones answered by the voice. **Claude's texts are read when the last one's sound has played** (the transcript's `done` comes early), and a trailing `Sources:` list is not read. **`ls ~/Downloads` hung 120 s behind a macOS privacy prompt for Walkie Talkie** (nobody at the locked screen) — the app needs Full Disk Access, or an *Allow* per protected folder.
  - **The panel starts only on an unlocked screen, and the lock ends it** (*"o să facem modul dialog să poată porni doar când ecranul e deblocat … lași cu toate uneltele posibile nerestricționate"*): `start` refuses on `CGSSessionScreenIsLocked` (every way in — wake word, 🔽 ←, Link; log `not started: the screen is locked`), `com.apple.screenIsLocked` stops a running one. That is the whole guard on an unrestricted agent — do not weaken it. Desk: `{"action": "start", "evenLocked": true}`; `state.voiceDialog {brain, brainStep, brainTold, brainModel, script}`.
- **The voice panel gets the screen, and Link ×2 mutes the microphone** (2026-11-15, Victor: *"când pun o întrebare cu butonul de forward și swipe left, el ia și o poză a ecranului … mi-ar plăcea așa, la fel. Plus, eventual, poze adiționale cu butonul de back"*; *"un click să pornească … un click să-l oprească. Două click-uri … să pună pe mute microfonul … independent de modul de dialog"*).
  - **The realtime session takes no picture** — `codex app-server` 0.164 has `thread/realtime/appendAudio` / `appendText` / `appendSpeech` only, and a `developer` text is refused (*"Developer messages are not supported for realtime sessions"*). So `VoiceDialog.look`: the display under the pointer as a prompt's 📸0 (`ScreenCapture.grab`, into `<shots>/voice/`, the panel `.none` for the frame), its 800 px copy described by a `QuickAsk.Worker` (`WT_VOICE_EYES_MODEL`, default `sonnet`, low effort; one kept warm — 5.6 s with the process start, Haiku 4.3 s but thinner), the words sent as a **`user` text**, which v2 does not answer but has. Probe: *"error code ZEBRA-7391"* in such a text → the spoken *"what is the error code on my screen"* → *"The error code is ZEBRA-7391."* Through the app (desk, no microphone, silent): picture → described in 2–8 s → the spoken question answered from it.
  - **One at the start** (taken at the gesture, described while the session comes up, held in `untold` until `thread/realtime/started`; **never of a locked screen** — a wake word can open the panel there) **and one per bare 🔽 while the panel is up** (`HotkeyTap.voiceDialogOn` ← `VoiceDialog.onChange`; `case VK_F6` first, only with no sentence open → `onVoiceShot`) — not the plain dictation's start, whose microphone the panel holds. 🔽 ← still ends the panel. Status row `📸 ×N reading the screen…`. Desk: `/test/voice-dialog {"action": "start", "look": true}` (default false from a desk), `{"action": "look"}`; `state.voiceDialog {shots, looking, told, lastLook, lookError}`.
  - **Link once = the panel on / off, Link twice = the microphone muted / live** (`DjiClicks`, `DjiClicksTests`): a second press 60–450 ms after one still waiting is the double (`onDjiDouble`), under 60 ms a bounce; **a single press therefore acts 0.45 s late**. Supersedes *drops a second press within 0.4 s* below. `MicMute.toggle`: CoreAudio's input mute on `InputDevice.resolve()`'s device — every app's microphone, the panel's included; a device with no mute switch is turned down to 0, its level kept, and `GainGuard` stands back (`MicMute.holdsDown`). **A HUD stays up while it is muted** (same day, *"să rămână persistent pe ecran, undeva jos, ca … volumul de la Mac, cum am implementat pentru addons"*; the first build's 4 s `🔇` flash was a speaker): `MicMuteHUD` — Addons' `VolumeHUD` look (200 pt dark glass, 140 pt above the bottom, the pointer's screen), `mic.slash.fill` in red + `Muted — <device>`, for any mute of the resolved device (read every 2 s, so the XLR's own tap too); live again → `mic.fill` 1.5 s, then gone. `sharingType = .none`. Desk: `POST /test/mic-mute {"on"?, "png"?: path}｜{"read": true}` → `hud {muted, visible, frame}` — proven on the Wave XLR (mute 0 → 1 → 0). **Not measured: two presses of Link on his transmitter** (the receiver was unplugged) — whether both arrive, and how far apart.
- **The DJI Mic Mini transmitter's Link button toggles the voice panel** (2026-11-13, *the same flick* as 🔽 ← until that was removed 2026-12-04; `DjiButton.swift`; Victor: *"La click pe Link pe TX DJI să pornești dialogul cu ChatGPT pt moment"*). With the receiver on USB-C a short press arrives as Consumer Volume Increment (`0x0C/0xE9`) from vendor `0x2CA3`; `hidutil property --matching '{"VendorID":0x2CA3}' --set` remaps it to **F20** (virtual key 90) on that vendor's devices only — the volume does not move, no Input Monitoring, nothing seized; F18/F19 are Wispr's. `HotkeyTap` swallows the bare F20 down and up, drops a second press within 0.4 s (`onDjiButton`). The mapping dies with the HID service, and `hidutil` exits 0 on no match: applied at launch, at every arrival of a device of that vendor (`IOServiceAddMatchingNotification` — nothing polls), read back (`holds`), taken off at quit. `GET /test/state.djiButton {at, why, exit, holds}`. **Written with the receiver unplugged — nothing here is measured on his unit yet** (does Link send `0xE9` on the Mini; does the remap survive sleep). Never double-press-and-hold Link: that is re-pairing.
- **🔽 ← cancels while a microphone is open, like 🔼 ←** (2026-10-21) — supersedes, mid-sentence, the bullet below. Victor: *"during a dictation or a prompt … either the Forward button swipe left or the back button swipe left on my mouse should do cancel both of them."* `case VK_F3` raises `onBackCancel` when `relayPromptOpen || relayPlainOpen || ownMicOpen || backStopsWispr || wisprMicIsOpen()`; `AppDelegate`'s closure is `cancelSentenceOrPanel` and, if that found nothing (the sentence ended on the way), `postReturn` — **never** `onLocalCancel`, whose at-rest branch would open a ⚡ question. Once the microphone has closed (words in flight, the held panel) the flick is the Return again, so a Return made while the words land still lands. Spec row: `evals/test_gesture_spec.py`, *🔽 back · drag left*.
- **🔽 ← is the Return key, on the mouse** (2026-10-05) — supersedes *🔽 ← cancels a Wispr sentence* (2026-09-21) and the Q6 bullet's *🔽 ← (the relay-cancel half)*. Victor: *"If I do the gesture for back and swipe to the left at any point, this means an Enter. Hitting an Enter in the terminal, for example, to submit a prompt or enter in a text file."* `case VK_F3` is `postReturn()` and nothing else — stamped `backButtonStamp`, so a held prompt panel passes it to the front app (TG11); **deliberately not routed through `submitAfterCleanWords`**, whose shell-prompt guard (Q18) would refuse the Return he asked for at a shell. Cancel is 🔼 ← alone (or ⌃Escape for a sentence started on Wispr's own key). `onWisprCancel` went with it. Spec row: `evals/test_gesture_spec.py`, *🔽 back · drag left*.
- **🔼 → mid-sentence flips bound ⇄ caret** (2026-10-05) — supersedes, for a sentence aimed at the bound terminal, *🔼 → ends the one open*. Victor: *"If, during a bound dictation, I do the gesture again to start a bound dictation, that dictation becomes a caret. If I'm repeating it one more time, it gets back to the bound status, so it's a toggle, just like kamikaze is."* The way back is the 2026-09-14 branch (`aimAtBoundTerminal`), so two flicks are a round trip. F10 raises its own `onForwardRight` → `toggleDictation(flipsDestination: true)`; ⌘⌃D and the wheel stay on `onLocalToggle` and keep their stop. The 2 s dwell still guards it, so the start's own re-fire cannot flip a sentence it just opened — **but only a sentence an F10 opened** (2026-10-08, `lastF10ActedAt`): a 🔼-click caret sentence flipped on the second flick only (*"I need to do the gesture forward swipe right twice"*, 09:15:17 — `F10 … the sentence is only 1335ms old`). Desk evals stop with `forward-click` now (`spoken`, `cases_audio.stop`); `evals/test_gesture_spec.py` mutates both halves back.
- **The bare back click starts the plain dictation, and every plain dictation ends in a Return** (2026-10-05) — supersedes, for the click at rest and for 🔽 →'s stop, the 2026-09-28 bullet below. Victor: *"butonul de back de pe mouse, gestul de back simplu, ar trebui să pornească dictarea curată. Nu doar gestul de back cu swipe la dreapta … Iar după ce inserezi textul, să pui un Enter întotdeauna … dictarea se termină cu o linie goală."* F6 with nothing open falls through to `plainToggle` (the same guards as 🔽 →), so **the back button no longer types a Return at rest**; 🔽 → still starts and stops it. Every stop through `plainToggle` queues `onBackSubmit` (Wispr's: after `postWisprRawStop`; the Engine's: before `onCleanToggle`, only while its microphone is open), so the words land and the Return follows — Q18's shell-prompt guard still holds it back at a shell. Not covered: a Wispr sentence that ends on its own (silence timeout) and the held right ⌘⌥ — no Return. `evals/test_gesture_spec.py --self-test` also asserts the 09-28 tap (`6efad93`) fails the spec.
- **The back button's two gestures swapped back** (2026-09-28) — supersedes the 2026-09-23 swap (`268b111`: the click the plain toggle, 🔽 → only Return) for everything below that names the click as the plain dictation's start/stop or 🔽 → as the Return. Victor: *"there is a bit of regression. The plain transcription, the simple dictation with no prompting, should be started on the gesture with back key and move the mouse to the right, not just by pressing back key. The back key should result in an Enter key being pressed, unless I'm doing a dictation of a prompt, in which case it results in a screenshot being taken."* So 🔽 → (F5) is the plain toggle (the 2026-09-17 shape, with the Engine and the clean envelope added since), and the click (F6) is Return, the shutter while the relay's own prompt records, and the way out of a plain sentence **with** its Return (`onBackSubmit`, which moved from F5 to F6). `evals/test_gesture_spec.py --self-test` reads `HotkeyTap.swift` at `c8d918b` (the 09-23 mapping) and asserts the spec rejects it.
- **Forward is a prompt, back is plain words** (2026-09-23, evening — `evals/test_gesture_spec.py` is the table, checked against the source; run it after touching any gesture). Victor: *"The forward click should be transcribing, basically prompting, at the carrot. There will be those metadata, the screenshot of the screen, the fact that is dictated … Clicking the back button on the mouse starts a plain voice transcription with no sorts of prompting tweaks around it. It should be just clean voice that I had."* Then: *"Enter is dispatched if I do a back click and move the mouse to my right"* and *"if I am putting my [caret] into a Claude Code terminal prompt, it should already submit the prompt."* `AppDelegate.caretPrompt` (set by `startDictation(paste:)`) makes the caret sentence `terminalLine`; `cleanSentence` (latched by `noteCleanStart` off `backStopsWispr`) makes it the words alone, at the caret even when bound — a bound delivery used to press Return itself (none since 2026-09-28, *A bound delivery leaves the Return to Victor*), and here the Return is 🔽 →'s (`onBackSubmit` → `submitAfterCleanWords`), which still submits. The Claude Code check is `TerminalBinding.frontClaudePromptTTY`: Terminal.app in front, a non-shell in front on the tab, a live `~/.claude/cwd/.last-<pid>` on the tty; IDE terminals are not covered. A sentence started with Wispr's own keyboard chord still follows the binding. → journal: *Forward is a prompt, back is plain words (2026-09-23)*
- **The back click follows the Engine** (2026-09-25). Victor: *"changing the transcription engine from wispr to elevenlabs should change it as well for «clean dictation» = back button click."* With the Engine off Wispr (`HotkeyTap.backUsesOwnEngine`, set in `wireDictationSource`) F6 no longer posts Wispr's chord: it calls `onCleanToggle` → `startDictation(paste: true, clean: true)`, the relay's own source with the same clean envelope, and a second click (or 🔽 →, which also queues the Return) stops it. `ownCleanSentence` tells that sentence apart from the forward click's, so the click is its stop and never its shutter; `cleanSentenceOpen` is what the context shot and ⌃⌥P refuse on. A Wispr sentence already open is still stopped with Wispr's chord, whatever the Engine.
- **No key held dictates — right ⌘ ×2 is the keyboard's only way in** (2026-10-23) — supersedes the two hold bullets below. Victor: *"Butonul ăsta Command din partea dreaptă să funcționeze doar ca toggle de on/off la dublu click pe el. La un singur click las-o în pace. Nu țin niciodată tasta aia apăsată. E foarte enervant."* On 2026-10-22 right ⌥ was taken out of the right ⌘⌥ hold and the hold moved to right ⌘ alone (armed 0.35 s after the press); within the hour he asked for no hold at all. The tap raises `onCleanHold` from nowhere now (`AppDelegate`'s handler stays as a dormant entry point), the *key under the pair is a shortcut* branch went with it, and `heldModifierFlags()` is always `[]`. Desk cases TW1–TW2 are retired.
- **Held right ⌘⌥ is the clean dictation too, on an Engine that is not Wispr** (2026-09-25; *gone 2026-10-23, above*). Victor: *"If I hold down the right command and the right option, that should enable the clean dictation for as long as I hold the two buttons."* `HotkeyTap.onCleanHold`: the press starts `startDictation(paste: true, clean: true)` (never over another sentence), the release ends it; a real key under the pair (`.shortcut`) or a hold under 0.35 s (`cleanHoldFloor`) cancels it quietly. The modifiers are watched, never swallowed. **Since Q9 step 2 (2026-09-28) the pair is `onCleanHold` whatever the Engine** — the tap's Wispr push-to-talk branch, `heldPairIsTheEngines` and the `WT_WISPR_STANDALONE` flag are deleted; Wispr's own push-to-talk is right ⌥⇧ (`61+60`, Q23), watched for the bridge's feed and never taken (`onWisprPushToTalk`), and a sentence started with it is Wispr's alone (not adopted, ⌘V not dropped, words not delivered). **On Engine = Wispr the hold is Wispr's** when its right ⌘⌥ + F19 shortcut is configured (`heldPairChordIsConfigured`, `postWisprHandsFreeUnderHeldPair` — `dictation-source.md`, *The bridge feeds From Walkie*); without it `onCleanHold` borrows `whisperSource` for that sentence (`borrowEngine`, no defaults / tick / flash) and gives Wispr back when nothing is open or in flight (`returnBorrowedEngine`, 0.5 s poll; `state.borrowedFrom`). **Only unstamped `flagsChanged` move the pair** (W1, 2026-09-28): every chord this app posts ends in a stamped `flagsChanged` (`TerminalBinding.tap`'s ⌘V is stamped since that day), and read as his hand it ended a hold ~0.25 s in (TW1/TW2). Those trailing events leave `HotkeyTap.heldModifierFlags()` — the pair if his hand still holds it — instead of `[]`. → `dictation-source.md`, journal *Wispr as engine: decisions Q14–Q23*.
- **The plain sentence's Return (🔽 since 2026-09-28, 🔽 → before) never lands at a shell prompt** (Q18, 2026-09-28; Victor's Q6 = C: the caret
  sentence still lands where the caret is when the words arrive). `submitAfterCleanWords` asks
  `TerminalBinding.frontTerminalShell` at the Return: Terminal.app in front with a shell (or a
  `shellCarriers` program) in its selected tab → the words stay, no Return, flash *⏎ not sent — a
  shell prompt is in front*. **VS Code's terminal holding the caret too** (2026-11-25, the
  `focusedTTY` signal: `caretInVSCodeTerminal` + the window's shell pid). Other IDE terminals,
  iTerm2, Ghostty are not covered (no caret to read).
- **The back button's click and 🔽 → swapped roles on 2026-09-23** — this supersedes the three bullets below about the back click being *the stop of a 🔽 → dictation* and *Return at every other moment*. Victor: *"când apăs butonul de back, asta doar să oprească și să pornească dictarea curată, cum ar fi Wispr normal, iar enterul să-l trimit cu gestul de back și swipe la dreapta. Așa nu avem niciun fel de race pe cine ce face."* One click used to mean a stop, a picture or a Return depending on state he could not see, and a stop clicked a beat late typed a Return. The toggle reads *stop* from the arm first (`backStopsWispr`, true before Wispr's microphone warms up) and then the microphone; a second click inside `backToggleSettleSeconds` (0.8 s) is dropped, because the microphone reads stale for up to 0.6 s after a stop and would re-open it. **The stop is checked before the shutter** (same afternoon): the relay routes a clean sentence and goes `listening`, so `dictating` was true under it and the stop click became a picture (`📸 attached to in-flight dictation` twice at 14:24:57/14:25:00). `captureContext` skips the context shot while `backStopsWispr` — *"fără poze, fără nimic"*.
- **🔼 ↑ mid-sentence converts instead of doing nothing** (2026-09-22). Victor: *"atunci când, în timpul unei dictări, mă hotărăsc să pornesc într-un terminal nou, să meargă în continuare gestul de deschidere dictare în sus cu butonul de forward și în sus."* `onGestureSpawn` used to be guarded `!listening, !recordWhenSourceReady` and dropped the gesture on the floor mid-sentence — so the one moment the decision is actually made (half a sentence in, realising this belongs in a *new* terminal) was the one moment the button did nothing at all. It now calls `AppDelegate.convertDictationToSpawn()`, which is the wheel's own second-click conversion (`onWheelDoubleSpawn`) lifted into a shared method so the two gestures cannot drift: same recording, same words, only the destination changes, and the folder menu is offered exactly as at a fresh spawn. `recordWhenSourceReady` counts as a dictation there — on a cold engine the start banked the gesture and is waiting, and the resumed start reads `spawnPending`. ~~Still a no-op for a sentence that is *already* a spawn.~~ **Since 2026-10-05 it offers the folder menu again** — Victor: *"Even if I already am in the state of opening in a new terminal, I might be able to choose a new one, or I may just as well leave it in a new terminal."* Nothing changes until a row is clicked (an *Active Terminals* row redirects to that session); the folder already picked stays if the menu fades. **A caret sentence converts too** (2026-10-04, reverses Q7): Victor, *"o dictare la caret se poate transforma într-o dictare în terminal nou, făcând gestul în sus. Să îmi arate atunci din nou dialogul cu unde vreau să pornesc."* `pasteMode` is cleared as `retarget` clears it for 🔼 → (a clean sentence gets `cleanRedirected`), and the folder menu is offered again.
- **The side buttons never reach any tap; do not look for a hold.** Measured 2026-09-09: a probe reading raw HID input reports *below every event tap*, beside a `.cghidEventTap` listener, saw the wheel perfectly (`WHEEL ▼ … ▲ ținut 5272 ms`) and the side buttons **not once**, held or clicked; killing `com.logi.cp-dev-mgr` changed nothing (the divert lives in the mouse, over Logitech's GATT service on Bluetooth LE — there is no Bolt receiver). What arrives is what Options+ *synthesises*: `TAP tastă ▼ code=124 (pid 75980)`, pid 75980 being `logioptionsplus_agent`. The earlier "~18 ms down-and-up pair" claim was wrong. → journal: *The side buttons speak in function keys (2026-09-09)*
- **The numbers are duplicated in two places and must not drift**: Options+'s own custom-gesture screen, and `HotkeyTap`'s `VK_F3…VK_F12`. Change one and the gesture goes to whatever app claims that chord instead — silently, since a chord nothing handles is a chord nothing complains about. → journal: *The side buttons speak in function keys (2026-09-09)*
- **F10 (🔼 →) can re-trigger with no autorepeat flag** (2026-09-16). Victor: *"fac gestul de forward-dreapta și cumva cred că-l fac de două ori, pentru că se și pornește și se și închide dictarea instant"* — one flick toggling the microphone open and shut in the same beat. Options+'s gesture engine sometimes re-fires the tap on the tail of one continued motion, and that second tap carries no autorepeat bit (only real key-repeat does), so the existing guard let it through and the toggle undid itself. `lastF10At` / `gestureRetriggerSeconds` drop a second F10 arriving that fast. ~~Scoped to F10 only~~ — every flick has it since 2026-09-26, next bullet but one.
- **The re-trigger window slides, and it is 0.6 s** (2026-09-18) — the 0.35 s above was measured against the last F10 *acted on*, so a train of re-fires at ~300 ms let every second one through (dropped, acted on, dropped, acted on), and it was too short for a flick made slowly: Options+ re-fires for as long as the motion lasts, not once per gesture. A dropped tap now stamps `lastF10At` too, so the guard lasts as long as the movement does. → journal: *One slow flick right is one gesture, and it cannot close what it just opened (2026-09-18)*
- **Every flick has the same 0.6 s sliding window** (2026-09-26, batch 4; TG14, TG15): 🔼 ← F11, 🔼 ↑ F8, 🔼 ↓ F9, 🔽 ← F3, 🔽 ↑ F4, 🔽 ↓ F12 through `refired` / `lastFlickAt` (per key, a dropped one stamps too), F10 and F5 keep their own. Measured before: a kamikaze flick re-fired 300 ms later took itself back; a film flick started and stopped a two-frame recording. The line is F10's: `🎯 🔼 ↓ ⌃⌥⌘F9 re-triggered 300ms after the last one — still the same motion, dropped`. Autorepeat is swallowed once, above the switch, for all ten.
- **Every chord this app takes goes through `swallow()`** (2026-09-26, TG1, TG28), never a bare `return nil`: the ten gestures (named by `gestureNames`, the one list the trace, the re-fire guard and the frozen-app drop share), ⌘⌃B, ⌘⌃D, fn+F7/F9, the panel's ⏎/⎋, the Wheel-mode shutter Return. With `POST /test/key-trace` on, each key-down is `⌨️trace ↓ key N … — SWALLOWED by <branch>`; the trace used to show only the key-up passing.
- **The prompt panel's ⏎ and ⎋ are only keys he pressed** (2026-09-26, TG11). A key-down stamped `backButtonStamp` — 🔽 →'s `postReturn`, a clean sentence's `submitAfterCleanWords` — is not the panel's and goes on to the front app (the *Rebind to…* rule of batch 2, asked in the tap because this panel never takes the keyboard). The autorepeats of the ⏎ / ⎋ that answered the panel are eaten until the key-up (`panelReturnHeld`, `panelEscapeHeld`) — they used to reach Claude Code as extra Returns, or a second Escape (its rewind); a repeat of a key already down when the panel appeared answers nothing.
- **Cancel while the prompt panel is held cancels the panel** (Victor, Q6, 2026-09-26: *"cancel (🔼←, ✕, menu) while the prompt panel is held: cancels the panel"*): 🔼 ← and the menu's Cancel Dictation go through `AppDelegate.cancelSentenceOrPanel` → the ✕'s path (`cancelHeldPrompt` → `releaseHeld(send: false)`), one line `✕ cancelled — N chars never left the overlay (<gesture> while the panel was held — Q6)`. A microphone open on a newer sentence outranks the panel. **🔼 ↓ on the held panel marks that prompt kamikaze** (TG16 — it is not committed yet), again = off; ~~🔼 ↑ on a caret sentence stays ignored (Q7)~~ — **since 2026-10-04 it converts the sentence to a spawn** (above), logged `✨ 🔼 ↑ on a caret sentence — off the caret, into a new session`.
- **A start and its stop queued behind a frozen main thread are neither acted on** (2026-09-26, TL21): every toggle the tap hands over (F10, ⌘⌃D, the wheel's) is a `ToggleTicket`; a start that waited over a second on main with its stop already queued is dropped with it — the recorder never opens — `⏸ a start and its stop were both queued behind a frozen main thread …` and the chip flashes `⏸ ignored — the Mac was frozen`.
- **While the main thread is frozen the tap fails open, except for its own chords** (2026-09-26, TG25): ⌃⌥⌘F3–F12, ⌘⌃B and ⌘⌃D are dropped (`🧊 🔼 → ⌃⌥⌘F10 dropped — the main thread is frozen …`), decided on the event alone, and not acted on later; handed through they typed escape sequences into the Claude prompt and opened the dictionary. ⌘⇧P and F7/F9 (bare or fn) are other apps' chords and pass. The gate itself: `dictation-source.md`, *A frozen app swallows nothing*.
- **A sentence younger than `gestureStopDwellSeconds` (2 s) cannot be ended by 🔼 →** (2026-09-18). Victor: *"if I hold down the forward button and move the mouse to the right, if I keep moving it to the right, that gesture both starts and then immediately ends the transcription … or at least just put a two seconds minimum threshold between stopping after starting"*. Read off `openSentenceAge`, which is `ownDictation`'s clock — so it covers the speculative ring and the caret as well. **Only the stop is guarded**: starting, the bind chord, the mid-sentence redirect, ⌘⌃D and the ⬅️ cancel are all untouched — throwing a sentence away must never be the gesture that waits. Price: a deliberate one-word dictation cannot be closed with the same flick for two seconds; ⌘⌃D closes it at once. → journal: *One slow flick right is one gesture, and it cannot close what it just opened (2026-09-18)*
- **The forward click (F7) is a caret dictation, in both engines, whatever is bound** (2026-09-12) — `onPasteToggle` → `startDictation(paste: true)`, and the source does the starting (Wispr by posting its own chord). It used to post the raw chord with Replace Wispr unticked, and that sentence was routed *by state* — to the bound terminal — which is the bug Victor found the evening the wrap shipped: *"apăsând butonul forward, click normal, el tot dictează legat de fereastră"*. His vocabulary: **🔼 click = caret (indiferent dacă e legat ceva); 🔼 → = legată; 🔼 ← = cancel (la caret sau legată); 🔼 ↑ = terminal nou — toate indiferent că Wispr sau modelul local e selectat.** The five-second bind grace that sent the click to the terminal is gone from this path for the same reason. → journal: *The forward click is the caret, and the arrow is the terminal (2026-09-12)*
- **⌃Escape typed by Victor is watched** (`onWisprMaybeCancelling`, 2026-09-12): it is Wispr's `dismiss` (`53+59`), and a sentence dismissed on Wispr's side pastes nothing, so the source ends the capture and the ring at once instead of at `settleTimeout`. Never taken; this app's own `postWisprCancel` is stamped and not reported. → journal: *The ring goes down when he dismisses in Wispr (2026-09-12)*
- **Historical — the forward click used to post Wispr's chord.** `postWisprHandsFree` types `fn ⌃ Space` — `fn ⌃ Space`, read from `prefs.user.shortcuts` in `~/Library/Application Support/Wispr Flow/config.json` as `"49+59+63": "popo"` (also there: `"61+60": "ptt"` since 2026-09-28 — `54+61` until 09-26, `54+60` on 09-27 —, `"178+59+63": "lens"`, `"53+59": "dismiss"`). Wispr cannot take the button itself: the ⌃⌥⌘F-key is refused with *"Shortcut must include a modifier key or a valid mouse button"* because Options+ stamps ⌃⌥⌘ into the flags rather than pressing them. → journal: *The forward click starts Wispr Flow too, because Wispr cannot take the button (2026-09-09)*
- **Press the chord's modifiers as keys, not just flags, and wait `settleForOptionsPlus` first.** Wispr stores three keycodes (49 Space, 59 Control, 63 fn), so fn and Control go out as real `flagsChanged` events around the Space — four events, correct under either reading — after the same settle `postReturn` waits, because it is posted from the F7 callback while Options+ has ⌃⌥⌘ on the wire. → journal: *The forward click starts Wispr Flow too, because Wispr cannot take the button (2026-09-09)*
- **The bind chord is the left button held, then the forward click — sharing F7.** Judged like the old left-plus-wheel chord: `leftIsHeld` = genuinely down (the window server is asked as well as our own bookkeeping) for `chordHoldSeconds` (0.3 s). A *click* leaves nothing held (`leftDownAt` cleared at release), so click-into-a-field-then-forward-click still dictates at the caret. **Not gated on Replace Wispr** — it says *where the words go*. **F9 is a free row**, not a second way in. → journal: *The bind is a chord again: hold the left button, click the forward one (2026-09-09)*
- **`postReturn` must sleep past Options+'s trailing flags-cleared event.** Posted inside the F6 callback the Return reached the front app as `code=36 mods=CTRL+OPT+CMD`; Terminal hands that to Claude Code as ⌥⏎ and the button inserted blank lines instead of sending the prompt. Two fixes measured and rejected: `down.flags = []` (clean against a synthesised chord, dirty against the real button — the window server merges live state back into a posted key), and polling `CGEventSource.flagsState` (answers *clean* through the whole window, because Options+ never presses ⌃⌥⌘ as keys; the Return went out 2 ms after the F6). The gap F6 → flags-cleared measured 12, 15 and 22 ms; `settleForOptionsPlus` is 45 ms, off the tap thread, with the modifier poll kept *after* it. Any key this app posts near a gesture has the same trap waiting (the selection watcher's ⌘C was caught as `code=8 mods=CTRL+OPT+CMD`). → journal: *The bind is a chord again: hold the left button, click the forward one (2026-09-09)*
- **The back click is the stop of the dictation 🔽 → started** (2026-09-17). Victor: *"butonul de Back trebuie să se transforme în a opri Wispr Flow din dictare. Să nu mai fie necesar să fac, încă o dată, gestul de Back cu dreapta … și după ce Wispr Flow nu mai dictează, revine butonul de back la tasta obișnuită de Enter."* The flick that starts it is made with the back button held, so the thumb is already on the one button that can end it; F5 arms `wisprGestureAt` and F6 consumes it, posting **the same `postWisprHandsFree` chord the second flick would have**, so the two stops cannot drift apart.
  - **The arm is decided on Wispr's own microphone, not on the relay's `listening`.** 🔽 → posts Wispr's chord raw, so with the **Engine on the local model** nothing in this app is watching Wispr at all — and that is exactly the configuration he dictates into other applications from. `AppDelegate.wisprMic` is a second `WisprWatch` with **no `onChange`**, sampled from the tap thread (`sampleIsRunningInput`, three CoreAudio reads over a cached id list). `wisprSource`'s own watch could not be borrowed: its `onChange` drives `edge(_:measured:)`, which opens captures and meters on a source that may not be the one wired up.
  - **The arm is retired by a watch, not only by being read.** A reading is not an ending: a 🔽 → dictation that stops on its own — Wispr's silence timeout, a ⌃Escape, the window closed — would leave `wisprGestureAt` standing, and the next time Wispr's microphone opened for some *other* reason the back button would read that as its own sentence still running. `AppDelegate.watchBackStop` polls the sampler every 250 ms **for the length of the arm and no longer**, and `HotkeyTap.retireWisprStop` takes it down on the first close after an open (or when the grace expires with no open at all). A **poll and not `onChange`**: the CoreAudio notification is 0–6 s late and produced no edge at all in five of five successful runs (2026-09-13).
  - **A cold-start grace of 12 s covers the gap before the microphone opens** — 324–674 ms warm, 5–6 s cold (2026-09-12), the measurement `speculativeGrace` is built on. Once the microphone closes the button is Return again with no edge to be told about, which is what makes the arm impossible to leave standing.
  - **The arm goes up before the chord is announced** (2026-10-06). `onWisprRawChord` hops to main, where `noteCleanStart` reads the arm to latch `cleanSentence`; raised after it, an idle main thread read it down and a 🔽 → sentence went to the bound terminal as a prompt, `[Dictated in RO or EN]` and all. Victor: *"When I transcribe just the clean dictation, there should be no label at the bottom"*. No `🧼 a plain dictation` line after `🎙️ 🔽 → — Wispr Flow's hands-free toggle (the start)` is the tell.
  - **The claim is consumed at the click, not at the microphone's close.** That close is a poll away, and a second back click inside it would post the toggle again and **open** a dictation — worse than a missing Return.
  - **The arm survives a restart** (2026-09-17, evening) — `Relaunch.stashBackStop` parks it on disk beside the binding whenever it *moves*, not at the restart, because `relay-restart.sh` kills from outside, `build-app.sh` replaces the bundle and a crash announces nothing. `AppDelegate.restoreBackStopAfterRestart` puts it back on **two** conditions: a marker younger than three minutes **and** Wispr's microphone open right now, asked 1.2 s after launch because `WisprWatch` answers *closed* until it has enumerated the audio process list. The age travels with the marker so the 12 s cold-start grace is not handed out twice. This is how the feature was lost the day it shipped: a 🔽 → dictation at 19:29:06 and a relaunch eight seconds into it, after which the click typed a Return into his terminal.
  - **…and since 2026-09-18 it stops ANY Wispr dictation, not only the one 🔽 → started.** Victor: *"back button alone still doesn't stop ongoing wisprflow dictation."* Where the previous bullet **logged** a Return typed over an open microphone and left it at that, the click now posts `postWisprHandsFree` and swallows the Return. The arm was never the point — it was the evidence; what he wants on this button while any Wispr sentence runs is the way out of it, and the same morning he asked for the ⚡ ring to cover the same set (`AppDelegate.wisprHearing`). A beacon that says *something is listening* over a button that will not stop it is half a gesture. `⌨️ ⬅️ back button — Return, though Wispr Flow's microphone is open: …` therefore no longer happens; the line is `🎙️ ⬅️ back button — stopping Wispr Flow's dictation (not one 🔽 → started; no Return typed)`.
    - **Gated on `ownDictation`, not on `dictating`.** While the relay is listening this button is the **shutter**, and `dictating` is only `hasDestination && listening` — an unbound or speculative relay dictation falls through to this branch with Wispr's microphone open, because it is the relay that opened it, and would be stopped by a click meant to type a Return. `ownDictation` (`listening || source.isRecording || speculative || settling`) is false for exactly the foreign sentences this is about.
    - **Both stops tell the state machine now** (`onWisprRawChord`), the armed one as well as this one. The chord this app posts is filtered out of the tap's own keyboard branch, so without it the machine never learns the sentence is over — and 🔽 → never learned it had begun. → `.claude/rules/dictation-source.md`
    - **The cost, accepted:** a back click made to type a Return while Wispr happens to be listening types nothing. That is the same trade the shutter makes for the length of a relay dictation, and the log names it.
  - **It outranks the shutter, and only for this one kind of sentence.** A 🔽 → sentence is Wispr's own: the relay rings for it and routes nothing, so a picture taken during it has no message to attach to. Every relay-started dictation keeps the shutter on this button.
- **The mouse's Return is posted by this app in Logi mode** — 🔽 ← (F3). Options+ owns the button, nothing upstream types anything: `HotkeyTap.postReturn` makes it, stamped `backButtonStamp` so the tap can tell it from a Return Victor typed. **If that branch is ever removed, the mouse loses its Return.** → journal: *Use Logi Gestures — the tick that chooses between the two sets*
- **The default is on, and it has to be written out.** `UserDefaults.bool(forKey:)` answers `false` for a key never written, which would ship the wheel gestures to the Mac already configured for the new ones. The row — `Mouse Gestures: Logi` / `: Wheel`, a submenu since 2026-09-14 — reads `object(forKey:) as? Bool ?? true`. → journal: *Use Logi Gestures — the tick that chooses between the two sets*
- **The tap subscribes to the mouse in both modes.** The event mask is fixed when the tap is created and the tick can flip at any moment; rebuilding the tap on a toggle would tear down the thing carrying ⌘⌃B while a dictation may be running. → journal: *Use Logi Gestures — the tick that chooses between the two sets*
- **The menu legend column carries both legends and picks one.** `restyleGestures` runs on the toggle as well as on every open, and the tab stop is measured against the wider of the two sets so the column cannot resize under the pointer. → journal: *Use Logi Gestures — the tick that chooses between the two sets*
- **Keep the wheel set compiled in, not commented out.** The Logi gestures live in an Options+ profile on *this* Mac; a fresh install or a training-room machine has no side buttons until that profile is rebuilt, and the wheel path needs nothing but the app. → journal: *Use Logi Gestures — the tick that chooses between the two sets*

## A plain dictation has a cancel and a stop — nothing else (2026-11-22)

Victor: *"nici kamikaze nu are sens în dictarea curată. elimină și gesturile de back - swipe right sau
down. și toate stopurile să dea și enter la final. deci dictation mai are doar cancel 🗑️ și stop pe
butonul de forward sau back. atât."* — then *"dictarea curată start: fără 🔽 →"*, *"scoate și ctrl-p"*,
and of the bar *"ce sens are copy în plain dictation?? … scoate, că nu are sens. dictez doar."*
**Supersedes, for a plain dictation, every row and bullet in this file that gives it another gesture.**

| while a plain dictation is open | does |
|---|---|
| 🔼 ← | cancel (unchanged) |
| 🔼 · 🔽 · right ⌘ ×2 | stop: the words, then Return |
| 🔼 → · 🔼 ↑ · 🔼 ↓ · 🔽 → · 🔽 ← · 🔽 ↑ · 🔽 ↓ | nothing — swallowed, no flash, no turn into a prompt |
| ⌃P | not this app's: passes through (Victor Mac's) |

- **One gate, in the tap**: `HotkeyTap.plainIgnores` (F10, F8, F9, F5, F3, F4, F12) swallowed before the
  gesture switch whenever `cleanSentenceOpen` — from the first word until the words have landed; log
  `🎙️ <gesture> over a plain dictation — nothing`. So no kamikaze for the last prompt from inside a
  plain sentence (2026-10-10's *a plain sentence passes it to the last prompt*), no `retarget` / spawn
  conversion (2026-10-08's *🔼 → / 🔼 ↑ make it a prompt*), no 🛑 on an auto-bound plain sentence, no
  🔽 → / 🔽 ↓ stop (2026-10-07). **The trackpad's swipes are the same chords** (`dispatchChord` → `handle`),
  so ☝️ / ✌️ lose the same seven. A sentence his own Wispr chord started (not the app's) keeps F12 / F6 as its stop.
- **Every stop ends in a Return**: `AppDelegate.endDictation` sets `submitAfterClean` for a plain sentence
  (🔼's `forwardClickToggle`, the menu's End Dictation, anything that ends it by his hand), `plainToggle`'s
  two stops raise `onBackSubmit` (right ⌘ ×2), the bare 🔽 already did. A cancel never comes through
  there. **Q18 still holds the Return back at a shell prompt**; an auto-bound plain sentence (over a
  Claude Code tab) is submitted by the bound delivery as before. Not covered: a sentence that ends by
  itself (the ten-minute ceiling, Wispr's silence timeout) — no Return.
- **🔽 → at rest starts nothing** (swallowed; log `🔽 → … nothing`). The bare 🔽 and right ⌘ ×2 start the
  plain dictation. Over a prompt it is still 🧠, over a ⚡ question still Google. ✌️ → is the same branch:
  nothing at rest, and the trackpad's rest bar shows a grey box there.
- **⌃P**: the 2026-10-22 branch (`onPlainToPrompt` → `promotePlainToPrompt`) is out of the tap; the handler
  stays wired and unreached. `~/.walkie-talkie/prompting` is written for a prompt only (`relayPromptOpen`),
  so Victor Mac's ⌃P is live during a plain dictation. **A plain dictation can no longer become a prompt.**
- **It gathers no copies** (2026-10-22's *Anything I Copy* exception is gone): `syncClipboardWatch` rides
  `attachable` again. The refusal flash reads `⚠️ Plain dictation — words only (🔼 starts a prompt)`
  (it named ⌃P); it is still raised by a wheel drag over a plain sentence (`onPlainRefused`).
- **The bar**: `⏹️ + ⏎` on both centres, 🗑️ on 🔼 ←, every other arm grey, no keys row (no copy, no
  `💬 / ⌃P`); without the mouse the ✌️ stop reads `⏹️ + ⏎ / ⌘⌘`.
- **Unchanged, his to decide**: how it starts (🔽, right ⌘ ×2); the wheel drag over it flashing the
  refusal; a plain sentence over a Claude Code tab still auto-binds to it.
- Tests: `HotkeyTapGestureTests` (the tap's own `handle`, no event posted), `GestureHintBarTests`,
  `evals/test_gesture_spec.py` rows *any flick but 🔼 ← during a plain dictation*, *right ⌘ ×2 during a
  plain dictation*. **Not made by hand on the mouse yet.**

## 🔼 ↑ over a ⚡ question makes it a new session's prompt (2026-11-24)

Victor: *"să pot să schimb din modul de întrebare în modul de agent, dând în sus Forward swipe up.
Pentru că uneori întrebarea vrea să rezulte într-o discuție mai complicată de prototipare … Vreau
să-mi facă, nu să-mi răspundă."* **Supersedes, for 🔼 ↑ only, the 2026-11-22 section below** — 🔼 →
over a question still does nothing.

- `HotkeyTap.questionIgnores` is `[F10]`: F8 goes on to `onGestureSpawn` → `convertDictationToSpawn`
  (the question is a caret sentence, so `pasteMode` off and `dropQuestion(for: "a new session")`): the
  same recording and pictures, the folder menu, no quick answer, no pop-up. Again = the folder menu again.
- **A follow-up takes the conversation with it** (same day, Victor: *"și transmite … ce am discutat deja ca
  întrebări"*): `dropQuestion` copies `quickThread` (≤ `QuickAsk.turnsKept`) into `carriedQuestions` (an
  `Envelope` field) when the question was a follow-up; `send` moves it onto `Message.earlier` and
  `terminalLine` writes `QuickAsk.carried` under the words — `[Before this, I asked these as ⚡ quick
  questions — continue from them:` then `Qn:` (the question's envelope), `  📸 <path>` per picture, `An:` (the
  best answer it got, `ReplyPanel.plain`). A first question carries nothing. Log `⚡ N earlier question(s) go
  with it`. Tests `QuickAskCarriedTests`. **Not seen on a live spawn.**
- **A prompt started *after* the answer takes the thread too** (2026-12-08, Victor: *"când trec din modul
  de întrebare în modul de acțiune, vreau să pasezi tot … răspunsul și întrebarea, tot"*). The log of
  15:39:55 showed a 🔼 ↑ at rest a second after a follow-up's answer: a fresh spawn, nothing carried,
  since only the conversion above carried it. Now `dictationBegan`: any prompt (new session, bound,
  caret — not a ⚡ question, not a plain dictation) opening while the ⚡ pop-up is on screen
  (`ReplyPanel.quickShown`) takes `quickThread` (≤ `turnsKept`, every question and its best answer) into
  `carriedQuestions`. Log `⚡ the pop-up is still up — N earlier question(s) go with this prompt`.
  ✕ the pop-up first to start clean. **Not seen on a live spawn.**
- The bar's 🔼 ↑ over a question is `✨ new` again (`GestureHintBar.crosses`, the README's `⚡ Question` column).
- Tests: `HotkeyTapGestureTests.testAQuestionIgnoresTheTerminalButNotTheNewSession`, `GestureHintBarTests
  .testAQuickQuestionAsks`; spec row *🔼 forward · drag up over a ⚡ question*. **Not made by hand on the mouse.**

## A ⚡ question is not redirected: 🔼 ↑ and 🔼 → do nothing over it (2026-11-22)

Victor: *"din modul question nu are sens să am ✨ sau prompt bound."* — first the bar, then, asked whether
the flicks should go too, *"și-și"*. **Supersedes, for a question, 2026-10-15's *🔼 → / 🔼 ↑ mid-sentence
make it a terminal / spawn prompt* and every row above that redirects one.**

| while a ⚡ question records | does |
|---|---|
| 🔼 | asks it |
| 🔼 ← | cancel |
| 🔼 ↓ | Google it and answer it |
| 🔽 → | Google only |
| 🔽 · 🔽 ↓ | shutter · typing box (a question is a prompt) |
| 🔼 → | nothing — swallowed, no flash |
| 🔼 ↑ | a new session's prompt (since 2026-11-24, above) |

- **The bar**: `GestureHintBar.crosses` — both arms grey boxes over a question, mouse or none.
- **The gate, in the tap**: `HotkeyTap.questionIgnores` (F10, F8) swallowed right after `plainIgnores`, before
  the gesture switch, whenever `relayQuickOpen` (`listening && quickAsk`, so the 🔽 ← Codex question too);
  log `⚡ <gesture> over a question — nothing`. Ahead of F10's left-held bind chord, so ◀️ + 🔼 → over a
  question is nothing either. The trackpad's ☝️ → / ☝️ ↑ and a Custom trigger are the same chords.
- **🔼 → over the answer's pop-up is untouched**: no question is open then (`relayQuickOpen` false), the
  flick reaches `onForwardRight` → `askFollowUp`. Once the follow-up records, the gate holds again.
- **Left in the code**: `dropQuestion` and its two callers (`retarget`, `convertDictationToSpawn`). No
  side-button flick reaches them with a question open any more, but they are not dead: the desk's
  `POST /test/gesture {"name": "forward-right" | "forward-up", "direct": true}` and Wheel mode's double
  click (`onWheelDoubleSpawn`) call the handlers round the tap's gate, and there `dropQuestion` keeps a
  redirected sentence from also being answered as a question.
- Tests: `HotkeyTapGestureTests.testAQuestionIgnoresTheTerminalAndTheNewSession`,
  `testForwardRightAndUpStillActWithNoQuestionOpen`; spec row *🔼 forward · drag right / drag up over a ⚡
  question*. **Not made by hand on the mouse.**

## 🔽 ← mid-sentence does nothing (2026-11-21)

Victor: *"curăță butonul de Back cu swipe stânga, pentru că fac mereu cancel cu butonul de forward
swipe stânga"*. Supersedes *🔽 ← cancels while a microphone is open* (2026-10-21) below: with a
microphone open F3 is swallowed and does nothing — 🔼 ← is the only cancel. At rest it was still
ChatGPT's voice (nothing since 2026-12-04). The hint bar's 🔽 ← is an empty box in every stage. `onBackCancel` is left wired,
unreached.

## 🛑 Every bound sentence is an interrupt by default (2026-12-09)

Victor: *"nu mai știu cum se făcea să forțezi interrupt … Trebuie să intre by default în modul ăsta. Control X, Control S"*.
`InterruptGate.byDefault` (`WT_INTERRUPT_DEFAULT`, then the `interruptByDefault` default; **on**): `syncBorrowedGestures` marks every
sentence bound for the terminal 🛑 as it opens (chip row `🛑 Interrupt`, the hint bar's 🔽 ← crossed out); **🔽 ← takes it back**
(`interruptTouched`, an `Envelope` field), again puts it on. The *works only in Claude Code in Terminal* flash is for a mark he made
himself (`Message.interruptAsked`); the default stays silent on an IDE or tmux target. Supersedes *off unless flicked* below.

**The menu's tick is the only control; nothing shows** (same evening, Victor: *"lasă să facă interrupt de fiecare
dată și … nu mai îmi pune nici măcar Emoji sau nici mod de a-l controla … doar un check în meniu de Walkie Talkie
dacă vreau să-l întrerup sau vreau să-l las să termine tura … nu mai apare niciun simbol de stop"*). `StatusItem`'s
`Interrupt the running turn` tick (under Autosend) writes the `interruptByDefault` default (`InterruptGate.setByDefault`);
every bound sentence takes it as it opens. **🔽 ← mid-sentence does nothing** (the flick, `InterruptGate.flick`,
`onInterruptToggle`, `relayBoundOpen` are gone); **no chip row** (`interruptRow`, `setInterrupt`, `setInterruptible`
gone, shot `listening-interrupt` deleted); **the hint bar's 🔽 ← is empty**. Supersedes *🔽 ← takes it back* above and
all of *🛑 🔽 ← over a bound sentence marks it an interrupt* below except **Delivery**, which stands.

## 🛑 🔽 ← over a bound sentence marks it an interrupt (2026-11-22)

Victor: *"la gestul de back cu swipe stânga în timpul dictării, dacă e dictare bound, doar dacă e bound dictarea, să însemne interrupt. Și să apară un tag nou în tooltip și să se manifeste ca și cum ți-aș da Control X, Control S în Claude. Adică să-ți injecteze repede ceea ce am spus eu, să nu stea în coadă. Uneori se întâmplă să aștept minute grele."*

- **What ⌃X ⌃S is on his machine**: Claude Code's default `chat:sendNow` (2.1.275+; his 2.1.330 has it,
  `~/.claude/keybindings.json` binds nothing on `ctrl+x`). Docs: *"Send your queued messages, and your
  draft with them, right away"* — work that can move to the background does and the turn reads the
  messages; a turn only writing (or running what cannot be backgrounded) is **interrupted** and the
  messages go next. `Ctrl+Enter` is the same action, but Terminal.app sends it as a plain Enter. A
  plain Enter mid-turn only queues (read at the next tool boundary). The tty has `-ixon` under Claude
  Code's raw mode (`stty -f /dev/ttys005 -a`), so `0x13` is not flow control; 136 chords in `relay.log`.
- **Every bound sentence already had the chord since 2026-11-05** (`waitsToSendNow`), but only on the
  hint `ctrl+x ctrl+s to send now` inside the tab's last 600 characters. On 2026-11-22: 56 bound
  deliveries, 19 chords — and deliveries that ended `0 extra Return(s), 5 read-back(s) — tail:
  …❯Pressuptoeditqueuedmessages` with no chord (14:01:46, 14:23:58, 14:58:55–15:00:02): queued, hint
  not read. Those are his *"minute grele"*.
- **The flick**: F3 with a microphone open asks `InterruptGate.flick(boundOpen: relayBoundOpen,
  ownDictation:, quick:)` first → `onInterruptToggle` → `AppDelegate.toggleInterrupt`. `relayBoundOpen`
  is pushed by `syncBorrowedGestures` from `boundSentenceOpen` (`InterruptGate.bound`: listening,
  something bound, not ⚡, not a spawn, not the caret, not a plain dictation at the caret — the
  auto-bound plain one over a Claude Code tab counts). Anything else: swallowed, nothing, as since
  2026-11-21. A marked sentence turned to the caret or a new session mid-way loses the mark.
- **The mark**: `interrupt`, an `Envelope` field cleared like `kamikaze`; chip row `🛑 Interrupt`
  (`RelayWindow.interruptRow`, under the 🧠 row, on the prompt panel too; shot `listening-interrupt`);
  the hint bar's 🔽 ← reads `🛑 interrupt`, crossed out once on. **Nothing in the envelope** — the agent
  is not told (no new per-message clause).
- **Delivery** (`Message.interrupt` → `TerminalBinding.deliver(_:to:interrupt:sentNow:)`): the words go
  exactly as ever — the chunk, 0.5 s, Return, the Return watch. In that watch `sendsNow(tail:sent:interrupt:)`
  presses the chord — `do script ((ASCII character 24) & (ASCII character 19))`, bytes `18 13` + the
  script's own `0D` — on the 2026-11-05 hint **or, for an interrupt, on the queue itself**:
  `queueShown`, the text after the last `❯` beginning `Press up to edit queued messages` (the empty
  box of a session holding a queue — so never a permission question, never a box with a draft). An
  idle session shows neither and gets nothing extra. Flash `🛑 Interrupt — sent now` (1.5 s).
- **Other targets**: only a Terminal.app tab and an Orca pane read the screen back
  (`Handle.readsBack`). tmux, an IDE terminal or chat, a pasted-into app: the words with their Return,
  flash `🛑 Interrupt works only in Claude Code in Terminal — sent as usual` (3 s). Codex or Copilot in
  a Terminal tab never show Claude Code's queue line, so they get the Return alone, no flash. No
  interrupt key of theirs is sent: none is known here. The shell guard is untouched.
- **Desk**: `POST /test/gesture {"name": "back-left", "direct": true}` while listening →
  `{"interrupt": true|false}`; `back-right` the same way → `{"model": "Fable/med"}`. Tests
  `InterruptGateTests` (the flick, *bound*, the bytes, `sendsNow` on the 14:23:58 screen, the receipt).
  **Not seen live** (2026-11-22: he was dictating with the installed build).

## 🧠 The ring never ends in *no mark*; every session is Opus / high; the chip shows the change (2026-12-09)

Victor: *"by default, toate conversațiile pleacă pe Opus High, toate terminalele noi, dar dacă eu schimb modelul … afișezi pentru
scurt timp Opus High și apoi îl treci pe Fable Medium … dacă mă întorc iarăși mai apăs o dată se duce pe Opus High, dar rămâne Opus
High afișat … să meargă și pe conversații existente … cu un slash model … ca prompt separat. Evaluează că merge."*

- **`ModelSwitch.assumed = .opusHigh`**: a session Walkie never switched is Opus / high (supersedes 2026-11-25's *nothing is
  assumed*), and **a spawn always gets `--model … --effort …`** — the pick, else Opus / high.
- **`flick` goes round for ever**: from Opus, Fable → Sonnet → Opus → Fable …; back on Opus is a real pick (`/model opus` typed).
- **The chip's 🧠 row** (`ModelSwitch.row`, `AppDelegate.showModelRow`): `Opus/high → Fable/med` for 1.2 s after a flick, then
  `Fable/med`; with no flick, the model Walkie last switched this very session to (`sessionModel`, an `Envelope` field, read at
  `dictationBegan`) — so it stays in sight on every later prompt. A session never switched shows no row.
- **Measured on a witness tab (Claude Code 2.1.340):** idle, `/model fable` + `/effort medium` as two lines switch it
  (`Set model to Fable 5.2`). **Mid-turn, `/model sonnet` is swallowed as text** — merged into the queued message, the model
  unchanged. So a switch to a busy session **waits for its turn to end** (`sessions/<pid>.json` `status`, polled 0.5 s, ≤
  `ModelSwitch.idleWait` 600 s, flash `🧠 Fable/med once the turn ends…`); after the wait, `/model sonnet` landed and the
  next answer was Sonnet 5.5. **`/model` also saves the pick as every new session's default** (`~/.claude/settings.json`
  `"model"` went `opus` → `fable`): `ModelSwitch.restoreDefault` puts that one line back for 3 s after the commands.
  **Not yet seen through Walkie's own delivery on a live sentence** — the witness was driven by `do script`, the same route.

## 🧠 🔽 → while a prompt records switches the session's model (2026-11-21)

- **Three in the ring since 2026-11-22** — Victor: *"Mai pune încă un model în listă. Normal pleacă de pe Opus, apoi Fable. Dacă nu, Sonnet High — când dau gestul de back cu swipe dreapta."* `ModelPick` is `opusHigh` → `fableMedium` →
  `sonnetHigh` (`/model sonnet` + `/effort high`, `--model sonnet --effort high` for a spawn, chip
  `🧠 Sonnet/high`). `ModelSwitch.flick(marked:session:)`: each flick marks the next after the one
  marked (after the session's own at first); back at the session's own = the mark off. A session on
  Opus: Fable → Sonnet → none; one Walkie switched to Fable: Sonnet → Opus → none. Supersedes *the
  other of the two* below. Tests `ModelSwitchTests`.
- **Only a moved ring sends, and nothing is assumed** (2026-11-25, after the Fable review: the per-tty
  memory outlived its session — a restart forgot it, a reused tty inherited it). Victor: *"dacă îl
  modific explicit, injectezi model effort; dacă nu ating, nu reinjectezi"*. A sentence whose ring was
  not moved types no `/model` / `/effort`. `ModelSwitch` keeps a pick per tty **and** that session's
  `claude` process (`TerminalBinding.agentProcess(onTTY:)`: the oldest `claude` on the tty, pid + start
  time; `ps` only when the tty has an entry), in memory only. A session not switched by this run of
  Walkie — after a restart, on a reused tty, a `claude` restarted in the tab, a spawn — is **unknown**:
  its ring is its own → Opus / high → Fable / medium → Sonnet / high → its own (`flick(marked:session: nil)`),
  so Opus / high is a real pick there. A known one keeps the ring above (starts after it, skips it).
  A switch that did not land, or whose `claude` `ps` cannot find, forgets the tty. Same order, glyphs
  and chip labels; nothing new on screen.


Victor: *"în timpul dictării să dau cu butonul de back și să-mi facă swipe dreapta … să se schimbe
modelul pentru acea sesiune … voi alterna între Opus High și Fable Medium … în tooltip să-mi scrie un
creier în față și apoi fable/med. Dacă repet gestul, să bucleze … înapoi la ce am avut înainte"*.

- **F5 with `relayPromptOpen && ownDictation && !relayQuickOpen` → `onModelToggle`** (before
  `plainToggle`, which refused it there), its own re-fire guard on `lastF5At`. A ⚡ question keeps
  its Google.
- **`AppDelegate.toggleModelPick`**: the other of `ModelPick.opusHigh` / `.fableMedium` than the
  session has now (`ModelSwitch.current(tty:session:)` — what Walkie switched that very session to in
  this run, else unknown since 2026-11-25, above; until then *else Opus / high*); again = taken back. `modelPick` is an `Envelope` field, cleared
  with `kamikaze` at a new sentence and a cancel; the chip shows `🧠 Fable/med` / `🧠 Opus/high` (`RelayWindow.modelRow`,
  shot `listening-model-switch`); the hint bar's 🔽 → reads `🧠 model`. A caret prompt has no session
  to switch: flash `🧠 Only for a bound or a new session`.
- **Delivery**: `send` moves it onto `Message.modelPick`. `deliverToTerminal` types `/model <alias>`
  and `/effort <level>` (Claude Code's own, argument form) by `terminal.deliver`, each a line, before
  the prompt, and remembers the tty's pick. A spawn launches
  `claude … --model fable --effort medium "<prompt>"` (`SpawnTerminal.launchClaude(flags:)`).
  Log `🧠 …`. **Not yet seen on a live session** (written 2026-11-21 evening).

## The trackpad under left ⌃⌥⌘ (2026-10-20)

Victor: *"intercept the scroll up on trackpad with one [finger] or two … while control option command
[are] pressed down … another option to trigger this Walkie Talkie without a mouse"*, then *"if I'm
pressing down Control Option Command from left side of the keyboard, I should see the same tooltips in
the bottom right corner … add a finger somehow to the center badge … while I hold this 300 millis"*.
The same day it went to two and three fingers for a few hours (three read off MultitouchSupport, the
Dock's gesture events held back) and came back: *"it's very tricky to click two fingers and three
fingers. So let's go back to one finger movement and clicks … and two fingers instead of three"*.

| gesture | is | | gesture | is |
|---|---|---|---|---|
| ☝️ click | 🔼 F7 | | ✌️ click (secondary) | 🔽 F6 |
| ☝️ ↑ | 🔼 ↑ F8 | | ✌️ ↑ | 🔽 ↑ F4 |
| ☝️ ↓ | 🔼 ↓ F9 | | ✌️ ↓ | 🔽 ↓ F12 |
| ☝️ ← | 🔼 ← F11 | | ✌️ ← | 🔽 ← F3 |
| ☝️ → | 🔼 → F10 | | ✌️ → | 🔽 → F5 |

- **The chord is the left ⌃⌥⌘ by hand**: all three device bits (`0x01`, `0x20`, `0x08`), no ⇧/fn,
  unstamped `flagsChanged` (`HotkeyTap.padChord`). A key typed under it is a ⌃⌥⌘ shortcut: the bar goes.
- **One finger = the pointer's travel** (`.mouseMoved` joined the tap mask for this alone, read only
  while the chord is down, before `noteInput`): 80 pt along one axis and 1.5× the other
  (`padDirection`); a 0.3 s pause re-arms it in the same hold.
- **The pointer stands still under the chord** (same day, Victor: *"block the move of the mouse if I
  keep these three keys down … exactly how it feels on the mouse, on the Logi"*): `holdCursor` unhooks
  the cursor from the hardware at the chord's press (`CGAssociateMouseAndMouseCursorPosition(0)` — the
  deltas keep coming) and hooks it back at the release, also while main is frozen (the frozen branch
  still follows the chord's edges). Every move under the chord is swallowed; only if the cursor
  moved anyway is it warped back (log once, `the pointer moved … though unhooked`) — a warp mutes the
  hardware's moves for a beat. Unmeasured with his hand at the time of writing.
- **Two fingers = a continuous scroll**, swallowed whole while the chord is down and for the rest of
  a scroll that began under it (momentum included) — **only its tail** (`HotkeyTap.padScrollTail`,
  2026-10-31): an event with neither a scroll nor a momentum phase belongs to no gesture and always
  passes, and momentum's end ends the ownership. Before that, ⌃⌥⌘ released ahead of the fingers left
  the gesture owned until the next one *began*, and a Logi smooth wheel (continuous, phaseless) never
  begins one: the mouse wheel was dead in every app until the trackpad was touched; 50 scroll points, one swipe per scroll; *Natural
  scrolling* undone through `isDirectionInvertedFromDevice` so ↑ is the fingers going up. A mouse
  wheel's notches pass. The first scroll of each hold is logged with its fields.
- **The clicks are taken under the chord, press and release** (`padClick`) — the one place this file
  swallows a left button, and the right button's besides a crop; Victor asked for it. Nothing
  underneath is clicked, no context menu opens.
- **A gesture is the side button's chord, not a copy of its branch** (`dispatchChord`): a ⌃⌥⌘F-key
  event stamped `trackpadStamp` (`0x7774_5041_4400_0000`) handed to `handle` and never posted — the
  re-fire, dwell and frozen-main guards are the button's own, in either gesture mode. Log
  `🖐️ ☝️ one finger up under left ⌃⌥⌘ — as 🔼 ↑ ⌃⌥⌘F8`.
- **The bar**: `onTrackpadHints` 0.3 s after the chord → `RelayWindow.setTrackpadHints` →
  `GestureHintBar.Stage.fingers` → `fingerCrosses`, at rest too and without the Logi gate. **The finger
  is drawn boxless in each cross's empty top-left cell** (`Cross.corner`, Victor: *"move the emoji
  showing how many fingers … out of any other badge … left top"*), and **the keyboard's way sits in
  the badge it stands for**: `🏁 / ⌘⌘`, `📸 / ⌃P`, a plain sentence's `⏹️ ⌘⌘`, at rest
  `🎙️ dictate ⌘⌘` (the footer of the same morning is gone).
- **⌃P is the shutter while a prompt records** (Victor: *"also allow control P as a way to take the
  screenshot … take over the shortcut and block the addon"*): bare ⌃, `relayPromptOpen && ownDictation
  && ownMicOpen`, press, release and autorepeat swallowed → `onScreenshot` (the 🔽 click's call).
  **Victor Mac owns ⌃P at every other moment and steps aside on a mark**: `HotkeyTap.relayPromptOpen`
  writes `~/.walkie-talkie/prompting` (this pid) on its rising edge and removes it on the falling one
  (and at launch); Addons' `EventTapManager.walkieIsPrompting` passes ⌃P on when the file names a live
  pid — whichever tap is first. Log `📸 ⌃P while a prompt records — the shutter`.
- **⌃P over a plain dictation makes it a prompt, then takes the shot** (2026-10-22, Victor: *"inventează
  … cum aș putea să [trec din dictare în promptare] din taste"*). `HotkeyTap`: bare ⌃P with
  `relayPlainOpen && !relayPromptOpen && ownDictation` → `onPlainToPrompt` →
  `AppDelegate.promotePlainToPrompt`: the turn `aimAtCaret` makes for a plain sentence with attachments
  (`cleanSentence` off, `caretPrompt` on, `pasteMode`, the caret pin), flash `💬 Now a prompt — at the
  caret`, then `plusOneShot` — one-way, the shot is an attachment. The key a prompt uses as its shutter,
  so the one he reaches for when he wants a picture is also the switch. **`~/.walkie-talkie/prompting`
  is written for a plain sentence too** (`relayPromptOpen || relayPlainOpen`), or Victor Mac would
  take the ⌃P. Log `💬 ⌃P over a plain dictation — it becomes a prompt, and the shutter`.
- **A prompt's gesture over a plain dictation flashes how to get one** (2026-10-22, Victor: *"dacă fac
  vreo mișcare, un gest în timpul dictării curate, care merge doar în timpul promptării, fleșuiește un
  warning"*): `⚠️ Plain dictation — ⌃P makes it a prompt`, 3 s, at most once per 3 s
  (`AppDelegate.warnPlain`). Every `refusesAttachment` door says it (shutter, crop, film,
  typing box) except the highlight watcher (`warn: false` — a selection in the field he dictates into
  is routine). The wheel drag never reached a door (the tap passes a plain sentence's press): the press
  is now watched (`plainWheelAnchorCG`) and a drag past `areaDragThreshold` calls `onPlainRefused` once,
  the press and drag still passing through.
- **The mouse's crosses carry the keys too, and a keys row sits under them** (2026-10-22, Victor: *"să-mi
  apară și shortcut-urile … pe care le pot apăsa"*). `crosses(for:)` itself writes `🏁 / ⌘⌘`,
  `📸 / ⌃P` (emoji, slash, key — the words `end` / `shot` went on 2026-10-23, *"lasă doar un slash între ele"*), a plain sentence's `⏹️ ⌘⌘` (only the trackpad's had them since 10-20; `fingerCrosses`
  inherits them now). `GestureHintBar.keys(for:)` — the keys with no gesture behind them — is drawn as
  boxes right-aligned under the 🔽 cross: plain `💬 prompt ⌃P` + `📋 copy ⌘C`, a prompt or question
  `📋 copy ⌘C`, nothing during a crop or with right ⌘⌥ held. `HINT_BAR_PNG` renders them.
- **No Logitech mouse attached → every sentence's bar is the trackpad's** (*"once you don't see the
  Logitech mouse attached … should be usable for trackpad only"*): `MouseDevices` polls the IOKit
  registry every 3 s for a HID device of primary usage mouse with vendor 0x046D (no `IOHIDManager`, no
  Input Monitoring prompt) → `RelayWindow.setNoMouse` → `Stage.noMouse`. Log `🖱️ no Logitech mouse —
  the corner bar speaks trackpad (mice: …)`. A crop keeps its mouse drawing.
  `HINT_BAR_PNG=<dir> swift test --filter GestureHintBarTests` renders `fingers`, `fingers-prompt`,
  `no-mouse-plain`.

## Wheel mode (unticked): still live code

Off by default since 2026-09-09. Everything in this section is what the menu's *Use Logi Gestures* turns back on when unticked; with it ticked the wheel is untouched and the side buttons arrive as chords instead. Middle-click-to-close-a-tab is what the default mode exists to protect (*"ideea e sa evit sa emit middle click, caci folosesc middle click sa inchid de ex taburi chrome/vsc"*).

| state | press | verdict |
|---|---|---|
| bound, not dictating | **click** | start a dictation |
| dictating | **click** | end it — transcribe and send |
| dictating | hold **2s** | **cancel** it — throw the audio away |
| **any state, bound or not** | **⌘ + click** | start a dictation **at a session that does not exist yet** — see *⌘ + the wheel* |
| anywhere, any state | **left button held ≥0.3s, then click the wheel** | **bind** — same call as ⌘⌃B, **without the toggle** |
| anywhere, any state | **left button held ≥0.3s, then the wheel held 1s** | bind **and** start the dictation at it |
| bound, any state | **right button down, then click the wheel** | **disconnect** — same call as the menu's Disconnect |
| anywhere, any state | **right button down, then the wheel held 1s** | dictate at a terminal that does not exist yet — ⌘ + the wheel, without the keyboard |
| bound, not dictating | **click twice** | the dictation the first click started **becomes** a spawn — new session, folder menu on the second click |
| nothing bound, no chord | click | passed straight through |

- **The wheel is the relay's whenever the relay runs — bound or not.** `localCapture` is true whether or not anything is bound since 2026-09-11 (`AppDelegate.syncLocalCapture`), so the table's last row and the unbound double-click branch (`idleWheelClickAt`, first click passed through, second swallowed with `wheelArmed` set / `wheelDown` cleared, carrying `wheelHeldFromPress` for the context shot) are unreachable through it. The hold went on 2026-11-22: unbound, the first click opens nothing (a bound prompt needs a binding) and the double click opens the spawn (`onWheelDoubleSpawn`). → journal: *Double-clicking the wheel turns the dictation into a spawn (2026-09-05)*
- **Judge the double click before `dictating` is consulted.** The test is `wheelDictateAt`, a stamp only *the bare wheel opening a dictation* sets — no chord and no cancel can be doubled into a spawn. Consulting `dictating` first is what killed the 2 s spawn hold: the flag only arrives from `syncBorrowedGestures` once the recording is up, ten seconds late on a cold model. → journal: *Double-clicking the wheel turns the dictation into a spawn (2026-09-05)*
- **A cold model converts like a warm one** (2026-09-26): nothing is banked any more — the first click opens the microphone at once (the WAV waits for the weights at the stop), so the second click finds `listening` and converts. `recordWhenModelReady`/`recordWhenSourceReady` and the `resumed:` start are gone. → journal: *Fixes to the test plan's findings, batch 3*
- **The second press is swallowed and left unclaimable.** It sets `wheelArmed` (the app underneath never sees a middle-up without its middle-down) and clears `wheelDown`, so `tapped` is false at the release — otherwise the click that re-aimed the dictation would immediately end it. → journal: *Double-clicking the wheel turns the dictation into a spawn (2026-09-05)*
- **The bare wheel starts without `captureContext` (`deferContext`)**; the first release takes the shot, so the picture is of the screen his finger left. The audio's zero stays the press. Every other route in (⌘⌃D, the menu, the chords) captures at the press. This is the only place `deferContext` is reachable. → journal: *Double-clicking the wheel turns the dictation into a spawn (2026-09-05)*
- **The chord does not toggle (2026-09-01).** `bindFrontmostTerminal(toggle:)` is the switch; only the chord passes `false`. Letting go already has two routes that mean nothing else — the right-held chord and the menu's Disconnect; a toggle is a trap on a gesture that has them. → journal: *The wheel is the relay's; mouse 5 is nobody's (except in Replace Wispr)*
- **Hold the wheel a further second after the left chord (`chordDictateSeconds`) and the microphone opens at the terminal just bound.** The bind still fires at the press — nothing about it is conditional on the hold. → journal: *Double-clicking the wheel turns the dictation into a spawn (2026-09-05)*
- **The right chord is judged at the press, with no hold to wait out.** The `chordHoldSeconds` threshold on it was a bug: right-press then wheel land inside 0.3 s often enough that the press fell through to the bare-wheel branch and opened a dictation *at the terminal already bound* (*"if I repeat it a bunch of times, I make it work eventually"*, 2026-09-04). `wheelRightChord` went with the second reading (2026-09-06); there is nothing left for the release to disambiguate. → journal: *The right chord has no hold to wait out (2026-09-04)*
- **`rightIsHeld` asks the window server too** (`rightDownAt > 0 || CGEventSource.buttonState(.combinedSessionState, button: .right)`): a press the tap never saw — re-enabled after a timeout, or a context menu's tracking loop in the way — leaves `rightDownAt` at zero with the finger down. **`reconcileButtons()` runs before any chord is judged** for the reverse staleness: a release the tap never saw would leave a button held for good and read every bare wheel click as a chord. → journal: *The right chord has no hold to wait out (2026-09-04)*
- **Disconnect is the first middle-button branch in `handle`.** It outranks a held prompt and a running dictation — the answer to *stop, this is going to the wrong place* — and a press it takes mid-dictation cancels the pending 2 s hold timer. The press is swallowed either way (`wheelArmed` claims the release). → journal: *The right chord means one thing again (2026-09-06)*
- **Gate it on `HotkeyTap.bound`, deliberately not `localCapture`.** The flag that means *there is a binding to let go of* must not be the one that means *the wheel may open the microphone*. With nothing bound the branch is skipped and the click stays available to whatever is underneath. → journal: *The right chord has no hold to wait out (2026-09-04)*
- **The left and right buttons are watched and never taken.** `.leftMouseDown`/`.leftMouseUp` are on the tap only to record *when* the button went down, returned untouched at the top of `handle`; a swallowed right click is a context menu that never opened. Nothing in that file may ever swallow one — it is how the Mac is used. → journal: *The right chord has no hold to wait out (2026-09-04)*
- **Do not put the 1 s start hold back.** The price of this mode is that while the relay runs middle-click in a browser does not open or close tabs; if it grates, the cheap fix is to hand the click back when the frontmost app is a browser, not the hold. → journal: *The wheel is the relay's; mouse 5 is nobody's (except in Replace Wispr)*

## Rules that hold in both modes

- **The dial does nothing over a sentence that wears the dust** (2026-12-04, `HaloStyle.dustIsForced`,
  `CaretHalo.dialStyle` → nil, no flash; the wheel is still swallowed). Victor: *"am văzut … lightning
  circle-ul … în locul dust-ului. N-ar mai trebui să mai văd niciodată"* — relay.log 12-03 10:13:56:
  one notch past Smoke (last of the offered list) wrapped to the lightning film for the rest of that
  sentence and saved `haloStyle.spawn = lightning`, which `current(for:)` does not read under
  `promptsWearDust` (same on `bound`, 11-21 and 11-24). A menu pick does not redraw such a sentence
  either. A plain dictation (`wispr`) still dials. The film remains the fallback of an engine that fails.
- **Wheel held and turned over the ring is the halo dial** (2026-09-20, `HotkeyTap.haloDial`): the next halo on a notch up, the previous on a notch down, round the list and back to the lightning film — the same list the menu's `Halo fx` row shows. **It writes the preference of the destination being worn** (2026-09-21, `dialStyle` → `haloStyle.<caret|bound|spawn>`), which it can because it turns only while the ring is up; the chip flashes the name and the destination (`✨ Tendrils · Bound terminal`). **fn + F7 / fn + F9** (and **⌘F7 / ⌘F9**, 2026-10-10) step the same list but only draw — **bare F7/F9 pass to the front app since Q10** (2026-09-26, batch 6: IntelliJ's Step Into / Resume). "fn down" is `fnKeyHeld`, tracked from the fn key's own `flagsChanged` (keycode 63): the F-key event's `.maskSecondaryFn` is stamped by macOS on every function/arrow key (a hardware F1 in relay.log: `0x800100`), so it cannot tell. Unmeasured: whether an Apple keyboard with *standard function keys* on sends fn+F7 as a media key instead (`POST /test/key-trace`, press fn+F7). **Gated on `haloUp`**, pushed from `syncBorrowedGestures` with the ring's own expression (`listening || speculative || wisprHearing`); with the ring down, or with the middle button up, **every scroll on the machine passes through untouched** — `.scrollWheel` joined the tap mask for this one branch and nothing else reads it. The button is asked of `CGEventSource.buttonState` (both state ids), because in Logi mode the press leaves no mark in this tap's gesture bookkeeping — **and, since 2026-10-31, this tap must also have seen the press itself** (`wheelPressSeen`, kept at the top of `handle` in both modes and while failing open): a release eaten by another app's tap (Victor Mac' wheel crop, ScreenBrush, an agent's unpaired click) leaves the window server believing the wheel is down for hours, and every dictation then ate every scroll on the Mac. **Same button as the crop drag, told apart by what the hand does**: the crop arms on travel past `areaDragThreshold`, the dial on the wheel turning; the first to happen owns the press — `haloDialed` refuses the crop for the rest of a press that has dialed, `areaCropping` refuses the dial (its scrolls pass through). In Wheel mode the dial claims the press as the drag does (`claimWheelPress`, hold cancelled), so the release ends nothing. One step per 120 ms, so a spin cannot skip three halos. Not fakeable from `.build/debug` (no tap); `WT_HALO_CYCLE=<s>` with `WT_HALO_DEMO` turns the dial on the live ring instead. → `.claude/rules/replace-wispr-and-halo.md`, *Other halos*
- **Mouse 4 is the shutter only while `listening`.** `AppDelegate.syncBorrowedGestures()` pushes it to the tap from both edges (a dictation starting, ending), so the recording row can never advertise it in a state where it is dead (⌘⇧-click in Chrome rode the same expression until the extension went, 2026-11-20). Borrowed in Replace Wispr too since 2026-09-08 (`live`, full stop). At rest, in Logi mode, it starts the plain dictation (2026-10-05, above); with the tick off it is Victor Mac' `BackButtonEnter` Return. → journal: *Mouse 4 is the shutter, but only while dictating*
- **Only the bare press, and both halves swallowed** (`otherMouseDown` *and* `otherMouseUp` — why the tap mask grew): ⌘+button is a separate mapping downstream, so any modifier passes straight through, and a downstream tap would otherwise see an orphan release to act on. → journal: *Mouse 4 is the shutter, but only while dictating*
- **Detect the Return-in-disguise by `backButtonStamp`, never by process name.** `0x7774_4241_434B_0000` in `eventSourceUserData`, set by Addons' `BackButtonEnter.post` / this app's `postReturn`, duplicated across the two repos and must not drift. On 2026-09-08 Addons was the newer tap (relay up since 22:14, addons since 22:37) and every press became a Return before this tap saw a button — the shot silently stopped and the Enter scrolled the Chrome page; Addons also posts genuine Returns (`KeySimulator`), so a name cannot tell them apart. Restart order is now irrelevant: whichever tap is first, the shot is taken exactly once. → journal: *Mouse 4 is the shutter, but only while dictating*
- **A press with a hold on it is claimed, not tested.** The timer (main queue) and the release (tap thread) both read `wheelDown` and acted, so a button let go in the millisecond the timer fired ran **both** halves — a disconnect *and* a spawn, or `mic.start` twice. `HotkeyTap.claimWheelPress()` takes it under `stateLock`; it sets `wheelArmed` **before** clearing `wheelDown`, because the release's swallow test reads `wheelArmed || wheelDown` and a window where neither is true is an orphan middle-up. `AppDelegate.startLocalRecording` refuses re-entry as the second net. → journal: *A cancelled sentence is kept for five minutes (2026-09-10)*
- **Nothing is replayed.** `replayMiddleClick` / `wheelReplayUntil` are gone. One rule at the release: **any release whose press we swallowed is ours**, whatever the state has become — the left button may have come up, the binding dropped; the app underneath must never be handed a middle-up it never saw a middle-down for. That is the orphan-event bug this file guards against, written a third time. → journal: *A cancelled sentence is kept for five minutes (2026-09-10)*
- **Cancelling costs a 2 s hold, and the state at the press and at the fire must agree.** The state at the press picks the timer; a dictation that ended under his finger cannot have its cancel land on the next one. Same verdict as the menu's `Cancel Dictation`. The flash says `Cancelled`, not `Dictation aborted`. → journal: *A cancelled sentence is kept for five minutes (2026-09-10)*
- **Cancelled audio is kept five minutes** (*"reține înregistrarea audio respectivă pe disk după cancel 5 minute … + menu entry de rigoare"*): in `~/Library/Caches/…/cancelled/`, a *sibling* of `shots` (`ScreenCapture.prune` walks that folder counting `.jpg`s); deleted by a timer in the running process, and a launch empties the folder outright. One is kept — a second cancel replaces the first. Words only: frames and highlights stay cleared. Destination decided at recovery (bound → the terminal, otherwise the caret), not at the cancel. A menu row (`Recover Cancelled Dictation`) and deliberately not a gesture; `POST /test/recover` from a desk. The recovered audio is filed in the corpus. → journal: *A cancelled sentence is kept for five minutes (2026-09-10)*
- **A toggle, not a push-to-talk.** A dictation aimed at an agent runs to a minute or more, and a mouse button held for a minute is a hand that cannot take the screenshots the same minute exists for. → journal: *A cancelled sentence is kept for five minutes (2026-09-10)*
- **`frontIsBindable` is still pushed from `AppDelegate` on every app activation** — the wheel no longer consults it (the chord acts wherever it is made and lets `bindFrontmostTerminal` refuse), but the menu's **Connect Terminal** row greys itself out with it. → journal: *A cancelled sentence is kept for five minutes (2026-09-10)*
- **The menu can start, end and cancel a dictation.** `Start Dictation` / `End Dictation` / `Cancel Dictation` call the same `stopLocalRecording()` a wheel tap does; the rows are always visible and merely disabled, since they are the only lines that say whether the microphone is open, and read `StatusItem.isRecording` on open. The wheel is one button on one specific mouse whose battery goes. → journal: *A cancelled sentence is kept for five minutes (2026-09-10)*
- **`MicRecorder` records 16 kHz mono 16-bit through `AVAudioConverter`** from the device's native rate; anything under 0.35 s is dropped as a misfire; the microphone is asked for **while the model loads**, not at the first press — the grant dialog is modal and mid-sentence with an agent waiting is the wrong moment. A recording is sent even below the confidence floor; the banner says the score. → journal: *A cancelled sentence is kept for five minutes (2026-09-10)*

- **Bare F5 on the keyboard is macOS Dictation's, not Walkie's** (2026-10-19). Victor: *"release the F5
  from starting the mic in the walkie-talkie so I can use the Mac dictation on F5"*. The tap's bare-F5
  branch (2026-10-02, the plain dictation's toggle) is gone; right ⌥ ×2 (right ⌘ ×2 since 2026-10-20) stays the keyboard's plain
  toggle, ⌃⌥⌘F5 (🔽 →) the mouse's. **Right ⌥⇧ opens nothing** the same day: Wispr's `61+60` ptt is
  out of its config and `onWisprPushToTalk` out of the tap (`dictation-source.md`).
- **Right ⌘ + Space is gone** (2026-10-20, the same day it came — Victor: *"I don't get the difference between command command on the right side and the command space. They both start hands free dictation. Give up on the command space"*). Right ⌘ ×2 is the keyboard's one toggle; Space under the right ⌘ passes to the front app again.
- **Right ⌘ ×2 moved from right ⌥ ×2** (2026-10-20, Victor: *"instead of right opt-opt, right cmd-cmd should open clean dictation"*) — same `plainToggle`, same 0.35 s tap / 0.45 s gap; right ⌘ alone (left ⌘ or any other modifier breaks it, a key between resets it). Right ⌥ ×2 is free for Victor Mac' emoji picker. Log `🎙️ right ⌘ double-tapped — the plain dictation's toggle (as F5)`.
- **Right ⌘ ×2 (right ⌥ ×2 until 2026-10-20; F5 until 2026-10-19) over an open prompt end it, as 🔼 would** (2026-10-09, `keyboardEndsOpenPrompt`). They used to be refused (*"the relay's own engine is mid-sentence"*) — the opening half of the no-second-engine rule applied to a stop: at 19:28 a forward-button prompt could not be closed from the keyboard and took a Force Quit. Only the keyboard triggers; the 🔽 gestures keep their mid-prompt meanings and their refusal. Log `🎙️ right ⌘ ×2 over an open prompt — its stop`.

- **A quick question is `Asking`, and its 🔽 stop says `⚡ ask`** — *since 2026-10-15 it is a prompt: 🔼 says `⚡ ask`, 🔽 `📸 shot`, 🔽 ↓ `⌨️ type`, no ✨ / ☠️ / video (`GestureHintBar`, `destinations-and-outbox.md`)* (2026-10-09, Victor: *"let's call it quick question … asking in the tooltip"*). The chip's row reads `❓ Asking → …` (`RelayWindow.asking`; the ❓ is a still of the halo's gold electric question mark, playing the film's 4 s loop at 12 fps on `RelayWindow.questionView` over a transparent hole in the words (same day, *"este și animat? Mi-ar plăcea"*) — 48 cells in `assets/question-mark-icon-8x6.png`, `tools/build-question-icon.py`; the states page and the `Transcribing...` row get the first cell, still; a ⚡ until 2026-10-12, Victor: *"în loc de fulger din fața Asking … un semnul întrebării … galben"*), and the corner hint bar's 🔽 click and 🔽 → read `⚡ ask` instead of the plain dictation's `⏹️ + ⏎` / `⏹️` — the stop asks the model and no Return follows (`GestureHintBar.Stage.quick`).
## Do not

- **The numbers are duplicated in two places and must not drift**: Options+'s own custom-gesture screen, and `HotkeyTap`'s `VK_F3…VK_F12`.
- **The literal is duplicated across the two repos and must not drift** (`backButtonStamp`, `0x7774_4241_434B_0000`).
- **If that branch is ever removed, the mouse loses its Return** (`HotkeyTap.postReturn`, 🔽 ←).
- **Do not relax that gate without re-reading this** (`bare` on both shutter routes).
- **Nothing in that file may ever swallow one** (a left or right button event).
- **No hold for a bind, under any name** (`holdsForBind` removed 2026-11-22); Pause is gone (2026-09-01).
- **The halo and the chip are veiled for the length of a wheel-drag crop** (2026-09-23; the chip the same day, `RelayWindow.veiled` hides `root`) — `CaretHalo.veiled` hides the ring's and the heads' content views (not `alphaValue`, which `refresh` rewrites at 20 Hz); everything keeps running, and it is back at the release or the cancel. Victor: *"trebuie să fie ascunsă pe durata când trag poza, ca să pot să mă concentrez pe ce selectez"*.

## The corner hint bar draws every gesture that acts (2026-10-25)

**A hidden switch takes the bar off the screen** (2026-11-22, for the teaser — Victor: *"nu arăta hint-urile astea
din colț"*): `defaults write ro.victorrentea.wispr-relay hintBarHidden -bool true` or `WT_HINT_BAR=0`
(`GestureHintBar.hidden`, read at every update). Off unless set, no menu row; the crop's own readout (the kit's
`⌘ move ⌃ square` pill and size badges) is not the bar and stays — it has its own switch, `cropReadoutsHidden` /
`WT_CROP_READOUTS=0` (`area-crop.md`).

**Glyphs alone with the mouse attached; the keys only without it; no words at all** (2026-11-22, Victor:
*"înlocuiește clipboard-ul care scrie Copy … pune iconița de Copy care e standard, cele două dreptunghiuri cumva
rotunjite. Și afișează tastele, adică Command Command pentru finish, Control P pentru poză, doar dacă nu e
mouse-ul conectat. Dacă e mouse-ul conectat, nu mă ajută. Alea, lasă doar emoji-urile, da? Gunoi, finish, new,
kamikaze. Și cred că poți chiar să scoți textele cu totul … mai puțin late acele badge-uri … la copy jos nici nu
mai spui Command [C] … Și mai pune-mi încă un badge, să fie ceva de genul select. Să aibă un caret și niște texte
pe care tragi, ca simbol, ca să înțeleg ce pot să fac în momentul acela al dictării."*) — supersedes, for what is
**drawn**, every `🗑️ discard` / `🏁 / ⌘⌘` / `📋 copy ⌘C` wording in this file and in the bullets below:
- **`crosses` / `mouse` / `keys` keep the full wording** (the spec, the tests, what a new gesture is written in);
  **`GestureHintBar.bar(for:)` is what `update` draws**, each label cut by `shown(_:keys:)`: ASCII words go
  (`🗑️ discard` → `🗑️`, `🔴 ✂️ video` → `🔴 ✂️`, `Ⓖ Google` → `Ⓖ`; a `+` stays between two glyphs), a key legend
  (a token with ⌘ ⌃ ⌥ ⇧, or `Esc`) stays only when `Stage.noMouse`, after a slash (`🏁 / ⌘⌘`, `📸 / ⌃P`,
  `⚡ / ⌘⌘`, `⏹️ / ⌘⌘`, `🎙️ / ⌘⌘`). **A label with no glyph keeps its words** — so a new gesture needs an emoji,
  or it is the one wide badge on the bar. Nothing else decides: add a string to `crosses` and it is cut the same.
- **With the mouse a key that has no gesture behind it is not drawn**: `💬 prompt ⌃P` leaves the keys row, the
  crop's palm (`Esc cancel`) is an empty box. Without it: `💬 / ⌃P`, and `Esc cancel` whole (no glyph to fall on).
- **The same rule under left ⌃⌥⌘**: the fingers' crosses with a Logitech mouse attached carry no `⌘⌘` either.
- **Copy is the Copy icon alone** (`copyKey`, SF Symbol `doc.on.doc` in the bar's ink — the chip's since
  2026-10-29) and **select is drawn** (`selectKey` → `Glyphs.select`: three lines, a stretch of the middle one
  highlighted, the I-beam at its end). Both are private-use characters in the label, painted by `drawBox` like
  Google's G (`pictureSize` / `runs`; `labelWidth` measures them — the font cannot). Row under the crosses:
  **prompt and ⚡ `copy · select`, plain `copy`** (the selection watcher runs on `attachable`, which a plain
  sentence is not; the clipboard's runs for both — `syncBorrowedGestures`). `AutoAttach`'s two switches are not
  read: the badges stay when one is off.
- **Copy is always the bar's bottom-right badge, select in the centre column** (same day, Victor: *"copy să fie
  mereu în colț dreapta jos. text selection să vină pe centru"*): `keys(for:)` ends with `copyKey` in every stage
  and the row is right-aligned (`Board.keyColumn`); pinned by `testCopyIsAlwaysTheBottomRightBadge`.
- **To the bound terminal is a drawn `>_` window, not 💻** (same day, Victor, at the wordless bar: *"ce înseamnă
  💻 în aceste poze?"* — and 💻 is the local model on the chip): `GestureHintBar.terminal` → `Glyphs.terminal`,
  on 🔼 → of a plain dictation, a ⚡ question and the trackpad's rest set. Read `💻 terminal` below as that.
- **The README shows the bar, and cannot drift** (same day, Victor: *"pune pe fiecare coloană un titlu ce
  reprezintă … și imaginea asta să fie generată și pusă și în README.md pe GitHub mereu"*).
  `GestureHintBar.sheets` — `hint-bar` (mouse attached), `hint-bar-keyboard` (none), `hint-bar-crop` — are the
  bars side by side, each under its situation's title, drawn by every shoot (`OverlayStates.finish` →
  `writeSheets` into `docs/states/`, copied to `docs/readme/` by `build-readme-shots.py`, which exits non-zero
  when one is missing). `docs/readme/hint-bar.txt` is `sheetSpec()` — every column's title and badges, the font
  and box sizes; `testTheReadmesSheetsAreThereAndCurrent` fails when the code's spec differs from the committed
  one, a PNG is gone, or `README.md` no longer shows the first two. **A red test there = run
  `./docs/shoot-overlay-states.sh` and commit `docs/readme/hint-bar*`.** A new situation worth showing is a
  `SheetColumn`.
- **Narrower, and the glyphs bigger**: font 12 → 15 pt, box 24 → 26 tall, the box's floor 68 → 38, and **each
  column is as wide as its own widest badge** (`Board.columnWidths`; all three took the widest label's until
  then). Prompt 260 → 122 pt wide (× 3 across the seam), plain 299 → 150, ⚡ 260 → 149, a crop 245 → 122; without
  the mouse 157 (plain 187). Height 220 → 234.
- **Photographed**: states page group *The corner hint bar* (`Shot.bar`, `shape: "bar"`,
  `GestureHintBar.writeStill`) — `bar-prompt-mouse` / `-no-mouse`, `bar-plain-mouse` / `-no-mouse`,
  `bar-question-mouse`, `bar-crop-mouse`, `bar-fingers-rest-no-mouse`. `HINT_BAR_PNG=<dir> swift test --filter
  GestureHintBarTests` renders every stage at the secondary's × 3 on a dark and a light desktop (`no-mouse-*`).

Victor: *"Am dat Forward sus și mi-a trecut ask în modul de terminal nou. Am dat back stânga și mi-a
făcut cancel. Ăsta n-apar pe … diagrama de butoane live"*. Three read-only audits traced each F-key
to its handler per stage and `GestureHintBar.crosses` now says what the code does:
- **every stage**: 🔽 ← `🗑️ discard` (`🗑️ cancel` until 2026-11-05 — Victor: *"să fie discard unde e coșul de gunoi"*; 2026-10-21's cancel was never drawn); 🔼 ↑ `✨ new`, `📂 folder`
  once a spawn (its folder menu again).
- **prompt**: 🔽 `⏹️ / ⌃P` while a film runs (the shutter is its stop); 🔼 → `🏁 end` on a spawn
  (nothing to flip to), else no box as before.
- **⚡ question**: 🔼 → `💻 terminal` (`dropQuestion` — a grey box and a swallowed flick since 2026-11-22), 🔽 → `Ⓖ Google`, 🔼 ↓ `Ⓖ + ⚡` (2026-11-11 — Ⓖ is Google's four-colour G, painted by `drawGoogleG` where `GestureHintBar.google` stands; Victor: *"iconița Google … nu doar o lupă"*); 🔽 ↑ stays grey and
  **`toggleFilm` refuses over a question** — a film there was never sent and kept running.
- **plain**: 🔼 `⏹️`, 🔽 ↓ `⏹️`, 🔼 → `💻 terminal`, 🔼 ↓ `☠️ last` (`kamikazeAfterTheWords`).
- **crop, drawing the destination**: right `🗑️ discard`.
- Bugs the audit found under the labels: a plain sentence made a prompt by 🔼 → / 🔼 ↑ drew the
  plain bar (`syncHalo`'s `overlay.prompting` ignored `cleanRedirected`); after ⌃P made it a
  prompt, `hotkeys.ownCleanSentence` stayed up, so right ⌘ ×2 and 🔽 ↓ did nothing
  (`promotePlainToPrompt` lowers it now); `RelayWindow.prompting` did not refresh the bar.
- **Left open**: the trackpad's at-rest set cannot know a held panel, words in flight, a reply
  pop-up under the pointer or an unbound terminal (`Stage` has none of them), so ☝️ ← `⚡ ask`,
  ☝️ → `💻 terminal`, ✌️ ↓ `🔌 unbind` are wrong in those moments; ✌️ ← posts its Return while
  left ⌃⌥⌘ is still held — suspected ⌃⌥⌘⏎ (⌥⏎ = newline in Claude Code), not tested by hand.

## ⚡ The DJI Link ×2 asks the quick question (2026-11-25)

Victor: Link pressed twice on the DJI receiver starts the ⚡ quick question, so he can ask from across the
room with no mouse; twice again while it records ends it, and it is answered. **Supersedes, for Link ×2,
2026-11-16's *two presses = ChatGPT's voice on / off*** (Victor Mac' `DjiLinkButton`, which seizes the
receiver's button and called `POST /test/chat-voice`); one press still mutes the receiver there.

| Link ×2 while | does |
|---|---|
| nothing records | a ⚡ question — `openQuickQuestion`, the very method 🔼 ← at rest calls |
| a ⚡ question records | ends it as 🔼 does (`endDictation`) — answered |
| any other sentence records, words in flight, a start the app would refuse | nothing — 409 with why |

- Victor Mac posts `POST /question/toggle` (token from `test-token`, to the port in `test-port` only); the decision is
  `QuestionToggle.decide`, `QuestionToggleTests`. Desk row in `desk-testing.md`.
- Unlike 🔼 ← at rest it never cancels: a ⚡ answer still coming is replaced by the new question
  (`QuickAsk.ask` ends the last run); a held prompt panel is not cancelled either.
- **Not pressed on the receiver yet.**
