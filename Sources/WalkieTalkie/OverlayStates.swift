import AppKit

/// Every state the overlay can be in, photographed in one run.
///
/// **Why this exists as code rather than as a folder of screenshots.** The
/// overlay is the whole user interface of this app and it is invisible to every
/// screen capture (`sharingType`; `RELAY_CAPTURABLE=1` stopped buying it back on
/// macOS 15). The only way to see it is `RelayWindow.snapshot`, the view drawing
/// itself — which until now was fired by hand with `kill -USR1` while the state
/// happened to be on screen. That is fine for one picture and hopeless for the
/// thirty-eight states below: half of them last a second and a half of *those*
/// cannot be reached on demand at all (`⚠️ Whisper unavailable`, a transcript the
/// confidence gate flagged).
///
/// So the states are named here, driven from here, and shot from here.
/// `docs/shoot-overlay-states.sh` runs it and rebuilds `docs/overlay-states.html`
/// from the manifest, which makes the document a *product of the code* rather
/// than a folder of pictures that quietly ages out of date. The rule that comes
/// with it is in `CLAUDE.md`: a change to the overlay is not finished until this
/// has been re-run.
///
/// **`RELAY_SHOOT=<dir>`**, and the app quits when it is done. It runs beside the
/// installed copy — `SingleInstance` never matched it (no bundle id, another
/// executable) — so since 2026-10-21 it leaves that copy alone: no event tap, no
/// outbox line, no binding marker, no "From Walkie" switch, and the script no
/// longer "puts it back" (that `open` was a reopen event — a Dock-tile restart).
enum OverlayStates {

    /// One photograph: what it is, when Victor sees it, and what the picture is
    /// of. `apply` leaves the overlay in exactly that state — every state is set
    /// up from scratch after `reset`, so nothing here depends on what came before.
    struct Shot {
        let slug: String
        /// Which section of the page it belongs to. Named here rather than
        /// derived from `shape`, because the story the page tells is by *moment* —
        /// standing by, dictating, being answered — not by drawing style.
        let group: String
        let title: String
        /// The moment it is on screen. This is the half a screenshot cannot show.
        let when: String
        /// What to look at, and why it looks like that.
        let note: String
        /// `chip` — bare text beside the cursor, no blur, no shadow.
        /// `flash` — a chip that borrowed the blur for a few seconds; still
        /// beside the pointer, still 0.80. `panel` — the held prompt: top-left,
        /// full opacity, ✕ on hover. `atom` — what stands in for it until the hand
        /// comes (`PromptAtom`, a still of its own). `none` — nothing visible at all.
        let shape: String
        /// The window's alpha, which the drawing cannot carry: the view is drawn
        /// opaque and the window fades it afterwards.
        let alpha: Double
        /// `shape: "bar"` — the corner hint bar's stage; the picture is the bar
        /// drawing itself (`GestureHintBar.writeStill`), not the chip.
        var bar: GestureHintBar.Stage? = nil
        let apply: (RelayWindow) -> Void
    }

    // MARK: - The catalogue

    static func catalogue() -> [Shot] {
        let terminal = icon("com.apple.Terminal")
        let code = icon("com.microsoft.VSCode")
        let selection = "public Order placeOrder(Cart cart) {"
        let transcript = "adaugă un test pentru cazul în care coșul e gol"
        // Every dictated panel names its microphone and engine (2026-10-06).
        let heard = "Mic: 🎤 DJI\nEngine: ☁️ ElevenLabs Scribe (scribe_v2)"
        let long = "verifică de ce endpointul de checkout întoarce 500 când "
                 + "coșul are un singur produs fără preț, și dacă e din cauza "
                 + "conversiei de monedă adaugă un test care prinde exact cazul ăsta"

        return [
            // ---- the chip -------------------------------------------------
            Shot(slug: "unbound-idle", group: "At rest", title: "Unbound, idle",
                 when: "Whenever nothing is bound — which is most of the day, since the app runs from login.",
                 note: "There is no window on screen at all — unless a sentence is waiting for a bind (`held-waiting`). Not a faded one: `orderOut`, because an invisible panel still swallows clicks on whatever it is over. This is the state the empty pointer was won back for.",
                 shape: "none", alpha: 0) { _ in },

            Shot(slug: "bound-idle", group: "At rest", title: "Bound, standing by",
                 when: "From ⌘⌃B (or ◀️ + 🔼, or ◀️ + 🛞 with Logi gestures off) until something happens.",
                 note: "A microphone, and nothing else. The `folder@branch` it used to spell out is the answer to a question only asked at the moment he opens his mouth, and it was being said beside the pointer all day instead — so it now waits for the dictation. **The same glyph for every destination**: at rest the only thing worth saying is *armed*, and bound has to look different from unbound, where there is no chip at all. Which terminal it is, is a menu away.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
            },

            Shot(slug: "bound-idle-logo", group: "At rest", title: "Bound, with the project's logo",
                 when: "Standing by, bound to a session working in a project that has a logo — here `~/workspace/petclinic`.",
                 note: "**The project's own mark beside the walkie** (2026-11-22, Victor: *\"când sunt bound la un proiect, lângă iconița walkie să apară logoul proiectului (de ex. cat pt petclinic)\"*). Only on the resting chip, the one place the walkie is drawn; a sentence in flight shows the terminal's icon and `folder@branch` instead. In its own colours, no rim and no shadow. The cat is the mark the spawn menu already gives petclinic (`ProjectIcons`); a project with no logo keeps the walkie alone.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setProjectLogo(ProjectLogo.logo(forDirectory: NSHomeDirectory() + "/workspace/petclinic"))
            },

            Shot(slug: "bound-idle-logo-file", group: "At rest", title: "…the logo the project names",
                 when: "The same, bound to a session in this repo.",
                 note: "`.walkie/logo.png` in the repo root is the project saying which picture it is — here a link to the Dock tile's artwork. Without one (or a mark in `ProjectIcons`) nothing is drawn — the project's own files are never searched (2026-11-23). A full square is drawn with rounded corners; this one is a disc already.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "walkie-talkie", folder: "walkie-talkie", title: "✳ walkie-talkie", icon: terminal)
                o.setProjectLogo(ProjectLogo.logo(forDirectory: FileManager.default.currentDirectoryPath))
            },

            Shot(slug: "listening-filming", group: "Dictating", title: "Recording the screen",
                 when: "🔽 ↑ while a dictation is open — bound, unbound, or headed for a folder that does not exist yet.",
                 note: "**A row of its own, under the shots**, and it carries two numbers because they answer different questions. `0:04` is what he is *spending* — the thing that says when to stop. `21` is what he has *got*, and it is not derivable from the seconds: the encoder drops a frame when it falls behind, so a recording that quietly caught half of what he thinks it did is exactly what this makes impossible. The row **stays after he stops**, with the finished pair on it — the sentence is carrying the film by then, and `📸 ×3` does not vanish when the shutter stops either. It goes when the sentence does. The recording stops itself at 30 s, and ends with the sentence if he never presses the gesture again.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.pinListenWarmth(1)
                o.setShotCount(3)
                o.filmFrames = { 10 }
                o.addFilmCarried(seconds: 3.1, frames: 15)
                o.addFilmCarried(seconds: 2.2, frames: 10)
                o.setFilming(true)
            },

            Shot(slug: "listening-spawned-session", group: "Dictating", title: "Into a session this app opened",
                 when: "Bound to a window the app spawned itself, from the bind that adopts it until the binding moves.",
                 note: "**The terminal's icon and the folder, nothing else.** Everywhere else this row is the tab's title, which names the session; a spawned session's title is Claude Code's summary of the very sentence that started it, so it only said back what he had just said. No branch either (2026-11-05). The panel's `To:` line keeps the task.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ Fix the tax rounding", spawned: true, icon: terminal)
                o.setListening(true)
                o.pinListenWarmth(1)
            },

            Shot(slug: "listening-kamikaze", group: "Dictating", title: "Kamikaze — the agent closes when done",
                 when: "🔼 ↓ while a sentence is open or still on its way. Again takes it back.",
                 note: "**Always the last row, under the destination too** (2026-11-22, Victor: *\"Kamikaze în tooltip vine mereu … ultimul\"*). It says the delivered prompt will end with `kamikaze` on a line of its own — the agent's cue to close its terminal once the job is done. It goes when the sentence is delivered or cancelled, or on a second 🔼 ↓.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.pinListenWarmth(1)
                o.setKamikaze(true)
            },

            Shot(slug: "listening-model-switch", group: "Dictating", title: "🧠 The session's model, switched for this prompt",
                 when: "🔽 → while a prompt records (2026-11-21). Again takes it back.",
                 note: "**A row under the others**, like kamikaze's: at delivery the bound session is typed `/model fable` and `/effort medium` before the prompt (a new session is launched with them). **Three in the ring since 2026-11-22** (Victor: *\"Normal pleacă de pe Opus, apoi Fable. Dacă nu, Sonnet High\"*): each flick marks the next one after the session's own — Opus / high → Fable / medium → Sonnet / high — and the flick that comes back to its own takes the row down.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.pinListenWarmth(1)
                o.setModelSwitch("Fable/med")
            },

            Shot(slug: "listening-interrupt", group: "Dictating", title: "🛑 Interrupt — the sentence does not wait in the agent's queue",
                 when: "🔽 ← while a sentence bound for the terminal records (2026-11-22). Again takes it back.",
                 note: "**A row under the others**, like kamikaze's (Victor: *\"să apară un tag nou în tooltip și să se manifeste ca și cum ți-aș da Control X, Control S în Claude … să nu stea în coadă\"*). At delivery the words go as ever — the chunk, then Return — and once Claude Code shows them queued behind its running turn (`Press up to edit queued messages`, or its own `ctrl+x ctrl+s to send now`) the app presses ⌃X ⌃S, `chat:sendNow`. An idle session gets nothing extra. Only a bound sentence: at the caret, for a new session, a ⚡ question or a plain dictation the flick does nothing.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.pinListenWarmth(1)
                o.setInterrupt(true)
            },

            Shot(slug: "bound-wispr-hearing", group: "At rest", title: "Wispr Flow is listening — not us",
                 when: "Bound, with a microphone open that this app is not running: he started Wispr with its own chord, or with 🔽 →, while the Engine is the local model or ElevenLabs.",
                 note: "**A yellow ring where our own sentence wears an orange one.** Since the engines became mutually exclusive there is a third thing this glyph has to be able to say, and it is not *recording* — nothing he says now will be routed, booked or filed here. Same disc, same geometry, one colour changed, so the two read as the same object in two states rather than as two icons. The device is drawn onto a filled circle rather than the orange artwork being tinted, which would yellow the screen and the button with it.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setWisprHearing(true)
            },

            Shot(slug: "bound-blind", group: "At rest", title: "Bound to an app with no directory",
                 when: "Bound to VS Code or IntelliJ — a target the relay pastes into blind.",
                 note: "Standing by this is the same 🎙️ as every other bound chip — the destination is not what the resting state is about. What differs is what appears once he starts talking: no tty to read a folder from, so the app's own name takes the line rather than a folder being invented, behind its own icon.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "Visual Studio Code", folder: "Visual Studio Code", icon: code)
            },

            Shot(slug: "spawn", group: "Dictating", title: "This sentence opens a new session",
                 when: "🔼 ↑ — the forward button held, mouse moved up (🛞🛞 with Logi gestures off): the dictation goes to a terminal that does not exist yet.",
                 note: "**One row, and the ✨ is all that is left of the destination.** It had a title row of its own — Terminal's icon, ✨, `workspace` — and Victor took it off on 2026-09-02: the folder is *always* `~/workspace`, which is the whole point of the gesture, and the icon names an app he is not looking at yet. So the mark rides in front of `Listening…` and the row above it goes. The 🔴 keeps the glyph column: a frozen recording row is indistinguishable from a hung app, and that is the one thing the pulse is here to rule out.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setSpawnDestination("✨ workspace", mark: "✨")
                o.setListening(true)
                o.setShotCount(1)
            },

            Shot(slug: "wake-candidate", group: "Dictating", title: "🎅 \"Hey Santa\" heard — is it really the wake word?",
                 when: "The wake word's detector fired (\"Hey Santa\" or \"Hey Claude\"): the new session's sentence is already open, silently, while the decode of the last 3 s decides whether the phrase was said.",
                 note: "**Santa Claude breathes where the microphone does, and the phrase he was heard saying is the bar** (2026-12-05, Victor: *\"să apară emoji-ul de Santa Claude în tooltip … un fel de progress bar, exact cum au și dictating, transcribing, redacting\"*). It fills over the decode's usual time — candidate → verdict is 0.4 s of audio plus the `base` decode: ~0.6–0.8 s on AC, ~2.1–2.5 s on battery beside the local model; 1.0 s / 2.6 s until the app has timed five verdicts on that power source, then their p90 (`WakeWord.ConfirmClock`). Late, it stays full. Rejected, the sentence is cancelled without a sound and the chip goes with it. The `🎅 Hey Santa — listening` flash it replaces borrowed the chip and hid this row.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setSpawnDestination("✨ workspace", mark: "✨")
                o.setListening(true)
                o.setShotCount(1)
                o.setWakeCandidate("Hey Santa", span: 1)
                o.pinWakeWarmth(0.45)
            },

            Shot(slug: "wake-confirmed", group: "Dictating", title: "…the decode heard it: the phrase lights up",
                 when: "The decode's verdict is `wake`: for 0.4 s the whole phrase is lit, then the row is the new session's own (*This sentence opens a new session*, above), with the squelch.",
                 note: "The last letters light at the verdict, so a short decode never leaves a half-filled bar behind; then Santa Claude gives the column back to the microphone and the ✨ comes in front of `Prompting` — one relayout. Whether it becomes a ⚡ question is decided at the end, from the words (*I have a question …*).",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setSpawnDestination("✨ workspace", mark: "✨")
                o.setListening(true)
                o.setShotCount(1)
                o.setWakeCandidate("Hey Claude", span: 1)
                o.pinWakeWarmth(1)
            },

            Shot(slug: "spawn-folder", group: "Dictating", title: "…and he picked which folder",
                 when: "After clicking a row in the folder menu, for the rest of that dictation.",
                 note: "**The chosen folder gets the row a binding would have taken**, behind the ✨ (Terminal's icon until 2026-10-07, *\"the new [✨] should be there instead of that console icon\"*) — Victor's ask, 2026-09-07: *\"ca și cum aș fi fost deja bind-uit la un alt astfel de terminal … să știu dacă am setat ce trebuie\"*. The argument that removed this row was that the folder is *always* `~/workspace`, so it said nothing; that holds until he picks one out of five, at which point the only place the choice could be checked was a label that had already gone. Since 2026-10-07 the ✨ is that row's icon and leaves `Listening...`: *not yet running* is said once, beside the folder it will run in.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setSpawnDestination("training-assistant", mark: "✨", icon: RelayWindow.sparkleGlyph)
                o.setListening(true)
                o.setShotCount(1)
            },

            Shot(slug: "replace-wispr", group: "At rest", title: "Replace Wispr — this one goes to the caret",
                 when: "The forward side button, while the mode is ticked in the menu: a dictation that is typed where the caret is instead of at an agent.",
                 note: "The caret is a destination like any other, and it takes the line a spawn takes — the bound terminal is still there, and for the length of this sentence the words are not going to it. Bare, it looks like this: no shots row, because this mode still takes no picture of its own — the row appears the moment he takes one — and no ⌘⇧ hint (the extension draws that one in the page).",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setSpawnDestination("caret", icon: RelayWindow.pinGlyph)
                o.setListening(true)
            },

            Shot(slug: "quick-question", group: "At rest", title: "⚡ A quick question",
                 when: "🔼 ← at rest — nothing to cancel (2026-10-09, `QuickAsk`); 🔼 → over a ⚡ answer asks a follow-up (2026-10-15).",
                 note: "A prompt whose outcome is an answer: its envelope — the screen, the shots and crops as pictures, the highlights and picks — goes to a fast model instead of anywhere on the screen, and the answer streams into the reply pop-up beside the pointer, its header the question as heard. The destination row says just `Asking` (2026-10-15; it named the model until then).",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setSpawnDestination(AppDelegate.askingRow, mark: RelayWindow.questionMark)
                o.asking = true
                o.setListening(true)
            },

            Shot(slug: "replace-wispr-attached", group: "At rest",
                 title: "…and he attached things to it anyway",
                 when: "The shutter during a caret dictation — live in this mode since 2026-09-08.",
                 note: "It borrowed nothing before, on the argument that both gestures add to a *message* and this mode has none. Victor overruled the premise: a paste is a message whose recipient happens to be whatever holds the caret, which is routinely another agent. So the rows a bound dictation grows, this one grows too — the tally included — and what gets pasted carries `[the shots I took: …]` and `[selected: …]` in the wording the terminal already uses. **The highlights joined them on 2026-09-09**, on his ask: they were the one deliberate attachment this envelope refused, and the refusal was really about the *probe* rather than about the highlight. What it still does not carry is anything **automatic**: no opening frame, no `[Focused window: …]` and no `dictated aloud` hint. Attach nothing and it pastes the words alone, byte for byte as before.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setSpawnDestination("caret", icon: RelayWindow.pinGlyph)
                o.setListening(true)
                o.setShotCount(2)
                o.setSelection(selection, count: 2)
                o.pinSelectionSettled()
            },

            Shot(slug: "typing", group: "At rest", title: "He started typing",
                 when: "Any keystroke, while the chip is on screen and not listening.",
                 note: "Faded to zero — the window is still there, unlike the unbound case, because this lasts as long as a keystroke and a panel ordered out and back would flicker. macOS hides the pointer while typing, and the chip belongs to the pointer. **Except while dictating**, which is the one state where the chip is the only evidence the microphone is open — and except at a bind, which is a keystroke whose whole answer is drawn beside the pointer, so ⌘⌃B wakes both the chip and the hidden pointer back up before the flight arrives.",
                 shape: "none", alpha: 0) { _ in },

            Shot(slug: "listening", group: "Dictating", title: "Dictating",
                 when: "From 🔼 → until he makes it again (🛞 with Logi gestures off) — the bulk of every dictation.",
                 note: "**The destination is named here**, and only here — the chip has been a bare 🎙️ all day, and now it wears the destination's own icon too; and the moment the microphone opens it spells out the terminal the words are going to, in time for him to ⌘⌃B somewhere else mid-sentence if it is the wrong one. The pulsing 🔴 says *now*, `Listening…` says what. The model id used to follow it and now lives only in the menu: it is a setting, and a setting restated beside the cursor all day pays rent to be read twice a month. **This is the bar full** — three voiced seconds in, every character of `Listening...` lit, and it stays that way for the rest of the sentence; the two shots below it are what the same row looks like on the way there. **The blue `HQ` after it is what the bar filling means**, said in two letters: past three voiced seconds the wrong-language mode is at its floor and the median WER of a short clip has halved, so the tag is a claim about *this* dictation rather than the gold star it replaced, which only said well done and left him to remember what for. It pops out when the last dot lights — a thing that moves is caught in peripheral vision, which is where this row spends its life. **`📸 ×1` from the first frame**: he took that picture by starting to talk, and the count is back on 2026-09-09 because the vignette answers *did that press land* while this answers *what am I about to send* — which is a different question three minutes and four presses in.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setShotCount(1)
            },

            Shot(slug: "listening-logo", group: "Dictating", title: "…to a project with a logo",
                 when: "The same, bound to a session in a project that has a logo — here `~/workspace/petclinic`.",
                 note: "**The project's logo stands where the terminal app's icon did, the terminal's name beside it** (2026-11-26, Victor: *\"just replace the terminal icon with the application icon\"*). Monochrome, like every logo on the chip (same day: *\"all the logos … displayed in the tooltip are monochrome\"*). A project with no logo keeps the app's icon.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setProjectLogo(ProjectLogo.logo(forDirectory: NSHomeDirectory() + "/workspace/petclinic"))
                o.setListening(true)
                o.setShotCount(1)
            },

            Shot(slug: "spawn-folder-logo", group: "Dictating", title: "…a new session in a project with a logo",
                 when: "A picked folder whose project has a logo — here `petclinic`.",
                 note: "**✨ then the logo** (2026-11-26): the ✨ says *a new session*, the logo which project. A bound sentence has the logo alone, so the ✨ in front is the whole difference between a new conversation and an existing one.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "walkie-talkie", folder: "walkie-talkie@master", title: "✳ walkie-talkie", icon: terminal)
                o.setSpawnDestination("petclinic", mark: "✨", icon: RelayWindow.sparkleGlyph,
                                      logo: ProjectLogo.logo(forDirectory: NSHomeDirectory() + "/workspace/petclinic"))
                o.setListening(true)
                o.setShotCount(1)
            },

            Shot(slug: "listening-plain-local", group: "Dictating", title: "A plain dictation, the local model",
                 when: "🔽 / 🔽 → or right ⌘ ×2 with Engine = the local model: words only, pasted at the caret.",
                 note: "**`Dictating → 💻...` — a plain dictation says where it will be transcribed, as a prompt does** (2026-11-22, Victor: *\"Și Dictating ar trebui să arate dacă se face local sau prin servicii online. Transcribing... Redacting... rămân însă curate\"*). The same row as `Prompting → <logo>...`, only the word differs: 💻 for this Mac, the service's logo for ElevenLabs or Wispr Flow. It is the row after it that is plain for the local model (`Transcribing...`).",
                 shape: "chip", alpha: 0.80) { o in
                o.setSpawnDestination("caret", icon: RelayWindow.pinGlyph)
                o.prompting = false
                o.setMicMark(" → \(Glyphs.Engine.mac.rawValue)")
                o.setListening(true)
            },

            Shot(slug: "listening-opening", group: "Dictating", title: "Opening Wispr Flow — its microphone is not open yet",
                 when: "A Wispr Flow sentence, from the gesture until Wispr's own microphone opens (0.3–0.7 s warm, 5–6 s cold).",
                 note: "**Q20 (2026-09-28, Victor's Q8 = A).** A cold Wispr is deaf for up to six seconds after the chord, and the chip used to say `Listening` over it — the first words went nowhere and nothing said so. It says `Opening Wispr Flow...` until the 100 ms poll or the CoreAudio edge sees Wispr's microphone open (`WisprFlowSource.micOpened`), then the ordinary row. The relay's own recording runs from the gesture regardless, which is what the local fallback (Q14) transcribes if Wispr never hears the sentence.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setOpening(true)
                o.pinListenWarmth(0.0)   // Wispr has heard nothing yet
                o.setShotCount(1)
            },

            Shot(slug: "listening-opening-mic", group: "Dictating", title: "Opening microphone — the relay's own recorder has not opened yet",
                 when: "A sentence on ElevenLabs or the local model whose microphone has not confirmed open 1.5 s after the gesture (an ordinary open takes under a second) — until it opens, or for 8 s, when the sentence fails with `⚠️ Microphone did not open — nothing was recorded`.",
                 note: "**2026-11-22.** At 13:47:48 `-[AVAudioEngine inputNode]` never came back: the chip said `Prompting` for 32 s over a microphone that was not open, then `Transcribing...` for ever over a sentence that was never recorded. The dictation still opens on the gesture; what the row may not do is claim a microphone it has not got. `AppDelegate.watchMicOpening` raises it, `DictationSource.didConfirmOpen` takes it down.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setOpening(true, saying: MicFailure.openingRow)
                o.pinListenWarmth(0.0)
                o.setShotCount(1)
            },

            Shot(slug: "listening-long", group: "Dictating", title: "Two minutes in",
                 when: "Any dictation that has been running for a whole minute — and every one that runs for several.",
                 note: "**`(2m)` is the one fact the rest of the row cannot carry.** `Listening...` fills in the first three voiced seconds and then never changes again, so from that moment on nothing distinguishes a sentence from a monologue — and a monologue costs real seconds at the other end, since the decode is charged per second of audio and the panel he has to read while Cancel is running is as long as he made it. Victor's ask, 2026-09-09: *\"să pui după toată povestea o paranteză rotundă în care treci numărul de minute\"*. **Nothing under a minute**: `(0m)` would be a readout saying only that a clock exists, an inch from what he is reading, for the length of every ordinary dictation — which is the rent the model id was taken off this row for paying.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setShotCount(1)
                o.pinListenElapsed(2)
            },

            Shot(slug: "listening-overrun", group: "Dictating", title: "Eight minutes — the wash starts creeping",
                 when: "From the eighth minute of a single dictation. Nothing Victor has ever said reaches it by talking.",
                 note: "**A microphone left open is the one failure the row could not report.** `Listening...` says exactly the same thing at ten minutes as at ten seconds, and `(8m)` is a number he has to read and then compare against a ceiling he has to remember. So the row itself changes: a brick wash creeps across it left to right over the whole of the eighth minute — the same direction the bar fills in, so the two readings never fight — and reaching the far end is the one-minute warning. **Behind the text, never in it**: the ink on this row is spoken for (the letters are the ramp, the tag is `HQ`, the grey is *not yet*), and a background is the only channel left that overwrites no meaning already there. Victor, 2026-09-20: *\"de la opt minute să înceapă progresiv … un fel de background pe subtext … cărămiziu, ceva care să se întindă pe tot textul timp de un minut, încet\"*. Shown here about halfway across.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setShotCount(1)
                o.pinListenElapsed(8)
                o.pinListenOverrun(8 * 60 + 30)
            },

            Shot(slug: "listening-overrun-blinking", group: "Dictating", title: "Nine minutes — one minute left, and it blinks",
                 when: "The tenth minute of a dictation, right up to the hard stop that ends it.",
                 note: "**The wash is full and now breathes**, about once a second, for the last minute — a state became an event, because there is something to do about it. The words never flicker: what pulses is the ground, so the row stays readable through the minute he is most likely to still be talking into it. **At ten minutes the relay stops the dictation itself** and delivers what it has — the caret, the bound terminal, or the new terminal it was going to spawn — because *\"orice ar fi fost, legată, nelegată, se termină\"*, and because ten minutes of speech is not something to throw away for running out of clock. A stop, therefore, never a cancel. Photographed at the dim end of the breath; at the bright end it is the picture above, full width.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setShotCount(1)
                o.pinListenElapsed(9)
                o.pinListenOverrun(9 * 60 + 30)
            },

            Shot(slug: "listening-cold", group: "Dictating", title: "The first words — too little speech to trust",
                 when: "From the instant the microphone opens until about a second of actual speech has arrived.",
                 note: "**`Listening...` is a progress bar, and it is empty here.** It fills one character at a time as speech arrives and is full when the last dot lights — a *count*, not a brightness, because a fade over an unknown backdrop gives him nothing to judge \"is it done yet?\" against. What it forecasts: the local model picks a language off a 30-second window before it decodes a word, and with a second of speech in that window the pick is a guess — and a wrong guess is not a wrong word, it is a whole sentence of Turkish made out of Romanian. Counted by re-decoding 803 of his own clips, **by voiced seconds**: 42% under one voiced second come back in a language Victor does not speak, 15% between one and two, and 1% past two. (The language pin has since taken that mode to zero — the bar still forecasts everything else that is worse when there is less to hear.)",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setShotCount(1)
                o.pinListenWarmth(0)
            },

            Shot(slug: "listening-warming", group: "Dictating", title: "Halfway — six characters lit",
                 when: "About a second and a half of speech in. Speech, not seconds: if he stops to think, the bar stops with him.",
                 note: "**It counts `MicRecorder.voicedSeconds`, not the clock**, and that correction is Victor's: *\"uneori eu pur și simplu tac — dacă tac pe microfon și nu vine semnal, nu știu cât de valoroasă e întârzierea asta\"*. The corpus is emphatic — the median dictation is only **38% voiced**, so a wall-clock bar would fill while he was thinking and tell him the one thing it exists not to. Full at **three voiced seconds**: the first bucket where both failure modes are at their floor, about fifteen words at his measured 5.1 words per voiced second, and within a hair of where he put the boundary by feel.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setShotCount(1)
                o.pinListenWarmth(0.5)
            },

            Shot(slug: "listening-selection", group: "Dictating", title: "Dictating, carrying a highlight",
                 when: "He had text selected when he started talking, or took a shot with a selection — for the four seconds after it lands.",
                 note: "The quotation mark and the highlight on one line, truncated. It rides along as a receipt only — the panel at the end shows it quoted in full, and widening the chip mid-sentence would throw a half-screen window over the thing he is reading. Four seconds later it is the row below.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setShotCount(1)
                o.setSelection(selection)
            },

            Shot(slug: "listening-change-pulse", group: "Dictating", title: "Something just changed: the row flashes yellow",
                 when: "For under half a second after a tally row's value changes — a new picture (the automatic first frame excepted), a highlight or a copy. One short blink (2026-10-23; three until then).",
                 note: "2026-10-22, Victor: *\"când se modifică vreo valoare, de exemplu o poză nouă sau un clipboard copiat sau o selecție … pune un fundal flashing … ceva ce să se vadă că se modifică ceva acolo\"*. Amber behind the icon and the words (`ChangePulse`), never in them, like the brick wash on `Listening...`; the copy lands on the quote row as `📋 …` instead of flashing over the whole chip. Shown here at its brightest, on every row at once — in the app only the row that changed blinks.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setShotCount(2)
                o.setSelection("📋 git push --force-with-lease", count: 2)
                o.pinChangePulse()
            },

            Shot(slug: "listening-typed", group: "Dictating", title: "A typed line: the keyboard, not a quote",
                 when: "After 🔽 ↓ while a prompt records, once the typing box sends its line.",
                 note: "2026-10-29, Victor: *\"when I type something, there shouldn't be a quote at the beginning of that line, but the keyboard emoji … Keep the quote only when I select text\"*. A copy wears the Copy icon in the same column (`listening-change-pulse`).",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setShotCount(1)
                o.setSelection(RelayWindow.typedLead + "use BigDecimal, not double", count: 1)
            },

            Shot(slug: "listening-selection-multi", group: "Dictating", title: "A highlight, four seconds later",
                 when: "Every highlight ends here — the words have had their seconds and the row is the running count alone. Three of them, here.",
                 note: "`×3` and nothing else. A highlight is read once, at the moment it is caught; from then on the only open question is whether any of them fell out, and a line of somebody else's code beside the cursor for the rest of a two-minute sentence is the widest row on the chip restating something already checked. `×1` is written out too — the number is all that is left, so an empty row would read as a highlight that got lost.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setShotCount(1)
                o.setSelection(selection, count: 3)
                o.pinSelectionSettled()
            },

            Shot(slug: "listening-selection-caught", group: "Dictating", title: "The shutter caught a highlight",
                 when: "For a beat after every side-button press that reads a new selection — including one in a Chrome page, which is where it used to read nothing at all.",
                 note: "His own words back, on a row that was not there a moment ago — deliberately not a flash, since a flash is a panel and a shutter press must not throw one over the work he is photographing. It said `selecting` in front of them until 2026-09-09, when Victor had the verb removed: the row appearing is the receipt. It collapses to `×N` after four seconds, and it truncates at 34 characters.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setShotCount(1)
                o.setSelection(selection, count: 2)
            },

            Shot(slug: "listening-everything", group: "Dictating", title: "Dictating, everything at once",
                 when: "Rare, and the widest the chip ever gets: three frames taken, a highlight riding along.",
                 note: "Five rows beside the cursor. This is the state to look at when a row is added — it is the one that says how much of his screen the chip can cover. **The counts line up in the icon column**, which is the overview Victor asked for — `📸 ×3`, the quotation, read downwards — rather than another row restating them. (The Chrome picks row that stood last went with the extension, 2026-11-20.)",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setShotCount(3)
                o.setSelection(selection, count: 2)
                o.pinListenElapsed(2)
            },

            Shot(slug: "listening-flash", group: "Dictating", title: "Something went wrong mid-sentence",
                 when: "A shot that failed, or any flash raised while he is still talking.",
                 note: "The flash takes the last row and the dictation rows stay above it — the chip grows the blur without losing what it was saying. The shot receipt is deliberately *not* one of these: taking a picture mid-dictation must not throw a panel across the screen, which is why the highlight it catches is announced on the chip's own row instead.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.setShotCount(1)
                o.flash("⚠️ screenshot failed", duration: 60)
            },

            Shot(slug: "transcribing", group: "Dictating", title: "Waiting on the model",
                 when: "Between the gesture that ends the sentence and the panel that shows what it heard.",
                 note: "The one row left in which Victor is waiting on the app — `preparing`, the model coming up, was the other, and it stopped existing once the weights started loading at launch instead of at the first gesture. It used to be a flash, which put it at the foot of a panel while the thing it replaced sat at the top. The seconds it used to count down came off on 2026-09-08 — the filling word says the same estimate, and a number ticking toward zero is a deadline to watch.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setTranscribing(true)
                o.setShotCount(1)
                o.pinTranscribeWarmth(0.45)
            },

            Shot(slug: "redacting", group: "Dictating", title: "The ✍️ Redactor is rewriting a plain dictation",
                 when: "After the transcript of a plain dictation at the caret has arrived, while the Redactor (ticked in the Engine list) rewrites it — until the words are pasted, edited or raw. Never for Wispr Flow's own words, a prompt, or a sentence under three words.",
                 note: "**The wait row's second phase** (2026-11-22, Victor: *\"e mult text acolo … pe durata redacting-ului, îmi scrii «redacting» și-l colorezi iarăși\"*; `Transcribing and redacting` for an hour before). `Transcribing via <logo>...` stays as it was while the audio is read; then the word is swapped in one relayout, the hourglass becomes ✍️ and the bar starts again from zero over two seconds — the redactor's p90 over 402 logged edits (median 1.4 s). No mark after the word: no tool's name on the chip. The row goes after the paste, so it costs the paste nothing.",
                 shape: "chip", alpha: 0.80) { o in
                o.setRedacting(true)
                o.pinTranscribeWarmth(0.45)
            },

            Shot(slug: "transcribing-ready", group: "Dictating", title: "Ready for more — talk again while it transcribes",
                 when: "The words are still in flight and a new sentence would be queued behind them, not refused (Q12; the local model too since 2026-10-21).",
                 note: "**`📻 Ready for more` is the top row** (2026-10-21, `Ready` until 2026-10-22, Victor: *\"even though it's transcribing, in the tooltip you should suggest ready whenever I could start talking again by displaying the walkie-talkie at the top of the list … literally saying ready\"*). The walkie and the row's ordinary ink, above the wait — **no green since 2026-10-22**, and the yellow flash of a changed row when it comes up (Victor: *\"să nu fie cu verde, ci același fond ca de obicei … flash-ul e galben ca de obicei și dispare\"*) — **on the word `Ready` alone** since 2026-10-23 (*\"cuvântul ready, nu și ready for more\"*), shown here at its brightest. Up from 0.8 s after the stop (a start sooner is the same click) until the words land; never with nothing transcribing, so the chip at rest is what it always was. Not shown while two sentences are already in flight.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setEngineMark("")   // the local model: no `via`, no 💻 (2026-11-22)
                o.setTranscribing(true)
                o.setReadyForNext(true)
                o.setShotCount(1)
                o.pinTranscribeWarmth(0.45)
                o.pinChangePulse()
            },


            Shot(slug: "transcribing-local-now", group: "Dictating", title: "⌘⌃X — the local model, now",
                 when: "From one second into the wait for ElevenLabs (or Wispr Flow) with *Fallback ☁️ → 💻 (Pre-Transcribe)* off — never while the microphone is open. With it on, the row is the `💻 local in 3s / ⌘⌃X ...` countdown.",
                 note: "**The quick exit, written where he is looking** (2026-09-28). Victor: *\"I want a local fallback that I can access during the dictation, at any point, through a key combination displayed in the tooltip\"*. ⌘⌃X closes the microphone as the ordinary stop does and has this Mac transcribe the take — nothing is uploaded; pressed during the wait, the cloud answer is abandoned and only logged when it lands. A row like `📋 Re-paste ⌘V`: an emoji, the words, the keys. The key works from the first sample; the row waits a second into the transcription (*\"only displayed after 1 s after starting the transcribing\"*), so a fast engine never shows it. It goes when the words land. **On the `Transcribing` line since 2026-10-22**, no row of its own — `— ⌘⌃X` in grey since 2026-10-27.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setTranscribing(true)
                o.setShotCount(1)
                o.pinTranscribeWarmth(0.5)
                o.setLocalNow(true)
            },

            Shot(slug: "transcribing-local-now-loading", group: "Dictating", title: "⌘⌃X while the local model is cold",
                 when: "Waiting on ElevenLabs with the local weights not loaded (a cold start, or the helper restarted).",
                 note: "`(loading)` says the key will not answer at once — not that it will not work. Pressed now, the WAV waits for the weights (up to 90 s, the fallback's own window) and the words go where the sentence was going.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setTranscribing(true)
                o.setShotCount(1)
                o.pinTranscribeWarmth(0.7)
                o.setLocalNow(true, loading: true)
            },

            Shot(slug: "transcribing-fallback-countdown", group: "Dictating", title: "Fallback to local — counting down to the budget",
                 when: "From one second into the wait for ElevenLabs or Wispr Flow with *Fallback ☁️ → 💻 (Pre-Transcribe)* on (the default), until the engine's p95 for that length runs out.",
                 note: "**Only `— ⌘⌃X` in grey since 2026-10-27** — no 💻, no seconds (Victor: *\"nu mai spune emoji-ul de laptop … nici câte secunde, că e stresant, ci doar progress bar-ul\"*): the bar is the countdown. **On the `Transcribing` line since 2026-10-22** — `Transcribing via <engine>... 💻 in 3s ⌘⌃X` then, no row of its own (Victor: *\"countdown-ul fix acolo după transcribing și scurtătura tot acolo după. Nu un rând separat, neintuitiv, confuz\"*); while the sentence still records it stays a row. Before that: **the countdown is on the row with the keys** (2026-10-07; `💻 local in 3s / ⌘⌃X ...` is Victor's own wording, the 💻 in the glyph column — replacing 10-06's `⌘⌃X - 💻 fallback, auto in 3s...`). Victor: *\"put a countdown timer … when the timer expires, the local dictation is automatically injected\"*, then *\"put it like fallback to local in countdown timer and then show the key shortcuts\"*. At the close the relay reads the engine's p95 (`DecodeRate.budget`) and starts the local model `budget − localEta` into the wait, so its words are ready about when the count reaches zero — and then they go in (`via: local-auto`). ⌘⌃X puts them in sooner (`via: local-forced`); the engine's words landing first take the row down and the local ones are discarded. Whole seconds, rounded up; **no engine's name** (*\"don't leak the name of any tool, only the icon\"* — the logo on the first row says which). It replaces the `🤔⏱️` the first row grew past 150 % of the estimate, and 09-29's *offered, never inserted* `Use local`.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setTranscribing(true)
                o.setShotCount(1)
                o.setEngineMark(" via \(Glyphs.Engine.eleven.rawValue)")
                o.pinTranscribeWarmth(0.55)
                o.setLocalNow(true, countdown: 2.4)
            },

            Shot(slug: "transcribing-fallback-now", group: "Dictating", title: "Fallback to local — the budget ran out",
                 when: "The count reached zero with the engine's words still out and the local decode not quite done.",
                 note: "**At `now` the engine on the line is this Mac** (2026-10-22, Victor: *\"când treci la modelul local, în transcribing să înlocuiești … cu calculatorul … zici now și efectiv înlocuiești motorul cu local\"*): `Transcribing... — ⌘⌃X` — the cloud's `via <logo>` goes and nothing takes its place since 2026-11-22 (Victor: *\"Fără emoji de laptop și fără via. Să pară via doar dacă folosim serviciile cloud\"*; `via 💻` from 2026-10-23, `now` went 2026-10-27). `now`: the local words go in the moment the decode ahead finishes — usually already done at zero, so this frame lasts a few hundred milliseconds at most. A local model that heard nothing leaves the sentence to the engine and the row goes.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setTranscribing(true)
                o.setShotCount(1)
                o.setEngineMark("")   // the local model: no `via`, no 💻 (2026-11-22)
                o.pinTranscribeWarmth(1.0)
                o.setLocalNow(true, countdown: 0)
            },

            Shot(slug: "listening-wispr-starting", group: "Dictating", title: "Wispr Flow is not up — this Mac listens",
                 when: "A sentence started on Engine = Wispr Flow while Wispr is not running, or was launched by the relay under 12 s ago (auto fallback on).",
                 note: "Victor: *\"10 s startup time is killing\"*. The relay records on its own microphone and the local model has the words at the close; Wispr Flow is launched in the background for the next sentence.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.setListening(true)
                o.flash(AutoLocal.wisprStartingFlash, duration: 60)
            },

            // ---- flashes: the chip becomes a panel for a few seconds -------
            Shot(slug: "flash-sent", group: "Flashes", title: "Flash — sent",
                 when: "Two seconds, the moment a dictation reaches the agent.",
                 note: "A flash is a panel: blur, rounded rect, shadow — riding beside the pointer like the chip. It dissolves rather than cutting out, because a window vanishing under his hand is an event and `🎙️ sent` is not.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash("🎙️ sent + 2 📸", duration: 60)
            },

            Shot(slug: "flash-nothing-bound", group: "Flashes", title: "Flash — nothing bound, so no bound prompt",
                 when: "Three seconds, on 🔼 → (or any other start of a bound prompt) with no terminal bound, and on 🔼 → mid-sentence when there is no terminal to flip to (2026-11-22).",
                 note: "**No microphone, no ring, no edge — only this.** Victor: *\"Să nici nu pornească în modul de bound dacă n-am terminal legat.\"* It replaces `bind to send`, the `📨 N waiting` row and the five-minute hold (2026-09-26). The caret prompt, the new session, the plain dictation and the ⚡ question never show it. On an unbound pointer, so the flash is the whole chip.",
                 shape: "flash", alpha: 0.80) { o in
                o.flash(BoundPromptGate.nothingBound, duration: 60)
            },

            Shot(slug: "flash-undelivered", group: "Flashes", title: "Flash — the terminal closed, the prompt is kept",
                 when: "Six seconds, when a prompt's terminal turns out to be gone at delivery — closed while he was talking, or before (2026-11-22). The dictation itself was never stopped.",
                 note: "**Not pasted at the caret, not held for a bind.** The envelope is an `undelivered` row in the outbox (so `Prompt History` shows it, pictures and Copy included) and on the clipboard again; the binding is let go. The same words with `Nothing bound` when the terminal was unbound mid-sentence, and with `No new session` for a spawn that failed. ⌘V because the clipboard holds it.",
                 shape: "flash", alpha: 0.80) { o in
                o.flash(BoundPromptGate.undelivered("Terminal closed"), duration: 60)
            },

            Shot(slug: "flash-question-open", group: "Flashes", title: "Flash — a question is open, the prompt waits",
                 when: "Six seconds, when a prompt reaches a Claude Code session that shows a dialog — a permission, the plan's approval, an AskUserQuestion — or one opens between the text and its Return (2026-11-25).",
                 note: "**Nothing is typed into the dialog and no Return lands on it** (one used to pick option 1 and drop the words). The prompt waits and goes by itself the moment the question is answered; after five minutes it is kept like an undelivered one, `⚠️ Question still open — find the prompt in Prompt History or ⌘V`. Told by the `walkie-inbox` mod's `.dialog` flag, and in Terminal.app by the screen too.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash(DialogGate.held, duration: 60)
            },

            Shot(slug: "flash-question-caret", group: "Flashes", title: "Flash — a caret prompt kept out by a question",
                 when: "Six seconds, when a caret prompt meets a question open in the Claude Code under the caret: at once in VS Code (a paste cannot wait for the caret), after five minutes in Terminal.app (2026-11-26).",
                 note: "**Never pasted into the dialog, never anywhere else.** A caret prompt has no outbox row, so it says ⌘V: the prompt has been on the clipboard since it started waiting. A bound prompt kept the same way says `⚠️ Question still open — find the prompt in Prompt History or ⌘V`.",
                 shape: "flash", alpha: 0.80) { o in
                o.flash(DialogGate.gaveUpCaret, duration: 60)
            },

            Shot(slug: "flash-kamikaze-queued", group: "Flashes", title: "Flash — kamikaze queued on a prompt on its way",
                 when: "1.5 s, on 🔼 ↓ after the words are done but before the prompt has landed — a spawn opening, a bound delivery still typing, a caret prompt still pressing Return (2026-10-10).",
                 note: "The word goes alone the moment the prompt lands, by the route it took. Again = `☠️ Kamikaze taken back`. With no prompt anywhere, `☠️ No prompt to kamikaze`; when the last prompt's kamikaze has already gone, `☠️ Kamikaze already sent` (2026-12-04).",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash("☠️ Kamikaze — once it lands", duration: 60)
            },

            Shot(slug: "flash-unguarded", group: "Flashes", title: "Flash — bound to an unguarded shell",
                 when: "At bind, when the target has no shell guard: the flight lands into this.",
                 note: "The one warning that is about a setup rather than a failure — it says the next dictation could be typed at a bare prompt.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash("⚠️ no shell guard", duration: 60)
            },

            Shot(slug: "flash-refused", group: "Flashes", title: "Flash — refused at the prompt",
                 when: "Delivery time, when the bound terminal turns out to be sitting at a shell prompt.",
                 note: "⛔️, not ⚠️: nothing was typed, and the sentence is still in the outbox. The distinction matters — this is the one failure that protects him rather than losing his words.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash("⛔️ zsh is at the prompt — not sent", duration: 60)
            },

            Shot(slug: "flash-cancelled", group: "Flashes", title: "Dictation cancelled",
                 when: "The instant 🔼 ← is made mid-sentence (🛞 held 2 s with Logi gestures off) — 1.5 s, then half a second of dissolve.",
                 note: "**Words and nothing else**, and **bare**: no glyph of its own, no lone 🎙️ above it, no blur, no rounded rect, no shadow, no ✕. It is a word replacing a word — it lands in the row `Listening…` was just occupying, beside the pointer — and a window opening and closing round it for a second and a half read as an *event* rather than as the state changing back to nothing. The audio is gone; there is nothing to offer him and nothing to undo.",
                 shape: "chip", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash("🗑️ Cancelled", duration: 60)
            },

            Shot(slug: "flash-mic-not-open", group: "Flashes", title: "Flash — the microphone did not open",
                 when: "Twelve seconds, 8 s into a sentence whose microphone never opened (`MicFailure.openTimeout`) — while he is still talking, not after he stops. Nothing was recorded, so there is no *recover it from the menu*.",
                 note: "**2026-11-22**, after two sentences were lost in silence to a CoreAudio call that never returned. The recorder is abandoned with the call inside it and a fresh one takes its place (`MicLanes`), so the next gesture records.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash("⚠️ \(MicFailure.didNotOpen)", duration: 60)
            },

            Shot(slug: "flash-local-fallback", group: "Flashes", title: "Flash — the local model stood in",
                 when: "Three seconds, the moment a sentence the local model wrote has landed while another engine was picked (2026-10-16): the engine failed, or its budget ran out. ⌘⌃X says `💻 Used local` instead.",
                 note: "Victor: *\"If something else like Wispr was selected, fall back to local mode. I want to know that.\"* A caret sentence has no panel to carry the `Engine:` row, so the chip says it. No engine's name — the icon only.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash(AppDelegate.localNotice(via: "local-fallback") ?? "", duration: 60)
            },

            Shot(slug: "flash-misheard", group: "Flashes", title: "Flash — the local model was unsure",
                 when: "Two seconds, once a plain dictation has landed whose words the local model was unsure of (`DictationResult.unsure`, 2026-12-04).",
                 note: "Victor: *\"în loc de acel microfon vreau, în tooltip-ul de lângă mouse, … acel „I don't know” emoji. După să zici „misheard?” … pentru 2 secunde\"*. The words ended with a pasted 🎤 from 2026-10-22 until then; nothing is added to them now.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash(AppDelegate.misheardNotice, duration: 60)
            },

            Shot(slug: "flash-foreign-words", group: "Flashes", title: "Flash — foreign words mended",
                 when: "Three seconds, once a sentence has landed that the engine heard in a language nobody spoke and a second listen mended (2026-11-04, `TranscriptGuard`).",
                 note: "Victor: *\"se mai întâmplă uneori să vină prompt-ul în altă limbă\"*. Said on the chip because the words that landed are not the ones the engine sent, and `transcript-guard.jsonl` holds both.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash(TranscriptGuard.notice, duration: 60)
            },

            Shot(slug: "flash-stock-cut", group: "Flashes", title: "Flash — a made-up sign-off cut",
                 when: "Three seconds, once a local-model sentence has landed with a sign-off cut off its end — `Thank you.`, `Să vă mulțumim pentru vizionare!` (2026-11-12, `TranscriptGuard.cutStockTail`). Said over the fallback's own notice.",
                 note: "Victor, 2026-11-12, removing the `👂` row he never looked at: *\"the purpose of that was literally to detect slop or hallucinations … perhaps we can do this another way\"*. The app catches the one invention that survives the LoRA instead of asking him to read: 75 of 3,119 local takes ended in a sign-off nobody said, Wispr 5 of 5,130. Only on a cut — a sign-off alone is no words at all, and goes to Recover.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash(TranscriptGuard.stockCutNotice("Thank you."), duration: 60)
            },

            Shot(slug: "flash-model-failed", group: "Flashes", title: "Flash — the recogniser is not there",
                 when: "Twelve seconds, when Whisper fails to load — a missing `mlx_whisper`, most often.",
                 note: "The longest flash there is, because it is the only one that means the next thing he tries will not work at all. This is the only recogniser the relay has.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash("⚠️ Whisper unavailable — no module named mlx_whisper", duration: 60)
            },

            Shot(slug: "paste-again", group: "Flashes", title: "Re-paste — ⌘V, after every sentence",
                 when: "Five seconds after every delivered sentence (caret, bound terminal, new session, a held sentence's release) and after a cancelled prompt. Never after a cancelled dictation.",
                 note: "**Q17 (2026-09-28): the clipboard always holds the finished sentence** — the envelope for a prompt, the clean words for a plain one — so the row says `Re-paste` and `⌘V`; ⌘⇧P is gone (it was `Re-paste ⌘⇧P` until 2026-09-28, `On the clipboard ⌘V` for a few hours, `Re-paste ⌘V` since). **An ordinary row**, built like `☠️ Kamikaze`: 📋, the words, then the keys in the chip's own face. It was a keycap in a window of its own until 2026-09-23 — a white outline round the keys in another font — and Victor read the border and the font as wrong. Unbound, it is the chip's only row, which is what puts the chip beside the pointer.",
                 shape: "chip", alpha: 0.80) { o in
                o.setPasteHint(true)
            },

            Shot(slug: "flash-nothing-to-paste", group: "Flashes", title: "Flash — nothing to paste yet",
                 when: "The menu's Paste last prompt row, before anything has been dictated this session (⌘⇧P said it too until 2026-09-28).",
                 note: "The only thing the re-paste ever says out loud. A paste that lands is silent — the words appear at the caret, which is the whole of the evidence — so this row exists for the one case where nothing happens at all.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash("⚠️ nothing dictated yet", duration: 60)
            },

            Shot(slug: "flash-accessibility", group: "Flashes", title: "Flash — permissions missing",
                 when: "Fifteen seconds at launch, before anything is bound.",
                 note: "The state that proves flashes must survive the unbound case: there is no title row above it, because nothing is bound yet, and this is the whole window.",
                 shape: "flash", alpha: 0.80) { o in
                o.flash("⚠️ grant Accessibility to Walkie Talkie", duration: 60)
            },

            Shot(slug: "flash-restarting", group: "Flashes", title: "Flash — the Dock tile was clicked mid-sentence",
                 when: "Three seconds, when a click on the Dock tile asks for a restart while a dictation is still in flight.",
                 note: "The one flash that is a **promise rather than an outcome**: the restart has not happened and will not until the words have been delivered, however long that takes. Said once and never repeated — a click he has already made does not need a countdown, and the restart announces itself again (`↻ restarting…`) the moment it actually goes.",
                 shape: "flash", alpha: 0.80) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.flash("↻ restarting after this sentence", duration: 60)
            },

            // ---- the panel: the held prompt --------------------------------
            Shot(slug: "prompt-atom", group: "The held prompt", title: "The prompt at rest: an atom in the corner",
                 when: "From the moment the words are ready until they have gone, with no hand on it (2026-11-06).",
                 note: "Three tilted rings, two blue and one pink, each with a comet running along its ellipse, 170 pt in the corner the panel used to rest in, and nothing over the page: it ignores the mouse, and so does the dialog until the hand comes. Moving the pointer onto it brings the solid dialog, which stays until the pointer leaves it; under Autosend that also stops the clock. It stays up exactly as long as the dialog would have, including the hold after the send, and the send's outline leaves from it. This is one frame of an animation.",
                 shape: "atom", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.showSentPrompt(transcript, hold: 6, words: transcript, heard: heard)
            },

            Shot(slug: "prompt", group: "The held prompt", title: "The held prompt",
                 when: "The pointer reached the atom, in the seconds between the model answering and the words reaching the agent.",
                 note: "The one thing he must actually read: what the model heard, while Cancel can still stop it. The panel takes only the width the text needs, up to a third of the screen — a four-word dictation in a half-screen window is empty space parked over his work. The last two lines name the microphone that heard it and the engine that wrote it (2026-10-06) — what this sentence actually went through, so a local fallback or ⌘⌃X says so. The panel is not on screen at all until the hand reaches the atom (2026-11-06; at 30 % for a day before that).",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.showSentPrompt(transcript, hold: 6, words: transcript, heard: heard)
            },

            Shot(slug: "prompt-autosend", group: "The held prompt", title: "The prompt, under Autosend",
                 when: "The same moment, with **Autosend** ticked in the menu — one second, then it is gone.",
                 note: "No Send and no Cancel, and the row they sat on goes with them: two buttons up for one second are two buttons nobody can reach, an invitation to press something that will not be there when the hand arrives. What is left is the receipt — a dictation that vanished into a terminal with nothing shown is the one state where a delivery cannot be told from a drop.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.showSentPrompt(transcript, hold: 6, words: transcript, heard: heard, buttons: false)
            },

            Shot(slug: "prompt-autosend-paused", group: "The held prompt", title: "Under Autosend, with the pointer on it",
                 when: "Autosend is ticked and he moved the pointer onto the panel before its second ran out (2026-09-23).",
                 note: "The clock stops for as long as the pointer stays on the panel, and the row flashes use says so — with the two keys that still answer it, since there are no buttons to carry them. Leaving restarts the one-second receipt whole rather than resuming it: resumed, a hover that began at 0.9 s would send the instant the hand let go.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.showSentPrompt(transcript, hold: 6, words: transcript, heard: heard, buttons: false)
                o.pinHoverPause()
            },

            Shot(slug: "prompt-shots", group: "The held prompt", title: "The prompt, with its frames",
                 when: "Any dictation carrying screenshots — which is most of them, since one is taken automatically.",
                 note: "The strip is the receipt, oldest first: the same order the agent reads them in. It grew from 54 to 65 tall when the shot *count* came off the recording row. Each frame carries the m:ss it was taken at, written into its corner — the stamps used to be a line of text above the strip, which had to be counted across to be read as captions. **The automatic context shot (📸0) is not in the strip since 2026-10-23** — it is drawn above the words, twice the strip's height, with its dot (Victor: *\"nu se vede bula galbenă … mută acea poză deasupra dictării efective\"*). **The yellow dot is where the pointer was** (2026-10-17, Victor: *\"pună o bulină galbenă pe captura ecranului acolo unde era mouse\"*) — drawn on the thumbnail only; the frames the agent reads stay clean.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.showSentPrompt(transcript, hold: 6, shots: mockShots(2),
                                 stamps: ["", "0:38"], words: transcript, heard: heard,
                                 pointers: [0: CGPoint(x: 0.55, y: 0.35), 1: CGPoint(x: 0.3, y: 0.6)])
            },

            Shot(slug: "prompt-film", group: "The held prompt", title: "The prompt, with a screen recording",
                 when: "The dictation carried a 🎬 film (🔽 ↑ while recording).",
                 note: "2026-10-08, Victor: the film shows in the strip like a picture, at the end — its middle frame, a red rim, and a red ● with its length where a screenshot carries its m:ss.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                let frames = mockShots(3)
                o.showSentPrompt(transcript, hold: 6, shots: Array(frames.prefix(2)),
                                 stamps: ["", "0:38"], words: transcript, heard: heard,
                                 films: [(poster: frames[2], seconds: 4.2, frames: 21)])
            },

            Shot(slug: "prompt-inline", group: "The held prompt", title: "The prompt, with its pictures where they were taken",
                 when: "Word timings placed the markers (ElevenLabs, local): every `[📸N…]` token in the words.",
                 note: "2026-10-07, Victor: the panel must show *where* each thing landed, to check the annotation. A picture token ends its paragraph, captions the picture drawn under it — the ✂️ cut-out, or the frame — and the words carry on below. A highlight or a picked element is its own indented paragraph. Frames the words did not take stay in the strip; the automatic one (📸0) leads the words since 2026-10-23. **A frame's caption no longer prints the pointer's pixels** (`[📸2]`, not `[📸2🖱️@1204:388]` — 2026-10-17): a yellow dot on the picture says where it was; the agent's words keep the numbers.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                let frames = mockShots(3)
                let said = "adaugă un test pentru coșul gol, uite aici [📸1✂️61,341→585,535] unde se calculează totalul "
                    + "[selected: \"public Order placeOrder(Cart cart) {\" from app IntelliJ IDEA] și apoi rulează-l "
                    + "[📸2🖱️@1204:388] și spune-mi ce iese."
                o.showSentPrompt(said, hold: 6, shots: frames, stamps: ["", "0:04", "0:09"],
                                 words: said, heard: heard,
                                 inlineShots: [1: frames[1], 2: frames[2]],
                                 pointers: [0: CGPoint(x: 0.55, y: 0.35), 2: CGPoint(x: 0.63, y: 0.36)])
            },

            Shot(slug: "prompt-recipient", group: "The held prompt", title: "The footer says who the words go to",
                 when: "Bound to a Claude Code session whose tab title carries only its task.",
                 note: "2026-10-17, Victor: *\"the first line should say to who it goes\"*; **moved to the footer on 2026-10-23** — `To:` under `Engine:`, in its font (*\"Terminalul destinat … în footer-ul de jos după Microfon, Engine … același font\"*). The folder the session started in, then the task its tab title carries — the reply pop-up's header wording. The title alone (`✳ Fix the tax rounding`) never said which folder.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ Fix the tax rounding", icon: terminal)
                o.showSentPrompt(transcript, hold: 6, words: transcript, heard: heard)
            },

            Shot(slug: "prompt-spawn", group: "The held prompt", title: "…and a new session, in the folder he picked",
                 when: "🔼 ↑ mid-sentence, then a folder clicked in the session list.",
                 note: "2026-10-17, Victor: *\"if it's a new session, not only the stars … similar to what I've picked in the session list\"*. The ✨ is the icon, the picked folder as its menu row spells it, then `new session`; the green button says `Start New`. Unpicked, the folder is `workspace`. 2026-10-20, Victor: *\"it displayed a robot icon and a slash\"* — the folder now rides in with the prompt (`spawnFolder:`), because the chip has already let its spawn label go by the time the panel is up; this shot sets no spawn label, as in the app.",
                 shape: "panel", alpha: 1.0) { o in
                o.showSentPrompt(transcript, hold: 6, words: transcript, heard: heard, spawnFolder: "victor-mac")
            },

            Shot(slug: "prompt-copied", group: "The held prompt", title: "The prompt, with what he copied where he copied it",
                 when: "Auto-attach › Everything I Copy: text and an image copied while the prompt recorded.",
                 note: "2026-10-17, Victor: *\"also display the copied text or image from clipboard in the preview\"*. A copied image is a numbered picture like any other (`[📸N 📋 copied]`), drawn under its caption; copied text is its own paragraph, like a highlight — it used to run on as plain words, indistinguishable from what he said. Since 2026-10-23 it leads with 📋 where a highlight has its `“` (the chip's quote row does the same).",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                let frames = mockShots(2)
                let said = "the build fails with this "
                    + ShotMarker.Token.copied("error: cannot find symbol TaxRule in OrderService.java:42", app: "Terminal")
                    + " and the icon should look like this [📸1 📋 copied] — fix both."
                o.showSentPrompt(said, hold: 6, shots: frames, stamps: ["", "0:07"],
                                 words: said, heard: heard,
                                 inlineShots: [1: frames[1]])
            },

            Shot(slug: "prompt-area-context", group: "The held prompt", title: "The prompt, a ✂️ area and the screen it was cut from",
                 when: "A wheel-drag area whose token is in the words.",
                 note: "2026-10-15, Victor: after the cut-out, the whole screen that goes with it — greyed outside the box, the box lit and ringed red — so it is plain that the entire screen is sent too. Drawn by `AreaContext`, never written to disk.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                let frames = mockShots(2)
                // The mock is drawn at 320 × 200 pt; its PNG may be 2× on a Retina.
                let pixels = ScreenCapture.pixelSize(of: URL(fileURLWithPath: frames[1])) ?? CGSize(width: 320, height: 200)
                let k = pixels.width / 320
                let box = CGRect(x: 18 * k, y: 50 * k, width: 200 * k, height: 70 * k)
                let said = "make this heading bold \(ShotMarker.Token.area(1, box)) and align it left."
                o.showSentPrompt(said, hold: 6, shots: frames, stamps: ["", "0:04"],
                                 words: said, heard: heard,
                                 inlineShots: [1: mockCut(frames[1], box) ?? frames[1]],
                                 inlineFrames: [1: (frames[1], pixels)])
            },

            Shot(slug: "prompt-area-context-right", group: "The held prompt", title: "The prompt, a ✂️ area on the right of the screen",
                 when: "A wheel-drag area whose box's centre is right of the screen's middle.",
                 note: "2026-10-24, Victor: the whole screen always on the left, the zoomed-in cut always on its right — wherever the box is (it changed sides with the box from 2026-10-21). The lines run from the box's right corners to the cut's left ones.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                let frames = mockShots(2)
                let pixels = ScreenCapture.pixelSize(of: URL(fileURLWithPath: frames[1])) ?? CGSize(width: 320, height: 200)
                let k = pixels.width / 320
                let box = CGRect(x: 190 * k, y: 110 * k, width: 120 * k, height: 60 * k)
                let said = "this button \(ShotMarker.Token.area(1, box)) should be green."
                o.showSentPrompt(said, hold: 6, shots: frames, stamps: ["", "0:03"],
                                 words: said, heard: heard,
                                 inlineShots: [1: mockCut(frames[1], box) ?? frames[1]],
                                 inlineFrames: [1: (frames[1], pixels)])
            },

            Shot(slug: "prompt-move-context", group: "The held prompt", title: "The prompt, a ⇧-drag move: red to green",
                 when: "A wheel-drag area with ⇧ / right-click, then a second box: *this, moved to there*.",
                 note: "2026-10-15, Victor: the whole screen in a thumbnail, the first box red, the second green, a white arrow from red to green — the same three colours the live overlay draws while he makes the gesture.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                let frames = mockShots(2)
                let pixels = ScreenCapture.pixelSize(of: URL(fileURLWithPath: frames[1])) ?? CGSize(width: 320, height: 200)
                let k = pixels.width / 320
                let box = CGRect(x: 18 * k, y: 50 * k, width: 150 * k, height: 50 * k)
                let to = CGRect(x: 150 * k, y: 130 * k, width: 150 * k, height: 50 * k)
                let said = "move this block \(ShotMarker.Token.area(1, box, movedTo: to)) down to the footer."
                o.showSentPrompt(said, hold: 6, shots: frames, stamps: ["", "0:06"],
                                 words: said, heard: heard,
                                 inlineShots: [1: mockCut(frames[1], box) ?? frames[1]],
                                 inlineFrames: [1: (frames[1], pixels)])
            },

            Shot(slug: "prompt-selection", group: "The held prompt", title: "The prompt, with a quoted highlight",
                 when: "The dictation carried a selection.",
                 note: "Set as a quotation — big mark, one line, ellipsis — rather than folded into the words, which made the passage he is approving indistinguishable from the sentence he spoke about it. One line on purpose: a selection can be a whole file.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.showSentPrompt(transcript, hold: 6, selection: selection, words: transcript, heard: heard)
            },

            Shot(slug: "prompt-warning", group: "The held prompt", title: "The prompt, flagged by the confidence gate",
                 when: "When the transcript came back under the confidence floor.",
                 note: "The note sits between the words and the frames, because it is *about* the words. It is the panel saying it does not trust what it is showing — which is exactly when the edit and the Cancel are worth their pixels.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.showSentPrompt(transcript, hold: 6, words: transcript,
                                 warning: "⚠️ low confidence (0.42) — check the words before it goes", heard: heard)
            },

            Shot(slug: "prompt-everything", group: "The held prompt", title: "The prompt, everything at once",
                 when: "A pointed dictation: highlight, several frames, a named window, a shaky transcript.",
                 note: "The tallest the overlay ever gets. Rows in the order the envelope is packed: what he said, what the app thinks of it, what it is carrying, where he was, which microphone and engine heard it — then the two buttons.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.showSentPrompt(transcript, hold: 6, shots: mockShots(3),
                                 stamps: ["", "0:38", "1:52"], selection: selection,
                                 words: transcript,
                                 warning: "⚠️ low confidence (0.42) — check the words before it goes", heard: heard)
            },

            Shot(slug: "prompt-long", group: "The held prompt", title: "A long transcript",
                 when: "A sentence that does not fit one line — the panel wraps and grows.",
                 note: "Width is capped at a third of the screen and the height at what is left of it; the transcript row is measured by asking the label, not by a parallel calculation, because any disagreement is a sentence that silently stops.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.showSentPrompt(long, hold: 6, words: long, heard: heard)
            },

            Shot(slug: "prompt-scrolling", group: "The held prompt", title: "A transcript taller than the screen",
                 when: "A dictation so long that its words would not fit what the screen leaves under the pictures and above the buttons.",
                 note: "The words sit in a scroll view (2026-10-26, Victor: *\"dacă prompt preview panel devine prea înalt, să-i apară scrollbar\"*): the row takes the room the screen has, an overlay scroller flashes once on the edge, and the panel opens on the first word — the document is a flipped box, so a relayout (the countdown ticks once a second) keeps the top, and his own scrolling, where it was. The text field used to clip the tail silently.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                let wall = (1...260).map { "Propoziția \($0) a unei dictări care nu se mai termină, ca să treacă de ecran." }.joined(separator: " ")
                o.showSentPrompt(wall, hold: 6, words: wall, heard: heard)
            },

            Shot(slug: "prompt-selection-only", group: "The held prompt", title: "A highlight with nothing said",
                 when: "He stashed a selection and said nothing at all.",
                 note: "There is no transcript row — and the panel is still held, because a highlight sent by accident deserves the same Cancel the words get. It stopped being part of the text when it moved above it, so without this it would have gone straight out.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.showSentPrompt("", hold: 6, selection: selection, heard: heard)
            },

            Shot(slug: "prompt-hover", group: "The held prompt", title: "The prompt, cursor over it",
                 when: "While the pointer is on the panel.",
                 note: "The whole panel comes up solid, for showing the details on it, and the ✕ appears — end the session. It exists only on the panel: an end-session button on something that moves away as you reach for it means nothing, which is why the chip has none and the menu bar keeps one that stays put.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.showSentPrompt(transcript, hold: 6, shots: mockShots(2),
                                 stamps: ["", "0:38"], words: transcript, heard: heard)
                o.setHovering(true)
            },

            Shot(slug: "prompt-editing", group: "The held prompt", title: "Correcting the transcript",
                 when: "He clicked the words — one wrong word in forty is not worth saying again.",
                 note: "The clock stops (`⏎ Send` with no seconds) and the field holds *only his words*: the `📸` and `↪` decorations the preview adds are not his, so they must not be in the box he is typing in. Nothing takes him out of it except Send or Cancel.",
                 shape: "panel", alpha: 1.0) { o in
                o.setBound(label: "petclinic", folder: "petclinic@main", title: "✳ petclinic — Fix the tax rounding", icon: terminal)
                o.showSentPrompt(transcript, hold: 6, words: transcript, heard: heard)
                o.beginPromptEdit()
            },
        ] + hintBar()
    }

    /// **The corner hint bar** (2026-11-22) — not the chip: a fixed spot on the
    /// secondary screen. Photographed per stage, with the Logitech mouse attached
    /// and without it, because that is what decides how much a badge says.
    private static func hintBar() -> [Shot] {
        let group = "The corner hint bar"
        func bar(_ slug: String, _ title: String, when: String, note: String, _ stage: GestureHintBar.Stage) -> Shot {
            Shot(slug: slug, group: group, title: title, when: when, note: note, shape: "bar",
                 alpha: Double(GestureHintBar.acrossOpacity), bar: stage) { _ in }
        }
        return [
            bar("bar-prompt-mouse", "A prompt — the mouse attached",
                when: "While a prompt records, on the secondary screen beside the Retina (three times this size there; the picture is at two).",
                note: "Two crosses, 🔼 over 🔽: the centre is the click, the arms are the swipes. **Glyphs alone since 2026-11-22** — Victor: *\"afișează tastele … doar dacă nu e mouse-ul conectat … lasă doar emoji-urile … mai puțin late acele badge-uri\"*. 🏁 end, ✨ new session, ☠️ kamikaze, 🗑️ discard; 📸 shot, 🔴 film, ⌨️ typing box, 🧠 model. Under them what the ordinary mouse does meanwhile: the new **select** badge, a caret dragged over lines of text (`Glyphs.select`), and in the corner the Copy icon (a copy rides along — no word, no ⌘C). 122 pt wide; 260 with the words.",
                .init(listening: true, prompting: true)),
            bar("bar-prompt-no-mouse", "A prompt — no Logitech mouse",
                when: "The same moment with no Logitech mouse in the registry (`MouseDevices`): the crosses are the trackpad's, ☝️ one finger and ✌️ two under left ⌃⌥⌘.",
                note: "Now the keys help, so they are back in the badges they stand for: `🏁 / ⌘⌘`, `📸 / ⌃P`. Still no words. The boxes are as wide as the widest badge, so this bar is wider than the mouse's.",
                .init(listening: true, prompting: true, noMouse: true)),
            bar("bar-plain-mouse", "A plain dictation — the mouse attached",
                when: "While a plain dictation records (🔽, or right ⌘ ×2).",
                note: "**A cancel and a stop, nothing else** (2026-11-22, Victor: *\"dictation mai are doar cancel 🗑️ și stop pe butonul de forward sau back. atât.\"*): 🗑️ on 🔼 ←, `⏹️ + ⏎` on both clicks — the words, then Return. Every other arm is a grey box and does nothing; no badge under the crosses (no copy, no ⌃P).",
                .init(listening: true, prompting: false)),
            bar("bar-plain-no-mouse", "A plain dictation — no Logitech mouse",
                when: "The same moment without the mouse.",
                note: "The same two gestures; the ✌️ stop also names right ⌘ ×2 (`⏹️ + ⏎ / ⌘⌘`).",
                .init(listening: true, prompting: false, noMouse: true)),
            bar("bar-question-mouse", "A ⚡ question — the mouse attached",
                when: "While a quick question records (🔼 ← at rest).",
                note: "⚡ asks, Google's G searches it, `G + ⚡` does both. **No ✨ and no `>_` terminal since 2026-11-22** (Victor: *\"din modul question nu are sens să am ✨ sau prompt bound\"*) — grey boxes on the bar; the two flicks themselves still redirect the question. It is a prompt, so copy and select both ride.",
                .init(listening: true, prompting: false, quick: true)),
            bar("bar-crop-mouse", "A wheel crop — the mouse attached",
                when: "From the wheel press until the crop lands: the bar draws the mouse, because that is the hand the crop is in.",
                note: "The wheel drags the ✂️ box, the right button ➡️ moves it elsewhere. **The palm says `🔽↑ 🔴`** (2026-11-22): 🔽 ↑ with the wheel still down films this box — the film only, no picture. `Esc cancel` is a key, so it shows only without the mouse.",
                .init(listening: true, prompting: true, crop: .selecting)),
            bar("bar-fingers-rest-no-mouse", "At rest, left ⌃⌥⌘ held — no Logitech mouse",
                when: "0.3 s into holding left ⌃⌥⌘ with no sentence open: what each trackpad gesture starts.",
                note: "☝️: 💬 a prompt at the caret, ✨ a new session, ⚡ a question, `>_` a prompt at the bound terminal, ☠️ kamikaze. ✌️: `🎙️ / ⌘⌘` a plain dictation (right ⌘ twice is its key), ⏎ Return, 🔌 unbind; ✌️ → starts nothing since 2026-11-22. With the mouse attached the same bar loses the `/ ⌘⌘`.",
                .init(fingers: true, noMouse: true)),
        ]
    }

    // MARK: - Driving it

    /// Walk the catalogue, one state per beat, and write `states.json` beside the
    /// pictures. A beat rather than a tight loop because the panel unfolds over
    /// 0.22 s and a photograph taken during that is a photograph of the animation.
    static func shoot(overlay: RelayWindow, into dir: String) {
        let shots = catalogue()
        let fm = FileManager.default
        try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        Log.info("shooting \(shots.count) overlay states into \(dir)")

        var manifest: [[String: Any]] = []
        func step(_ i: Int) {
            guard i < shots.count else { return finish(manifest, dir: dir) }
            let shot = shots[i]
            reset(overlay)
            shot.apply(overlay)
            // One more beat after the state is set: the same run loop that lays
            // the window out has to run before the view can be asked to draw it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                var row: [String: Any] = [
                    "slug": shot.slug, "group": shot.group, "title": shot.title, "when": shot.when,
                    "note": shot.note, "shape": shot.shape, "alpha": shot.alpha,
                ]
                if shot.shape != "none" {
                    let path = (dir as NSString).appendingPathComponent("\(shot.slug).png")
                    var barSize: NSSize?
                    if shot.shape == "atom" { PromptAtom.writeStill(to: path) }
                    else if let stage = shot.bar { barSize = GestureHintBar.writeStill(of: stage, to: path) }
                    else { overlay.snapshot(to: path) }
                    row["image"] = "\(shot.slug).png"
                    let size = barSize ?? (shot.shape == "atom" ? NSSize(width: PromptAtom.side, height: PromptAtom.side)
                                                                : overlay.chipFrame.size)
                    row["width"] = Int(size.width.rounded())
                    row["height"] = Int(size.height.rounded())
                }
                manifest.append(row)
                step(i + 1)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { step(0) }
    }

    private static func finish(_ manifest: [[String: Any]], dir: String) {
        // The README's titled sheets of the corner hint bar ride every shoot.
        GestureHintBar.writeSheets(into: dir)
        let path = (dir as NSString).appendingPathComponent("states.json")
        if let data = try? JSONSerialization.data(withJSONObject: manifest,
                                                  options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: URL(fileURLWithPath: path))
            Log.info("manifest → \(path)")
        }
        NSApp.terminate(nil)
    }

    /// Back to nothing, so every state is defined by its own `apply` alone and
    /// the catalogue can be reordered without the pictures changing.
    private static func reset(_ o: RelayWindow) {
        o.asking = false
        o.prompting = true
        o.cancelHeldPrompt()
        o.clearFlash(animated: false)
        o.setHovering(false)
        o.setListening(false)
        o.setTranscribing(false)
                o.pinTranscribeWarmth(nil)
        o.setWakeCandidate(nil)
        o.pinWakeWarmth(nil)
        o.setRedacting(false)
        o.setShotCount(0)
        o.clearSelection()
        o.setSpawnDestination(nil)
        o.setBound(label: nil)
        o.setWisprHearing(false)
        o.setKamikaze(false)
        o.setModelSwitch(nil)
        o.setInterrupt(false)
        o.setLocalNow(false)
        o.setPasteHint(false)
        o.setReadyForNext(false)
        o.unpinChangePulse()
        o.setFilming(false)
        o.clearFilmsCarried()
        o.filmFrames = nil
        // **Pinned to Wispr's logo, so the page cannot change with a menu
        // setting** (2026-09-18; a letter until 2026-09-22). `AppDelegate` pushes the live engine's mark
        // into the overlay at launch, which would otherwise make every
        // `Listening…` picture on this page depend on which recogniser happened
        // to be selected the day it was shot — the same class of nondeterminism
        // as the 1× / 2× snapshots, and just as hard to explain in a diff. Wispr
        // is the default engine, so its five bars are the honest default
        // picture.
        //
        // **And pinned to a microphone too, since 2026-09-19**, when the mark
        // grew its first half (`Listening to 🎤...`). Same argument one level
        // down: `InputDevice.resolve()` answers with whatever is plugged into
        // this Mac at the moment the shooter runs, so an unpinned page would
        // change its `Listening…` pictures when a cable moved. The receiver is
        // the picture to pin for the same reason Wispr's mark is: it is what he
        // teaches through, and *automatic* means it wins whenever it is there.
        o.setEngineMark(" via \(Glyphs.Engine.wispr.rawValue)")
        o.setMicMark(" → \(Glyphs.Engine.wispr.rawValue)")
        o.setRecordDevice("🎤")
        // **Settled, unless a shot says otherwise.** `Listening…` ramps from dark
        // grey to full over six seconds (`RelayWindow.listenWarmth`), so without
        // a chosen frame every dictating state on this page would be a picture of
        // its own first 200ms — the shutter fires immediately after `apply`. The
        // default is the end of the ramp, which is what the row looks like for
        // all but the first seconds of every sentence; the two shots that are
        // *about* the ramp pin their own.
        o.pinListenWarmth(1)
        // No clock runs for a catalogue shot — every state is set up and
        // photographed in the same millisecond — so the minutes are pinned, and
        // pinned to nothing unless a shot asks for them.
        o.pinListenElapsed(nil)
        // And no overrun, for the same reason: the wash is a function of a clock
        // that does not run here, and the two shots that are *about* it pin
        // their own minute.
        o.pinListenOverrun(nil)
    }

    // MARK: - Props

    private static func icon(_ bundleID: String, height: CGFloat = 18) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        let size = NSSize(width: height, height: height)
        let out = NSImage(size: size)
        out.lockFocus()
        icon.draw(in: NSRect(origin: .zero, size: size))
        out.unlockFocus()
        return out
    }

    /// Stand-in frames for the strip. Drawn rather than borrowed from a real
    /// dictation: the shots that ride with a prompt are pictures of Victor's
    /// screen, and a documentation page is the last place they belong.
    /// A cut-out of a mock frame, beside it as `screenshot-N.png` — the
    /// rectangle in the frame's pixels, top-left origin, like a real area.
    private static func mockCut(_ frame: String, _ box: CGRect) -> String? {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: frame) as CFURL, nil),
              let full = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let cut = full.cropping(to: box) else { return nil }
        let path = frame.replacingOccurrences(of: "-original.png", with: ".png")
        let rep = NSBitmapImageRep(cgImage: cut)
        guard let png = rep.representation(using: .png, properties: [:]),
              (try? png.write(to: URL(fileURLWithPath: path))) != nil else { return nil }
        return path
    }

    private static func mockShots(_ count: Int) -> [String] {
        let dir = NSTemporaryDirectory() + "walkie-state-shots"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        var paths: [String] = []
        for i in 0..<count {
            // Named like a real frame: the panel matches inlined pictures to the
            // strip by `ScreenCapture.number(of:)`.
            let path = (dir as NSString).appendingPathComponent("screenshot-\(i)-original.png")
            let size = NSSize(width: 320, height: 200)
            let image = NSImage(size: size)
            image.lockFocus()
            NSColor(calibratedWhite: 0.13, alpha: 1).setFill()
            NSRect(origin: .zero, size: size).fill()
            NSColor(calibratedWhite: 0.30, alpha: 1).setFill()
            NSRect(x: 0, y: size.height - 22, width: size.width, height: 22).fill()
            for line in 0..<7 {
                let w = CGFloat([180, 240, 120, 200, 90, 260, 150][(line + i) % 7])
                NSColor(calibratedWhite: 0.42, alpha: 1).setFill()
                NSRect(x: 18, y: size.height - CGFloat(60 + line * 20), width: w, height: 8).fill()
            }
            image.unlockFocus()
            if let tiff = image.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: path))
                paths.append(path)
            }
        }
        return paths
    }
}
