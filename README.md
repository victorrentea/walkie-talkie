# 📻 Walkie Talkie

1. **Dictate** at caret + **redactor** auto-learns from 🎙️ prompted sessions
2. **Ask**: 🤖 answer from training, then internet research + quotes
3. **Prompt**:
   (a) at caret, or<br>
   (b) to a background agent session in terminal or VS Code / IntelliJ chat/terminal<br>
   (c) to a new [of a common project menu], running or exited agent session

- Voice is transcribed on **local model**\*, **Wispr Flow** or **ElevenLabs**
- … and **inserted at correct position** with what you **did while talking**:
  - **Screenshot** with **mouse location** – enough for >50% of my prompts ⭐
  - **Cropped** screen area ("look here") ± **moved** to a new location
  - **Screen recording** – to capture animation glitches (token eval-ed 🔽)
  - **Anything you select** or **copy to clipboard**, including images
  - Option to **type a few characters** – to enter new names, emojis, …
- All triggered via **mouse gestures** ± pressed keys

<!-- -->

- **Screen effects** to encourage creativity
- **Sounds** on start/stop/cancel – easier signals
- Get **agent replies at mouse** + see completed turn token cost 💰
- **Read face** (fatigue 😩 / happiness 😊) and **voice** (anger 😡 / hesitation 🤷)
- **Wake word** for handsfree question/action

<sub>\* I use a pipeline on a whisper-large-v3-turbo after **LoRA** on my voice: rented a $0.5M H100 for 2h, for $3, to train on 40h of .wav + transcription.txt</sub>

https://github.com/user-attachments/assets/0c92b580-6b19-4906-86f9-3ec6c715b043

<sub>84 s teaser, with sound. Music: "Brain Dance" by Kevin MacLeod (incompetech.com), licensed under <a href="https://creativecommons.org/licenses/by/4.0/">CC BY 4.0</a>.</sub>

<p align="center">
  <img src="docs/readme/hero.png" width="1057" alt="Dictating with three screenshots, a highlight and a Chrome element → the prompt held behind Send and Cancel → sent">
  <br><sub>talk → a few seconds to check it → sent</sub>
</p>

## Features

| | feature | in the teaser |
|---|---|---|
| 📍 | **Bind once a terminal or IDE chat pane**, then talk to it whatever you have in front: the prompt is typed behind the scenes | [0:03](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=3) · [0:43](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=43) |
| 🎙️ | **Speak the prompt**: any local voice-to-text model (eg: whisper-v3-turbo 2.3GB), Wispr Flow👑, or ElevenLabs Scribe | [0:07](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=7) |
| 📸 | **Point while you talk**: screenshots, crop [0:21](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=21) or record [0:33](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=33) a screen area, grab selected text and anything you copy to clipboard, all injected in your speech at the time you did it |  · [0:38](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=38) |
| ↔️ | **Move a screen area**: drag a box round it, shift-drag it to its new place | [0:14](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=14) |
| ✨ | **New session**, in a folder picked from a menu of usual projects | [0:47](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=47) |
| 👂 | **Wake word**: "Hey Claude" / "Hey Santa" opens a new session hands-free | [0:51](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=51) |
| ⌨️ | **Prompt at the cursor**, for an agent you did not bind | [0:55](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=55) |
| ✍️ | **Plain dictation into any app**, cleaned by a redactor and a dictionary your agents keep teaching | [0:58](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=58) |
| ⚡ | **Question mode**: an answer in a second, then web research and an adversarial review; ⏹ stops them, 🪏 digs deeper | [1:03](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=63) |
| 💬 | **The agent answers back** in a pop-up beside your pointer | |
| 💸 | **The turn's cost** by the pointer when Claude Code finishes | [0:12](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=12) |
| 🛡️ | **Never types at a shell prompt**, only into a running agent | |
| 💻 | **Everything can stay on your Mac**: local model, local files | [1:12](https://victorrentea.github.io/walkie-talkie/teaser.mp4#t=72) |

<sub>Each time opens the teaser at that moment ([the whole film](https://victorrentea.github.io/walkie-talkie/)).</sub>

## Why

- 👀 **Your eyes stay on the work**: a browser, an IDE, the projector. The terminal can sit behind other windows.
- 🎙️ **You speak instead of typing**, in Romanian, English or both mixed.
- 📸 **Context comes along**: screenshots and highlighted text.
- ⏱️ **You can still cancel**: every prompt waits a few seconds before it is sent.
- 🛡️ **It never types at a shell prompt**, only into a running agent.

## How it goes

| step | what you see |
|---|---|
| **1. Bind** a terminal running Claude Code: hold Left, click Forward (or the menu's **Bind Terminal**) | the chip by your cursor names the session |
| **2. Talk**: <kbd>⌘⌃D</kbd> to start, <kbd>⌘⌃D</kbd> again to stop | <img src="docs/readme/listening.png" width="348" alt="Dictating: the session name and one screenshot"> |
| **3. Show it what you mean**: highlight some text… | <img src="docs/readme/listening-selection.png" width="348" alt="A highlighted line rides along"> |
| **4. Check it**: the prompt waits ~6 s behind **Cancel**, then goes | <img src="docs/readme/prompt-shots.png" width="409" alt="The held prompt with two screenshots, Send and Cancel"> |

## More tricks

- ✨ **Start a new session by voice.** A new Terminal opens Claude Code with your sentence as its first prompt, in `~/workspace` or a folder you pick.
  <br><img src="docs/readme/spawn-folder.png" width="275" alt="A dictation aimed at a new session in training-assistant">
- 💻 **The cloud is slow?** <kbd>⌘⌃X</kbd> transcribes on this Mac, right away.
- 🎵 **Your music pauses** in Chrome while you talk, and resumes after.
- 📋 **The clipboard always holds the last sentence**, so <kbd>⌘V</kbd> pastes it again.

## Keys

| key | does |
|---|---|
| <kbd>⌘⌃D</kbd> | start / stop a dictation |
| <kbd>⌘⌃X</kbd> | transcribe on this Mac, now |
| <kbd>⌘⇧</kbd>-click in Chrome | add that element to the prompt |

🖱️ It can also be driven entirely from the mouse, with Logitech side-button gestures or the
wheel. The menu bar icon lists every action next to the gesture that does it.

## Install

There is no release to download: it is built from source, on the Mac that runs it.

```bash
xcode-select --install            # once: the Swift toolchain (or full Xcode); skip if `swift --version` answers
curl -fsSL https://claude.ai/install.sh | bash     # Claude Code, if it is not there yet
git clone https://github.com/victorrentea/walkie-talkie.git ~/workspace/walkie-talkie
cd ~/workspace/walkie-talkie
./build-app.sh                    # → /Applications/Walkie Talkie.app (first build 2–10 min, silent while it compiles)
mkdir -p ~/.local/bin && ln -sf "$PWD/helpers/walkie-reply" "$PWD/helpers/walkie-dict" ~/.local/bin/
echo 'export WALKIE_SHOTS="$HOME/Library/Caches/ro.victorrentea.wispr-relay/shots"' >> ~/.zshrc
open "/Applications/Walkie Talkie.app"
```

- 🛠️ Builds with the Command Line Tools alone (Swift 6.3, checked on a clean macOS 26 on 2026-12-12) or with Xcode. The default branch is `master`.
- 📂 The clone stays: the app runs `helpers/` from it, and the agent rules call `walkie-reply` / `walkie-dict` by bare name, hence the two links on `PATH` (`~/.local/bin`, where Claude Code's installer puts `claude` too).
- 🍏 Apple silicon only: the vendored projectM libraries are arm64.
- 📦 [`victor-mac-kit`](https://github.com/victorrentea/victor-mac-kit) is fetched from GitHub on the first build, unless it is checked out next to this folder (then that copy is used).
- 🔏 Without `CODESIGN_IDENTITY` the app is signed ad hoc, and macOS forgets the Accessibility grant on every rebuild; any local self-signed code-signing certificate fixes that.
- 🔐 Grant the permissions below when macOS asks.
- 🗣️ Pick a recogniser from the menu: **ElevenLabs Scribe** (key in `~/.walkie-talkie/elevenlabs.env`), a **local Whisper** (`pip install mlx-whisper`, plus `ffmpeg`) or **Wispr Flow**. **The default is ElevenLabs**, so without a key nothing transcribes (the log says `⚠️ ElevenLabs: no API key`) until you pick 💻 Local in Engine.
- 💻 **No account at all — the local Whisper:** `python3 -m pip install --user mlx-whisper` (Apple's own `/usr/bin/python3` is enough, ~3 min) and `ffmpeg` **at `/opt/homebrew/bin/ffmpeg` or `/usr/local/bin/ffmpeg`** — the app looks only there, not on your `PATH` (`brew install ffmpeg`; without Homebrew, a static arm64 build copied into `/usr/local/bin`, which needs `sudo`). The first pick of 💻 downloads `whisper-large-v3-turbo` (~1.6 GB, ~2 min).
- 📜 **Agent rules — a required step, done by the app at every launch.** Walkie writes its standing instructions (when to run `walkie-reply`, when `walkie-dict`) once, where each agent reads its global instructions, so a dictation carries only data. Nothing to run by hand for Codex and Copilot. For Claude Code the short form needs the `walkie-inbox` mod, which lives in a **private** repository for now: without it every prompt reaches Claude Code in the long envelope, which carries the same rules itself — nothing breaks. Details under [Agent rules](#agent-rules-the-instructions-live-in-the-agent-not-in-every-prompt).

### Permissions

| Permission | What the app does with it | Without it | |
|---|---|---|---|
| **Accessibility** | hears the mouse gestures and shortcuts in every app, types the sentence at the caret, reads the selected text | no gesture or shortcut works | required |
| **Microphone** | records your dictation | nothing to transcribe | required |
| **Screen & System Audio Recording** | screenshots, area crops and screen recordings attached to a prompt | black pictures; dictation still works | required |
| **Automation ▸ Terminal** | sends the prompt into the bound Terminal tab, opens new sessions | no binding; prompts go to the caret only | required |
| **Camera** | 🙂 *Read my face*: tags a smile, tiredness or looking away; no picture is kept | no face tag | optional |
| **Open at Login** | starts the app at login | start it by hand | optional |

The menu's last row before Quit turns into `❌ 2 permissions missing` while a required one is not granted; a click opens the **Permissions** page ([row](docs/readme/permissions-menu-row.png), [page](docs/readme/permissions-page.png)), which says what each is for and opens the right pane of System Settings. On the page a required permission that is missing wears ❌, an optional one that is not granted ⚠️ — and nothing at all while its feature is switched off (the Camera with 🙂 *Read my face* unticked); the optional ones never change the menu. With everything granted the page is one link away, at the foot of the Gesture Guide. The app only ever reads these states; macOS asks at launch (the first three) and at the first use (the rest). A missing permission switches off only what needs it, the chip says which one, and the feature is back when you grant it — at once for Accessibility, Screen Recording and Automation; the Microphone needs the Quit & Reopen macOS offers.

👉 Every state the overlay can be in, photographed: [docs/overlay-states.html](docs/overlay-states.html)

<br>

---

# The long version

*For agents, and for anyone who wants the details.* This is the map. Every rule,
with the measurement or the incident behind it, lives in
[`.claude/rules/`](.claude/rules/) (one file per area) and
[`docs/journal.md`](docs/journal.md). Where they disagree with this page, they win.

The relay is **one-way and non-interactive** by design: the agent gets your words
and cannot ask anything back, because you are not reading the terminal.

## Where the words go

| destination | how you aim at it | what happens |
|---|---|---|
| **a bound terminal** | hold Left, click Forward on it | typed in and submitted, wherever your cursor is |
| **a new Claude Code session** | 🔼 ↑ | a new Terminal window starts `claude "<your words>"`, then gets bound |
| **the caret** | 🔼 (forward click) | pasted where you are typing; submitted if that is a Claude Code prompt |

- **Nothing bound? A prompt for the bound terminal does not start**: the chip says `Nothing bound — hold Left, click Forward to bind the terminal in front`. The caret prompt, a new session and plain dictation work without a binding.
- **The recipient is fixed when the microphone closes.** Binding something else afterwards does not redirect a sentence already said. If its terminal closes while you talk, keep talking: the prompt is not sent anywhere else, it stays in **Prompt History** and on the clipboard, and the chip says so.
- **The clipboard always holds the last finished sentence**, so <kbd>⌘V</kbd> pastes it again.

### Bound terminals

| what | addressed by | delivered with | takes focus? |
|---|---|---|---|
| Terminal.app tab | its **tty** | `do script` | no |
| tmux pane | its **`%pane`** | `send-keys` | no |
| VS Code / IntelliJ terminal | the editor's extension ([`victor-vsc`](https://github.com/victorrentea/victor-vsc), [`live-coding`](https://github.com/victorrentea/live-coding)) | the terminal widget's own API | no |
| any other editor (fallback) | its pid | paste + Return | ~200 ms, then put back |

- **It never types at a shell prompt.** Before *every* delivery it checks the foreground job; a shell, or anything that hands the line to one (`ssh`, `sudo`, `less`, `docker`…), is refused. The test fails closed. At a prompt, a dictated *"delete the build folder"* would be run.
- **A raw chunk plus Return, never a bracketed paste**: Claude Code wraps a paste in `<pasted_content>` and the model treats it as data. Up to four more Returns follow if the sentence is still sitting under `❯`.
- Binding draws a blue rectangle that flies from the window into the chip; sending draws a white outline from the panel onto the terminal.

### A new session

- **🔼 ↑** (in Wheel mode: ⌘ + wheel click, or double click) aims the dictation at a session that does not exist yet. Mid-sentence it re-aims the open one.
- A **folder menu** pops up: active terminals, pinned and recent projects. Untouched, the folder is `~/workspace`.
- The prompt travels in **argv** (via a file, never through the keyboard), so it cannot be run by a shell, typed early, or mangled by quotes.

### The caret

- **🔼, the forward click**: a prompt at the caret, carrying everything below (screenshots, highlights, picks).
- **🔽, or right ⌘ ×2**: a plain dictation, the words alone, then Return. Wispr Flow's habit, with this app's engine. While it records only two things act: 🔼 ← discards it, 🔼 or 🔽 stops it.

## What rides along with the words

Every attachment is a **token where you made it**, and a legend under the words says
where the files are. A real one:

```
[📸0 auto]
make the overlay draw above the screen grow effect, right now it ends up under it

kamikaze

[Transcribed in RO or EN by ☁️ ElevenLabs Scribe]
[📁=$WALKIE_SHOTS/2026-10-04-17-13-27]
[📸0 = 📁/screenshot-0-800px.jpg, or -original.jpg at 3456x2234px]
```

### Agent rules: the instructions live in the agent, not in every prompt

Until 2026-11-12 every dictation ended with two instruction clauses (~120 tokens, the same words
each time). They are now installed **once per agent**, and the envelope keeps only what changes.

| agent | where the rules are installed | who installs them |
|---|---|---|
| Claude Code | a system-prompt section added by the `walkie-inbox` mod (`victor-skills-private/mods/walkie-inbox`), read from `~/.walkie-talkie/agent-rules.md` | **you enable the mod once** (`walkie-inbox@victor-skills-private` in `~/.claude/settings.json`; a private repo for now, so others get the long envelope); Walkie writes the file at launch |
| Codex CLI | a marked block in `~/.codex/AGENTS.md` | Walkie, at launch |
| Copilot CLI | a marked block in `~/.copilot/copilot-instructions.md` | Walkie, at launch |

The block sits between `<!-- walkie-talkie rules vN -->` and `<!-- walkie-talkie rules end -->`;
everything outside it is yours and is never touched. A newer Walkie replaces the block in place.
To uninstall, delete the block (it comes back at the next launch while the app is installed).

**A destination that does not hold the current version gets the long envelope**, exactly as
before: the caret, an IDE chat, a Claude Code session without the mod (or started before the rules
changed), any other program. So a short prompt never reaches an agent that cannot read it. The log
says `📜 short envelope` each time one is sent.

Before (what an agent without the rules still gets):

```
[📸0 auto]
why is the build red?

[Transcribed in RO or EN by 💻 Local Whisper Turbo LoRA · 🎤]
[If I asked you a question, also run: walkie-reply "<the answer in ≤2 short sentences>" [--image <path> when a small picture says it better]. Only to answer me — never to ask me something, never to report work done.]
[If you are 100% sure a term I said came out misheard (a name, a tool, a technical word — not a Romanian ending), also run: walkie-dict add "<right spelling>" --heard "<as transcribed>". Silently, no need to tell me.]
[📁=$WALKIE_SHOTS/2026-11-12-13-09-24]
[📸0 = 📁/screenshot-0-800px.jpg, or -original.jpg at 1920x1080px]
```

After (an agent that holds the rules — v2, the same evening: the engine and microphone as icons,
and no row for a plain frame, since the rules say `📸n` is `📁/screenshot-n-800px.jpg`):

```
[📸0 auto]
why is the build red?

[dictated 💻 · 🎤]
[📁=$WALKIE_SHOTS/2026-11-12-13-09-24]
```

Rows that say something of their own stay: `[📸1 at 0:04]` for a frame the words could not
carry, areas (`✂️`), Chrome picks, recordings (`🎦`), highlights.

### Screenshots

- **📸0 is automatic**: the screen as it was when you started talking (`auto`). The token says no pointer coordinates (2026-10-21); the prompt panel draws the pointer as a yellow dot on its preview.
- **More shots**: the shutter (🔽 in Logi mode, the back button in Wheel mode) while a prompt records. The frame flies into the chip's 📸 and a red target blooms on the desktop where the pointer was. **Nothing is drawn into the picture**: a mark would cover what it points at.
- **A region**: hold the wheel and drag during a dictation (`✂️x,y→x,y` in the token). ⌘ moves the box, ⌥ draws it from the middle, Esc calls it off. It is Victor Mac' crop, shared through `victor-mac-kit`.
- **Two files per shot**: the retina original, and an 800 px copy that the agent reads. Same answers in the evals, about 40% fewer tokens.
- `$WALKIE_SHOTS` must be exported in `~/.zshrc`. It points at `~/Library/Caches/ro.victorrentea.wispr-relay/shots/` (the newest 300 frames are kept).

### Highlighted text

- **Highlighting is enough.** During a dictation the selection is read every second through Accessibility (never ⌘C, never the clipboard) and filed after three identical reads, plus once more when the microphone closes.
- The shutter reads it too, falling back to ⌘C with the clipboard restored. That is how a highlight inside a **Chrome page** gets in.
- The text lands **inside the sentence**, where you said it. If it cannot be placed, it goes in a list under the words, with `mm:ss` and the window it came from.

### Other markers

- **`kamikaze`** (🔼 ↓): appended on its own line, the agent's cue to close its terminal when done. Again to take it back.
- **😡 when your voice is tense**, read off the pitch of the recording, on every engine. **🤷‍♂️ (hesitant)** and **`[?]` where you paused**: ElevenLabs only, since they need word timings.

## The held prompt

- Shown whole, **held 4–7 s** (scaled by length) behind **Send** and **Cancel**. Once a line is in the terminal the agent may already be acting on it, so that is the only honest moment to cancel.
- <kbd>⏎</kbd> sends now. Clicking the words edits them, and the clock stops while you do.
- **Autosend** (menu) skips the buttons; the pointer on the panel still pauses it.
- Thumbnails carry the `m:ss` at which each shot was taken. With ElevenLabs, two sentences can be in flight at once, delivered in order.

## Recognisers

Picked from the menu's **Engine** row:

| engine | notes |
|---|---|
| ☁️ **ElevenLabs + Live** | Scribe, plus the words streaming beside the pointer as you speak |
| ☁️ **ElevenLabs** (default) | Scribe, one upload at the end; key in `~/.walkie-talkie/elevenlabs.env` |
| 💻 **Local** | Whisper on MLX (`pip install mlx-whisper` + `ffmpeg`); loaded at launch, ~2.5 GB resident |
| ☁️ **Wispr Flow** | its own app, behind a firewall: its ⌘V is dropped and the words are read from its History row |

- <kbd>⌘⌃X</kbd> **transcribes on this Mac now**: the take being recorded or uploaded goes to the local model instead. A cloud failure falls back to it automatically.
- The local interpreter is found by probing, not from `PATH` (an app launched by Finder gets launchd's bare `PATH`). `RELAY_WHISPER_PYTHON` and `RELAY_WHISPER_MODEL` override it.
- The **Mic** row picks the input. Automatic prefers a wireless receiver over the laptop microphone.

## Gestures

| key | |
|---|---|
| <kbd>⌘⌃D</kbd> | start / stop a dictation |
| <kbd>⌘⌃X</kbd> | the local model, now |

**Logi mode** (default, *Gestures* in the menu): the side buttons arrive as ⌃⌥⌘F3–F12 chords from
Logi Options+, and the app takes no mouse button at all.

| gesture | does |
|---|---|
| 🔼 → | start / stop a prompt at the bound terminal |
| 🔼 | a prompt at the caret |
| 🔼 ↑ | a prompt at a new session |
| 🔼 ← | cancel |
| 🔼 ↓ | kamikaze; within 3 s after a prompt landed in a terminal (`☠️ Kamikaze?` by the pointer): send `kamikaze` alone to it |
| ◀️ held, then 🔼 | bind the window in front |
| 🔽 → | while a prompt records: the session's model; over a question: Google it; at rest: nothing |
| 🔽 | start / stop a plain dictation (ends in Return); the shutter while a prompt records |
| 🔽 ↑ | start / stop a screen recording while a prompt records; with the wheel still down on a dragged box: film that box; the keys pressed while it runs are listed for the agent |
| 🔽 ← | a microphone open: cancel; at rest: Codex voice in the app's window, full screen, a new chat each time; again ends it |
| 🔽 ↓ | while a prompt records: the typing box; at rest: unbind |

A plain dictation answers only 🔼 ← (discard) and 🔼 / 🔽 (stop, then Return); every other flick does nothing while it records.

**While you dictate, a bar on the second screen shows what each flick does right now.** Two crosses, as
the buttons sit on the mouse: the forward button 🔼 above, the back button 🔽 below. The centre badge is
the click, each arm the flick in that direction; a grey box is a flick with nothing to do at this moment.
Under the crosses, what the ordinary mouse adds meanwhile: select text, copy.

<p align="center">
  <img src="docs/readme/hint-bar.png" width="1000" alt="The corner hint bar with the mouse attached, one column per situation: prompt, plain dictation, question, filming">
</p>

With no Logitech mouse attached the crosses are the trackpad's (☝️ one finger, ✌️ two, under left ⌃⌥⌘)
and the keys that do the same are back in their badges:

<p align="center">
  <img src="docs/readme/hint-bar-keyboard.png" width="1000" alt="The same bar with no mouse attached: the trackpad's crosses, with ⌘⌘ and ⌃P in the badges">
</p>

**Wheel mode** needs no Logitech software: click the wheel to start and stop, hold 2 s to cancel,
left button held plus a wheel click to bind, right button held plus a wheel click to unbind, the
back button as the shutter.

**Custom** (*Gestures ▸ Custom*, off by default) is for an ordinary three-button mouse. With a Logitech
mouse, Logi Options+ turns the two side buttons into the gestures in the table above; without one, tick
*Custom* and give each of those gestures a trigger of your own in the window that opens: a mouse button
(left, right, or the wheel pressed) with any of ⌘ ⌥ ⌃ ⇧ held — `⌘ wheel click`, `⌥⌘ click`,
`⌃⇧ right click` — or a key combination. Click a field, make the trigger over the window; Esc cancels,
✕ clears, and a trigger already used on another row (or a click with nothing held) is refused. The
trigger does exactly what the Logi gesture does, the click itself never reaches the app underneath, and
a plain wheel click and the wheel-drag crop stay as they are. Unticking keeps your triggers; *Edit Custom
Gestures…* reopens the window. It works beside either mode.

<p align="center">
  <img src="docs/readme/custom-gestures-dark.png" width="560" alt="The Custom gestures window: one row per gesture, each with a field that records a trigger such as ⌘ wheel click">
</p>

The menu bar icon lists every action with its gesture. The spec is `evals/test_gesture_spec.py`,
the reasoning `.claude/rules/mouse-gestures.md`.

## The outbox

Each delivered message is also appended to `~/.walkie-talkie/outbox.jsonl`, **at delivery and
never before**: a held sentence leaves no trace. `kind` is `dictation` | `screenshot` |
`session_end`, and every line carries its `session`, so several relays can share one queue.

```json
{"ts":"2026-10-04T14:13:27Z","session":"walkie-talkie@master","kind":"dictation",
 "text":"…","line":"<the envelope, as typed>","screen":"…/screenshot-0-original.jpg",
 "selection":"…","selections":[{"at":"0:31","seconds":31,"text":"…","in":"<window>"}],
 "elements":[{"path":"div#cart > span.price","text":"…","url":"…","at":12}]}
```

Any agent that can tail a file can consume it. The Claude Code side is the `relay` skill in
[`victorrentea/skills-private`](https://github.com/victorrentea/skills-private).

## Loopback control

The relay listens on the first free port of **8917–8919** (the one it took is in `~/.walkie-talkie/test-port`). Every call carries the token the app writes at each launch, or it answers `{"error":"token"}`:

```bash
curl -s -H "X-Walkie-Token: $(cat ~/.walkie-talkie/test-token)" "http://127.0.0.1:$(cat ~/.walkie-talkie/test-port)/engine"
```

| route | |
|---|---|
| `POST /bind` · `POST /unbind` · `GET /target` | bind the front terminal · let go · what it is aimed at |
| `GET /engine` · `POST /engine {"id"}` | which recogniser, and is it ready · pick one |
| `GET /test/state` | `busy` and the rest of the live state |
| `POST /test/dictation {"text"}` | put a sentence through the whole path without speaking |
| `POST /test/spawn` | the same, at a new session |

About forty more `/test/*` routes drive every feature from a desk: see `.claude/rules/desk-testing.md`.

## The voice corpus

- Every dictation leaves its **WAV beside its transcript** in `~/.walkie-talkie/voice-corpus/` (about 35 MB a day, never pruned), so a recogniser can be judged, and later trained, on your own voice.
- `helpers/corpus_harvest.py` (a LaunchAgent, every 2 h) also copies Wispr Flow's recordings before Wispr prunes them after about a week, read-only.
- Measured on 60 clips (2026-09-01): the local turbo model is at **19.7% WER**, 22.7% on Romanian and 7.1% on English. Bigger models, a pinned language and a vocabulary prompt all made it worse, which is the case for a fine-tune. That work continues in `voice-distill`.
- `docs/teacher-loopback.md` covers labelling recordings by playing them back into Wispr. Read it before running `helpers/teacher_label.py`.

## Build and run

```bash
./relay-restart.sh --build     # build, wait for a quiet moment, swap the app, relaunch
```

- The restart **waits** until 5 s after the last dictation and refuses while anything is recording or transcribing. A bare `./build-app.sh` only when the app is not running: a bundle replaced under a running app breaks every bind.
- Launch it with `open "/Applications/Walkie Talkie.app"`, never by its executable path, which macOS registers as a second app for permissions.
- The `.app` is signed (`CODESIGN_IDENTITY`) because macOS keys Accessibility, Screen Recording and Microphone grants to the signing identity plus the bundle id (`ro.victorrentea.wispr-relay`, kept from its old name on purpose).
- `../victor-mac-kit`, when it is there, wins over the GitHub copy, so an edit to the crop rebuilds in one step.
- **After any overlay change, run `./docs/shoot-overlay-states.sh`.** It regenerates [the states page](docs/overlay-states.html) and the README's pictures.

## Debugging

- `~/.walkie-talkie/relay.log` is the log. `GET /test/state` is the live state.
- `kill -USR1 <pid>` writes what the overlay shows to `~/.walkie-talkie/snapshot.png`. The overlay is `sharingType = .none`, so it never lands in its own screenshots, and no screenshot can show it either.
- `POST /test/key-trace {"on":true}` logs every key the tap sees and what it decided.

## Licence

[The Unlicense](LICENSE): public domain. Take it, change it, ship it, sell it; no attribution required.
