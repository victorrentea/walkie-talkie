# Walkie Talkie — rules

A macOS overlay that relays Victor's dictation into a bound terminal, a Claude Code session it
spawns, or the caret. Recognisers: **ElevenLabs Scribe** (default since 2026-09-19), a local
Whisper, and **Wispr Flow behind a firewall** (since 2026-09-22 evening: `HotkeyTap` drops its ⌘V,
the words come from its `History` row, the relay delivers them). `README.md` says how it works.

This file holds only what every session needs. The rest is disclosed on demand:

- **`docs/journal.md`** — every decision, measurement and reversal (contents + *superseded* list at
  the top). Read the relevant section before re-deriving anything; the later date always wins.
- **`.claude/rules/*.md`** — the paid-for traps per area; each loads when a matching file is read.
  **Read the one for your area first** when starting from a task rather than a file:

  | rule file | area |
  |---|---|
  | `dictation-source.md` | recognisers, the Wispr firewall, `History` row, Scratchpad wrap, markers, env switches |
  | `desk-testing.md` | the loopback routes (`/test/*`, `GET /test/state`) — **read before driving the app from a desk** |
  | `build-and-launch.md` | `build-app.sh`, restart gate, `QuitGate`, Dock-tile restart, bundle identity |
  | `terminal-binding.md` | `TerminalBinding`, `IDEBridge`, rebind panel, session search, `relay-restart.sh` |
  | `destinations-and-outbox.md` | `AppDelegate` routing, `Outbox`, `SessionLabel` |
  | `overlay-chip.md` | `RelayWindow`, `OverlayStates`, `Glyphs`, the states page |
  | `mouse-gestures.md` | `HotkeyTap` keys and side buttons (the full gesture table) |
  | `area-crop.md` | wheel-drag crop, **the stale-⌘ rule** |
  | `screenshots-and-selection.md` | `ScreenCapture`, `SelectionCapture`, `WindowContext`, evals |
  | `whisper-and-corpus.md` | `Transcriber`, `MicRecorder`, `InputDevice`, `VoiceCorpus`, `helpers/` |
  | `replace-wispr-and-halo.md` | `CaretHalo`, `DropArrow`, `PasteHint` |
  | `spawn.md` | `SpawnTerminal`, folder menu, `ProjectList` |
  | `menu-bar.md` | `StatusItem`, `MessageLog`, `GestureGuide` |

## UI language: English only

Every string the app renders is English (projector, international rooms) — chip rows, flashes,
menus, About. Logs, comments and commits are unaffected. Strings live in
`RelayWindow.swift`, `flash(_:)` / `flashTitle(_:)` in `AppDelegate.swift`, `StatusItem.swift`
and `GestureGuide.swift`. Hidden rows count too.

## Build, install, restart

- **Build + install:** `./relay-restart.sh --build` (stages, waits for the gate, quits, swaps, relaunches).
  A bare `./build-app.sh` swaps the bundle at once — only with the app not running: a bundle
  replaced under the running app breaks its AppleEvents (every bind fails). Never commit an `.icns`.
- **Restart ONLY through `./relay-restart.sh [--build]`** — never `pkill`/`kill`/`open` by hand.
  2026-09-28, Victor: *"restart is only possible after 5 secs of inactivity after the last insert
  of text"*, then at 21:20 *"there should only be 5 seconds since the last ended dictation for the
  walkie deploy to be authorized"* — **5 s since the last ended dictation, never while any engine
  is dictating or transcribing; his typing does not hold it.** The gate waits for
  `GET /test/state.busy` false (every engine, Wispr's own mic and History row included) and 5 s
  after the last insert/dictation edge; an app that does not answer is refused (exit 4), never
  restarted blind.
  `--dry-run` checks the gate; `--force` is a human's only. If it refuses, WAIT — never override.
- **Never launch by the executable path** — `open "/Applications/Walkie Talkie.app"`; a path launch
  is a second app to TCC.
- **A fix "did not take"? Read the bundle, not the repo** (`find "/Applications/Walkie Talkie.app"
  -type f`); the About row's build stamp is the executable's mtime.
- **Nothing calls `NSApp.activate`** (only the `WisprSink` test instrument).
- **Deps:** `mlx_whisper` + `ffmpeg` for the local model; `Package.swift` needs the sibling
  checkout `../victor-mac-kit`. **No Chrome extension since 2026-11-20** (the ⌘⇧ element pick and
  the music bridge were removed — `docs/journal.md`).

## Identity and data

- **Bundle id `ro.victorrentea.wispr-relay` stays** — Accessibility, Screen Recording and mic grants
  are keyed to it. Everything else says `walkie-talkie`. Do not tidy it.
- **`~/.walkie-talkie/`**: `outbox.jsonl` (written at delivery), `voice-corpus/` + `corpus.jsonl`
  (forever — never lossy, never pruned), `bound-tty`, `relay.log`, `elevenlabs.env`, `hangs/`.
  `--home` moves outbox, corpus and key. **`~/Library/Caches/ro.victorrentea.wispr-relay/`**: shots
  staging (≤ 300 frames), `cancelled/`, message log.

## Agent rules: installed once, not sent with every prompt (2026-11-12)

- **The standing instructions (`walkie-reply`, `walkie-dict`) live in each agent's global
  instructions; a dictation carries only data** (engine · mic, folder, frames). Source of truth:
  `AgentRules.swift` (`text`, `version`). Installed at every launch: `~/.walkie-talkie/agent-rules.md`
  (read by the `walkie-inbox` mod → a system-prompt section in Claude Code), and a marked block in
  `~/.codex/AGENTS.md` and `~/.copilot/copilot-instructions.md`.
- **Change the rules' text ⇒ raise `AgentRules.version`.** Every agent then gets the long envelope
  until it holds the new version (Claude: a new session; Codex/Copilot: the next Walkie launch).
- **The short envelope goes only where the version is proven present** (`AgentRules.known(onTTY:)`:
  the mod's `.alive` beat says `rules: N`; the harness file holds the marker). IDE chat, unknown
  program, older mod, a caret not in an agent's terminal → the long envelope. Never make the short
  form unconditional. **The caret prompt too since 2026-11-13** (Victor: *"do it for caret dictation
  too"*): `deliverCaretPrompt` builds both lengths and sends the short one when the tty under the
  caret (Terminal's front tab, VS Code's focused terminal) passes `known(onTTY:minimum:)`.
- **A new instruction for agents goes into `AgentRules.text`, never as a new per-message clause.**
- **v2 (same day): `[dictated 💻 · 🎤]` replaces `[Transcribed in RO or EN by …]` and a plain frame
  gets no `[📸n = …]` row** — both only in the short envelope; the long one is unchanged. After any
  change, re-run `evals/agent-rules/run.py`.
- **v3 (2026-11-13): an area is its token alone, a film one short row** — the rules say what
  `📸n✂️x,y→x,y [moved to …]` and `🎦n` mean, so an inlined area gets no row and a footer area is
  `[📸1✂️1085,85→1350,130]` (~30 chars against 170–230). **The version needed is per message**
  (`AgentRules.needed`): v3 only with an area or a film, else v2 — sessions started before an
  upgrade keep the short form for plain prompts.
- **v4 → v5 (2026-12-18): `📸n👆x,y`, the pointing click — the wheel's since v5** (a left click for one
  morning); original's pixels, `evals/click-proof/` 35/35. Needed only by a prompt with a click; the long
  envelope carries `clickLegend`.
- **The one exception to *no per-message clause*: `AgentRules.replyNudge`** (`[a question →
  walkie-reply]`, 27 chars) under a `?` to **Copilot only** (2026-11-13). Copilot holds the rules yet
  skipped `walkie-reply` on 8/9 picture questions; no rewording fixed it (2/9), the nudge did (29/30).
  Do not extend it to Claude/Codex (20/20 without) and do not grow it into the old clause.

## The overlay is photographed

**No overlay change is finished until the states are re-shot — in the lab guest:
`./docs/shoot-overlay-states-vm.sh`** (2026-12-04, Victor: *"stările overlay-ului: în VM"*; it regenerates
`docs/overlay-states.html` — never edit it by hand; `docs/vm-lab.md`, *The overlay states, shot in the guest*).
`./docs/shoot-overlay-states.sh` is the same on the host, beside the installed app — only when he asks for it. Pointer-riding windows cannot be screenshot;
use the states page, `kill -USR1 <pid>` → `<home>/snapshot.png`, or the `WT_SHOOT_*` / `WT_HALO_DEMO`
hooks (`overlay-chip.md`, `replace-wispr-and-halo.md`).

## Gestures, in one screen

- **Keys:** ⌘⌃B and ⌘⌃D are not this app's (⌘⌃D since 2026-10-25, ⌘⌃B since 2026-12-05 — pass through; bind is Hold Left + Forward click or the menu's Bind Terminal), **⌘⌃X = the local model now** (recording or
  waiting on the cloud: this Mac transcribes the take, `via: local-forced`; 2026-09-28). Swallowed. ⌘⌃⌥D and ⌘⌃L belong to Victor Mac, ⌘⌃W to Wispr Flow.
  **Right ⌘ ×2 = the plain dictation's toggle (its stop ends in Return, like every stop — 2026-11-22) — the only keyboard way; no key held dictates** (2026-10-23: the right ⌘⌥ hold, `54+61`, and the one-day right ⌘ hold are gone; the toggle was right ⌥ ×2 until 2026-10-20, Victor Mac' emoji picker now); right ⌥⇧ opens nothing (Wispr's ptt removed 2026-10-19); **bare F5 is macOS Dictation's** (2026-10-19).
- **Trackpad, under left ⌃⌥⌘** (2026-10-20): one finger (its travel, its click) is 🔼, two fingers
  (scroll, secondary click) are 🔽 — the same F-key branches; held 0.3 s, the corner bar shows both
  crosses with ☝️ / ✌️ in the corner — and with no Logitech mouse
  attached, every sentence's bar is that one, with `⌘⌘` / `⌃P` in the badges (**the bar is glyphs alone with the
  mouse attached, keys only without it, no words** — 2026-11-22); the pointer stands still under the chord
  (`mouse-gestures.md`, *The trackpad*). **⌃P is the shutter while a prompt records** (Victor Mac' ⌃P steps aside on `~/.walkie-talkie/prompting`); **over a plain dictation it is not this app's** (2026-11-22 — it made it a prompt from 2026-10-22; the key passes, the mark is not written).
- **The clipboard always holds the finished sentence** (Q17, 2026-09-28): the envelope for a prompt,
  the clean words for a plain one, whatever the engine or destination; never restored. ⌘V re-pastes.
- **Side buttons** (Options+ → ⌃⌥⌘F3…F12, duplicated in `HotkeyTap`, must not drift;
  `evals/test_gesture_spec.py` is the spec): 🔼 = prompt at the caret (full envelope); 🔼 → at the
  bound terminal (mid-sentence: flips bound ⇄ caret, 2026-10-05 — 🔼 ends it; nothing bound: no start, 2026-11-22); 🔼 ← cancel (**every sentence bound for the terminal is a 🛑 interrupt by default since 2026-12-09; 🔽 ← while it records takes it back** — ⌃X ⌃S, Claude Code's `chat:sendNow`, once it shows the sentence queued; any other open microphone: nothing since 2026-11-21 (a cancel from 2026-10-21) — **at rest 🔽 ← does nothing, swallowed**, 2026-12-04 (the Codex/ChatGPT app's voice it opened from 2026-11-13 is removed — `mouse-gestures.md`; the voice panel is the DJI Link button's alone, no wake word opens it — **except in a "Hey Claude" call, where Link leaves voice mode and Link again resumes it in the same chat**, 2026-12-15, `ClaudeVoice.linkPress`; Link ×2 = ⚡, Victor Mac no longer seizes the receiver); **🔼 ← at rest: a ⚡ quick question** — Opus via a pre-started `claude -p`, answer in the reply pop-up, 2026-10-09; then 🔎 web check + 🧐 adversarial review, ✕ stops them, 2026-10-10; **a prompt since 2026-10-15** — pictures, crops, highlights — and **🔼 → over its pop-up asks a follow-up** with the conversation); 🔼 ↑ new session; 🔼 ↓ kamikaze (**over a ⚡ question: Google it *and* answer it**, 2026-11-11 — 🔽 → there Googles only; **🔼 → over a question does nothing**, swallowed, no flash, 2026-11-22 — `HotkeyTap.questionIgnores`; **🔼 ↑ over it makes it a new session's prompt**, 2026-11-24; 🔼 → over the *answer's* pop-up is still the follow-up); ◀️-held + 🔼 bind; **🔽 = plain dictation** (start/stop; words only, follows the Engine; **every stop inserts, then
  Return**; 🔽 → at rest does nothing since 2026-11-22). **A plain dictation has a cancel and a stop, nothing else** (2026-11-22, `HotkeyTap.plainIgnores`): 🔼 ← discards, 🔼 / 🔽 / right ⌘ ×2 stop it with a Return; 🔼 → ↑ ↓ and 🔽 → ← ↑ ↓ are swallowed, ⌃P passes, it gathers no copies and can no longer become a prompt. 🔽 is the shutter while a prompt
  records; **🔽 ↑ = the film — the whole display, or with the wheel still down on a dragged box that box alone, film only** (2026-11-22, `FilmCorner`; *after a crop films the previous box* is gone); **while a film runs no other effect is drawn** (halo, dust, edge — `FxHold`); **🔽 → while a prompt records = 🧠 the session's model** (from Opus / high, every session's start: Fable / medium → Sonnet / high → Opus / high → …, the row kept on the chip; a busy session switches when its turn ends — 2026-12-09); **🔽 ↓ while a prompt records = the typing box** (`[typed: "…"]` inline, 2026-10-07 —
  `mouse-gestures.md`). A prompt with a `?` asks the agent for `walkie-reply`, shown beside the
  pointer (`destinations-and-outbox.md`).
- **Nothing bound ⇒ no bound prompt** (2026-11-22, `BoundPromptGate`; supersedes 2026-09-26's *held 5 min for the next bind*): 🔼 → opens nothing and flashes `📍 Nothing bound — ⌘⌃B binds the terminal in front`; mid-sentence it leaves a caret sentence at the caret. The caret prompt, new session, plain dictation, ⚡ and the wake word work unbound. **A bound terminal that closes mid-dictation does not stop it**; at the end the prompt is not delivered, not pasted at the caret, not held: an `undelivered` outbox row (Prompt History), the clipboard, and `⚠️ Terminal closed — find the prompt in Prompt History or ⌘V` (`destinations-and-outbox.md`).
- **The recipient is latched when the microphone closes — which terminal, not only *not the caret*.**
  A deliberate bind mid-sentence redirects; the 10 s poll never may; a bind or unbind after the close
  changes nothing (Q2, 2026-09-26).

## Never reintroduce

- **Pause** — Disconnect is the hand-back. **The hold for a bind** (`holdsForBind`, `awaitingBind`, the `bind to send` row — removed 2026-11-22) and **the caret as a fallback for an agent's prompt** (Q4).
- **⌘⇧P re-paste** (or any re-paste key) — the clipboard holds the sentence instead (Q17, 2026-09-28).
- **Wispr's DB as a recogniser**, **`copy_last_text` by default**, **focus-stealing as the Wispr
  wrap**, **revoking Wispr's Accessibility**, **`open -a "Wispr Flow"`** — why: `dictation-source.md`.
- **Bracketed paste for terminal delivery** — Claude Code wraps it in `<pasted_content>` and the
  model treats it as data. Delivery stays a raw `do script` chunk + Return, plus up to four more
  Returns (watched 4 s, ~1/s — 2026-09-29) while the tab reads back the sentence still under `❯` or `review and press Enter to send`
  *after* the sentence's own echo (2026-09-28: Claude Code folds a Return within ~150 ms of a large
  chunk into the paste — `terminal-binding.md`).
- **A keystroke into an open dialog** (2026-11-25) — a Claude Code dialog drops the words and a Return
  picks option 1 (11-23: a public repo created). Every text, Return and ⌃X ⌃S goes through
  `TerminalBinding.holdingForDialogs` (`DialogGate`: the mod's `.dialog` flag + Terminal's screen) — `terminal-binding.md`.
- **A typing affordance on the overlay** (`RelayPanel.wantsKey` only while editing).
- **A leash/smoothing/spring** on cursor-following; **a ✕ by the pointer**; **border, blur or
  shadow** on anything that rides the pointer; **an emoji where the mouse should be drawn**
  (`Glyphs.mouse`); **the corner beacon** (the halo is the beacon).
- **A denominator in a shot's name**, **the cursor burned into the JPEG**, **F3 as the shutter**,
  the **1000 px** handover (800 is the ceiling the evals allow).

## Conventions

- `(2026-MM-DD)` in a heading marks a behaviour change; later date wins.
- A rule with a measured number keeps the number. A feature that cannot be screenshot keeps a
  `WT_SHOOT_*` route, or it cannot be reviewed.
- New detail goes into the matching `.claude/rules/` file (or the journal), not here.
- **The README's Features table carries the teaser's minute:second per feature**: a teaser recut or
  re-upload is not finished until the Pages copy is republished (`teaser/publish-pages.sh`) and the
  times and their `#t=` links are re-derived from the published file (`teaser/CLAUDE.md`).

## Memoria lui Claude

Memoria generală (cine e Victor, cum vrea să lucrezi) e în repo-ul privat `victorrentea/assistant`.
Într-o sesiune din cloud, atașează-l la sesiune și urmează-i `CLAUDE.md`-ul. Pe Mac se încarcă singură.
