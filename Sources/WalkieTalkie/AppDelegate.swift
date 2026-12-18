import AppKit
import ServiceManagement
import ApplicationServices
import VictorMacKit

/// **The last time the ring came down, and why** — written where the
/// `⚡ ring down` line is, read by `GET /test/state`.
///
/// There are two such lines and they are in different files: the settle's, in
/// `AppDelegate.endSettling`, and the one `WisprFlowSource` writes when a chord
/// Wispr ignored has run out its `speculativeGrace`. On 2026-09-13 it was the
/// second of those that fired twelve seconds after a 2.5 s dictation had already
/// been pasted into Word — the ring had been standing over nothing the whole
/// time — and the difference between the two is the whole diagnosis. A test that
/// has to `grep` the log for it is a test that cannot say *which*.
///
/// Written from the main thread and from the source's own callbacks; read on the
/// listener queue, hence the lock.
/// A place for a main-thread answer to land, so the listener queue can wait for
/// it without capturing a `var` across two threads.
final class StateBox {
    var value: [String: Any] = [:]
}

enum RingDown {
    private static let lock = NSLock()
    private static var value: (reason: String, at: Date)?
    /// **And the words landing, which stopped being the same event on
    /// 2026-09-13.** The ring now means *a microphone is open* and comes down at
    /// the relay's own stop gesture; the settle ends later, when the transcript
    /// arrives. One box could not hold both without one of them overwriting the
    /// other, and *why did the ring go* and *why did the wait end* are two
    /// different questions with two different fixes.
    private static var settled: (reason: String, at: Date)?

    static func note(_ reason: String) {
        lock.lock(); defer { lock.unlock() }
        value = (reason, Date())
    }

    static func noteSettled(_ reason: String) {
        lock.lock(); defer { lock.unlock() }
        settled = (reason, Date())
    }

    static var last: [String: Any]? {
        lock.lock(); defer { lock.unlock() }
        guard let v = value else { return nil }
        return ["reason": v.reason, "at": Outbox.iso(v.at)]
    }

    static var lastSettled: [String: Any]? {
        lock.lock(); defer { lock.unlock() }
        guard let v = settled else { return nil }
        return ["reason": v.reason, "at": Outbox.iso(v.at)]
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {

    private var overlay: RelayWindow!
    private var status: StatusItem!
    private var snapshotSignal: DispatchSourceSignal?
    private let hotkeys = HotkeyTap()
    private let picker = ElementPicker()

    /// **The ring round the pointer for the whole of every dictation**, breathing
    /// on his voice — see `CaretHalo`. Since 2026-09-11 it is also the answer to
    /// *is it still hearing me?*, which the chip gives beside the cursor and
    /// therefore in the one place he is not looking while he talks. The 84pt
    /// microphone on the bottom edge that used to answer it is gone: *"în loc de
    /// microfonul care apare jos pe centrul ecranului, aș dori ca fulgerele să
    /// pulseze în același ritm al discuției"*.
    private let caretHalo = CaretHalo()
    /// The orange outline round the window a caret sentence will be typed into,
    /// and the caret in it for the heads (2026-10-13) — see `FocusFrame`.
    private let focusFrame = FocusFrame()
    /// Reverse tunnel in the atom's corner while the words are transcribed (2026-11-10).
    private let cornerTunnel = CornerTunnel()
    /// Which prompt it is, on an edge of the screen (2026-11-16, `EdgeDust`).
    private let edgeDust = EdgeDust()

    /// **`⌘⇧P`, shown for five seconds after every delivered sentence** — see
    /// `PasteHint`. Until 2026-09-23 it was faint and said only after a caret
    /// sentence and a cancelled prompt; now it follows every delivery (caret,
    /// bound terminal, spawn, a held sentence's release, Wispr's routed ones),
    /// because *"uneori îl plasez greșit"* is true of every destination. A
    /// cancelled prompt keeps it; a cancelled *dictation* is still not one of
    /// them, because there the key would paste the sentence before last.
    private let pasteHint = PasteHint()

    /// Keeps every dictation's **recording** beside the model's reading of it,
    /// so a recogniser can be measured on Victor's own voice later. It changes
    /// nothing about what the agent receives — see `VoiceCorpus`.
    private let corpus = VoiceCorpus()

    /// **The local recogniser, retired from every gesture on 2026-09-12** and
    /// kept as a fallback — see `LocalWhisperSource`. The weights are no longer
    /// loaded at launch; nothing below names it except the menu row that selects
    /// it and the five-minute recovery that re-reads a cancelled WAV.
    private let whisperSource = LocalWhisperSource()

    /// **Wispr Flow, driven and read as if it were this app's own microphone** —
    /// see `WisprFlowSource`. `lazy`, because it takes the event tap: the wrap
    /// rests on seeing the ⌘V Wispr posts before the front app does.
    private lazy var wisprSource = WisprFlowSource(hotkeys: hotkeys)

    /// **The relay's own microphone, transcribed in the cloud** (2026-09-18) —
    /// see `ElevenLabsSource`. Not lazy and costing nothing until it is picked:
    /// it holds a `MicRecorder` at rest and a string, and `prepare()` is a file
    /// read. It is never the default — the only engine that puts Victor's voice
    /// on a wire has to be chosen by hand.
    private let elevenSource = ElevenLabsSource()

    /// **The same engine with the words streamed while he talks** (2026-09-25)
    /// — `☁️ ElevenLabs + Live`. What it delivers is `elevenSource`'s batch
    /// transcript; the stream only feeds the chip's `💬` row.
    private let elevenLiveSource = ElevenLabsSource(live: true)

    /// **The screen recording in progress, if there is one** (2026-09-18) — see
    /// `ScreenFilm`. Main-thread only, like every other piece of the dictation's
    /// own state; the gesture hops here before it touches this.
    private var film: ScreenFilm?

    /// What the finished recording left behind, waiting for the sentence it
    /// belongs to. Cleared with the rest of the pending state, so a film never
    /// rides a dictation it was not made during.
    /// **Every recording made during this sentence**, oldest first — Victor
    /// asked for the row to read `6.1s (31📸), 2.1s (10📸)`, which is a sentence
    /// carrying two. One film per sentence was the first shape and it was mine,
    /// not his: the argument was that a second recording would have to replace
    /// the first or teach the envelope a new shape. The envelope learned the
    /// shape; replacing what he deliberately captured was never acceptable.
    private var pendingFilms: [ScreenFilm.Result] = []
    /// **Films stopped and still being finished off main** (2026-11-25,
    /// `ScreenFilm.Stopping`), oldest first: each moves to `pendingFilms` when it
    /// is done, or is waited for by `takeFilms` when the sentence ends first.
    /// Main only.
    private var filmsStopping: [ScreenFilm.Stopping] = []
    /// **🔽 ↑ was made with the wheel still down on a box** (2026-11-22,
    /// `filmTheBoxUnderTheWheel`): the crop that comes back before this moment is
    /// filmed, not filed as a picture. A deadline, not a flag — a crop that never
    /// comes back must not turn the next one into a film. Main only.
    private var cropEndsAsFilmUntil: CFAbsoluteTime = 0


    /// **Is Wispr Flow's microphone open right now?** — a `WisprWatch` that only
    /// ever answers and never reports (2026-09-17).
    ///
    /// The back button's stop (`HotkeyTap.backStopsWispr`) has to know this
    /// **in both engines**: 🔽 → posts Wispr's chord raw, so with the Engine on
    /// the local model nothing else in this app is watching Wispr at all, and
    /// that is precisely the configuration he dictates into other applications
    /// from. A second instance rather than `wisprSource`'s own, deliberately —
    /// that one's `onChange` drives `edge(_:measured:)`, which opens captures
    /// and meters on a source that may not be the one wired up; this one has no
    /// `onChange` at all and exists to be sampled.
    private lazy var wisprMic = WisprWatch()

    /// **Wispr Flow is hearing him right now, and the relay did not start it** —
    /// `WisprFlowSource.hearingChanged`, mirrored here for the ring (`syncBorrowedGestures`).
    ///
    /// Separate from `listening` because it is a different claim. `listening` is
    /// *the relay has a sentence in flight*; this is *a microphone is open in
    /// another app*, which is true of every ⌘⌥ push-to-talk Victor makes with
    /// the Engine on the local model — the commonest dictation of the day.
    private var wisprHearing = false
    /// **The sentence in flight is being heard by Wispr's microphone** (2026-09-22,
    /// evening) — set by the `wisprSource` wiring, cleared by the wired engine's.
    /// Behind the firewall a 🔽 → sentence raises `listening` like any other, so
    /// `foreignMic` (which needs `!listening`) can no longer tell it from a ⌘⌃D one
    /// and the ring wore the bound terminal's Tunnel over a Wispr dictation Victor
    /// had given Mosaic. **True only for a sentence Wispr's own chord opened**
    /// (`relayStarted == false`): with Wispr picked as the Engine a relay
    /// gesture lands on the same wiring, and it wears its destination's dress.
    private var wisprMicSentence = false

    /// **The ring is never left up.** The only thing that lowers
    /// `wisprHearing` is the state machine leaving `listening`, and that is a
    /// phase driven by Wispr's own `History` rows — so a Wispr that dies
    /// mid-sentence, or a row that never turns terminal, would otherwise leave
    /// a ring round his pointer with nothing behind it. Ten minutes is far past
    /// any dictation ever measured (the longest in the corpus is 197 s) and is a
    /// backstop, not a timeout: reaching it is a bug, and it says so in the log.
    private var wisprHearingCap: DispatchWorkItem?
    private static let wisprHearingCeiling: TimeInterval = 600

    /// The poll that runs for the length of a 🔽 → dictation and no longer —
    /// see `watchBackStop`.
    private var backStopPoll: Timer?
    /// Whether Wispr's microphone has been seen open since this arm went up. A
    /// close only means *the sentence is over* once there was one.
    private var backStopSawMic = false

    /// **Where the words come from, and the only thing below this line that
    /// knows there is more than one answer.**
    ///
    /// Victor, 2026-09-12: *Wispr Flow is the dictation source for everything*,
    /// the bound relay included. Everything downstream — the chip, the halo, the
    /// settle, the corpus, the held prompt, the caret paste — reads
    /// `DictationSource` and cannot tell which recogniser it is serving, which
    /// is the whole point: the Wispr path spent a month with no transcript in it
    /// precisely because it was a second branch nobody exercised.
    ///
    /// `WT_SOURCE=whisper` for one run; the menu's **Engine** row for good —
    /// see `setEngine`, which is the only thing that writes `engineKey`.
    /// **The microphone that is actually open, which is not always the wired
    /// engine's.**
    ///
    /// The halo breathes on a level and deforms on a waveform, and it used to
    /// ask `source.meter` for both. `source` is the engine the `Engine` row
    /// picked — ElevenLabs since 2026-09-19 — while **a dictation Wispr Flow
    /// runs on its own records into `wisprSource.meter`**, a different object,
    /// whichever engine is wired (`WisprFlowSource.startMeter`, called from the
    /// CoreAudio edge that is the only witness such a sentence has). So on every
    /// Wispr dictation the halo asked an idle recorder, got nil, and
    /// `CaretHalo`'s render timer fed the effect **1024 zeros, thirty times a
    /// second** — digital silence, for the whole sentence.
    ///
    /// Victor found it on the dress that shows it most (2026-09-21, Mosaic on
    /// the Wispr destination): *"abia, abia după zece secunde … au început să
    /// apară firav niște pătrate … nu se rotesc, nu sunt diagonale, e
    /// amatoricește. Ori sonorul nu e considerat destul de puternic"*. He was
    /// right about the cause and generous about it: there was no sound at all.
    /// The faint squares are the preset drifting on its own clock.
    ///
    /// It was invisible for as long as it was because it needs **two** things
    /// true at once — the engine not being Wispr, and the sentence being one
    /// Wispr started — and with the engine on Wispr the two objects are the
    /// same one.
    ///
    /// Order matters: the wired engine first, so a relay sentence reads its own
    /// recorder even if a stale Wispr meter were somehow still open.
    var liveMeter: MicRecorder? {
        if source.meter.isRecording { return source.meter }
        if wisprSource.meter.isRecording { return wisprSource.meter }
        return nil
    }

    private lazy var source: DictationSource = {
        let wanted = ProcessInfo.processInfo.environment["WT_SOURCE"]?.lowercased()
            ?? UserDefaults.standard.string(forKey: AppDelegate.engineKey)
        return self.engine(named: wanted)
    }()

    /// **The preference the Engine row writes** — `wispr`, `whisper` or
    /// `eleven`. It is a preference rather than data, so it lives in
    /// `UserDefaults` beside `autosend` and not in `~/.walkie-talkie`, and
    /// `--home` has no business moving it.
    private static let engineKey = "dictationSource"

    /// **One table, read by the launch pick and by the menu's pick alike**
    /// (2026-09-18, when there were three of them). Two `?:` chains that had to
    /// agree on the same spellings is a third engine's worth of ways to be
    /// wrong; `WT_SOURCE=local` is kept because it was already in the journal.
    ///
    /// **ElevenLabs Scribe is the default since 2026-09-19**, and that is a
    /// reversal of the rule directly above this line, which read *anything
    /// unrecognised is Wispr … least of all the one engine that uploads*.
    ///
    /// Victor, 2026-09-19: *"Wispr Flow nu mai e motorul meu de dictare default
    /// … o să trec la ElevenLabs. Wispr Flow va rămâne motor de dictare atunci
    /// când vreau să dictez o idee, nu un prompt, cu gestul acela de back plus
    /// dreapta. M-a mulțumit calitatea, atât în română cât și în engleză, și
    /// știe și să pună timpii pe cuvinte."*
    ///
    /// The old rule was written to protect him from uploading his voice by
    /// accident. It is not repealed, it is **spent**: he has chosen to upload,
    /// for a reason the rest of this repo now depends on — Scribe returns
    /// `words[]` with timings, which is the only thing that can put
    /// `[📸1🖱️@…]` where he pressed rather than in a list underneath. Wispr
    /// keeps the one job it is still better at (🔽 → , an idea rather than a
    /// prompt), and that path does not come through here at all: it posts
    /// Wispr's own chord raw.
    ///
    /// **And since 2026-09-22 that is the *only* job it has.** Victor:
    /// *"scoate wisprflow ca sursă de dictare din lista de Engine — n-am reușit
    /// niciodată să-l integrăm ca lumea în fluxul nostru să-i preluăm ce text
    /// injectează."* `WisprFlowSource` is still built and still a
    /// `DictationSource` — the raw-chord gesture, the meter, the
    /// `hearingChanged` witness and the ⚡ ring all hang off `wisprSource` —
    /// but it is no longer something `source` can *be*, so `wispr` is not a
    /// case below and has no row in the menu. The wrap was the whole of the
    /// integration and the wrap never became dependable: a recogniser that
    /// pastes into whatever has focus cannot be made to hand this app a
    /// transcript without a race, and the settle, the corpus and the envelope
    /// all assume the words come back. The Scratchpad parking, the sink window,
    /// the `History` polling and the key redirection were all the price of
    /// that one missing thing, and none of them bought it outright.
    ///
    /// **The fallback follows the default rather than naming an engine**, so a
    /// typo cannot silently pick a *third* thing — and the day the default
    /// moves again, this line moves with it.
    private func engine(named id: String?) -> DictationSource {
        switch id {
        case "whisper", "local": return whisperSource
        case "eleven", "elevenlabs": return elevenSource
        case "eleven-live": return elevenLiveSource
        // **Back on 2026-09-22, the same day it left**, behind the firewall:
        // `HotkeyTap` drops Wispr's ⌘V at the tap whatever the mode, and the
        // words come from the `History` row — the row the menu could not offer
        // while a sentence might land in the front window on its own.
        case "wispr": return wisprSource
        default: return elevenSource
        }
    }

    /// **The logo the chip wears while that engine is listening** — ElevenLabs'
    /// pause-in-a-ring, Wispr Flow's five bars, a laptop (the Apple mark until
    /// 2026-10-04) for the model
    /// that runs on this Mac. Victor, 2026-09-22: *"în loc de litera care
    /// urmează, aș vrea să am logo-ul lor stilizat cu gri. Exact culoarea
    /// fontului."*
    ///
    /// **It was a letter from 2026-09-18 to 2026-09-22** — `(E)`, `(L)`, `(W)`,
    /// and `(S)` / `(G)` while Speechmatics and Gemini were in the code. A
    /// letter is a thing to decode, and it needed a legend that lived in this
    /// comment: `L` and not `W` for Whisper, because the two recognisers whose
    /// names start with the same letter were exactly the two he most needed to
    /// tell apart. A logo needs no legend, which is the whole of why it changed.
    ///
    /// **The characters are `Glyphs.Engine`'s**, private-use scalars the chip
    /// draws as pictures. They are strings here rather than an enum crossing the
    /// boundary for `RelayWindow.engineMark`'s standing rule: the chip is handed
    /// a mark and may not know there is more than one recogniser.
    ///
    /// Beside `engineId` rather than on the sources, because it is a fact about
    /// this app's vocabulary — the menu's `Engine` row and this mark have to
    /// agree — and a source may not know it is one of two. **A new engine adds
    /// a row here**; the default is ElevenLabs' logo for the same reason
    /// `engine(named:)` falls back to ElevenLabs, and an unknown id reaching
    /// this is already a bug somewhere above.
    private static func engineMark(_ id: String) -> String {
        switch id {
        // **The bare laptop, whatever the weights** (2026-11-22, Victor: *"scoate
        // de după laptop V-ul mic … pune doar laptop, fără V"*) — the subscript
        // `ᵥ` for his LoRA (2026-10-04) is gone from `Prompting →` and
        // `Transcribing via` alike.
        case "whisper": return String(Glyphs.Engine.mac.rawValue)
        case "eleven", "eleven-live": return String(Glyphs.Engine.eleven.rawValue)
        case "wispr": return String(Glyphs.Engine.wispr.rawValue)
        // The default's logo, like `engine(named:)`'s default source.
        default: return String(Glyphs.Engine.eleven.rawValue)
        }
    }

    /// **The recogniser's half: `Transcribing via ⬮...`** — the row that is
    /// actually about it. Victor, 2026-09-22 evening: *"când fac transcribing,
    /// să zici «transcribing via» și să pui simbolul tool-ului care face
    /// transcrierea efectivă."*
    ///
    /// **The two facts rode one row for three days and should not have.** From
    /// 2026-09-19 this was `Listening(🎙️/E)...` — brackets, then a slash he
    /// picked over the `⇒` he first asked for (*"the arrow is a wide glyph in
    /// the middle of a word that is also a progress bar"*), then on 2026-09-22
    /// the brackets went and the letters became logos. All of it said both facts
    /// at the one moment only the first is true: while the microphone is open
    /// nothing has been transcribed yet, and by the time something is, the
    /// microphone is shut. So each half now waits for its own row, and the
    /// separator that was the whole design problem is gone with the pairing —
    /// a preposition does the work instead.
    ///
    /// It is still the one pair of facts he cannot recover by looking at
    /// anything else while he is talking: the menu answers both, two clicks away
    /// and behind whatever is in front.
    ///
    /// **A Wispr sentence names Wispr's microphone** (2026-09-22). Until then
    /// this said the device the *relay's* recorder was on — the meter's, the
    /// corpus's — while the words came from whatever Wispr had picked inside
    /// its own settings. Victor: *"poate să fie un pic mincinos să zici că
    /// asculți la microfonul lui Walkie … ar trebui să-i citești microfonul
    /// activ al lui Wispr"*. See `pushMicMark`.
    ///
    /// **The local model has no mark: the row is the plain `Transcribing...`**
    /// (2026-11-22, Victor: *"Vreau in tooltip doar Transcribing... Fără emoji
    /// de laptop și fără via. Să pară via doar dacă folosim serviciile cloud,
    /// gen [Wispr] Flow sau ElevenLabs. Altfel să stea doar simplificat"*). Only
    /// this row — `Prompting → 💻` keeps its laptop (`pushMicMark`).
    static func mark(engine id: String) -> String { id == "whisper" ? "" : " via " + engineMark(id) }

    /// **Whose microphone the chip names: whoever is doing the hearing.**
    /// Wispr is, while it holds a sentence (`isRecording`, or `wisprHearing` for
    /// one the relay is not running) and whenever it is the Engine at rest; then
    /// the mark is Wispr's own `History.micDevice` mapped onto the roster
    /// (`InputDevice.glyph(wisprName:)`) — read from Wispr, never written to it.
    /// Otherwise it is the relay's recorder, as it always was.
    ///
    /// **Then an arrow and the recogniser** (2026-09-24) — `Listening to 🎤 →
    /// ⬮...`. Victor: *"place an arrow and then specify as well the
    /// transcription engine that is used under the hood."* It rides the device
    /// half rather than being a third mark because it is the same question —
    /// *who is hearing me* — and it names Wispr whenever Wispr is the one
    /// holding the microphone, whatever the Engine row says.
    ///
    /// **The device left the sentence for the ring** (2026-10-04, Victor: *"în
    /// loc de simbolul de Walkie Talkie care clipește lent când dictez, pune
    /// simbolul microfonului folosit pentru dictare"*, then *"muta simbolul
    /// microfonului in fata, inainte de Dictating/Prompting"*). The text keeps
    /// only the arrow and the recogniser; the device is what breathes in the
    /// orange disc in front of the word (`RelayWindow.setRecordDevice`).
    ///
    /// **The device is asked off the main thread** (2026-10-09). `currentGlyph`
    /// lists the inputs through CoreAudio, a round trip to `coreaudiod`, and at
    /// 19:05 that day — the wireless receiver dropping in and out — it did not
    /// answer for 30 s: the sample in `hangs/` is this function under
    /// `dictationBegan`, and the whole app froze with it. The glyph arrives a
    /// beat later; the newest ask wins.
    /// The listening row's `→ <logo>` — every engine has one, the local model's
    /// 💻 included, for a plain dictation as for a prompt (2026-11-22, Victor:
    /// *"Și Dictating ar trebui să arate dacă se face local sau prin servicii
    /// online. Transcribing... Redacting... rămân însă curate"*).
    static func micMark(engine id: String) -> String { " → " + engineMark(id) }

    private func pushMicMark() {
        let wispr = wisprHearsThis
        let wisprName = wisprMicName
        // No "to" (2026-09-29, Victor: "Prompting to" -> "Prompting").
        overlay.setMicMark(Self.micMark(engine: wispr ? "wispr" : engineId))
        micMarkAsk += 1
        let ask = micMarkAsk
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let device = wispr ? InputDevice.glyph(wisprName: wisprName) : InputDevice.currentGlyph()
            DispatchQueue.main.async {
                guard let self, ask == self.micMarkAsk else { return }
                self.overlay.setRecordDevice(device)
            }
        }
    }
    /// Main only — see `pushMicMark`.
    private var micMarkAsk = 0

    /// **The prompt panel's last line: which microphone heard this sentence and
    /// which engine wrote it** (2026-10-06, Victor: *"be sure to clearly mention
    /// the engine that was used and the microphone that was used"*). Built from
    /// the route the words actually came by, never from the Engine setting — a
    /// local fallback, ⌘⌃X or the auto countdown says so. A Wispr route names
    /// Wispr's own microphone (`pushMicMark`'s rule); every other one the device
    /// the recorder opened (`MicRecorder.lastOpened`).
    private func heardLine(via: String, engineLabel: String) -> String {
        "Mic: \(micLabel(via: via))\nEngine: \(Self.engineName(via: via, engineLabel: engineLabel))"
    }

    /// The microphone half of `heardLine` — `🎤 DJI`, `🎙️ <CoreAudio name>`.
    private func micLabel(via: String) -> String {
        let wispr = via.hasPrefix("wispr") || via == "pasteboard"
        return wispr ? InputDevice.label(wisprName: wisprMicName)
                     : InputDevice.label(opened: MicRecorder.lastOpened?.device)
    }

    /// **The microphone back out of a `heardLine`** — the `Mic:` row, for the
    /// envelope (`Message.mic`, 2026-10-26). Read back from the line rather than
    /// kept beside it because that line is what the held sentence already
    /// carries across a bind, a panel and a restart (`pendingHeard`); a second
    /// field would be a second thing to lose.
    static func mic(inHeard heard: String?) -> String {
        guard let row = heard?.components(separatedBy: "\n").first, row.hasPrefix("Mic: ") else { return "" }
        return String(row.dropFirst("Mic: ".count))
    }

    /// The engine that wrote a sentence, by the route its words came — the
    /// panel's `Engine:` row and the envelope's `[Transcribed … by …]` clause.
    static func engineName(via: String, engineLabel: String) -> String {
        let wispr = via.hasPrefix("wispr") || via == "pasteboard"
        // The ☁️ / 💻 first, as everywhere an engine is named (`StatusItem.cloud`).
        // `💻 Local Whisper LoRA` — the model's name (`Local LoRA`) without
        // saying *Local* twice (2026-10-14); a name of another shape in brackets.
        let model = engineLabel.hasPrefix("Local") ? String(engineLabel.dropFirst(5)) : (engineLabel.isEmpty ? "" : " (\(engineLabel))")
        let local = "\(StatusItem.local) Local Whisper" + model
        let engine: String
        switch via {
        case "elevenlabs-scribe": engine = "\(StatusItem.cloud) ElevenLabs " + (engineLabel.isEmpty ? "Scribe" : engineLabel)
        case "local-whisper": engine = local
        case "local-fallback": engine = local + " — fallback"
        case "local-forced": engine = local + " — ⌘⌃X"
        case "local-auto": engine = local + " — auto fallback"
        case TranscriptGuard.via: engine = local + " — foreign words"
        case TranscriptGuard.scribeVia: engine = "\(StatusItem.cloud) ElevenLabs " + (engineLabel.isEmpty ? "Scribe" : engineLabel) + " — foreign words"
        case _ where wispr: engine = "\(StatusItem.cloud) \(WisprFlowSource.engineLabel)"
        default: engine = engineLabel.isEmpty ? via : engineLabel
        }
        return engine
    }

    private var wisprHearsThis: Bool { wisprSource.isRecording || wisprHearing || source === wisprSource }

    /// Wispr's name for its microphone — the adopted row's once Wispr fills it
    /// in, until then the last row that named one (`WisprHistory.lastNamedMic`).
    private lazy var wisprMicName = WisprHistory.lastNamedMic()

    /// **Victor picked a microphone from the menu** (2026-09-19).
    ///
    /// Unlike `setEngine` this is never refused mid-sentence, and the difference
    /// is real rather than an oversight: switching engines rewires five
    /// callbacks under a dictation in flight, while `InputDevice.select` is read
    /// once, at `MicRecorder.start`. A pick made while he is talking therefore
    /// takes effect on the *next* sentence and cannot disturb this one — which
    /// is also the honest behaviour, because the words already spoken really did
    /// come through the old device.
    ///
    /// The chip is re-marked immediately even so: the glyph is a statement about
    /// what the next dictation will use, and leaving it stale until the next
    /// gesture would make the menu and the chip disagree for as long as he is
    /// not talking.
    private func setMicrophone(_ id: String) {
        InputDevice.chosenId = id
        micId = id
        status.setMic(id)
        overlay.setEngineMark(Self.mark(engine: engineId))
        pushMicMark()
        let resolved = InputDevice.currentLabel()
        Log.info("🎚️ microphone → \(id == "auto" ? "automatic" : id) — recording through \(resolved)")
        if listening {
            overlay.flash("🎚️ \(resolved) — from the next sentence", duration: 2.5)
        } else {
            overlay.flash("🎚️ \(resolved)", duration: 2)
        }
    }

    /// Which of the two `source` currently is, in the menu's vocabulary.
    /// Derived rather than stored: the source is the fact, and a second copy of
    /// it is a second thing that can be wrong.
    ///
    /// **Anything that is not the local model is ElevenLabs**, and after
    /// 2026-09-22 that is a total statement rather than a fallback:
    /// `engine(named:)` can only hand back one of these two, and `wisprSource`
    /// is never assigned to `source` at all.
    /// **The mic id the menu is currently showing.** Not the source of truth —
    /// `MicChoice` on disk is — only the last value this app applied, so the
    /// file watcher can tell a pick that arrived from the other app apart from
    /// the echo of its own write.
    private var micId = MicChoice.automatic
    /// The green *Listening to* tab (2026-09-23) — see `MicAnnouncer`.
    private let micAnnouncer = MicAnnouncer()

    private var engineId: String {
        if source === whisperSource { return "whisper" }
        if source === wisprSource { return "wispr" }
        if source === elevenLiveSource { return "eleven-live" }
        return "eleven"
    }

    /// **Swap the recogniser under a running relay** (2026-09-14).
    ///
    /// It is a re-wire and nothing else — the callbacks come off the old source
    /// and go on to the new one — which is the whole reason `DictationSource` is
    /// a protocol: nothing downstream is told, because nothing downstream ever
    /// knew which one it was serving.
    ///
    /// **Refused mid-sentence.** A source swapped between `didStopListening` and
    /// `didTranscribe` takes the words with it: the old one is left holding a
    /// transcript with nobody wired to receive it, and the settle then runs out
    /// over a sentence that was already spoken. The menu is told what is
    /// actually running afterwards either way, so a refused pick cannot leave a
    /// tick beside an engine that is not listening.
    private func setEngine(_ id: String) {
        let next = engine(named: id)
        // A pick of the borrowed engine itself ends the borrow (Q21): what he
        // picked is what stays.
        if borrowedFrom != nil, next === source {
            borrowedFrom = nil
            borrowReturn?.invalidate(); borrowReturn = nil
            return
        }
        guard next !== source else { return }
        // Answers still owed count too (wave 4): a cancel's late `.cancelled`
        // (the WAV for Recover) would find its callbacks unwired.
        guard !listening, !settling, !speculative, !source.isRecording,
              source.answersPending == 0, !source.phase.isWaitingForWords else {
            // Refused: a borrow in force stays in force — its return is what
            // brings the Engine back (wave 4: it used to be forgotten here).
            overlay.flash("⏳ finish the sentence first — the engine stays \(source.name)",
                          duration: 3)
            status.setEngine(engineId)
            return
        }
        // A pick of his own ends a borrow (Q21): what he picked is what stays.
        if borrowedFrom != nil {
            borrowedFrom = nil
            borrowReturn?.invalidate(); borrowReturn = nil
        }
        source.didMaybeBegin = nil
        source.didBegin = nil
        source.didStopListening = nil
        source.didTranscribe = nil
        source.didEnd = nil
        source.didHearLive = nil
        source.didOpenLive = nil
        source = next
        UserDefaults.standard.set(id, forKey: Self.engineKey)
        wireDictationSource()
        status.setEngine(engineId)
        // The weights come up in `prepare()`, which `wireDictationSource` above
        // has just called — see `LocalWhisperSource.prepare`. It used to be a
        // no-op with this line doing the work; both existed for a while, which
        // meant the switch loaded the model twice (harmless, `bringUpModel` is
        // guarded) and left this comment describing the opposite of the truth.
        Log.info("🎙️ dictation engine switched to \(source.name)")
        keepLocalWarm("engine picked: \(source.name)")
        // **A pick that cannot listen says so at the pick, not at the gesture**
        // (2026-09-18). `prepare()` has just run, so `isReady` is the real
        // answer — and for the cloud engine it means *is there a key*, which is
        // a file he has to create. Finding that out from a refused ⌘⌃D, three
        // minutes later and mid-thought, is the version of this that wastes a
        // sentence. The engine is still switched: the refusal is his to fix, and
        // a pick that silently bounced back would be the menu lying about what
        // is running.
        //
        // **A table since there are two that can be keyless** (2026-09-18): the
        // variable and the file it belongs in are the whole of the fix, and an
        // `if` chain that named only one of them would leave the newer engine
        // failing silently at the gesture — which is the exact failure this
        // paragraph exists to prevent.
        let keyless: (variable: String, file: String)?
        switch source {
        case let s where s === elevenSource || s === elevenLiveSource:
            keyless = ("ELEVENLABS_API_KEY", ElevenLabsSource.configURL.path)
        default:
            keyless = nil
        }
        if !source.isReady, let keyless {
            overlay.flash("⚠️ \(source.name) has no API key — put \(keyless.variable) in "
                            + "\(keyless.file); until then this Mac transcribes", duration: 12)
        } else {
            overlay.flash("🎙️ \(source.name)", duration: 2.5)
        }
    }

    /// **One sentence on another engine, without changing the Engine** (Q21,
    /// 2026-09-28): right ⌘⌥ held with Engine = Wispr is the local model's. The
    /// swap is `setEngine`'s, minus the defaults, the menu tick and the flash;
    /// the engine he picked comes back as soon as nothing is open or in flight
    /// (`returnBorrowedEngine`, polled every 0.5 s). `GET /engine` says what is
    /// live, `borrowedFrom` in `/test/state` says it is a borrow.
    private var borrowedFrom: DictationSource?
    private var borrowReturn: Timer?
    private func borrowEngine(_ next: DictationSource, for why: String) {
        guard borrowedFrom == nil, next !== source,
              !listening, !settling, !speculative, !source.isRecording else { return }
        swapSource(to: next)
        borrowedFrom = wisprSource
        Log.info("🔁 \(next.name) for this sentence — \(why); the Engine stays Wispr Flow")
        borrowReturn?.invalidate()
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.returnBorrowedEngine(nil) }
        RunLoop.main.add(t, forMode: .common)
        borrowReturn = t
    }
    private func returnBorrowedEngine(_ why: String?) {
        guard let back = borrowedFrom else { borrowReturn?.invalidate(); borrowReturn = nil; return }
        guard why != nil || (!listening && !settling && !speculative && !source.isRecording
                             && !fallingBack && !source.phase.isWaitingForWords && source.answersPending == 0
                             && held == nil && !liveInFlight) else { return }
        borrowReturn?.invalidate(); borrowReturn = nil
        borrowedFrom = nil
        swapSource(to: back)
        Log.info("🔁 back on \(back.name) — \(why ?? "the borrowed sentence is over")")
    }
    private func swapSource(to next: DictationSource) {
        source.didMaybeBegin = nil
        source.didBegin = nil
        source.didStopListening = nil
        source.didTranscribe = nil
        source.didEnd = nil
        source.didHearLive = nil
        source.didOpenLive = nil
        source = next
        wireDictationSource()
    }

    /// **The dictation is over but the words have not landed yet.**
    ///
    /// Victor, 2026-09-12: the ring and the chevrons go away when the text is
    /// *inserted*, not when the microphone closes. Between those two is the whole
    /// of the transcription — another app's round trip for Wispr Flow, the
    /// model's for the local one — and it is exactly the stretch in which he is
    /// waiting and has nothing to look at.
    ///
    /// **The source ends it**, and there is no pasteboard poll here any more:
    /// waiting for a transcript is the recogniser's business, and the settle is
    /// over when `didTranscribe` or `didEnd` says so. `settleTimeout` is the
    /// backstop for a source that answers neither.
    private var settling = false {
        didSet { if settling != oldValue { DispatchQueue.main.async { [weak self] in self?.syncReadyRow() } } }
    }
    /// What the ring was saying about the destination when the microphone closed,
    /// so the chevrons do not disarm underneath the settle.
    private var settlingAtCaret = false
    /// **📍 The pin stays until the words are in** (2026-11-11, Victor: *"pinul acela
    /// roșu pentru promptul sau dictarea la caret să nu dispară decât după ce ai
    /// confirmarea că ai inserat textul în acel loc. Am văzut că îl ștergi și abia
    /// după o secundă, două, apare efectiv textul în terminalul Claude"*). The settle
    /// ends when `deliver` starts the caret's delivery, but a caret prompt is typed
    /// into Claude Code's tty after that (19:45:04 pin down → 19:45:09 *typed*), and a
    /// plain sentence waits for `DictationEditor` first. Non-zero while a caret
    /// sentence's words travel after the settle: the serial `pinLanded` must match.
    private var caretLanding = 0
    private var caretLandingSerial = 0
    /// The longest the pin waits for a delivery to say it landed.
    static let caretLandingCeiling: TimeInterval = 12

    /// Called just before the settle of a caret sentence ends: the pin stays.
    private func holdPinUntilLanded() -> Int {
        caretLandingSerial += 1
        let serial = caretLandingSerial
        caretLanding = serial
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.caretLandingCeiling) { [weak self] in
            self?.pinLanded(serial, "no confirmation in \(Int(Self.caretLandingCeiling)) s", landed: false)
        }
        return serial
    }

    /// The words are in at the caret (or will never be): the pin may go. On main.
    private func pinLanded(_ serial: Int, _ why: String, landed: Bool = true) {
        guard caretLanding == serial, serial != 0 else { return }
        caretLanding = 0
        Log.info("📍 the pin goes — \(why)")
        // The caret's bottom edge swells and goes, as a terminal's does on `.delivered`.
        if landed { edgeDust.sent(only: .bottom) }
        syncBorrowedGestures()
    }
    private var settlingFrom: CFAbsoluteTime = 0
    /// How long the words are expected to take, fixed at the close — the
    /// chip's bar and the ring's fade (`CaretHalo.setCoasting`) read this one
    /// number, so they cannot count down two different waits.
    private var settleEstimate: TimeInterval = 0
    /// **What he has just said, kept for the halo's rewind** (2026-09-23) —
    /// taken at the close, played backwards round the pointer while a caret
    /// sentence is transcribed (`CaretHalo.setRewind`). Emptied when the
    /// settle ends.
    private var settleTake: [Int16] = []
    /// **Where that rewind converges** (2026-09-30) — the middle of the window
    /// the sentence lands in, filled in by `aimRewind` a moment after the close,
    /// or the middle of the pointer's screen when there is none (2026-10-01);
    /// nil keeps it on the pointer.
    private var settleAim: NSPoint?
    private var settleGiveUp: DispatchWorkItem?
    /// **The longest the ring waits for words that may never come — 8 s, the
    /// safety net behind Wispr's own answer** (2026-09-12, evening).
    ///
    /// It was 6, which is the *average* of Wispr's round trip (2.6 s) with room
    /// over it, and on 2026-09-12 Victor watched the ring go dark while the
    /// words were still coming: measured that evening, 5.9 s on one sentence and
    /// past six on another, against a fleet maximum of 22.8 s. So it became 20 —
    /// and then he watched the lightning stand for twenty seconds over a
    /// sentence Wispr had inserted 0.7 s after the microphone closed, by a route
    /// the tap could not see. Since that evening the settle normally ends on
    /// **Wispr's own row** (`WisprHistory`: `formatted`, `dismissed`, `empty`),
    /// and this number is only what happens when that row never answers. 8 s is
    /// Wispr's p99 over 589 dictations (2.2 / 3.5 / 7.1 s at p50 / p90 / p99).
    ///
    /// Shorter than `WisprFlowSource.captureTimeout` on purpose: the capture
    /// costs a flag and can afford to wait 30 s, the ring is on screen and a
    /// beacon standing for half a minute over nothing would stop meaning
    /// anything.
    private static let settleTimeout: TimeInterval = 8
    // `settleCeiling` (30 s) and `fallbackCeiling` (180 s) went on 2026-09-26:
    // the settle waits for as long as the recogniser or the fallback says it is
    // working, and each of those is bounded by its own timeouts now — see
    // `armSettleGiveUp`.
    /// A local transcription is standing in for the engine that failed.
    private var fallingBack = false {
        didSet { if fallingBack != oldValue { DispatchQueue.main.async { [weak self] in self?.syncReadyRow() } } }
    }
    /// **Which fallback is current, and its recording** (2026-09-26, R2 — TL11).
    /// A cancel bumps the token and keeps the WAV for *Recover*; the local
    /// model's answer, when it comes, carries the old token and is dropped.
    private var fallbackToken = 0
    private var fallbackAudio: (wav: URL, duration: TimeInterval)?
    /// **The transcript on its way belongs to a sentence he cancelled**
    /// (2026-09-26, R2 — TL10, TG8, TG9). Set by `cancelDictationInFlight` in the
    /// settle, i.e. after the microphone closed; `deliver` drops what arrives
    /// under it. The sources disown their own reply first (`ElevenLabsSource.Upload`,
    /// `LocalWhisperSource.Decode`, Wispr's `discardOnArrival`); this is the net
    /// under all three. Cleared by the next sentence's first edge.
    private var transcriptDisowned = false
    /// The last `.failed` end, for `GET /test/state.lastFailure` (gap G7).
    private var lastFailure: (why: String, engine: String, at: Date)?

    // **The sentence queue** (Q12, 2026-09-26 batch 6) — see `Sentence`.
    /// The sentence whose envelope is in the fields: recording, or the newest in flight.
    fileprivate var liveSentence: Sentence?
    /// The older sentence still in flight, its envelope parked in it.
    fileprivate var parkedSentence: Sentence?
    fileprivate var sentenceSerial = 0
    fileprivate var parkedAt: Date?
    /// A parked sentence's answer is running with its envelope swapped in: the
    /// microphone, the chip's live rows and the halo are the live sentence's and
    /// are left alone (`runParked`).
    fileprivate var answeringInBackground = false
    /// Prompt panels `send` has decided to show and not yet shown (its main-queue hop).
    fileprivate var panelsComing = 0
    static let maxSentencesInFlight = 2
    /// A start this soon after the stop is the stop's click again, not a new sentence.
    static let queueStartAfterStop: CFAbsoluteTime = 0.8
    static let parkedGiveUp: TimeInterval = 15
    /// **On by default; `WT_SENTENCE_QUEUE=0`** (environment, then `elevenlabs.env`)
    /// puts back the old rule — no start while the words are in flight. Read once.
    static let sentenceQueueOn: Bool = {
        let v = ProcessInfo.processInfo.environment["WT_SENTENCE_QUEUE"] ?? ElevenLabsSource.fileValue("WT_SENTENCE_QUEUE")
        return v != "0"
    }()

    /// **The gesture that opens a microphone has been seen and the microphone
    /// has not.** Only a source whose recorder lives in another process has a
    /// gap here worth drawing — see `DictationSource.didMaybeBegin`.
    private var speculative = false {
        didSet { if speculative, !oldValue { speculativeSince = CFAbsoluteTimeGetCurrent() } }
    }

    /// What was in front when the dictation started, for the message's `app`
    /// field. Read at the press, not at the end: by the time the words come back
    /// he has usually switched away.
    private var localRecordingApp: String?

    /// The terminal dictations are typed into, when Victor has pointed the relay
    /// at one. Unbound, everything below behaves exactly as it did before this
    /// existed — the outbox is still written, and the skill's watcher still
    /// reads it.
    private let terminal = TerminalBinding()

    /// The first highlight that belongs to *this* dictation — the subject he
    /// selects and talks about. **Never whatever was already selected at the
    /// gesture** (reverted 2026-09-16, the same day it briefly worked the other
    /// way): Victor found it kept attaching a leftover highlight that had
    /// nothing to do with what he was saying. Filled only by `fileSelection`'s
    /// `fillsTheBlank` rule, from a selection the watcher sees *change* during
    /// the sentence or one he deliberately takes with the shutter.
    private var pendingSelection: String?

    /// **Where in the dictation the frozen selection was read, and in which
    /// window** (2026-09-13).
    ///
    /// The extras have carried an offset since they existed; the subject never
    /// did, because for most of a year it was read at the gesture and `0:00` was
    /// the only answer it could have. It is not the only answer any more — a
    /// dictation that opens with nothing highlighted takes the first
    /// mid-sentence highlight into this slot, and *that* one happened somewhere
    /// in particular, relative to words he was already saying. Victor's ask is
    /// one sentence for all of it: the agent should know **when** in the
    /// dictation each selection happened, relative to what he was saying.
    ///
    /// The window is the same reading `WindowContext` gives every frame, sampled
    /// when the highlight is filed rather than when the message is built: a
    /// title read at delivery names whatever he ended up in front of.
    private var pendingSelectionAt: TimeInterval?
    private var pendingSelectionIn: String?
    /// The spoken marker that names the frozen selection, when one was said —
    /// only the mid-sentence case (`fillsTheBlank`) ever has one, because a
    /// highlight read at 0:00 has no place *inside* the sentence to be marked
    /// at. → `SelectionRecord.marker`
    private var pendingSelectionMarker: Int?

    /// Text he highlighted **later in the same dictation**, each stamped with
    /// where in the sentence he was when he took the shot that carried it.
    ///
    /// `pendingSelection` above is still frozen at the first non-empty read and
    /// still means what it always meant: the subject he started talking about.
    /// This is the other thing that happens in a long dictation — he keeps
    /// talking, highlights a second line, presses the shutter, highlights a
    /// third. Overwriting the frozen one with each of those would lose the
    /// subject; ignoring them loses everything he pointed at after the first
    /// sentence. So they accumulate beside it, in order, with their offsets.
    ///
    /// Only the shutter fills this (`plusOneShot`), which is what keeps it
    /// honest: a selection lands here because he deliberately took a picture
    /// while it was highlighted, not because the caret happened to be somewhere
    /// when a timer fired.
    private var pendingExtraSelections: [SelectionRecord] = []

    /// One highlight, as it travels: when in the sentence, what it said, where
    /// it was read, and which spoken marker names it. `source` is nil when
    /// nothing could be asked — a frozen app, an AX read that came back
    /// empty-handed — and prints nothing rather than guessing a window.
    ///
    /// `marker` is nil for every highlight this app could not say out loud: the
    /// one read before he started talking, a source that cannot hear an injected
    /// sound, the eleventh highlight of a sentence. Those keep the behaviour
    /// they have always had — a line of their own under the words. → `ShotMarker`
    typealias SelectionRecord = (at: TimeInterval, text: String, source: String?, marker: Int?)

    /// The screen Victor was looking at when he started talking, captured
    /// automatically. Offered as context ("look if you need to"), unlike the
    /// deliberate ⌃⌥P shots which are things he wants seen.
    private var pendingScreen: String?

    /// Deliberate ⌃⌥P shots taken while a dictation is in flight.
    private var pendingShots: [String] = []

    /// What was in front when each picture was taken — `Chrome — Gmail – Inbox`,
    /// `IntelliJ IDEA — OwnerController.java` — keyed by the path of the frame it
    /// belongs to.
    ///
    /// **A dictionary and not a fourth parallel array.** `pendingShots` and
    /// `pendingShotOffsets` already run alongside each other under one lock, and
    /// the automatic context screen lives in a field of its own rather than in
    /// either of them; a third list would have to be kept in step with two
    /// different things at once. Keyed by path, the source travels with the
    /// picture no matter which of those two routes the picture took.
    private var shotSources: [String: String] = [:]

    /// **Which spoken marker names each picture** — see `ShotMarker`.
    ///
    /// Keyed by path, like `shotSources` and for a sharper version of its reason:
    /// the number is reserved at the **shutter**, before `screencapture` has run,
    /// and the append happens a subprocess later. Two presses a third of a second
    /// apart can finish in the other order, and a number read off the list's
    /// position would then name the wrong frame — which is the one failure that
    /// makes the whole feature untrustworthy. Carried on the `Message` beside
    /// `sources` and printed by `shotsClause`.
    private var shotMarkerNumbers: [String: Int] = [:]

    /// **The three facts a picture used to spell in its own name** (2026-09-19),
    /// keyed by path like `shotSources`: where the pointer was, which rectangle
    /// he dragged, and how big the frame is — all in the pixels of that frame.
    /// They are tokens inside the sentence now (`[📸1🖱️@1000:800]`,
    /// `[📸3✂️900,345→2594,574]`) and a line in the footer (`at 3456x2234px`), so
    /// they have to survive from the gesture to the envelope, which the file
    /// name used to do for them. Reset wherever `shotSources` is.
    private var shotMice: [String: CGPoint] = [:]
    private var shotAreas: [String: CGRect] = [:]
    private var shotSizes: [String: CGSize] = [:]

    /// **How many pictures this dictation has taken**, 0 being the automatic
    /// context frame — it is the digit in `📸3` *and* in `screenshot-3.jpg`, so
    /// it is reserved at the gesture (two presses a third of a second apart can
    /// finish in the other order) and it is unconditional: the name needs it
    /// whether or not a marker can be placed.
    private var picturesTaken = 0

    /// **Which part of the desktop each picture of a prompt shows** (2026-12-18),
    /// keyed by the prompt's `dictationStartedAt` and then by the picture's
    /// number — set at the press, before the file exists, so a click right after
    /// the shutter already finds its frame. Read by `filePointClick`. Keyed by
    /// the opening rather than reset with the rest, so no reset site can forget
    /// it; the newest few prompts are kept. Under `stateLock`.
    private var frameCoverage: [Date: [Int: ScreenCapture.Coverage]] = [:]
    /// The last point click filed: a second one on the same spot within
    /// `pointClickFold` is the same gesture (a double click the tap saw as two).
    private var lastPointClick: (opened: Date, at: CGPoint, when: Date)?
    private static let pointClickFold: TimeInterval = 0.5

    /// How many markers of each kind this dictation has spoken; the next one is
    /// this plus one. Reset wherever `shotSources` is, because it has exactly
    /// that lifecycle — every dictation ends through `send`, `flushOrphaned`,
    /// `caretLine` or `clearCancelledDictationState`, and each of those clears
    /// all of them.
    ///
    /// **Two counters and not one**, because the two vocabularies are separate:
    /// `screenshot two` and `selected text two` cannot be confused for each
    /// other, and a shared counter would make the second picture of a sentence
    /// `screenshot four` for no reason a listener could reconstruct.
    private var markersSpoken: [ShotMarker.Kind: Int] = [:]

    /// **Every press of this dictation, stamped where it fell in the recording**
    /// (2026-09-19) — the input to `ShotMarker.place`.
    ///
    /// The spoken marker put the position *in the audio* and hoped the
    /// recogniser would write it back; this keeps the position here, where
    /// nothing can mishear it, and matches it against the word timings the
    /// recogniser returns anyway. Same lifecycle as `markersSpoken`, which it is
    /// reset beside everywhere: it describes one sentence.
    private var markerCues: [ShotMarker.Cue] = []

    /// **Which selection markers made it into the words.** Filled by
    /// `resolvingMarkers` at delivery and read when the envelope is built: a
    /// highlight whose marker landed is already *in* the sentence, quoted where
    /// he said it, and listing it again under `text selected during dictation:`
    /// would hand the agent the same paragraph twice. The ones that are not here
    /// are the fallback Victor asked for — *"în cazul în care markerul nu este
    /// detectat în textul transcris, pui transcripția ca acum, la final"*.
    /// **Which pictures' tokens the words carry** (2026-09-19). Their footer
    /// rows drop the `at m:ss`, because the sentence already says when: the
    /// token is standing at the word he pressed on. Filled by
    /// `resolvingMarkers`, drained where its two neighbours are.
    private var shotMarkersInlined: Set<Int> = []

    private var selectionMarkersInlined: Set<Int> = []

    /// The frozen highlight went in front of the words, so it is not also listed
    /// under them — `resolvingMarkers`. Not a `Set`: there is only one of it.
    private var frozenSelectionInlined = false

    /// **How this source places a marker, or nil when it cannot place one.**
    ///
    /// Published by `wireDictationSource` and read by `reserveMarker`, both under
    /// `stateLock`, because the shutter is **not on the main thread**
    /// (`HotkeyTap.onScreenshot` → `DispatchQueue.global()`) and `setEngine`
    /// reassigns `source` from the main one. A captured closure rather than the
    /// property, and nil is the whole of *do not mark*.
    ///
    /// What it does differs per source and nothing here knows which: Wispr plays
    /// into the device it listens to, the local model splices into the file it
    /// transcribes. → `DictationSource.mark`
    private var markMarker: ((ShotMarker.Kind, Int) -> Void)?

    /// **Where in the recording a moment fell, or nil when this source has no
    /// recording of its own** (2026-09-19).
    ///
    /// Published beside `markMarker` and for exactly its reason: the shutter
    /// runs on `DispatchQueue.global()` and may not read `source`, which the
    /// main thread reassigns. The two are the two mechanisms — one puts a sound
    /// in the audio, the other reads a clock off it — and a source answers for
    /// at most one of them. → `DictationSource.audioOffset(of:)`
    private var markerClock: ((Date) -> TimeInterval?)?
    /// When each deliberate shot was taken, in seconds since this dictation
    /// opened — parallel to `pendingShots`, written under the same lock.
    ///
    /// Wall-clock times would say nothing: what makes a shot findable in a
    /// three-minute dictation is *where in the sentence* it was taken, and the
    /// only clock that measures that starts when he starts talking.
    private var pendingShotOffsets: [TimeInterval] = []

    /// When the current dictation opened, i.e. the zero of those offsets.
    /// Its edges — set, cleared — are the restart gate's *dictation start/stop*.
    private var dictationStartedAt: Date? {
        didSet { if (oldValue == nil) != (dictationStartedAt == nil) { lastDictationEdgeAt = Date() } }
    }
    /// **The last time a dictation of the relay's opened or closed** (2026-09-28)
    /// — `GET /test/state.lastDictationEdgeAt`, one of the three clocks of
    /// `RestartGate.inactivity`.
    private var lastDictationEdgeAt: Date?
    private var dictationInFlight = false
    /// 🔼 ↓ was made during this sentence: it goes out with `kamikaze` on a
    /// line of its own, the agent's cue to close its terminal when it is done.
    /// Main-thread state, like `listening` and `settling` it is gated on.
    /// 🧠 This sentence switches its session's model (🔽 → while it records, 2026-11-21).
    private var modelPick: ModelPick? {
        didSet { if modelPick != oldValue { showModelRow() } }
    }
    /// 🧠 **The model Walkie last switched this sentence's session to** (2026-12-09), so the chip's
    /// row keeps saying which model he is on after a switch; nil — Opus / high, never switched.
    private var sessionModel: ModelPick? {
        didSet { if sessionModel != oldValue { showModelRow() } }
    }
    private var modelRowSettle: DispatchWorkItem?
    /// The chip's 🧠 row (`ModelSwitch.row`): with `from`, `Opus/high → Fable/med` for 1.2 s, then
    /// the pick alone (2026-12-09, Victor: *"afișezi pentru scurt timp Opus High și apoi îl treci pe
    /// Fable Medium"*).
    private func showModelRow(from: ModelPick? = nil) {
        modelRowSettle?.cancel(); modelRowSettle = nil
        overlay.setModelSwitch(ModelSwitch.row(pick: modelPick, session: sessionModel, from: from))
        guard from != nil, modelPick != nil else { return }
        let settle = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.overlay.setModelSwitch(ModelSwitch.row(pick: self.modelPick, session: self.sessionModel))
        }
        modelRowSettle = settle
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: settle)
    }
    private var kamikaze = false {
        didSet { if kamikaze != oldValue { overlay.setKamikaze(kamikaze) } }
    }
    /// **🛑 This sentence is an interrupt**: at delivery the bound Claude Code gets ⌃X ⌃S on its
    /// queue (`TerminalBinding.sendsNow`). Set as a bound sentence opens, from the menu's
    /// `Interrupt the running turn` tick (`InterruptGate.byDefault`) — no chip row, no flick since
    /// 2026-12-09 evening. Not in the envelope: the agent is told nothing.
    private var interrupt = false
    /// 🛑 Never set since the 🔽 ← flick went (2026-12-09 evening); kept in the `Envelope` so the
    /// *works only in Terminal* flash stays for a mark asked by hand, should one come back.
    private var interruptTouched = false
    /// The open sentence goes to the bound terminal — the only one 🔽 ← can mark.
    private var boundSentenceOpen: Bool {
        InterruptGate.bound(listening: listening, isBound: isBound, quick: quickAsk, spawn: spawnPending,
                            caret: pasteMode || caretPrompt, plainAtCaret: cleanSentence && !cleanRedirected)
    }
    private var orphanFlush: DispatchWorkItem?

    /// The context shot is promised but `screencapture` has not come back yet.
    ///
    /// It counts as a picture from the instant the dictation opens, because that
    /// is when he took it — by starting to talk. Waiting for the file meant the
    /// row appeared saying `📸 ×0` and only became `×1` the best part of a second
    /// later, once a clipboard probe and a subprocess had both finished: a count
    /// that reads zero while a picture is being taken is simply wrong, and it is
    /// wrong in the one moment he looks at the row. It drops back to zero if the
    /// capture actually fails, which is the only case where zero is the truth.
    private var contextShotPending = false
    /// The bare-wheel dictation whose context shot is taken at the wheel's
    /// release rather than at the press (`startLocalRecording(deferContext:)`,
    /// consumed by `onWheelRelease`). **Only ever set with *Use Logi Gestures*
    /// off** — a Logi gesture ends with the mouse already moved, so there is no
    /// release worth waiting for and the shot is taken at the press.
    private var contextAtWheelRelease = false
    /// **No 📸0 for a sentence opened by the bind chord** (2026-12-18, Victor:
    /// *"când leg un terminal cu left button hold și apoi apăs forward, să nu
    /// facă și poza … că fac poza la terminal"*): ◀️ held + 🔼 binds the terminal
    /// in front and talks to it, so the context frame would only be a picture
    /// of the terminal the prompt is going into. Set by `startDictation(noContext:)`,
    /// read by `captureContext`; the shutter, crops and films still attach.
    private var noContextShot = false

    // MARK: - The cancelled sentence, kept for five minutes

    /// **A cancel throws the audio away, and for five minutes it does not.**
    ///
    /// Victor's ask, 2026-09-10: *"reține înregistrarea audio respectivă pe disk
    /// după cancel 5 minute, în caz că vreau totuși s-o recuperez + menu entry
    /// de rigoare."*
    ///
    /// Cancelling is the one verdict in this app that cannot be taken back —
    /// which is why it costs a two-second hold, and why that hold is described
    /// as the confirmation dialog the gesture does not have. The hold protects
    /// against the *slip*; it does nothing about the change of mind, and a
    /// sentence spoken once is gone in a way a screenshot never is. Five minutes
    /// is long enough to notice and short enough that this is a safety net
    /// rather than a second outbox: the file lives in Caches and is deleted by
    /// the clock whether or not he looks.
    ///
    /// What comes back is **the words and nothing else**. The shots, the picked
    /// elements and the highlights the cancelled dictation had gathered are
    /// cleared at the cancel and stay cleared: those are cheap to take again and
    /// the screen has moved on, which is the same reasoning `releaseHeld` uses
    /// when it drops the frames.
    private var cancelledAudio: (url: URL, at: Date, duration: TimeInterval)?
    private var cancelledSweep: DispatchWorkItem?
    private static let cancelledGrace: TimeInterval = 300

    private let stateLock = NSLock()

    /// **A marker is waiting for the local model's word timings** (2026-10-04):
    /// the helper is asked for them only then — they cost +45 % decode time.
    /// Main thread, never under `stateLock`.
    private var wantsLocalWordTimings: Bool {
        stateLock.lock(); defer { stateLock.unlock() }
        return !markerCues.isEmpty
    }
    /// `POST /test/local-fallback {"words": true}` — timings without a cue.
    private var forceLocalWords = false
    /// The engine's sentence between its `didTranscribe` and its `didEnd`, while
    /// `TranscriptGuard` sends it to the local model (`deliverGuarded`).
    private var guardHeld: DictationResult?
    /// `POST /test/transcript-guard {"replay"}` — a fabricated sentence on a corpus
    /// WAV leaves no second row in the corpus.
    private var testSkipsCorpus = false

    /// A dictation that never arrives (nothing was said, or the model returned
    /// nothing) must not strand the shots. After this long with no transcript
    /// they are released as a message of their own.
    private let orphanTimeout: TimeInterval = 120

    /// **Send the transcript without asking.** Held here and nowhere else, and
    /// **restored from the last launch** — see the menu row it comes from
    /// (`StatusItem.autosendOn`), which owns the stored value; this is seeded
    /// from it once the menu exists and then only ever moves through
    /// `onToggleAutosend`, so there is one writer and no second copy to drift.
    ///
    /// The panel still opens; it opens for `autosendHold` with no buttons on it.
    /// The receipt is the half of it that survives, because a dictation that
    /// vanished into a terminal with nothing shown would be the one state where he
    /// cannot tell a delivery from a drop.
    private var autosend = false
    private var endAnnounced = false

    /// **There is a destination, so a dictation is the relay's business.**
    ///
    /// Unbound the app does nothing at all: no dictation can be started, mouse 4
    /// and mouse 5 stay with the software they belong to, no picture
    /// is taken, and no line is written. It bails out of `captureContext`,
    /// `plusOneShot`, `send` and `syncBorrowedGestures` — plus `syncLocalCapture`,
    /// which is where the microphone's claim on the wheel lives. **It is the only
    /// such gate now**: pause used to bail out of the same four and is gone.
    ///
    /// Why this became necessary: the relay was started per session and lived
    /// only as long as Victor was dictating at an agent, so "running" and "aimed
    /// at something" were the same fact. Since 2026-08-26 it is a login item and
    /// sits there all day — and every one of those behaviours was being applied
    /// to every sentence he spoke into a browser, a chat or a commit message,
    /// with nowhere for the words to go. That is what pause existed to stop, and
    /// he was having to press it against an app that had no destination anyway —
    /// which is why, once this gate was in, pause had nothing left to do.
    ///
    /// Read off `TerminalBinding`, which locks, so this is safe from any thread.
    private var isBound: Bool { terminal.target != nil }

    /// **The dictation being spoken right now is going to open its own
    /// terminal** — ⇧ + the wheel. Set at the press that starts it and carried
    /// on the `Message`, so a prompt held on screen for five seconds cannot be
    /// overtaken by whatever the flag has become by the time it commits.
    ///
    /// It is the second half of *Unbound is inert*: every gate there asks "is
    /// there anywhere for these words to go", and until now a binding was the
    /// only way to answer yes. A spawn is the other way — the destination does
    /// not exist yet, but it is going to, which is the same answer for every
    /// purpose those gates have.
    private var spawnPending = false

    /// **Which folder that new session opens in, if he said.** Nil is the whole
    /// of the old behaviour — `spawnDirectory`, i.e. `~/workspace`.
    ///
    /// Set by a click on `SpawnFolderMenu`, which is up for the first three
    /// seconds of a spawn dictation, and read exactly once: `send` moves it onto
    /// the `Message` beside `spawn` itself and clears it, for that flag's reason
    /// — the panel holds a prompt for seconds, and the next dictation may have
    /// started by the time this one is delivered.
    private var spawnFolder: String?

    /// **Replace Wispr — the relay as a way to type, not a way to talk to an
    /// agent.** Ticked in the menu, the forward side button opens the microphone
    /// and closes it, and what was said is pasted at the caret: no outbox line,
    /// no terminal, no screenshots, no prompt panel. The back
    /// button is handed back to LinearMouse, which types Return with it.
    ///
    /// It is named after the app it replaces. Victor dictates into chats, commit
    /// messages and forms all day through Wispr Flow, and this app already has
    /// the two expensive halves of that — a warm local Whisper and a mouse button
    /// — pointed at agents only.
    ///
    /// **Restored from the last launch** (Victor, 2026-09-07), the same call
    /// `autosend` makes: the mode is not a setting he drifts into, it is how he
    /// dictates for a whole stretch of work, and re-ticking it every launch is a
    /// tax charged on the one gesture that exists to save typing.
    ///
    /// **The preference lives here since 2026-09-14**, because the row that used
    /// to hold it is gone: `Replace WisprFlow` was replaced in the menu by the
    /// **Engine** picker, on the grounds that a checkbox named after another app
    /// reads as *that app: yes or no*. The mode itself is untouched — the
    /// forward button still opens a caret dictation — but the only way to turn
    /// it over now is `POST /test/replace-wispr`, and the chip saying `⌨️ at the
    /// caret` on every sentence is the only place it can be read.
    private var replaceWispr = UserDefaults.standard.bool(forKey: AppDelegate.replaceWisprKey)
    /// The preference behind it — see the note above.
    private static let replaceWisprKey = "replaceWispr"

    /// The one place the mode is written, so the flag the tap reads, the
    /// preference and the flash on screen cannot say three different things.
    private func setReplaceWispr(_ on: Bool) {
        replaceWispr = on
        hotkeys.replaceWispr = on
        UserDefaults.standard.set(on, forKey: Self.replaceWisprKey)
        Log.info("Replace Wispr \(on ? "on — the forward button dictates at the caret" : "off")")
        overlay.flash(on ? "Replace Wispr on — forward button dictates at the caret"
                         : "Replace Wispr off", duration: 2.5)
    }

    /// This dictation is going to the caret — decided at the press that opened
    /// the microphone, like `spawnPending`, and for the same reason: the mode may
    /// be switched off while a sentence is still being spoken, and the
    /// destination must not change halfway through.
    private var pasteMode = false

    /// **The two things a sentence can be at the caret** (2026-09-23). Victor:
    /// *"The forward click should be transcribing, basically prompting, at the
    /// caret … the screenshot of the screen, the fact that is dictated … Clicking
    /// the back button on the mouse starts a plain voice transcription with no
    /// sorts of prompting tweaks around it. It should be just clean voice that I
    /// had."*
    ///
    /// `caretPrompt` — opened by the forward click (`startDictation(paste:)`):
    /// the context frame at the press, `[Dictated in RO or EN]`, selections,
    /// and pictures, i.e. the terminal's envelope pasted at the caret; and
    /// **submitted** when the caret is a Claude Code prompt
    /// (`TerminalBinding.frontClaudePromptTTY`).
    ///
    /// `cleanSentence` — opened by 🔽 → (the back click until 2026-09-28; the
    /// arm, `backStopsWispr`, is up when Wispr's begin callbacks run): the words
    /// and nothing else, at the caret **even when a terminal is bound** (Return
    /// is the back click's to give), no context frame, no probe, no shutter, no
    /// kamikaze, no marker splicing. `submitAfterClean` is the back click having
    /// ended it (🔽 → until 2026-09-28): Return once the words land.
    ///
    /// Anything else reaching the caret — the held right ⌘⌥, a hand-started Wispr
    /// sentence with nothing bound, `/test` — keeps `caretLine`'s old envelope.
    /// All three are consumed by `deliver` or cleared by `dictationEnded`.
    private var caretPrompt = false
    private var cleanSentence = false
    private var submitAfterClean = false
    /// **⚡ A quick question** (2026-10-09): a clean sentence whose words go to
    /// `QuickAsk` — a fast model, answering in the reply pop-up — instead of the
    /// caret. 🔼 ← at rest opens one (`onLocalCancel`). Consumed by `deliver`.
    /// **A prompt since 2026-10-15, not a clean sentence** (Victor: *"all the
    /// features available for prompting should be available as well for
    /// questioning … the outcome is honestly just an answer"*): the context
    /// frame, the shutter, the crops and the highlights ride it, and
    /// `deliver` hands the envelope and its pictures to `QuickAsk`.
    private var quickAsk = false
    /// **This sentence was opened by "Hey Claude"** (2026-11-12, `WakeWord`):
    /// started as a spawn, turned into a ⚡ question at delivery when the words
    /// open with *I have a question*, and closed by the helper's silence.
    private var wakeTake = false
    /// The wake whose sentence is still open — its outcome is not written yet
    /// (`closeWake` → `WakeWord.note`).
    private var wakeLive: (id: String?, word: String, score: Double, at: CFAbsoluteTime)?
    /// **The sentence a detector's hit opened, still awaiting the decode**
    /// (2026-11-27, `wakeEvent(.candidate)`): its wake id. Opened without the
    /// squelch; `.wake` plays it, `.rejected` cancels the sentence quietly.
    private var wakeUnconfirmed: String?
    /// The next sentence's start plays no squelch (a wake candidate's).
    private var muteNextChime = false
    /// **The open sentence's microphone opened with the squelch** (2026-12-04), so its
    /// close plays it too (`dictationStoppedListening`). False for a wake candidate
    /// until the decode confirms it: a rejected one stays silent at both ends.
    private var chimedOpen = false
    /// **The sentence is closing on a cancel** (2026-12-04): its close plays the
    /// paper tear, not the sparkle. Set by `cancelDictationInFlight` before the
    /// recogniser is told, read (and cleared) by `dictationStoppedListening`.
    private var closingOnCancel = false
    /// The helper's gapless head is being decoded (`wakeEvent(.silence)`); the
    /// sentence's delivery parks on it (`parkedWake`) for at most `wakeHeadWait`.
    private var wakeHeadPending = false
    private var wakeHeadText: String?
    private var parkedWake: DictationResult?
    private var wakeHeadToken = 0
    private static let wakeHeadWait: TimeInterval = 2.5
    /// **A follow-up to the ⚡ answer on screen** (2026-10-15): 🔼 → over its
    /// pop-up opens it (`askFollowUp`), and `askQuick` sends `quickThread` with it.
    private var quickFollowUp = false
    /// **The ⚡ turns a question turned agent's prompt takes along** (2026-11-24,
    /// Victor: *"transmite … ce am discutat deja ca întrebări"*): set by
    /// `dropQuestion` from `quickThread` when the question was a follow-up,
    /// moved onto `Message.earlier` by `send`, written by `QuickAsk.carried`.
    private var carriedQuestions: [QuickAsk.Turn] = []
    /// **🔽 → over a ⚡ question: Google it instead** (2026-10-25, Victor: *"dacă
    /// în timpul întrebării fac … butonul back și swipe la dreapta, se deschidă în
    /// loc de dialogul mic inline … Google Search cu … un query extras din ce am
    /// spus"*). Set by `HotkeyTap.onQuickGoogle`, which also ends the sentence;
    /// `deliver` sends the envelope to `googleQuestion` instead of `askQuick`.
    private var quickGoogle = false
    /// **🔼 ↓ over a ⚡ question: Google it AND answer it** (2026-11-11, Victor:
    /// *"dacă în timpul unei întrebări … fac gestul forward-swipe down … să deschidă
    /// Google în browser cu un search query succint … și în același timp, imediat
    /// după ce deschizi Google search, continui cu răspunsul tău din training data,
    /// apoi research pe net, adversarial"*). Set by `onGestureKamikaze`, which ends
    /// the sentence as 🔼 does; `deliver` asks `askQuick(google: true)`: the reply
    /// pop-up with its 🌐 + 🧐 checks as ever, and the browser on the query
    /// (`QuickAsk.ask(search:)`, its own process, started at the flick).
    private var quickGoogleToo = false
    /// **🎙️ The room's last 30/60 s, picked in the ⚡ question's modal** (2026-11-25,
    /// `RoomPick`): the question's research topic. Set by the click, which also
    /// ends the sentence; `deliver` frames it with his words, `dictationEndedForGood`
    /// asks it alone when he said nothing.
    private var quickRoom: RoomTranscript?

    /// **A bound prompt with nothing bound does not start** (2026-11-22). Victor:
    /// *"Dacă n-am niciun terminal legat … nu pot să pornesc o dictare bound. Ideea
    /// asta de «bind to send/paste» e stupidă. Să nici nu pornească în modul de
    /// bound dacă n-am terminal legat."* It supersedes 2026-09-11's `holdsForBind`
    /// (*"urmând a mă lega ulterior"*) and 2026-09-26's Q1 (*held 5 min for the
    /// next bind*): no microphone, no ring, no edge — one flash that says why
    /// and which key answers it. The question is asked **once, at the start**
    /// (`startDictation`); a sentence already open keeps its shutter, its film
    /// and its microphone whatever happens to the binding under it, and its
    /// ending is `keepUndelivered`. The caret prompt, the new session, the plain
    /// dictation, the ⚡ question and the wake word never ask.
    /// The decisions and the sentences are `BoundPromptGate`'s.
    /// The refusal, said on the chip and in the log.
    private func refuseUnbound(_ what: String) {
        Log.info("🚫 \(what) — nothing is bound (no microphone, no ring; Hold Left + Forward click binds the terminal in front)")
        overlay.flash(BoundPromptGate.nothingBound, duration: 3)
    }

    /// **When the last bind Victor actually pressed for landed**, and the grace
    /// it buys the sentence that follows it.
    ///
    /// Pointing the relay at a terminal is a statement about where the next
    /// words go, so words said a breath later belong to it — even when the
    /// gesture that opened the microphone was the forward button's, which in
    /// Replace Wispr means *the caret*. Measured over his own afternoon
    /// (`relay.log`, 2026-09-09): every dictation opened 2–3s after a bind came
    /// out at the caret and had to be pasted by hand — 11:51:32 bound ttys014
    /// and 11:51:34 dictated at the caret, 11:55:45 bound ttys009 and 11:55:48
    /// the same — while the one opened nine seconds later was the bound gesture
    /// and went where he meant. His ask: *"rezolvă race-ul ăsta ca să pot
    /// imediat ce am legat terminalul să pot și începe dictarea"*.
    ///
    /// It is the rule *A bind mid-sentence changes the recipient* already runs
    /// on, reaching a few seconds **earlier**: there the chord lands while the
    /// words are being spoken and takes the destination back; here it landed
    /// just before the first of them, which the sentence could not otherwise
    /// know about.
    ///
    /// **Consumed by the first dictation that reads it** (`takeBindGrace`), so a
    /// caret dictation started deliberately a minute later is untouched, and so
    /// is the second one inside the same window. One sentence inherits a bind —
    /// it is not a mode, and Replace Wispr's tick is never touched.
    private var boundAt: Date?

    /// How long a bind speaks for the sentence after it. Long enough for the
    /// hand to travel from the chord to the gesture that opens the microphone
    /// (2–3s, measured), short enough that it cannot be lived in.
    private static let bindGrace: TimeInterval = 5

    /// **A bind is still resolving.** `bindFrontmostTerminal` spends one to two
    /// seconds of `osascript` working out what it is looking at (measured:
    /// 11:50:15 pressed, 11:50:17 bound), and for the whole of that `isBound` is
    /// false — so a dictate gesture made in that window fell through
    /// `hasDestination` (gone 2026-11-22) and did nothing at all, with nothing said about it. That
    /// is the other half of the same complaint, and the literal race in it.
    private var bindInFlight = false

    /// A dictate gesture that arrived while a bind was still resolving. Banked
    /// the way a gesture on a cold model used to be (`recordWhenSourceReady`,
    /// retired 2026-09-26), and for that flag's reason: the intention is unambiguous,
    /// and asking him to make it again means noticing nothing happened first.
    private var recordWhenBound = false

    /// Does the bind he just made speak for the sentence about to start?
    ///
    /// Reading it **consumes** it, which is what keeps this a grace and not a
    /// mode. A bind still in flight answers yes without spending anything: the
    /// caller then opens an ordinary dictation, which banks itself on
    /// `recordWhenBound` and starts when the terminal is known.
    private func takeBindGrace() -> Bool {
        if bindInFlight { return true }
        guard isBound, let at = boundAt, Date().timeIntervalSince(at) < Self.bindGrace else { return false }
        boundAt = nil
        return true
    }

    /// A dictation is running. Main thread only, and kept here rather than read
    /// back off the overlay because it is half of what decides whether mouse 4 and
    /// ⌘-click belong to the relay or to the software they were borrowed from
    /// (`syncBorrowedGestures`).
    ///
    /// **It is not `source.isRecording`** (2026-09-12). That one answers *is a
    /// microphone open*, which for a source living in another process becomes
    /// true a beat after the gesture and stays true through a close this app has
    /// not processed yet. This is *the relay has a sentence in flight*, which is
    /// what every gate below means — and it is what `localRecording` was called
    /// while the relay's own microphone was the only one that could be open.
    private var listening = false {
        didSet {
            if listening, !oldValue {
                listeningSince = CFAbsoluteTimeGetCurrent()
                // The speakers must not be dictated.
                lastTakeReplay.stop()
            }
            // The microphone closed with the 🔽 ↓ box up: what is typed goes in
            // before the words are sent (2026-10-07).
            if !listening, oldValue {
                DispatchQueue.main.async { if TypeInBox.isOpen { TypeInBox.commitIfOpen() } }
            }
        }
    }

    /// **The ten-minute ceiling on one dictation** — armed in `dictationBegan`,
    /// cancelled in `dictationStoppedListening`, and what it does when it fires
    /// is `dictationCeilingReached`.
    ///
    /// Not to be confused with `wisprHearingCap` above, which is the same ten
    /// minutes spent on a different question: that one is a backstop that
    /// unmutes his music when a Wispr row never turns terminal, and reaching it
    /// is a bug. This one is a **policy** — a microphone left open is ended and
    /// its words delivered — and reaching it is the feature.
    private var dictationCeiling: DispatchWorkItem?

    private let lastTakeReplay = LastTakeReplay()

    /// A message that is built, shown, and *not yet written*. It lives here for
    /// the few seconds the overlay displays it, so Cancel has something to stop.
    /// Main thread only.
    private var held: Message?

    /// Long enough to see the prompt, read it, and get a hand to the mouse.
    /// Started at 3–5s and went to 4–7s the first time Victor tried to cancel a
    /// real dictation and didn't make it. Scaled up with length so a long
    /// dictation is still readable, and capped so it never parks over his work.
    private static let minHold: TimeInterval = 4.0
    private static let maxHold: TimeInterval = 7.0

    /// What Autosend leaves of that: one second, flat, and not scaled by length —
    /// it is not there to be read to the end, it is there so a delivery is
    /// something he saw happen.
    private static let autosendHold: TimeInterval = 1.0

    /// Everything one outbox line is made of, kept together so it can be held
    /// back, released, or dropped as a unit.
    private struct Message {
        let kind: String
        /// `var`, because the panel can hand back a corrected transcript: a local
        /// Whisper line is occasionally fluent nonsense, and the hold exists so
        /// that is catchable before it reaches an agent.
        var text: String?
        let selection: String?
        /// Where in the dictation that one was read, and in which window — see
        /// `pendingSelectionAt`. Both nil for a message with no selection, and
        /// the offset is 0 for the ordinary case where he was already holding
        /// the highlight when he started talking.
        var selectionAt: TimeInterval?
        var selectionSource: String?
        /// The spoken marker that names the frozen selection, if one was said —
        /// `pendingSelectionMarker`, carried for `shotNumbers`'s reason: the
        /// panel holds a prompt for seconds and the next dictation may already
        /// have started by the time this envelope is built.
        var selectionMarker: Int?
        /// Highlighted later in the same dictation, each with its offset. Empty
        /// in the ordinary case, which is why `selection` above stays exactly
        /// what it was rather than becoming element zero of a list.
        var extraSelections: [SelectionRecord] = []
        /// The selection markers that were found in the words and replaced by
        /// the highlight itself. Those rows are **left out** of the list under
        /// the sentence: the paragraph is already in it, where he said it.
        /// → `ShotMarker.resolve`, `selectionsClause`
        var inlinedShots: Set<Int> = []
        var inlinedSelections: Set<Int> = []
        let paths: [String]
        let screen: String?
        /// **The screen recording this sentence carries, if he made one**
        /// (2026-09-18) — the contact sheet, the folder of full-resolution
        /// frames, and how long and how many. Carried on the message for
        /// `sources`' reason: the panel holds a prompt for seconds and the next
        /// dictation may already have started a recording of its own.
        var films: [ScreenFilm.Result] = []
        /// Where the pointer was, which rectangle he dragged and how big each
        /// frame is — in that frame's own pixels, keyed by path. The envelope's
        /// tokens (`[📸1🖱️@1000:800]`, `[📸3✂️…]`) and the footer's
        /// `at 3456x2234px` are built from these; the file name no longer says
        /// any of it (2026-09-19).
        /// Aligned with `[screen] + paths`, the same construction `send` makes
        /// — what puts `at 0:08` on a row whose token the words could not carry.
        var shotOffsets: [TimeInterval] = []
        var mice: [String: CGPoint] = [:]
        var areas: [String: CGRect] = [:]
        var sizes: [String: CGSize] = [:]
        /// Path → what was in front when that frame was taken. Covers both
        /// `paths` and `screen`, which is the reason it is keyed rather than
        /// ordered.
            var sources: [String: String] = [:]
        /// Path → the marker number Wispr heard for that frame. Carried for
        /// `sources`'s reason — the panel holds a prompt for seconds and the
        /// next dictation may have started — and empty for every dictation with
        /// no markers. → `ShotMarker`
        var shotNumbers: [String: Int] = [:]
        let app: String?
        /// This one opens its own terminal instead of being typed into a bound
        /// one. Carried here rather than read off `spawnPending` at delivery,
        /// because the two are seconds apart — the panel holds every prompt — and
        /// the next dictation may have started by then.
        var spawn: Bool = false
        /// Where that terminal opens. Carried for `spawn`'s reason and not read
        /// off `spawnFolder` at delivery: the menu that sets it is long gone by
        /// then, and a second dictation may have chosen differently since.
        var directory: String = AppDelegate.spawnDirectory
        /// **Which route the recogniser delivered by** (`DictationResult.via`),
        /// carried here for the same reason `spawn` is: the outbox line is
        /// written at `commit`, seconds after the words arrived, and by then the
        /// next dictation may have started. Recorded, never acted on.
        var via: String = "test"
        /// **Which recogniser produced these words** (`DictationResult.engine`),
        /// carried for `via`'s reason: the panel holds every prompt for seconds
        /// and the engine is a menu row that may have been switched by then.
        ///
        /// **Rendered into the prompt again since 2026-10-12** (`dictatedHint`).
        /// From 2026-09-19 until then `dictatedHint`
        /// stopped naming it, so this is now filed in `outbox.jsonl` and read
        /// back from there — which is where a question about *which recogniser
        /// heard that sentence* is actually asked, after the fact.
        var engine: String = ""
        /// **Which microphone heard it**, as the panel's `Mic:` row says it
        /// (`🎤 DJI`) — rides in the envelope's `[Transcribed …]` clause so the
        /// `walkie-inbox` mod can draw the real device instead of a stock 🎙️
        /// (2026-10-26, Victor: *"sursa reală de microfon … doar emoji-ul"*).
        var mic: String = ""
        /// **Wispr gives text and no word timings, so no token stands in its
        /// words** — not even 📸0 in front of them (2026-09-30). Every frame
        /// then says when, in the footer, after what he said.
        var wordsUntimed: Bool { engine == WisprFlowSource.engineLabel }
        /// …and what the source said about who had already inserted it.
        var deliveryKind: DictationDelivery = .route
        /// **The terminal these words are for, latched when the microphone
        /// closed** (2026-09-26, Victor's Q2: *"vechi, ca poate vreau să deschid
        /// altă dictare deja"* — the recipient is the terminal bound while he
        /// spoke). `commit` delivers here whatever was bound, rebound or unbound
        /// in the seconds since — the settle, the panel. Nil is *the next bind*:
        /// nothing was bound at the close (Q1), a spawn, or an *Active
        /// Terminals* pick still on its way. → `latch`, `deliverToTerminal`
        var target: TerminalBinding.Target?
        /// **What the transcript lost** (2026-09-27, `VoiceAffect`): the `[?]`
        /// marks are already in `text`; this carries the verdict for the one
        /// footer line (`terminalLine`) and the outbox's `affect`. Nil when the
        /// sentence had no word timings, or the feature is off.
        var affect: VoiceAffect.Report? = nil
        /// **🧠 The model this prompt switches its session to** (2026-11-21, `ModelSwitch`):
        /// typed as `/model` + `/effort` before the words, or a new session's flags.
        var modelPick: ModelPick? = nil
        /// **🛑 Must not wait in the agent's queue** (2026-11-22): ⌃X ⌃S after the words,
        /// in a bound Claude Code tab — `TerminalBinding.deliver(_:to:interrupt:)`.
        var interrupt = false
        /// 🛑 He flicked it on himself — not the default (2026-12-09); only then the flash that
        /// says a target cannot be interrupted.
        var interruptAsked = false
        /// **⚡ The questions asked before this one** (2026-11-24): a follow-up turned
        /// into an agent's prompt carries the conversation — `QuickAsk.carried`.
        var earlier: [QuickAsk.Turn] = []
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        SingleInstance.enforce()
        // 💸 The turn-cost watches the last run left, armed again (never in a states shoot).
        if ProcessInfo.processInfo.environment["RELAY_SHOOT"] == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { TurnCost.resume() }
        }
        _ = BackgroundCursor.allow
        // **Whatever the session was left holding while no tap was running.**
        // After `SingleInstance.enforce`, so the relaunch path — the instance
        // that has just been stood down being the likeliest poster of the last
        // event — is behind it as well. See `clearStaleModifiersAtLaunch`.
        HotkeyTap.clearStaleModifiersAtLaunch()
        // A prompt mark left by the last instance is not a prompt (Victor Mac' ⌃P).
        HotkeyTap.markPrompting(false)
        Self.startAtLogin()
        FromWalkieDevice.set(true, reason: "launch")
        WisprWedge.isQuiet = { [weak self] in self?.wisprQuietForRestart ?? false }
        Outbox.prepare()
        DispatchQueue.global(qos: .utility).async { AgentRules.install() }
        // The recording device's gain is put back when it falls to nothing (2026-10-15).
        GainGuard.start { [weak self] text in self?.overlay.flash(text, duration: 6) }
        // Synthesised once per Mac and loaded off the main thread — a shutter
        // press must never wait for `say`. → `ShotMarker`
        ShotMarker.prepare()
        // ⚡ The quick model's process, started now so the first 🔼 ← question
        // does not pay its ~4 s start-up (`QuickAsk`).
        QuickAsk.shared.warm()
        // ✍️ And the dictation editor's, Sonnet (`DictationEditor`).
        DictationEditor.shared.warm()
        // 👂 "Hey Claude" (2026-11-12, `WakeWord`) — its own helper, its own venv.
        if ProcessInfo.processInfo.environment["RELAY_SHOOT"] == nil {
            WakeWord.shared.onEvent = { [weak self] in self?.wakeEvent($0) }
            // ☎️ "Hey Claude" → Claude Desktop's voice mode (2026-12-09, `ClaudeVoice`).
            ClaudeVoice.shared.onFlash = { [weak self] in self?.overlay?.flash($0, duration: 4) }
            wakeListening = WakeWord.listens
            if wakeListening { WakeWord.shared.start() }
        }
        overlay = RelayWindow()
        overlay.cornerTunnel = cornerTunnel

        // **The ✕ cancels the dictation before it ends anything.** It ended the
        // session outright until 2026-09-12, which is the wrong verb at the one
        // moment the ✕ is actually reachable: it is hidden until the pointer is
        // over the overlay, and the overlay is a panel he can reach *during a
        // dictation*. Victor, dictating into Wispr Flow with the ring up: the ✕
        // beside it has to mean **stop this sentence and throw it away**, not
        // quit the app that drew the ring. With nothing being dictated it still
        // means what it always did.
        overlay.onEndSession = { [weak self] in
            guard let self else { return }
            if self.cancelDictationInFlight(reason: "✕ button") { return }
            self.endSession(reason: "✕ button")
        }

        status = StatusItem()
        status.onExit = { [weak self] in self?.endSession(reason: "menu bar Quit") }
        // **The engine.** The row is a readout of `source` and a way to change
        // it; `setEngine` is what decides, and it tells the row back what is
        // actually running — see its note on the sentence in flight.
        status.onPickEngine = { [weak self] id in self?.setEngine(id) }
        // **The local model's weights** (2026-10-03) — stored at once, applied
        // to the helper at the next idle moment (`applyWhisperModelWhenIdle`).
        status.onPickWhisperModel = { [weak self] id in self?.pickWhisperModel(id, from: "the Engine menu") }
        // **The microphone picker** (2026-09-19). Three closures and no state of
        // its own: the menu asks what is plugged in and what would record, and
        // hands back an id. The preference lives in `InputDevice` beside the
        // matching table, because the thing that resolves a pick into a device
        // is the only thing that can say whether the pick is still possible.
        status.micAvailable = { InputDevice.availableIds() }
        status.micCurrentLabel = { InputDevice.currentShortLabel() }
        status.onPickMic = { [weak self] id in self?.setMicrophone(id) }
        status.setMic(InputDevice.chosenId)
        // **The other app picked a microphone.** Victor Mac writes the same
        // file (`MicChoice`), and a pick made in its menu has to land here
        // without a restart — one microphone, two menus, and they must not be
        // able to disagree. The adopt is silent: no flash, because he is
        // looking at the *other* app's menu when this fires.
        MicChoice.watch { [weak self] in
            guard let self else { return }
            self.micAnnouncer.choiceChanged()
            let id = InputDevice.chosenId
            guard id != self.micId else { return }
            self.micId = id
            self.status.setMic(id)
            self.pushMicMark()
            Log.info("🎚️ microphone ← the other app: \(id == "auto" ? "automatic" : id)")
        }
        micId = InputDevice.chosenId
        // `walkie-reply` reads it; made now, not at the first answer.
        _ = Self.replyToken
        ReplyPanel.watchShareZoom()
        // 💬 The reply pop-ups the last process was showing or holding (2026-11-21).
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            ReplyPanel.restore()
            self?.restoreQuickThread()
        }
        // 🐋 Orca's tabs wear their sessions' titles (2026-11-19) — idle while the switch is off.
        OrcaBridge.startTitleSync()
        ReplyPanel.onBind = { [weak self] tty in self?.rebindFromMenu(tty: tty, from: "the reply pop-up", fly: true) }
        ReplyPanel.isBound = { [weak self] tty in
            self?.terminal.target?.address == (tty as NSString).lastPathComponent
        }
        ReplyPanel.onPresent = { [weak self] tty in
            DispatchQueue.global(qos: .userInitiated).async {
                if TerminalBinding.presentAtPointer(tty: tty, slide: true) { return }
                // Not a Terminal.app tab (an IDE's terminal, a tmux pane): its
                // window cannot be moved from here — brought forward where it is.
                guard let target = self?.terminal.resolve(tty: tty) else {
                    Log.error("🪟 no terminal on \(tty) — nothing brought forward")
                    return
                }
                TerminalBinding.bringToFront(target)
            }
        }
        // The folder menu's ▢ on a session line (2026-11-20): that terminal to
        // the front where it is, nothing bound.
        SpawnFolderMenu.onRaise = { [weak self] tty in
            DispatchQueue.global(qos: .userInitiated).async {
                guard let target = self?.terminal.resolve(tty: tty) else {
                    Log.error("🪟 no terminal on \(tty) — nothing brought forward")
                    return
                }
                TerminalBinding.bringToFront(target)
            }
        }
        ReplyPanel.agentRunning = { TerminalBinding.agentRunning(onTTY: $0) }
        ReplyPanel.onKamikaze = { [weak self] tty in
            DispatchQueue.global(qos: .userInitiated).async {
                let target = self?.terminal.resolve(tty: tty)
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    guard let target = target else { self.kamikazeNotSent(to: tty); return }
                    Log.info("☠️ kamikaze — sent from the answer panel to \(target.address)")
                    self.overlay.flash("☠️ Kamikaze sent", duration: 1.5)
                    self.sendKamikaze(to: target)
                }
            }
        }
        // **⌨️ The answer typed in the pop-up's field** (2026-12-04, `ReplyTypeBox`): into the
        // sender's session as a prompt — the pop-up goes in TV snow, as 🔼 → over it takes it.
        // The bound delivery's guards hold (no shell, dialogs waited out); a send that could not
        // land leaves the words on the clipboard.
        ReplyPanel.onTypedReply = { [weak self] tty, text in
            ReplyPanel.shatter(.snow)
            // The ☠️'s road (`sendKamikaze`): the tty resolved to its terminal — a Terminal.app tab,
            // an IDE's terminal, a tmux pane — and the words delivered there as a bound sentence is.
            DispatchQueue.global(qos: .userInitiated).async {
                let target = self?.terminal.resolve(tty: tty)
                DispatchQueue.main.async {
                    guard let self else { return }
                    guard let target else {
                        Log.error("⌨️ no terminal on \(tty) — the typed reply is left on the clipboard")
                        self.holdOnClipboard(text, why: "the typed reply that did not land")
                        self.overlay.flash("⌨️ Not sent — that terminal is gone. ⌘V has it", duration: 3)
                        return
                    }
                    Log.info("⌨️ typed reply from the reply pop-up → \(target.address) — \(text.count) chars")
                    self.deliveriesInFlight += 1
                    self.deliveryQueue.async { [weak self] in
                        guard let self else { return }
                        let outcome = self.terminal.deliver(text, to: target)
                        DispatchQueue.main.async {
                            self.deliveriesInFlight -= 1
                            if case .delivered = outcome {} else { self.holdOnClipboard(text, why: "the typed reply that did not land") }
                            self.report(outcome)
                        }
                    }
                }
            }
        }
        // Over a ⚡ answer: the typed words are its follow-up, as 🔼 → over it would ask.
        ReplyPanel.onTypedFollowUp = { [weak self] text in
            guard let self else { return }
            Log.info("⚡ ⌨️ typed follow-up over the quick answer — \(self.quickThread.count) turn(s) before it")
            ReplyPanel.shatter(.questions)
            self.askQuick(text, followUp: true)
        }
        micAnnouncer.start()
        // 🔽 ↑ — the screen recording. Hops to main because everything it
        // touches (the film, the overlay, the pending state) is main's.
        hotkeys.onGestureFilm = { [weak self] in
            DispatchQueue.main.async { self?.toggleFilm() }
        }
        // 🔼 ↓ — **kamikaze** (2026-09-23): this sentence is a small job, and
        // the agent should close its own terminal when it has done it. Only
        // while a sentence is open or still on its way — with nothing in
        // flight there is no prompt to add the word to. A second flick takes
        // it back off, because the one reason to repeat it is having changed
        // your mind.
        hotkeys.onTypeIn = { [weak self] cursor in self?.openTypeIn(at: cursor) }
        hotkeys.onPointClick = { [weak self] point, moment in self?.filePointClick(at: point, moment: moment) }
        hotkeys.onGestureKamikaze = { [weak self] in
            DispatchQueue.main.async {
                guard let self = self else { return }
                // **Every moment from a sentence's start to the next one's has
                // an owner for the flick** (2026-10-10, `kamikazeAfterTheWords`).
                // The words still coming — the microphone, the recogniser, the
                // local fallback — are the sentence's own, unless it is a plain
                // one (no kamikaze on plain words): that flick is the newest
                // prompt's, below.
                let wordsComing = self.listening || self.settling || self.fallingBack
                    || self.source.phase.isWaitingForWords
                let plain = self.cleanSentence && !self.cleanRedirected
                // **Over a ⚡ question: Google it and answer it** (2026-11-11,
                // `quickGoogleToo`) — a question takes no kamikaze (`deliver`
                // drops the word), so the flick is free for this. While the
                // microphone is open it ends the question, as 🔼 would; once
                // closed (words in flight) it only marks it.
                if wordsComing, self.quickAsk {
                    guard !self.quickGoogleToo else { return }
                    self.quickGoogleToo = true
                    self.quickGoogle = false
                    QuickAsk.shared.warmSearch()
                    Log.info("🔎⚡ 🔼 ↓ over the ⚡ question — Google it, and answer it in the pop-up as well")
                    self.overlay.flash("🔎 Google + ⚡ answer", duration: 1.5)
                    if self.listening || self.source.isRecording { self.endDictation() }
                    return
                }
                // **The prompt on the panel is not committed yet** (2026-09-26,
                // TG16): it may still be marked, and unmarked. A sentence
                // still being spoken or transcribed outranks it — it is the
                // newer one, and the one the flick is made during.
                if !(wordsComing && !plain), self.held != nil {
                    self.toggleHeldKamikaze()
                    return
                }
                guard wordsComing && !plain else {
                    self.kamikazeAfterTheWords()
                    return
                }
                self.kamikaze.toggle()
                // No flash either way: the chip's `☠️ Kamikaze` row is the
                // receipt, and its going away is the whole of *taken back*.
                Log.info(self.kamikaze ? "☠️ kamikaze — this sentence closes its agent when done" : "☠️ kamikaze taken back")
            }
        }
        // **Use Logi Gestures** — pushed into the tap, which is the only thing
        // that acts on it. No flash and no overlay: it is a wiring switch, not
        // something that happens to a dictation.
        // **The halo picker** (2026-09-20): the choice is the halo's own and is
        // written where it is applied, so a restart comes back with the same
        // ring and the menu's tick is read off the same preference.
        // A pick under one of the three destination rows writes that
        // destination's preference; a pick in the top-level list writes all
        // three (Victor, 2026-09-21: *"dacă îl selectez precis, atunci toate
        // trei sunt puse pe același"*).
        status.onPickHalo = { [weak self] style, destination in
            guard let self = self else { return }
            if let destination = destination { self.caretHalo.setStyle(style, for: destination) }
            else { self.caretHalo.setStyleEverywhere(style) }
        }
        status.onPickHaloEngine = { [weak self] engine in self?.caretHalo.setEngine(engine) }
        // Plugged in or out mid-sentence: the ring follows on the spot.
        BatteryFx.watch { [weak self] in self?.syncBorrowedGestures(); self?.syncWakeWordToPower() }
        status.onPickHaloVoice = { voice in
            UserDefaults.standard.set(voice.rawValue, forKey: HaloVoice.defaultsKey)
            VoicePrep.shared.refresh()
            Log.info("🎚️ halo voice: \(voice.rawValue) — \(voice.title)")
        }
        status.onToggleLogiGestures = { [weak self] on in
            self?.hotkeys.useLogiGestures = on
            Log.info(on ? "🖱️ Logi gestures on — the wheel is the browser's"
                        : "🖱️ Logi gestures off — the wheel is the relay's again")
        }
        status.onToggleAutosend = { [weak self] on in
            self?.autosend = on
            Log.info(on ? "autosend on — the panel is a one-second receipt, no buttons"
                        : "autosend off — the panel waits for Send or the countdown")
        }
        // **Seeded from the menu, not read from the defaults again here.** The
        // row is where the setting lives and where it is written; a second read
        // of the same key would be a second source of truth, and the two would
        // disagree the first time one of them changed key or meaning.
        autosend = status.isAutosend
        if autosend { Log.info("autosend restored on from the last launch") }
        // Pushed **through the flag and the tap by hand** rather than through
        // `setReplaceWispr`: that call flashes the overlay, and a mode restored
        // from the last launch is not an event to announce.
        // **The wrap is on, and is no longer a preference** (2026-09-14): the
        // menu tick went as redundant beside `Engine`, and with it the stored
        // `wrapWispr` key — a session that had switched it off would otherwise
        // start wrapped-off for ever with nothing in the UI to say so.
        // `WT_WRAP_WISPR=0` still overrides it for one run, which is what the
        // harness uses to watch Wispr paste for itself, and `POST
        // /test/wrap-mode` still moves it at runtime.
        let wrapOverride = ProcessInfo.processInfo.environment["WT_WRAP_WISPR"]
        wisprSource.wrapWispr = wrapOverride.map { $0 != "0" } ?? true
        // **Here and not in `wireDictationSource`**, because it is not the wired
        // source's event: it has to arrive with the Engine on the local model
        // too, which is the configuration the ⌘⌥ dictations happen in. See
        // `WisprFlowSource.hearingChanged`.
        wisprSource.hearingChanged = { [weak self] on in self?.wisprIsHearing(on) }
        wisprSource.micNamed = { [weak self] name in
            guard let self else { return }
            if name != self.wisprMicName {
                Log.info("🎚️ Wispr Flow is hearing through \(name)")
            }
            self.wisprMicName = name
            self.pushMicMark()
        }
        // The ⏳ in the menu bar belongs to whichever source is slow to come up,
        // and only one of them ever is.
        whisperSource.wantsWordTimings = { [weak self] in self?.wantsLocalWordTimings ?? false }
        whisperSource.onLoadingChanged = { [weak self] loading in
            guard let self else { return }
            self.status.setEngineLoading(loading)
            // The RAM the warm weights cost, as the Engine row reports it (2026-09-28).
            if !loading, self.whisperSource.isReady, AutoLocal.isOn, self.source !== self.whisperSource {
                let gb = self.whisperSource.footprintBytes.map { String(format: "%.1f GB", Double($0) / 1_073_741_824) } ?? "? GB"
                Log.info("💻 local model warm for the local transcript prepared ahead — \(gb) resident")
            }
        }
        status.onToggleAutoLocal = { [weak self] on in self?.setAutoLocal(on, from: "the Engine menu") }
        status.onToggleWakeWord = { [weak self] on in self?.setWakeWord(on) }
        status.onOverrideWakeOnBattery = { [weak self] in self?.overrideWakeOnBattery() }
        status.onToggleLocalLive = { [weak self] on in
            LocalLive.isOn = on
            Log.info("💬 live captions (local) \(on ? "on" : "off") — from the menu")
            self?.whisperSource.liveSettingChanged()
        }
        hotkeys.replaceWispr = replaceWispr
        // Seeded from the menu — the row is the one source of truth, and the
        // tick is already drawn.
        hotkeys.useLogiGestures = status.isLogiGestures
        if !status.isLogiGestures { Log.info("🖱️ Logi gestures off from the last launch — the wheel is the relay's") }
        if replaceWispr { Log.info("Replace Wispr restored on from the last launch") }
        // **The engine row starts out saying what is actually running**, which
        // may be `WT_SOURCE` rather than the preference — the row is the only
        // place the answer is written down, so it may never be the one guessing.
        status.setEngine(engineId)
        // **The local transcript's weights, warm from the launch** (2026-09-28) —
        // a couple of seconds in, off the launch's own critical path.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.keepLocalWarm("launch") }
        // **Offline → a Wispr sentence is the local model's** (2026-10-19, `Connectivity`).
        Connectivity.shared.start()
        // The same call `POST /unbind` makes: the words go back to the outbox and
        // the relay keeps running, which is the difference between this and ⌘⌃B
        // on the bound target.
        status.onDisconnect = { [weak self] in self?.unbindTerminal() }
        // **Both halves run when the submenu opens, not when the menu does.**
        // `liveTitles` is an AppleScript round trip over every Terminal.app
        // window — cheap once, and paid on the gesture that asks for the list.
        status.rebindRows = { [weak self] in
            guard let self = self else { return [] }
            return RebindHistory.shared.rows(live: TerminalBinding.liveTitles(),
                                             boundAddress: self.terminal.target?.address)
        }
        // The same round trip a second time, for the panel's other half: a
        // session found in a transcript is bindable only if the tab it ran in is
        // still showing it. Two calls at one opening rather than a cached map
        // passed between them — 30 ms against a list that would otherwise be
        // deciding liveness from a snapshot it did not take.
        status.liveTitles = { TerminalBinding.liveTitles() }
        status.onRebindMessage = { [weak self] text in
            DispatchQueue.main.async { self?.overlay.flash(text, duration: 3) }
        }
        // **A session found in the transcripts whose window has been closed.**
        // The spawn is the one ⇧ + wheel makes, minus the prompt: same tiling,
        // same flight, same bind at the end — `adoptSpawnedWindow` does not care
        // that the session inside the window is an old one.
        //
        // The flash is not decoration here. `do script` plus a Claude Code
        // starting up is a couple of seconds in which the panel has closed, the
        // window is not on a screen he is looking at, and the only alternative is
        // a gesture that appears to have done nothing.
        status.onResumeSession = { [weak self] session, cwd in
            self?.resumeSession(session, in: cwd)
        }
        // No toggle, off the main thread, and the window brought forward — see
        // `rebindFromMenu`.
        status.onRebind = { [weak self] tty in self?.rebindFromMenu(tty: tty) }
        status.whisperFootprint = { [weak self] in self?.whisperSource.footprintBytes }
        status.liveFootprint = { [weak self] in self?.whisperSource.liveFootprintBytes }
        status.lastEngineUsed = { [weak self] in self?.lastEngineUsed }
        // The id the overlay used to carry beside the pulse. Same shape as the
        // footprint: asked when the menu opens, because that is the one moment
        // its answer has to be right.
        status.whisperModel = { [weak self] in self?.whisperSource.displayModelName }
        // **And the cloud engine's equivalent of *are the weights up*, which is
        // *is there a key*.** It re-reads the file rather than answering from
        // launch, so pasting the key in and opening the menu is the whole of
        // setting it up — see `ElevenLabsSource.reloadKey`.
        status.elevenReady = { [weak self] in self?.elevenSource.reloadKey() ?? false }
        // **The launch tab** (2026-09-28, Victor: *"when walkie starts up, it should
        // show an overlay on the bottom saying what source/engine it uses. this way
        // I know when it restarted"*): the blue tab at the bottom of the screen
        // under the mouse, with the Engine row's words, 3 s. Here, after
        // `elevenReady` is wired — placed earlier it said `⚠️` (no key) on a Mac
        // with the key, because the menu had no way to read it yet (21:15).
        micAnnouncer.announceStartup(engine: status.engineBannerTitle(engineId))
        micAnnouncer.engine = { [weak self] in self.map { $0.status.engineBannerTitle($0.engineId) } }
        // The menu asks rather than being told, like the footprint above: the flag
        // flips on every dictation, and the only moment its answer has to be right
        // is the moment the row is on screen.
        status.isRecording = { [weak self] in self?.listening ?? false }
        // **The same question `⌘⇧P` asks** (2026-09-22) — see
        // `pastableDictation`. Asking `lastDictation` here is what left the row
        // greyed out above a submenu full of sentences after every relaunch.
        status.hasLastDictation = { [weak self] in self?.pastableDictation != nil }
        status.onPasteLast = { [weak self] in self?.pasteLastDictation(fromMenu: true) }
        // Deliberately the *same* call mouse 5 makes rather than a quieter variant:
        // a recording ended from the menu is still a dictation, and it is
        // transcribed and sent exactly as if the button had ended it.
        status.onStopRecording = { [weak self] in self?.endDictation() }
        // **Cancel Dictation means whichever microphone is open**, not only the
        // relay's — same reason the ✕ does, and the same one call.
        status.onCancelDictation = { [weak self] in
            self?.cancelSentenceOrPanel(reason: "menu bar Cancel Dictation")
        }
        status.isDictationCancellable = { [weak self] in
            guard let self else { return false }
            return self.listening || self.source.isRecording || self.speculative || self.held != nil
        }
        status.onRecoverDictation = { [weak self] in self?.recoverCancelledDictation() }
        picker.onTestWake = { [weak self] body in
            guard let self else { return [:] }
            if let name = body["event"] as? String {
                let word = body["word"] as? String ?? "hey claude", id = body["id"] as? String
                let event: WakeWord.Event? = ["wake": .wake(score: 1, word: word, id: id), "silence": .silence(head: body["head"] as? String, voiced: 1),
                                              "candidate": .candidate(score: 1, word: word, id: id),
                                              "rejected": .rejected(score: 1, word: word, id: id, heard: body["heard"] as? String ?? "(desk)"),
                                              "timeout": .timeout, "speech": .speech][name]
                guard let event else { return ["ok": false, "error": "event"] }
                DispatchQueue.main.async {
                    self.wakeEvent(event)
                    // A desk's verdict is not the decode's: it must not teach the bar's length.
                    if name == "candidate" { self.wakeVerdictClock = nil }
                }
                return ["ok": true]
            }
            guard let text = body["text"] as? String else { return ["ok": false, "error": "text or event"] }
            var out: [String: Any] = ["ok": false]
            DispatchQueue.main.sync {
                guard !self.listening, !self.source.isRecording, self.startBlocker() == nil else {
                    out["error"] = "a sentence is in flight"; return
                }
                let quick = WakeWord.question(in: text) != nil
                self.wakeTake = true
                self.spawnPending = true
                self.deliver(DictationResult(text: text, language: nil, audio: nil, duration: 2, engine: "test",
                                             warning: nil, delivery: .route, via: "test"))
                out = ["ok": true, "route": quick ? "quick" : "spawn"]
            }
            return out
        }
        picker.onTestTension = { wav in
            guard let reading = VoiceTension.read(wav: URL(fileURLWithPath: wav)) else { return ["reading": NSNull()] }
            return ["score": reading.score, "frames": reading.frames, "tense": reading.tense]
        }
        status.onReplayLast = { [weak self] in self?.replayLastDictation() }
        status.isReplayable = { [weak self] in self?.replayableTake != nil }
        status.isReplaying = { [weak self] in self?.lastTakeReplay.playing != nil }
        picker.onTestReplayLast = { [weak self] in
            DispatchQueue.main.async { self?.replayLastDictation() }
        }
        // Wispr Flow's microphone, faked — the only way the ⚡ ring, the
        // chevrons and the ✕'s cancel are reachable without talking into
        // another app. Straight onto main: everything it reaches is AppKit's.
        picker.onTestWispr = { [weak self] on in
            DispatchQueue.main.async { self?.wisprSource.simulateEdge(on) }
        }
        picker.onTestWisprPoll = { [weak self] on in
            DispatchQueue.main.async { self?.wisprSource.simulatePoll(on) }
        }
        picker.onTestWisprHotkey = { [weak self] in
            DispatchQueue.main.async { self?.wisprSource.simulateHotkey() }
        }
        picker.onTestAXInsert = { on in
            HotkeyTap.axInsert = on
            return ["axInsert": on]
        }
        picker.onTestKeyGuard = { on in
            HotkeyTap.redirectEnabled = on
            return ["redirect": on]
        }
        // **The prompt panel, answered from a desk** (2026-09-26, test-plan gap
        // G5) — send, cancel or edit what is held, the three answers the panel
        // takes from ⏎ / ⎋ / a click on its words. It exists because a panel
        // that paused under the harness's pointer could only be let go by hand
        // (TD20, TL25). Cancel takes the ✕'s path, so it is Q6's cancel exactly.
        // `POST /test/autosend {"on": bool}` (test-plan gap G6, batch 6): the
        // menu's Autosend for this run — not written to the defaults, so a
        // harness that dies mid-case cannot leave his setting changed.
        picker.onTestAutosend = { [weak self] on in
            DispatchQueue.main.sync {
                guard let self else { return }
                self.status.setAutosend(on, persist: false)
            }
            Log.info("🧪 POST /test/autosend — \(on ? "on" : "off") (this run only)")
            return ["autosend": on]
        }
        picker.onTestPrompt = { [weak self] verb, text in
            var answer: [String: Any] = ["ok": false, "error": "gone"]
            DispatchQueue.main.sync {
                guard let self else { return }
                // **The atom and its dialog with no sentence behind them** (2026-11-06):
                // `releaseHeld` finds nothing held, so nothing can be delivered. `send`
                // then leaves the dialog held, and `release` is what lets it go.
                if verb == "show" {
                    let words = text ?? "the atom's dialog, with nothing behind it"
                    self.overlay.showSentPrompt(words, hold: 30, words: words, buttons: false)
                    answer = ["ok": true, "did": verb, "prompt": self.overlay.promptState]
                    return
                }
                if verb == "release" {
                    self.overlay.releaseSpawnPanel(fadeOver: Self.spawnPanelFade)
                    answer = ["ok": true, "did": verb]
                    return
                }
                guard self.overlay.isHoldingPrompt else {
                    answer = ["ok": false, "error": "no prompt on the panel", "prompt": self.overlay.promptState]
                    return
                }
                switch verb {
                case "send": self.overlay.sendHeldPrompt()
                case "cancel": self.overlay.cancelHeldPrompt()
                case "edit": self.overlay.testEditPrompt(text)
                default:
                    answer = ["ok": false, "error": "\"do\" is show, send, cancel, edit or release"]
                    return
                }
                Log.info("🧪 POST /test/prompt — \(verb)\(text.map { " (\($0.count) chars)" } ?? "")")
                answer = ["ok": true, "did": verb, "prompt": self.overlay.promptState]
            }
            return answer
        }
        picker.onTestKeyTrace = { on in
            HotkeyTap.keyTrace = on
            return ["keyTrace": on]
        }
        picker.onTestScratchpadPark = {
            var answer: [String: Any] = [:]
            DispatchQueue.main.sync { answer = WisprScratchpad.park() }
            return answer
        }
        picker.onTestFirewall = { [weak self] on in
            guard let self else { return ["ok": false, "error": "gone"] }
            if let on { self.hotkeys.setWisprFirewall(on) }
            let gate = DispatchSemaphore(value: 0)
            var alive = false
            self.hotkeys.proveAlive("POST /test/firewall") { alive = $0; gate.signal() }
            _ = gate.wait(timeout: .now() + 1.0)
            // `tap` is the verdict in one word (2026-09-26, TG26): `open` is a
            // live tap failing open on purpose while main is frozen — not dead.
            let open = self.hotkeys.lastCanary?.failingOpen ?? false
            // `blind` (2026-09-28): unseen because Secure Input / the lock
            // screen hides every key from every tap — not a dead tap.
            let hidden = alive ? nil : self.hotkeys.lastCanaryBlindness
            var out: [String: Any] = ["firewall": self.hotkeys.wisprFirewallOn, "alive": alive,
                    "failingOpen": open, "tap": open ? "open" : alive ? "alive" : hidden != nil ? "blind" : "dead",
                    "canaryMs": self.hotkeys.lastCanary?.ms ?? -1]
            if let hidden { out["hidden"] = hidden }
            // A harness polling this route sees the heal start too.
            if !alive && !open {
                DispatchQueue.main.async {
                    if !self.tapHealing { self.healTap("POST /test/firewall", attempt: 0, since: Date()) }
                }
            }
            if self.tapHealing { out["healing"] = true }
            return out
        }
        picker.onTestTap = { [weak self] kill, seconds in
            guard let self else { return ["ok": false, "error": "gone"] }
            var out = self.hotkeys.breakTapForTest(kill, seconds: seconds)
            // The self-heal runs as it would after a wake: the canary first.
            if kill != "secure" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.canary("POST /test/tap \(kill)") }
                out["heal"] = "canary in 0.2 s, then rebuild with back-off; poll POST /test/firewall"
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.canary("POST /test/tap secure") }
            }
            return out
        }
        picker.onTestWrapMode = { [weak self] mode in
            guard let self else { return ["ok": false, "error": "gone"] }
            var answer: [String: Any] = [:]
            DispatchQueue.main.sync { answer = self.wisprSource.setWrapMode(mode) }
            return answer
        }
        picker.onTestHistoryRoute = { [weak self] on in
            DispatchQueue.main.async { self?.wisprSource.historyIsTheRoute = on }
        }
        // **The state machine's unit test, over HTTP** — a fresh `WisprState`
        // with a clock of its own, driven by the script and asked what it did.
        // It touches nothing in the running app on purpose: a test that has to
        // put the relay into a state in order to assert on the state machine is
        // a test of the relay.
        // The marker's unit test — see `ElementPicker.onTestShotMarker`. Pure:
        // `available` comes from the request, not from this dictation, so the
        // rewrite can be asserted with nothing attached and nobody talking.
        picker.onTestBridge = { on in
            AudioBridge.isEnabled = on
            Log.info("🔀 audio bridge \(on ? "armed" : "disarmed") — takes effect at the next dictation")
            return ["bridge": on]
        }
        picker.onTestShotMarker = { body in
            // `{"kind": "selection"}` on either audio half, so both vocabularies
            // are reachable from a desk. Default `shot`, which is what the route
            // shipped as and what every existing script passes.
            let kind = ShotMarker.Kind(rawValue: (body["kind"] as? String) ?? "shot") ?? .shot
            if let index = body["play"] as? Int {
                ShotMarker.play(kind, index: index)
                return ["played": index, "kind": kind.rawValue, "enabled": ShotMarker.isEnabled]
            }
            // **The splice, reachable whatever source is live.** Without it the
            // only way to exercise `MicRecorder.insert` is to switch to the
            // retired local model and load its weights, which is a lot of
            // machinery between a change and the question *did the bytes land in
            // the file*. It writes into whatever recording is open — the meter
            // runs during a Wispr dictation too — so the file it marks is a
            // corpus clip nobody transcribed from. A test artefact, said plainly.
            if let index = body["splice"] as? Int {
                guard let pcm = ShotMarker.pcm(kind, index: index, in: MicRecorder.fileFormat) else {
                    return ["spliced": false, "why": "no samples — is the clip loaded?"]
                }
                DispatchQueue.main.async { [weak self] in self?.source.meter.insert(pcm) }
                return ["spliced": index, "frames": Int(pcm.frameLength),
                        "seconds": Double(pcm.frameLength) / pcm.format.sampleRate]
            }
            let text = (body["text"] as? String) ?? ""
            // The pictures that really exist, as the tokens they would carry —
            // `{"available": [1, 2]}` stands in for two plain frames, and a
            // `{"areas": {"3": [900, 345, 2594, 574]}}` entry for a dragged one.
            let areas = (body["areas"] as? [String: [Double]]) ?? [:]
            var available: [Int: String] = [:]
            for n in (body["available"] as? [Int]) ?? [] {
                available[n] = ShotMarker.Token.shot(n, mouse: nil)
            }
            for (key, box) in areas {
                guard let n = Int(key), box.count == 4 else { continue }
                available[n] = ShotMarker.Token.area(n, CGRect(x: box[0], y: box[1],
                                                               width: box[2] - box[0],
                                                               height: box[3] - box[1]))
            }
            // `{"selections": {"1": "the highlighted paragraph"}}` — the other
            // half of the same rewrite, and the only way to exercise it without
            // talking: the map stands in for the highlights really filed, the
            // way `available` stands in for the pictures really attached.
            var selections: [Int: String] = [:]
            for (key, value) in (body["selections"] as? [String: String]) ?? [:] {
                if let index = Int(key) { selections[index] = value }
            }
            var elements: [Int: String] = [:]
            for (key, value) in (body["elements"] as? [String: String]) ?? [:] {
                if let index = Int(key) { elements[index] = value }
            }
            let inline = (body["inline"] as? Bool) ?? true
            // **The timestamp path, driven the same way the spoken one is**
            // (2026-09-19). `{"words": [{"text": "label", "start": 15.0, "end":
            // 15.6, "type": "word"}, …], "cues": [{"kind": "shot", "index": 1,
            // "at": 15.7}]}` — the tokens stand in for what Scribe returned and
            // the cues for the presses, which is the whole of what `place`
            // needs. Without it the only way to exercise the mechanism is to
            // talk at a microphone for twenty seconds, and the seam it has to
            // get right — the gap in front of the insertion, the space after —
            // is not a thing anybody can eyeball reliably.
            let cues: [ShotMarker.Cue] = ((body["cues"] as? [[String: Any]]) ?? []).compactMap {
                guard let kind = ShotMarker.Kind(rawValue: ($0["kind"] as? String) ?? "shot"),
                      let index = $0["index"] as? Int,
                      let at = $0["at"] as? Double else { return nil }
                return ShotMarker.Cue(kind: kind, index: index, at: at)
            }
            let words: [TimedWord] = ((body["words"] as? [[String: Any]]) ?? []).compactMap {
                guard let text = $0["text"] as? String,
                      let start = $0["start"] as? Double,
                      let end = $0["end"] as? Double else { return nil }
                return TimedWord(text: text, start: start, end: end,
                                 isSpacing: ($0["type"] as? String) == "spacing")
            }
            let selectionTokens = selections.mapValues { ShotMarker.Token.selection($0, app: nil) }
            let elementTokens = elements.mapValues { text in
                ShotMarker.Token.element(elements.first { $0.value == text }?.key ?? 1, text: text)
            }
            let resolved = cues.isEmpty
                ? ShotMarker.resolve(text: text, shots: available,
                                     selections: selectionTokens, elements: elementTokens,
                                     inline: inline)
                : ShotMarker.place(words: words, cues: cues, shots: available,
                                   selections: selectionTokens, elements: elementTokens,
                                   inline: inline)
            return ["text": resolved.text, "found": resolved.shots,
                    "selections": resolved.selections, "elements": resolved.elements]
        }
        picker.onTestWisprStateSimulate = { steps in WisprStateSimulation.run(steps) }
        // Wispr's Scratchpad note, read — see `WisprNotes`. Read-only and wired
        // to no gesture: the Scratchpad is the candidate wrap (it inserts
        // nothing and never moves the focus, measured 2026-09-13) and this is
        // the half that reads the answer back.
        picker.onTestWisprNotes = { since in
            let note = since.map { WisprNotes.newest(since: $0) } ?? WisprNotes.newest()
            if let note {
                Log.info("🗒️ wispr notes: \(note.id) — \(note.text.count) chars, version \(note.versionSource)")
            }
            return WisprNotes.describe(note)
        }
        // Wispr's Scratchpad chord, and the one this app has to hold — see
        // `HotkeyTap.postWisprScratchpad`.
        picker.onTestScratchpad = { command in
            let chord = HotkeyTap.scratchpadChord().map(String.init).joined(separator: "+")
            switch command {
            case .down: HotkeyTap.postWisprScratchpad(down: true)
            case .up: HotkeyTap.postWisprScratchpad(down: false)
            case .tap: HotkeyTap.tapWisprScratchpad()
            }
            // **The tap's release is 60 ms away**, so reading `scratchpadIsHeld`
            // here would answer `held: true` for a chord that is about to be
            // let go — measured, and it read as a stuck key that was not one.
            // Measured the same minute: a 60 ms tap did **not** toggle the
            // Scratchpad window and a 250 ms press/release did, so the tap is
            // reported as what it is and the caller times its own.
            let held = command == .tap ? false : HotkeyTap.scratchpadIsHeld
            return ["chord": chord, "held": held, "did": "\(command)"]
        }
        // The real chord on the wire, for the end-to-end harness — see
        // `tools/wispr-test.sh`. Only useful from the installed build: a
        // `.build/debug` binary has no Accessibility grant, so `CGEventPost`
        // does nothing and does it silently.
        picker.onTestMicOverride = { [weak self] name in
            guard let self else { return [:] }
            InputDevice.testOverride = (name?.isEmpty ?? true) ? nil : name
            Log.info("mic: test override \(InputDevice.testOverride.map { "→ \"\($0)\"" } ?? "cleared")")
            return ["override": InputDevice.testOverride ?? NSNull(),
                    "chosen": InputDevice.chosenId,
                    "resolved": InputDevice.resolve().known?.id ?? "",
                    "device": InputDevice.currentLabel(),
                    "available": InputDevice.availableIds().sorted()]
        }
        picker.onTestMic = { [weak self] id in
            guard let self else { return [:] }
            let ids = ["auto"] + InputDevice.known.map(\.id)
            if !id.isEmpty {
                guard ids.contains(id) else {
                    return ["changed": false, "why": "unknown id", "ids": ids]
                }
                // **The preference is written here, the UI hops.** A
                // `main.sync` from the picker's own network thread is a
                // deadlock waiting for the one moment the main thread is
                // blocked on the picker, and this route is read by the harness
                // in exactly the states where that is likeliest. `chosenId` is
                // `UserDefaults`, safe from any thread, and it is what the
                // answer below is built from — so the reply is true when it is
                // sent and the menu catches up a run loop later.
                InputDevice.chosenId = id
                DispatchQueue.main.async { self.setMicrophone(id) }
            }
            return ["chosen": InputDevice.chosenId,
                    "resolved": InputDevice.resolve().known?.id ?? "",
                    "device": InputDevice.currentLabel(),
                    "available": InputDevice.availableIds().sorted(),
                    "mark": Self.mark(engine: self.engineId),
                    "changed": !id.isEmpty]
        }
        picker.onTestInputDevice = { name in
            let was = InputDevice.systemDefaultName() ?? ""
            guard !name.isEmpty else { return ["input": was, "inputs": InputDevice.inputNames()] }
            // The harness owns the default for its run: Victor Mac keeps the
            // system input on the roster's microphone (`SystemMicKeeper`,
            // 2026-11-13) and stands back while this file is under 10 min old.
            let hold = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".walkie-talkie/mic/default-hold")
            try? FileManager.default.createDirectory(at: hold.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !FileManager.default.createFile(atPath: hold.path, contents: nil) { Log.error("input: could not touch \(hold.path) — Victor Mac may move the default back") }
            guard let now = InputDevice.setSystemDefault(matching: name) else {
                return ["input": was, "changed": false, "inputs": InputDevice.inputNames()]
            }
            return ["input": now, "was": was, "changed": true]
        }
        picker.onTestWisprHandsFree = { [weak self] hand in
            DispatchQueue.main.async {
                Log.info("POST /test/wispr-handsfree — posting fn ⌃ Space"
                         + (hand ? " as though he had pressed it (ring only)" : ""))
                self?.wisprSource.postStartChord(byHand: hand)
            }
        }
        // **Wispr as an engine, from a desk** (2026-09-28, the reviews in
        // `evals/plan/wispr/`): H2 the process, H4 the chord decoupled from the
        // state (+ `mute`, so a desk run over `WT_WISPR_DB`'s fake rows never
        // reaches his real Wispr), C/H6 a held right-hand modifier pair.
        // **An agent's answer, beside the pointer** (2026-10-07, `ReplyPanel`).
        picker.onReply = { body in
            guard LoopbackToken.replyTokenMatches(body["token"], expected: Self.replyToken, route: "/reply") else {
                return (403, ["ok": false, "error": "token"])
            }
            // **Pictures ride the answer** (2026-10-09, Victor: *"the reply bubble
            // should be able to show images … small, but when clicked, opened
            // up"*): copied now, so a scratch file the agent deletes still opens.
            let images = ReplyPanel.keep((body["images"] as? [String]) ?? [])
            let text = (body["text"] as? String) ?? ""
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !images.isEmpty
            else { return (400, ["ok": false, "error": "text"]) }
            // **Which terminal asked** (Victor: *"do show what terminal asked
            // instead of 'walkie talkie'"*): the folder, then the task its tab
            // title carries — the spawn menu's own wording — else the tty.
            let folder = body["from"] as? String
            var label = folder
            if let tty = body["tty"] as? String, !tty.isEmpty {
                let title = TerminalBinding.liveTitles()[tty]
                let base = folder ?? tty
                if let task = ActiveTerminals.task(fromTitle: title, folder: base) {
                    label = "\(base) — \(task)"
                } else {
                    label = "\(base) · \(tty)"
                }
                // **Not over the terminal he is looking at** (2026-10-13, Victor:
                // *"if I'm focusing the window, don't use the reply pop-up"*): the
                // agent's answer is already on screen there.
                if TerminalBinding.focusedTTY() == (tty as NSString).lastPathComponent {
                    Log.info("💬 answer from \(label ?? tty) not shown — \(tty) is the terminal in front")
                    return (200, ["ok": true, "shown": false, "reason": "sender in front", "from": label ?? NSNull()])
                }
            }
            ReplyPanel.show(text, from: label, tty: (body["tty"] as? String).flatMap { $0.isEmpty ? nil : $0 },
                            images: images)
            return (200, ["ok": true, "chars": text.count, "images": images.count, "from": label ?? NSNull()])
        }
        // **The 🔽 ↓ typing box from a desk**: opens it at the pointer as the
        // gesture would; `text` types into it, `submit: true` presses Return.
        picker.onTestTypeIn = { [weak self] body in
            guard let self else { return (503, ["ok": false]) }
            var out: [String: Any] = [:]
            DispatchQueue.main.sync {
                guard self.listening else { out = ["ok": false, "error": "no prompt recording"]; return }
                self.openTypeIn(at: NSEvent.mouseLocation)
                if let text = body["text"] as? String { TypeInBox.type(text) }
                if body["submit"] as? Bool == true { TypeInBox.commitIfOpen() }
                out = ["ok": true, "open": TypeInBox.isOpen]
            }
            return (200, out)
        }
        // **⚡ A quick question from a desk** (2026-10-09): the words, as if
        // dictated after 🔼 ←. `wait: true` answers when the answer is complete,
        // with the two clocks `evals/quick-ask/` measures.
        // **🔬 A fact-check from the addons app** (2026-10-15, Victor: *"this
        // discussion was overheard … answer it in the same way that you would
        // answer a question"*): the ⚡ quick question, its header and its prompt
        // supplied by the caller. Fire-and-forget: the answer is the pop-up.
        picker.onAsk = { [weak self] body in
            guard LoopbackToken.replyTokenMatches(body["token"], expected: Self.replyToken, route: "/ask") else {
                return (403, ["ok": false, "error": "token"])
            }
            guard let self, let text = body["text"] as? String,
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { return (400, ["ok": false, "error": "text"]) }
            let prompt = body["prompt"] as? String
            Log.info("⚡ asked by another app: \(text.prefix(80))")
            DispatchQueue.main.async { self.askQuick(text, prompt: prompt) }
            return (200, ["ok": true])
        }
        picker.onTestQuick = { [weak self] body in
            // `capturable` alone just flips the switch — every reply pop-up after
            // it shows up in a screenshot (agents' answers included).
            if let c = body["capturable"] as? Bool { DispatchQueue.main.sync { ReplyPanel.capturable = c } }
            // `room: 30 | 60` (2026-11-25) — that window clicked in the ⚡ question's
            // modal (`RoomPick`), as the real click would; `roomShot: {path, seconds?: [30, 60]}`
            // — the modal for the windows Victor Mac answers now, drawn into a PNG, never on a screen.
            if let r = body["room"] as? Int {
                let (picked, offered): (Bool, [Int]) = DispatchQueue.main.sync { (RoomPick.choose(r), RoomPick.offered.keys.sorted()) }
                return (picked ? 200 : 409, ["ok": picked, "offered": offered])
            }
            if let shot = body["roomShot"] as? [String: Any], let path = shot["path"] as? String {
                let wanted = shot["seconds"] as? [Int] ?? RoomTranscript.windows
                let done = DispatchSemaphore(value: 0)
                var got: [Int: RoomTranscript] = [:]
                RoomTranscript.fetch(wanted) { got = $0; done.signal() }
                _ = done.wait(timeout: .now() + 3)
                let ok = DispatchQueue.main.sync { RoomPick.snapshot(got, to: URL(fileURLWithPath: path)) }
                let words = got.mapValues(\.words).reduce(into: [String: Int]()) { $0["\($1.key)"] = $1.value }
                return (ok ? 200 : 500, ["ok": ok, "words": words, "open": DispatchQueue.main.sync { RoomPick.isOpen }])
            }
            // `close` takes the open reply pop-up down, as its ✕ would.
            if body["close"] as? Bool == true { DispatchQueue.main.sync { ReplyPanel.close() } }
            // `wheel: n` — n notches of the wheel over the open pop-up (+ = rolled up, grows it).
            if let n = body["wheel"] as? Double { DispatchQueue.main.sync { ReplyPanel.wheelOpen(n) } }
            // `select: {from, length}` (2026-11-23) — those characters of the open
            // pop-up's words selected, as a drag over them would (length 0 clears).
            if let sel = body["select"] as? [String: Any], let from = sel["from"] as? Int, let n = sel["length"] as? Int {
                DispatchQueue.main.sync { ReplyPanel.testSelect(from: from, length: n) }
            }
            // `link: {index, click?}` — the pointer over the open pop-up's
            // index-th link, through the same handlers as the real one, then
            // pressed and released when `click` (the opened URL is answered
            // and, with `open: false`, not opened). The real mouse is not moved.
            var linkOut: [String: Any]?
            if let l = body["link"] as? [String: Any], let i = l["index"] as? Int {
                linkOut = DispatchQueue.main.sync {
                    ReplyPanel.testLink(i, click: l["click"] as? Bool == true, open: l["open"] as? Bool ?? true,
                                       trail: l["trail"] as? Bool == true)
                }
            }
            // `hint: {on: "name" | "pin" | "skull", hold?}` — the pointer on that
            // control of the open pop-up, through its own handlers; `hold` leaves
            // the hint up for a screenshot, until the pop-up closes.
            if let h = body["hint"] as? [String: Any], let on = h["on"] as? String {
                linkOut = DispatchQueue.main.sync { ReplyPanel.testHint(on, hold: h["hold"] as? Bool == true) }
            }
            // `typeReply: {text?, send?}` (2026-12-04) — the ⌨️ clicked, `text` typed into its
            // field, Return when `send` (into the sender's session, or a ⚡ follow-up — for real).
            if let t = body["typeReply"] as? [String: Any] {
                linkOut = DispatchQueue.main.sync { ReplyPanel.testType(t["text"] as? String, send: t["send"] as? Bool == true) }
            }
            let frame: Any = DispatchQueue.main.sync {
                ReplyPanel.frame.map { ["x": $0.minX, "y": $0.minY, "w": $0.width, "h": $0.height] } ?? NSNull()
            }
            if let linkOut { return (200, linkOut.merging(["frame": frame]) { a, _ in a }) }
            guard let self, let text = body["text"] as? String, !text.isEmpty else {
                // `peek: true` — only the open pop-up's frame and words (`shown`).
                let shown: Any = DispatchQueue.main.sync { ReplyPanel.shown ?? NSNull() }
                let selected: Any = DispatchQueue.main.sync { ReplyPanel.selectedText ?? NSNull() }
                return body["capturable"] != nil || body["close"] != nil || body["wheel"] != nil
                    || body["peek"] != nil || body["select"] != nil
                    ? (200, ["ok": true, "frame": frame, "shown": shown, "selected": selected, "held": ReplyPanel.hasSelection]) : (400, ["ok": false, "error": "text required"])
            }
            // `wait: "all"` waits for the 🔎 web check and the 🧐 review too.
            let waitAll = body["wait"] as? String == "all"
            let wait = body["wait"] as? Bool == true || waitAll
            let done = DispatchSemaphore(value: 0)
            var out: [String: Any] = ["ok": true]
            // `google: true` — the query 🔽 → would Google, and its URL; opens
            // nothing unless `open: true` (2026-10-25).
            if body["google"] as? Bool == true {
                DispatchQueue.main.async {
                    self.googleQuestion(text, prompt: text, images: body["images"] as? [String] ?? [],
                                        open: body["open"] as? Bool == true) { q, url in
                        out = ["ok": true, "query": q, "url": url.absoluteString]
                        done.signal()
                    }
                }
                _ = done.wait(timeout: .now() + 30)
                return (200, out)
            }
            // `googleToo: true` — 🔼 ↓'s question (2026-11-11): the answer as ever,
            // and `query` / `url` / `queryMs` from the process beside it; opens the
            // browser only with `open: true`.
            let googleToo = body["googleToo"] as? Bool == true
            let asked = CFAbsoluteTimeGetCurrent()
            var googledOut: [String: Any] = [:]
            if googleToo { QuickAsk.shared.warmSearch() }
            DispatchQueue.main.async {
                // `images: [path]` and `followUp: true` — a prompt's pictures, and a
                // question asked over the ⚡ answer on screen (2026-10-15).
                self.askQuick(text, images: body["images"] as? [String] ?? [],
                              followUp: body["followUp"] as? Bool == true,
                              google: googleToo, openGoogle: body["open"] as? Bool == true,
                              googled: { q, url in
                    googledOut = ["query": q, "url": url.absoluteString,
                                  "queryMs": Int((CFAbsoluteTimeGetCurrent() - asked) * 1000)]
                }, done: { answer, error, first, total in
                    out = ["ok": answer != nil, "answer": answer ?? NSNull(), "error": error ?? NSNull(),
                           "firstWordMs": first.map { Int($0 * 1000) } ?? NSNull(), "totalMs": Int(total * 1000),
                           "model": QuickAsk.shared.model,
                           "frame": ReplyPanel.frame.map { ["x": $0.minX, "y": $0.minY, "w": $0.width, "h": $0.height] } ?? NSNull()]
                    if !waitAll { done.signal() }
                }, checked: { web, review in
                    guard waitAll else { return }
                    out["web"] = web ?? NSNull()
                    out["review"] = review ?? NSNull()
                    out["shown"] = ReplyPanel.shown ?? NSNull()
                    done.signal()
                })
            }
            guard wait else { return (200, ["ok": true, "asked": text]) }
            let limit = QuickAsk.timeout + (waitAll ? QuickAsk.checkTimeout + QuickAsk.reviewTimeout : 0) + 5
            guard done.wait(timeout: .now() + limit) == .success else {
                return (504, ["ok": false, "error": "no answer"])
            }
            return (200, DispatchQueue.main.sync { out.merging(googledOut) { a, _ in a } })
        }
        picker.onTestWisprHook = { [weak self] path, body in
            guard let self else { return (503, ["ok": false, "error": "gone"]) }
            switch path {
            case "/test/mic-hang":
                // `{"opens": n}`: the next n `MicRecorder.start(to:)` calls never
                // return (they wait without touching CoreAudio) — the microphone
                // that does not open, at a desk. `{"opens": 0}` puts it back; a
                // call already hanging stays hung until the app quits.
                if let n = body["opens"] as? Int { MicRecorder.hangOpensForTest = max(0, n) }
                var out: [String: Any] = ["ok": true, "micHang": MicRecorder.hangOpensForTest]
                DispatchQueue.main.sync { out["micLanes"] = self.source.micLanes }
                return (200, out)
            case "/test/wispr-wedge":
                // `{"miss": true}` counts one *row made, mic never opened* (the
                // threshold'th one restarts his REAL Wispr once the relay is quiet);
                // `{"opened": true}` resets; `{"clearCooldown": true}` forgets the
                // last restart. Answers `GET /test/state.wisprWedge`.
                var out: [String: Any] = [:]
                DispatchQueue.main.sync {
                    if body["clearCooldown"] as? Bool == true { WisprWedge.clearCooldownForTest() }
                    if body["opened"] as? Bool == true { WisprWedge.noteMicOpened() }
                    if body["miss"] as? Bool == true { WisprWedge.noteMissedMic(row: 0) }
                    out = WisprWedge.describe()
                }
                out["ok"] = true
                return (200, out)
            case "/test/wispr-proc":
                // Batch 4: the quit without a signal — his real Wispr is never touched.
                if body["fakeExit"] as? Bool == true {
                    var out: [String: Any] = [:]
                    DispatchQueue.main.sync { out = self.wisprSource.simulateWisprExit() }
                    return (200, out)
                }
                return WisprProc.handle(body)
            case "/test/wispr-paste":
                // B (2026-09-28): a Wispr ⌘V through the firewall's decision (HK4).
                // `dryClaim` (batch 3): the Q19 claim decides and logs, pastes nothing, for 10 s.
                if body["dryClaim"] as? Bool == true {
                    self.wisprSource.foreignClaimDryUntil = CFAbsoluteTimeGetCurrent() + 10
                }
                var out = self.hotkeys.simulateWisprPaste()
                out["ok"] = true
                return (200, out)
            case "/test/modifiers":
                let keys = (body["keys"] as? [NSNumber])?.map { $0.intValue } ?? []
                let stamped = body["stamped"] as? Bool ?? false
                guard !keys.isEmpty || stamped else { return (400, ["ok": false, "error": "keys: [54, 61]…, or [] with stamped: true"]) }
                let out = HotkeyTap.postTestModifiers(keys: keys, holdMs: (body["holdMs"] as? NSNumber)?.intValue ?? 500,
                                                      stamped: stamped)
                return (out["ok"] as? Bool == true ? 200 : 400, out)
            default:   // /test/wispr-chord
                if let mute = body["mute"] as? Bool {
                    HotkeyTap.muteWisprChords(for: mute ? ((body["seconds"] as? NSNumber)?.doubleValue ?? 600) : 0)
                    Log.info("🧪 POST /test/wispr-chord — Wispr's chords \(mute ? "muted" : "live again")")
                }
                let post = body["post"] as? String ?? "none"
                let verb = body["state"] as? String ?? "none"
                guard ["on", "off", "toggle", "cancel", "none"].contains(post),
                      ["start", "stop", "cancel", "none"].contains(verb) else {
                    return (400, ["ok": false, "error": "post: on｜off｜cancel｜none, state: start｜stop｜cancel｜none"])
                }
                var out: [String: Any] = [:]
                DispatchQueue.main.sync { out = self.wisprSource.testChord(post: post, state: verb) }
                out["ok"] = true
                return (200, out)
            }
        }
        // Async: the pop-up's tracking loop holds main until it closes itself.
        picker.onTestEngineMenu = { [weak self] body in
            DispatchQueue.main.async {
                let frame = NSScreen.screens.first?.frame ?? .zero
                let x = (body["x"] as? NSNumber)?.doubleValue ?? Double(frame.maxX - 420)
                let y = (body["y"] as? NSNumber)?.doubleValue ?? Double(frame.maxY - 40)
                let secs = min(max((body["seconds"] as? NSNumber)?.doubleValue ?? 3, 0.5), 10)
                self?.status.popEngineMenuForTest(appearance: body["appearance"] as? String,
                                                  seconds: secs, at: NSPoint(x: x, y: y),
                                                  main: (body["menu"] as? String) == "main")
            }
        }
        picker.onTestPasteHint = { [weak self] in
            DispatchQueue.main.async { self?.pasteHint.pulse(reason: "POST /test/paste-hint") }
        }
        // `POST /test/whisper {"kill"|"stop"|"cont"|"restart": true}` — the
        // helper on demand: dead, hung, resumed, replaced (test-plan gap G4).
        picker.onTestWhisper = { [weak self] body in
            guard let self else { return [:] }
            var did: [String] = []
            if body["kill"] as? Bool == true, self.whisperSource.signalHelper(SIGKILL) { did.append("SIGKILL") }
            if body["stop"] as? Bool == true, self.whisperSource.signalHelper(SIGSTOP) { did.append("SIGSTOP") }
            if body["cont"] as? Bool == true, self.whisperSource.signalHelper(SIGCONT) { did.append("SIGCONT") }
            if body["restart"] as? Bool == true {
                DispatchQueue.main.async { self.whisperSource.restartHelper() }
                did.append("restart")
            }
            // `{"model": "<repo id or folder>"}` — the Engine list's model pick (2026-10-03).
            if let model = body["model"] as? String {
                DispatchQueue.main.sync { self.pickWhisperModel(model, from: "POST /test/whisper") }
                did.append("model")
            }
            if !did.isEmpty { Log.info("🧪 /test/whisper: \(did.joined(separator: ", "))") }
            Thread.sleep(forTimeInterval: 0.15)
            var out = self.whisperSource.describe()
            out["did"] = did
            return out
        }
        // `POST /test/eleven {...}` — the ElevenLabs fault switch (gap G3):
        // `{"fail":"429|429x2|500|401|422|timeout|transport|unreadable|empty",
        //   "delayMs":n, "once":true, "scope":"final|correction|any", "lang":{"code":"it","p":0.3},
        //   "live":"drop|never-open|error:<type>"}` or `{"clear":true}`.
        picker.onTestEleven = { body in
            if body["clear"] as? Bool == true {
                ElevenLabsSource.fault = nil
                ElevenLabsLive.fault = nil
            } else {
                if let fail = body["fail"] as? String {
                    ElevenLabsSource.fault = ElevenLabsSource.Fault(
                        spec: fail, delayMs: (body["delayMs"] as? Int) ?? 0,
                        once: (body["once"] as? Bool) ?? true,
                        lang: (body["lang"] as? [String: Any]).flatMap { l in
                            (l["code"] as? String).map { ($0, (l["p"] as? Double) ?? 0.3) } },
                        scope: (body["scope"] as? String) ?? "final")
                } else if let l = body["lang"] as? [String: Any], let code = l["code"] as? String {
                    ElevenLabsSource.fault = ElevenLabsSource.Fault(spec: "lang", delayMs: 0, once: (body["once"] as? Bool) ?? true,
                                                                    lang: (code, (l["p"] as? Double) ?? 0.3),
                                                                    scope: (body["scope"] as? String) ?? "final")
                }
                if let live = body["live"] as? String { ElevenLabsLive.fault = live }
            }
            Log.info("🧪 /test/eleven: batch \(ElevenLabsSource.fault?.describe() ?? "none"), live \(ElevenLabsLive.fault ?? "none")")
            let batch: Any = ElevenLabsSource.fault?.describe() ?? NSNull()
            let live: Any = ElevenLabsLive.fault ?? NSNull()
            return ["fault": batch, "live": live]
        }
        picker.onTestLocalFallback = { [weak self] wav, words in
            let done = DispatchSemaphore(value: 0)
            var answer: [String: Any] = ["ok": false, "error": "no words"]
            DispatchQueue.main.async {
                guard let self else { done.signal(); return }
                let url = URL(fileURLWithPath: wav)
                let seconds = Double((try? FileManager.default.attributesOfItem(atPath: wav)[.size] as? Int) ?? 0) / 32000
                let t0 = Date()
                self.forceLocalWords = words
                self.transcribeLocally(wav: url, duration: seconds, standingInFor: "a test") { r in
                    self.forceLocalWords = false
                    if let r {
                        answer = ["ok": true, "text": r.text, "via": r.via, "engine": r.engine,
                                  "warning": r.warning ?? "", "seconds": Date().timeIntervalSince(t0),
                                  // The local word timings (2026-10-04) — what `ShotMarker.place`
                                  // would be handed; `evals/test_local_marker_place.py` feeds
                                  // them back through `/test/shot-marker`.
                                  "words": (r.words ?? []).map { ["text": $0.text, "start": $0.start, "end": $0.end] }]
                    }
                    done.signal()
                }
            }
            _ = done.wait(timeout: .now() + 180)
            return answer
        }
        picker.onTestLiveCaption = { [weak self] body in
            DispatchQueue.main.async {
                guard let self else { return }
                if let on = body["on"] as? Bool { self.overlay.setLiveCaptionOpen(on) }
                // The band's dodge, without moving the real mouse (2026-09-28).
                if body.keys.contains("pointer") {
                    let p = body["pointer"] as? [String: Any]
                    self.overlay.liveCaption.testPointer = p.flatMap { p in
                        guard let x = (p["x"] as? NSNumber)?.doubleValue, let y = (p["y"] as? NSNumber)?.doubleValue else { return nil }
                        return NSPoint(x: x, y: y)
                    }
                }
                if let text = body["text"] as? String {
                    self.overlay.setLiveCaptionOpen(true)
                    self.overlay.setLiveCaption(text, partial: (body["partial"] as? String) ?? "",
                                                gentle: (body["gentle"] as? Bool) ?? false)
                }
            }
        }
        picker.onTestCancelDictation = { [weak self] in
            DispatchQueue.main.async {
                _ = self?.cancelDictationInFlight(reason: "POST /test/cancel")
            }
        }
        picker.onTestTranscriptGuard = { [weak self] body in
            var out: [String: Any] = [:]
            if let on = body["on"] as? Bool { TranscriptGuard.isOn = on }
            out["on"] = TranscriptGuard.isOn
            guard let text = body["text"] as? String else { return out }
            // **The engine's two callbacks, in their order, on a real WAV**: the
            // hold, the real local model and the delivery; only the microphone and
            // the engine are not there.
            if let wav = body["replay"] as? String {
                let asLocal = body["local"] as? Bool ?? false
                guard let self, !self.listening, !self.settling, !self.source.isRecording,
                      asLocal || self.source !== self.whisperSource else {
                    out["error"] = "a sentence is in flight, or the engine is the local model"
                    return out
                }
                let copy = FileManager.default.temporaryDirectory.appendingPathComponent("guard-replay-\(UUID().uuidString).wav")
                do { try FileManager.default.copyItem(at: URL(fileURLWithPath: wav), to: copy) } catch {
                    out["error"] = "\(error)"
                    return out
                }
                self.testSkipsCorpus = true
                self.deliverGuarded(DictationResult(
                    text: text, language: nil, audio: copy,
                    duration: (body["duration"] as? NSNumber)?.doubleValue ?? 0,
                    engine: asLocal ? "whisper-local" : "wispr-flow", warning: nil, delivery: .route,
                    via: asLocal ? "local-whisper" : "wispr-history",
                    markersInAudio: false, engineLabel: WisprFlowSource.engineLabel))
                self.dictationEnded(.delivered)
                out["replayed"] = true
                return out
            }
            let held = DictationResult(text: text, language: nil, audio: nil,
                                       duration: (body["duration"] as? NSNumber)?.doubleValue ?? 0,
                                       engine: "wispr-flow", warning: nil, delivery: .route, via: "wispr-history",
                                       markersInAudio: false, engineLabel: "")
            let v = TranscriptGuard.judge(held)
            out["verdict"] = v?.why ?? NSNull()
            guard let v else { return out }
            if case .wholeTake = v { out["shape"] = "whole" } else { out["shape"] = "run" }
            var retry: DictationResult?
            if let t = body["retry"] as? String {
                retry = DictationResult(text: t, language: nil, audio: nil, duration: held.duration, engine: "whisper-local",
                                        warning: nil, delivery: .route, via: "local-forced", markersInAudio: true, engineLabel: "")
            }
            let r = TranscriptGuard.resolve(held, retry: retry)
            out["outcome"] = r.outcome
            out["sent"] = r.sentence.text
            out["via"] = r.sentence.via
            return out
        }
        // 🐋 Orca at a desk (2026-11-19): `enabled` (written to the defaults —
        // the caller puts it back), `panes`, `front`, `sessions`, `resolve`,
        // and `{"tty", "text"}` — a delivery to that pane as a latched sentence
        // would make it, the binding left as it is (the reply pop-up's ☠️ path).
        picker.onTestOrca = { [weak self] body in
            guard let self = self else { return [:] }
            var answer: [String: Any] = [:]
            if let on = body["enabled"] as? Bool { OrcaBridge.enabled = on }
            answer["enabled"] = OrcaBridge.enabled
            answer["installed"] = OrcaBridge.installed
            answer["running"] = OrcaBridge.app != nil
            let describe = { (p: OrcaBridge.Pane) -> [String: Any] in
                ["handle": p.handle, "tty": p.tty ?? "", "title": p.title ?? "", "path": p.worktreePath]
            }
            if body["panes"] as? Bool == true { answer["panes"] = OrcaBridge.panes().map(describe) }
            if body["front"] as? Bool == true { answer["front"] = OrcaBridge.frontPane().map(describe) ?? NSNull() }
            if body["sessions"] as? Bool == true {
                answer["orcaTitles"] = OrcaBridge.liveTitles()
                answer["sessions"] = TerminalBinding.activeAgentSessions().map {
                    ["tty": $0.tty, "directory": $0.directory, "title": $0.title ?? "", "busy": $0.busy]
                }
            }
            let describeTarget = { (t: TerminalBinding.Target) -> [String: Any] in
                ["address": t.address, "app": t.appName, "label": t.label, "folder": t.folder ?? "",
                 "title": t.title ?? "", "guarded": t.isGuarded, "owner": t.owner?.token ?? ""]
            }
            if let tty = body["resolve"] as? String {
                answer["resolved"] = self.terminal.resolve(tty: tty).map(describeTarget) ?? NSNull()
            }
            if let tty = body["tty"] as? String, let text = body["text"] as? String {
                guard let target = self.terminal.resolve(tty: tty) else {
                    answer["outcome"] = "no terminal on \(tty)"
                    return answer
                }
                switch self.terminal.deliver(text, to: target) {
                case .delivered: answer["outcome"] = "delivered"
                case .noTarget: answer["outcome"] = "noTarget"
                case .targetGone(let why): answer["outcome"] = "targetGone: \(why)"
                case .wouldRunAsShell(let c): answer["outcome"] = "wouldRunAsShell: \(c)"
                case .failed(let why): answer["outcome"] = "failed: \(why)"
                case .heldTooLong(let why): answer["outcome"] = "heldTooLong: \(why)"
                }
            }
            return answer
        }
        picker.onTestLocalAuto = { [weak self] body in
            guard let self else { return ["error": "gone"] }
            if let on = body["on"] as? Bool { self.setAutoLocal(on, from: "POST /test/local-auto") }
            // 2026-09-29: the next closes' budget / local ETA, forced; null clears.
            if body.keys.contains("budget") { self.testBudget = (body["budget"] as? NSNumber)?.doubleValue }
            if body.keys.contains("localEta") { self.testLocalEta = (body["localEta"] as? NSNumber)?.doubleValue }
            if let down = body["wisprDown"] as? Bool { self.testWisprDown = down }
            // 2026-10-19: read as offline / online; null = the real network again.
            if body.keys.contains("offline") { Connectivity.shared.forced = body["offline"] as? Bool }
            // Item 4 (batch 4): Wispr's process read as this many seconds old; null clears.
            if body.keys.contains("wisprAge") { self.testWisprAge = (body["wisprAge"] as? NSNumber)?.doubleValue }
            if let fake = body["fakeLaunch"] as? Bool {
                self.testFakeWisprLaunch = fake
                if !fake { self.wisprLaunchedAt = nil }
            }
            return ["localAuto": self.describeAutoLocal()]
        }
        picker.onTestLocalNow = { [weak self] in
            DispatchQueue.main.async { self?.transcribeLocallyNow(from: "POST /test/local-now") }
        }
        picker.onTestRecover = { [weak self] in
            // The listener's thread; everything this touches is the main queue's.
            DispatchQueue.main.async { self?.recoverCancelledDictation() }
        }
        status.isRecoverable = { [weak self] in
            guard let kept = self?.cancelledAudio else { return false }
            return FileManager.default.fileExists(atPath: kept.url.path)
        }
        // The *Close Wispr Scratchpad* row went from the menu on 2026-09-14
        // (Victor: *"sterge!"*) — the window is closed by
        // `closeScratchpadAfterwards` and the idle sweep already, so the row was
        // a button for a job the app does for itself. See `StatusItem`.
        // **On main, like the toggle two lines down.** It was not, and the
        // asymmetry is the whole bug: the tap dispatches globally, so cancelling
        // reached `RelayWindow.layoutContent` → `NSWindow.setFrame` on
        // `com.apple.root.default-qos` and AppKit trapped. Crash log
        // 2026-08-29 11:04:40, EXC_BREAKPOINT, one frame under
        // `cancelLocalRecording`.
        // **⬅️ — the forward button held and the mouse flicked left** (and the
        // wheel held, with Logi gestures off) — and since 2026-09-12 it throws a
        // **Wispr Flow** dictation away too, through the same one call the ✕ and
        // the menu row make. Victor's ask: the gesture that abandons a sentence
        // must not depend on which app happens to be hearing it. Local behaviour
        // is untouched — `cancelDictationInFlight` tries `localRecording` first.
        // **At rest it asks a ⚡ quick question** (2026-10-09, Victor: *"the key
        // to bind it to. I think forward and left"*): with nothing to cancel —
        // no microphone, no words in flight, no held panel — the flick opens a
        // clean sentence for `QuickAsk`. An answer still coming is cancelled.
        hotkeys.onLocalCancel = { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                // **☎️ In a Claude Desktop voice call it ends the voice, not the chat**
                // (2026-12-11, `ClaudeVoice.silence`): no Walkie sentence can be open then.
                if ClaudeVoice.shared.isBusy, !(self.listening || self.source.isRecording) {
                    Log.info("☎️ 🔼 ← during the Claude Desktop call — its voice stops")
                    DispatchQueue.global(qos: .userInitiated).async { ClaudeVoice.shared.silence() }
                    return
                }
                if self.cancelSentenceOrPanel(reason: "⬅️ a cancel flick (🔼 ←)") { return }
                if QuickAsk.shared.cancel() {
                    Log.info("⚡ 🔼 ← while the quick answer was coming — dropped")
                    ReplyPanel.close()
                    self.overlay.flash("🗑️ Cancelled", duration: 1.5)
                    return
                }
                guard !self.source.phase.isWaitingForWords else { return }
                self.openQuickQuestion(by: "🔼 ← at rest")
            }
        }
        // ⚡ without the mouse (2026-11-25): Victor Mac' DJI Link ×2 → `POST
        // /question/toggle`. At rest the question 🔼 ← opens; over it, 🔼's end.
        picker.onQuestionToggle = { [weak self] in
            guard let self else { return QuestionToggle.answer(.refuse("Walkie Talkie is quitting")) }
            let open = self.listening || self.source.isRecording
            let verdict = QuestionToggle.decide(open: open, quick: self.quickAsk,
                                                wordsInFlight: self.source.phase.isWaitingForWords,
                                                blocked: open ? nil : self.startBlocker())
            switch verdict {
            case .start: self.openQuickQuestion(by: "POST /question/toggle (DJI Link ×2) at rest")
            case .end:
                Log.info("⚡ POST /question/toggle (DJI Link ×2) over the ⚡ question — it ends, as 🔼 ends it")
                self.endDictation()
            case .refuse(let why): Log.info("⚡ POST /question/toggle refused — \(why)")
            }
            return QuestionToggle.answer(verdict)
        }
        // 🔽 ← with a microphone open (2026-10-21): 🔼 ←'s cancel, never its
        // ⚡ question — the tap only raises this mid-sentence. A sentence that
        // ended on the way here: nothing.
        hotkeys.onBackCancel = { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                if self.cancelSentenceOrPanel(reason: "⬅️ a cancel flick (🔽 ←)") { return }
                Log.info("🔽 ← — nothing left to cancel")
            }
        }
        // The DJI transmitter's Link button (2026-11-13): this app's voice panel, on / off —
        // **and in a "Hey Claude" call, Claude's microphone off / on** (2026-12-14,
        // `ClaudeVoice.toggleMute`): the call stays, Claude stops hearing the room.
        // **2026-12-15: Walkie hears Link itself** (Victor Mac no longer seizes the receiver) — in a
        // call Link leaves voice mode, the next Link resumes it in the same chat
        // (`ClaudeVoice.linkPress`); nothing mutes the microphone.
        hotkeys.onDjiButton = {
            if !ClaudeVoice.shared.linkPress() { VoiceDialog.shared.toggle() }
        }
        // **2026-12-15: Link ×2 = the ⚡ quick question**, as it was in Victor Mac (2026-11-25) —
        // the device mute it was here is gone: *"nu e de niciun interes să opresc … microfonul"*.
        hotkeys.onDjiDouble = { [weak self] in
            DispatchQueue.main.async { _ = self?.picker.onQuestionToggle?() }
        }
        MicMuteHUD.shared.start()
        // The bare 🔽 while the voice panel is up: a picture for the voice.
        hotkeys.onVoiceShot = { cursor in
            DispatchQueue.main.async { VoiceDialog.shared.look(at: cursor, why: "🔽") }
        }
        VoiceDialog.shared.onChange = { [weak self] on in self?.hotkeys.voiceDialogOn = on }
        DjiButton.watch()
        // `onWisprMaybeStarting` belongs to `WisprFlowSource` now — it is the
        // source that decides what a gesture on the wire means, and it takes the
        // callback in its own initialiser.
        // ⬆️ held, mouse moved down. **No toggle**, exactly as the left-plus-wheel
        // chord it replaces: the gesture is made while pointing at the terminal he
        // means, and making it twice means "again", never "let go".
        hotkeys.onGestureBind = { [weak self] in self?.bindFrontmostTerminal(toggle: false) != nil }
        // **Bind, then talk to what was bound** — see `HotkeyTap.onGestureBindAndDictate`.
        //
        // In that order and only in that order: the destination is latched when
        // the microphone closes, but everything a dictation opens with — the
        // context frame, the highlight probe, the chip's own destination row —
        // is read at the start, and a sentence that opened unbound and was bound
        // a beat later would have gathered all of it against the wrong session.
        //
        // `toggle: false`, like the plain bind: this gesture means *point at
        // this one*, never *let go of it*. A frontmost window nothing can be
        // bound to leaves the dictation unstarted rather than opening one aimed
        // at the caret, because the gesture named a terminal and there is not
        // one — and the bind's own flash has already said so.
        // **`bindFrontmostTerminal` must NOT be called on the main thread** — it
        // hops to main itself, with `sync`, so a caller already there traps:
        // `BUG IN CLIENT OF LIBDISPATCH: dispatch_sync called on queue already
        // owned by current thread`, `EXC_BREAKPOINT`, the app gone. That is what
        // this closure did for one build (2026-09-14, twice in a minute): the
        // tap hands it over on `DispatchQueue.global()` — which is exactly the
        // thread it wants — and wrapping the body in `main.async` threw that
        // away. `onGestureBind` one line up is the shape to copy: it calls
        // straight through. Only `startDictation` goes to main.
        hotkeys.onGestureBindAndDictate = { [weak self] in
            guard let self = self else { return }
            guard self.bindFrontmostTerminal(toggle: false) != nil else { return }
            DispatchQueue.main.async { self.startDictation(noContext: true) }
        }
        // ⬇️ held on the **back** button, mouse moved down. **The same call the
        // menu's Disconnect row makes**, so the gesture cannot end up meaning
        // something subtly other than the row that documents it — including the
        // chip's burst, which is the only thing on screen that says it happened.
        hotkeys.onGestureUnbind = { [weak self] in self?.unbindTerminal() }
        // **The end of a drag is when a highlight is finished** — see
        // `HotkeyTap.onSelectionDragEnded`. On `selectionQueue`, which is the
        // watcher's own serial queue, so the probe and the poll can never be
        // reading and filing at the same time.
        hotkeys.onSelectionDragEnded = { [weak self] in
            guard AutoAttach.isOn(.selection) else { return }
            self?.selectionQueue.async { self?.probeSelectionAfterDrag() }
        }
        status.onBind = { [weak self] in
            // Off the main thread: `bindFrontmostTerminal` asks it for the front
            // app with `main.sync`, and a menu action arrives already on main.
            DispatchQueue.global().async { [weak self] in _ = self?.bindFrontmostTerminal() }
        }
        status.frontIsBindable = { [weak self] in self?.hotkeys.frontIsBindable ?? false }
        startWatchingFrontApp()

        // **The model is brought up at launch again** (2026-09-06, Victor's ask),
        // and the actual load is at the end of this method.
        //
        // It has been both ways. Lazy loading was argued from memory: since
        // 2026-08-26 the relay starts at **login** and sits there all day, so
        // eager weights mean 2.5 GB of unified memory held from breakfast for a
        // dictation that may not come until the afternoon — on a Mac whose GPU
        // memory is also what the training demos run in. What that costs is the
        // other side of the trade, and it is charged to the one moment that
        // cannot absorb it: the first sentence of the day waits ten seconds
        // between the wheel and the microphone. Held memory is a number in
        // Activity Monitor; ten seconds mid-gesture is the app being broken in
        // front of a room. The memory loses.
        syncLocalCapture()
        overlay.onPromptResolved = { [weak self] send, edited in
            self?.releaseHeld(send: send, edited: edited)
        }
        overlay.onRefreshBound = { [weak self] in self?.refreshBoundTitle() }

        // **While a screen recording runs the shutter is its stop** (2026-10-23,
        // Victor: *"butonul de back apăsat simplu nu mai face poză și oprește
        // înregistrarea … Trebuie să fie ușor să opresc … să fac poză în timpul
        // unui film nu prea are tare sens"*) — 🔽, ⌃P and the Wheel-mode Return
        // alike. `film` is main's, so the question is asked there.
        hotkeys.onScreenshot = { [weak self] cursor in
            DispatchQueue.main.async {
                guard let self else { return }
                if self.film != nil {
                    Log.info("🎥 the shutter while a screen recording runs — it stops the recording, no picture")
                    self.toggleFilm()
                    return
                }
                DispatchQueue.global().async { self.plusOneShot(cursor: cursor) }
            }
        }
        hotkeys.onPlainToPrompt = { [weak self] cursor in
            DispatchQueue.main.async { self?.promotePlainToPrompt(cursor: cursor) }
        }
        hotkeys.onPlainRefused = { [weak self] what in self?.warnPlain(what) }
        hotkeys.onAreaShot = { [weak self] anchor, at in self?.areaShot(from: anchor, at: at) }
        // **Wheel held and turned over the ring: the next halo** (2026-09-20).
        // The ring itself changing is the feedback; the chip's flash names it,
        // because nine of them are hard to tell apart in the corner of an eye.
        // Same preferences the menu's destination rows read, so the tick
        // follows on the next open.
        // **The dial writes, and it writes the destination's row** (2026-09-21):
        // it turns only while the ring is up, so what kind of dictation is on
        // screen is known, and the turn is a decision about *that* kind.
        hotkeys.onHaloDial = { [weak self] step in
            guard let self = self else { return }
            // Nil over a sentence that wears the dust: nothing changes, nothing is said (2026-12-04).
            guard let landed = self.caretHalo.dialStyle(by: step) else { return }
            self.overlay.flash("✨ \(landed.menuTitle) · \(self.caretHalo.destination.title)", duration: 4)
        }
        // **fn+F9 / fn+F7 (Q10) step the halo outside a dictation, and preview it on his
        // own voice for six seconds** (2026-09-20, late) — the same cycle as
        // the wheel, plus the preview, which the wheel does not need because
        // the ring is already up. **Preview and nothing else since
        // 2026-09-21** (*"F7, F9 rămân doar de preview așa"*): they are how he
        // browses the list, and browsing must not rewrite any of the three
        // destinations' picks. `cycleStyle` draws without saving.
        hotkeys.onHaloStep = { [weak self] step in
            guard let self = self else { return }
            MilkDropHalo.optionsOverride = nil
            let landed = self.caretHalo.cycleStyle(by: step)
            // Logged since 2026-10-09: *"make sure that fn+F7 and F9 look through
            // the gallery"* — until then a step left no trace to check it by.
            Log.info("✨ ⌘/fn+F\(step > 0 ? 9 : 7) — the gallery steps to \(landed.rawValue) (\(landed.title))")
            self.overlay.flash("✨ \(landed.menuTitle)", duration: 4)
            // 12 s, not 6 (Victor, 2026-09-23: *"at f7/9 leave the animation 2x longer"*)
            self.caretHalo.preview(seconds: 12)
        }
        // The fluid sliders' Preview button: the same look as F7/F9, without stepping.
        FluidTuner.onPreview = { [weak self] in self?.caretHalo.preview(seconds: 12) }
        // **`POST /test/halo`** — the same two moves from a desk, for him and
        // for an agent alike: `{"style": "milkdrop87"}` or `{"step": 1}`,
        // `"demo": 6` for the preview, `"opts": {"gain": 0.4}` merged over a
        // preset's options for this run. Answers the style now drawn, the
        // destination being worn and what each of the three is set to.
        //
        // **It previews by default and saves only when asked** (2026-09-21):
        // `{"style": …}` draws it for this run, `{"style": …, "for": "bound"}`
        // writes that destination's preference, `{"for": "spawn"}` alone wears
        // that destination's dress. A harness looking at effects has no
        // business leaving Victor's three picks rearranged behind it.
        picker.onTestHalo = { [weak self] body in
            guard let self = self else { return ["error": "gone"] }
            if let opts = body["opts"] as? [String: Any],
               let data = try? JSONSerialization.data(withJSONObject: opts) {
                MilkDropHalo.optionsOverride = String(data: data, encoding: .utf8)
            } else if body["style"] != nil || body["step"] != nil {
                MilkDropHalo.optionsOverride = nil
            }
            let destination = (body["for"] as? String).flatMap(HaloDestination.init(rawValue:))
            if let name = body["style"] as? String {
                guard let style = HaloStyle(rawValue: name) ?? HaloStyle.allCases.first(where: { $0.title.lowercased() == name.lowercased() }) else {
                    return ["error": "no such style: \(name)", "styles": HaloStyle.offered.map { $0.rawValue }]
                }
                if let destination = destination { self.caretHalo.setStyle(style, for: destination) }
                else { self.caretHalo.use(style) }
                self.overlay.flash("✨ \(style.menuTitle)", duration: 1.5)
            } else if let step = body["step"] as? Int {
                let landed = self.caretHalo.cycleStyle(by: step)
                self.overlay.flash("✨ \(landed.menuTitle)", duration: 4)
            } else if let destination = destination {
                self.caretHalo.setDestination(destination)
            }
            if let demo = body["demo"] as? Double, demo > 0 { self.caretHalo.preview(seconds: min(demo, 60)) }
            return ["ok": true, "style": self.caretHalo.style.rawValue, "title": self.caretHalo.style.title,
                    "destination": self.caretHalo.destination.rawValue,
                    "picks": Dictionary(uniqueKeysWithValues: HaloDestination.allCases.map {
                        ($0.rawValue, HaloStyle.current(for: $0).rawValue) }),
                    "opts": MilkDropHalo.optionsOverride ?? "", "styles": HaloStyle.offered.map { $0.rawValue }]
        }
        // One line per selection, in the app's own log: how many frames the box
        // was actually drawn in, and the longest it went without one. It took a
        // bug report to ask that question the first time.
        CropSelectionOverlay.log = { Log.info($0) }
        // The ⌃Escape posted to Wispr Flow is not his Esc: it must neither end
        // the box he is framing nor be eaten on its way to Wispr (2026-11-03).
        CropSelectionOverlay.ownEventStamp = HotkeyTap.backButtonStamp
        // Main, because it touches the overlay's own state; and `async`, because
        // this arrives on the tap thread mid-gesture.
        hotkeys.onAreaEnd = { DispatchQueue.main.async { CropSelectionOverlay.endDrag() } }
        // **The corner hints get out of a crop's way** (2026-10-09, Victor: *"if
        // my mouse while dragging gets into the area … occupied by the other
        // controls like hints … you should just hide those"*). A crop swallows
        // every drag before any window sees it, so the chip's own mouse monitors
        // — the hint bar's only news of the pointer — heard nothing, and the bar
        // sat under the box he was drawing. Already on main.
        hotkeys.onAreaMoved = { [weak self] in self?.overlay.pointerMovedUnseen() }
        hotkeys.onAreaFilm = { [weak self] corner in
            DispatchQueue.main.async { self?.filmTheBoxUnderTheWheel(cornerCG: corner) }
        }
        hotkeys.onAreaFilmRefused = { [weak self] in
            DispatchQueue.main.async { self?.overlay.flash("🎬 Not while the box is locked — film it before locking", duration: 3) }
        }
        hotkeys.onTrackpadHints = { [weak self] on in self?.overlay.setTrackpadHints(on) }
        // With no Logitech mouse the corner bar speaks trackpad (2026-10-20).
        MouseDevices.watch { [weak self] logi in self?.overlay.setNoMouse(!logi) }
        CropSelectionOverlay.onAwaitingDestination = { [weak self] parked in
            self?.hotkeys.areaAwaitingDestination = parked
        }
        // The corner bar draws the mouse while a crop is up (2026-10-07).
        CropSelectionOverlay.onPhase = { [weak self] phase in
            let hint: GestureHintBar.CropPhase?
            switch phase {
            case .selecting: hint = .selecting
            case .locked: hint = .locked
            case .parked: hint = .parked
            case .drawing: hint = .drawing
            case .done: hint = nil
            }
            guard let self else { return }
            // 🔽 ↑ films the box only while it is still being dragged.
            self.hotkeys.areaBoxLocked = hint == .locked
            self.overlay.setCropPhase(hint)
        }
        // ⌘⌃X — the local model, now (2026-09-28). The tap hands it over on main.
        hotkeys.onLocalNow = { [weak self] in self?.transcribeLocallyNow(from: "⌘⌃X") }
        hotkeys.onReplyCopy = { [weak self] in self?.copyReplySelection() }
        hotkeys.onReplySend = { [weak self] in self?.sendReplySelection() }
        hotkeys.onLocalToggle = { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                // **A start whose stop is already queued behind it is not
                // opened** (2026-09-26, TL21) — see `HotkeyTap.takeToggle`.
                if self.toggleCoalescedByStall() { return }
                self.toggleDictation()
            }
        }
        hotkeys.onForwardRight = { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                if self.toggleCoalescedByStall() { return }
                if !self.listening, !self.source.isRecording, let tty = ReplyPanel.ttyUnderPointer {
                    return self.replyBack(to: tty)
                }
                if !self.listening, !self.source.isRecording, ReplyPanel.quickUnderPointer {
                    return self.askFollowUp()
                }
                self.toggleDictation(flipsDestination: true)
            }
        }
        // ⬆️ held, mouse moved up — **dictate at a session that does not exist
        // yet.** A gesture of its own, where from 2026-09-05 it was the wheel
        // clicked twice converting a dictation already in flight: the wheel had
        // one press to spend and no working hold, so the second click was the
        // only spare gesture on it. This button has four directions, so the spawn
        // gets one outright and needs nothing to reinterpret.
        //
        // The context shot is taken at the press like every other dictation's.
        // `deferContext` went with the wheel: it existed because the wheel's
        // *release* was the moment the picture wanted — the screen his finger had
        // left, before a second click could land — and a gesture that ends with
        // the mouse already moved has no such moment.
        hotkeys.onGestureSpawn = { [weak self] in
            DispatchQueue.main.async {
                guard let self = self else { return }
                // **Mid-sentence, the gesture converts instead of doing nothing**
                // (2026-09-22) — see `convertDictationToSpawn`. At rest it opens a
                // spawn dictation as it always has.
                if self.listening {
                    // **A caret sentence converts too** (2026-10-04, reverses Q7);
                    // one already a spawn gets the folder menu again (2026-10-05).
                    self.convertDictationToSpawn()
                    return
                }
                self.startDictation(spawn: true)
            }
        }
        // ── Only reachable with *Use Logi Gestures* off ─────────────────────
        // **The bare wheel at rest** — distinct from the toggle above because its
        // press is only half a verdict: a second click on its heels turns the
        // dictation into a spawn, so the context shot waits for the release
        // (`onWheelRelease`) and pictures the screen his finger left.
        hotkeys.onWheelDictate = { [weak self] in
            DispatchQueue.main.async { self?.startDictation(deferContext: true) }
        }
        // **The wheel clicked a second time: convert the dictation to a spawn.**
        // Same recording, same words — only the destination changes: the terminal
        // it opens in does not exist yet, so the folder menu is offered exactly
        // as at a fresh spawn press.
        // **The same double click made at rest** — nothing bound, no dictation
        // to convert, so this one *opens* one that is a spawn from its first
        // sample. `startLocalRecording(spawn:)` is the whole implementation:
        // `spawnPending` is set before the `hasDestination` (gone 2026-11-22) gate is read, which
        // is exactly how a spawn is allowed through the gate a bare dictation is
        // not — see its doc comment. `deferContext` is on for the same reason it
        // is on the bare wheel: the picture wanted is the screen his finger
        // *left*, so the second click's release is what asks for it.
        hotkeys.onWheelIdleDoubleSpawn = { [weak self] in
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard !self.listening else { return }
                self.startDictation(spawn: true, deferContext: true)
            }
        }
        hotkeys.onWheelDoubleSpawn = { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                // Nothing to convert: the first click was a bound prompt with
                // nothing bound, which no longer opens (2026-11-22) — so the
                // double click is the spawn it has always meant.
                if !self.convertDictationToSpawn(), !self.listening {
                    self.startDictation(spawn: true, deferContext: true)
                }
            }
        }
        // The deferred context shot's cue — see `onWheelDictate`.
        hotkeys.onWheelRelease = { [weak self] in
            DispatchQueue.main.async {
                guard let self = self, self.contextAtWheelRelease else { return }
                self.contextAtWheelRelease = false
                // Ended under the finger (menu, ⌘⌃D) — no sentence, no picture.
                guard self.listening else { return }
                self.captureContext()
            }
        }
        // The forward side button **clicked** — a dictation at the caret, in
        // every mode and whatever is bound (2026-09-12). Shaped exactly like a
        // spawn dictation, and ending the same way: whichever gesture opened
        // the microphone, closing it is closing it, and the destination was
        // decided at the press.
        //
        // **The bind grace is gone from here.** For three days the click made
        // within five seconds of a bind went to the terminal instead, on the
        // argument that a bind is him naming a precise destination and the
        // caret is the vaguest one. Victor's vocabulary, restated 2026-09-12:
        // *"butonul forward pornește dictare la caret (indiferent dacă e legat
        // ceva); forward + right move: dictare legată"*. The two gestures are
        // the two destinations, and a click that sometimes means the other one
        // is a click he cannot trust. `takeBindGrace` still serves the
        // left-held chord's own dictation.
        // **And it asks about the settle, not only about `listening`** —
        // 2026-09-13's second failure in one line. The first click stopped the
        // microphone; the closing edge came three seconds late; a second click
        // landed inside the settle, where this asked only `listening`, and
        // started a **phantom dictation** whose `gestureSeen` disarmed the first
        // sentence's swallow window. Wispr's ⌘V arrived a second later and landed
        // in the Terminal that happened to be in front, and the chip spent twelve
        // seconds on a dictation that did not exist.
        //
        // A click while the words are in flight is him ending a sentence he has
        // already ended. It is a stop, or it is nothing; it is never a start.
        hotkeys.onPasteToggle = { [weak self] in
            DispatchQueue.main.async { self?.forwardClickToggle() }
        }
        // Right ⌘ ×2 over an open prompt (2026-10-09; right ⌥ ×2 until 10-20) — a stop and only a
        // stop: by the time this hop lands the sentence may have ended, and then
        // nothing starts.
        // **🔽 → over a ⚡ question: end it, and Google it** (2026-10-25) — see
        // `quickGoogle`. The stop is 🔼's (`endDictation`); only where the words
        // go changes.
        hotkeys.onModelToggle = { [weak self] in self?.toggleModelPick() }
        hotkeys.onQuickGoogle = { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.quickAsk, self.listening || self.source.isRecording else { return }
                Log.info("🔎 🔽 → over the ⚡ question — it ends, and goes to Google instead of the reply pop-up")
                self.quickGoogle = true
                self.overlay.flash("🔎 Google", duration: 1.5)
                self.endDictation()
            }
        }
        hotkeys.onKeyboardEndsSentence = { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.listening || self.source.isRecording else { return }
                self.endDictation()
            }
        }
        picker.onBind = { [weak self] in self?.bindFrontmostTerminal() }
        // **Bind a named session** — the restore half of a restart, never a
        // gesture. It skips everything `bindFrontmostTerminal` does *because*
        // somebody pressed something: no toggle (a caller putting a binding back
        // must not find it there and let it go), no bind flight and no flash (an
        // app that has just replaced itself is not announcing a gesture Victor
        // made), and no `wakePointer` — he is not necessarily at the machine.
        //
        // **And not deliberate** (2026-09-26, the test plan's §3.5: TD5, TD6). It
        // was `showBound(bound)`, so a restore landing while he dictated took a
        // caret sentence off the caret (`pasteMode`) and a spawn off its new
        // window (`spawnPending`) — the two take-backs that exist for *his*
        // bind mid-sentence. A restore is nobody pointing at anything.
        picker.onBindTTY = { [weak self] tty, pane, owner in
            guard let self = self,
                  let bound = self.terminal.bind(tty: tty, pane: pane,
                                                 owner: owner.flatMap(TerminalBinding.TTYOwner.init(token:)))
            else { return nil }
            Log.info("📍 re-bound to \(bound.address) by request")
            DispatchQueue.main.async { [weak self] in self?.showBound(bound, deliberate: false) }
            return Self.describe(bound)
        }
        hotkeys.onMouse5Double = { [weak self] in
            guard let self = self else { return }
            // The first click of the pair has already opened the microphone if
            // the local engine is up. Close it: a double click is by definition
            // faster than `MicRecorder.minimumDuration`, so the recording is
            // dropped by the guard there rather than transcribed and sent.
            // On main: the stop draws and moves the sentence; only the bind
            // below needs to be off it.
            DispatchQueue.main.sync { if self.listening { self.endDictation() } }
            _ = self.bindFrontmostTerminal()
        }
        hotkeys.onPromptEnter = { [weak self] in self?.overlay.sendHeldPrompt() }
        hotkeys.onPromptEscape = { [weak self] in self?.overlay.cancelHeldPrompt() }
        picker.onUnbind = { [weak self] in self?.unbindTerminal() }
        picker.describeTarget = { [weak self] in self?.terminal.target.map { Self.describe($0) } }
        // Enters exactly where a real dictation does, so what it exercises is
        // the real path and not a shortcut through it.
        // **The wheel drag, without the wheel** (2026-09-19). Enters at
        // `fileArea`, so the naming, the cut-out, the marker, the attachment and
        // the chip's count all run exactly as they do for his hand; the crop
        // overlay is the only thing skipped, and it is the only part of the
        // gesture a desk cannot drive. Answered synchronously on the listener's
        // thread — the capture is a subprocess either way, and a route that
        // returned before the files existed would be a route nobody can assert
        // against.
        picker.onTestArea = { [weak self] asked, movedTo in
            guard let self = self else { return ["ok": false, "error": "gone"] }
            guard let main = NSScreen.main else { return ["ok": false, "error": "no screen"] }
            // The wheel drag's own refusal (`areaShot`), asked here because this
            // route goes straight to `fileArea`.
            if self.refusesAttachment("✂️ the area crop (test route)") {
                return ["ok": false, "error": "a plain dictation attaches nothing"]
            }
            let rect = asked ?? NSRect(x: main.frame.midX - 400, y: main.frame.midY - 120,
                                       width: 800, height: 240)
            let screen = NSScreen.screens.first { $0.frame.intersects(rect) } ?? main
            let source = WindowContext.describe()
            guard let frame = self.fileArea(rect, on: screen, takenAt: Date(), source: source,
                                            movedTo: movedTo) else {
                return ["ok": false, "error": "area capture failed"]
            }
            var answer: [String: Any] = ["ok": true, "frame": frame,
                                         "handed": ScreenCapture.handover(for: frame)]
            if let zoom = ScreenCapture.zoom(for: frame) { answer["zoom"] = zoom }
            return answer
        }

        // **The pointing click, without the mouse** (2026-12-18) — enters at
        // `filePointClick` like the tap's `onPointClick`; answers the row it filed.
        picker.onTestClick = { [weak self] point in
            guard let self else { return ["ok": false, "error": "gone"] }
            let done = DispatchSemaphore(value: 0)
            var filed: String?
            self.filePointClick(at: point, moment: Date()) { filed = $0; done.signal() }
            _ = done.wait(timeout: .now() + 2)
            return filed.map { ["ok": true, "token": "[\($0)]"] }
                ?? ["ok": false, "error": "not filed — no prompt recording, a plain one, a film, or no picture of that screen"]
        }

        picker.onTestRedacting = { [weak self] on in self?.overlay.setRedacting(on, span: DictationEditor.typical) }
        picker.onTestDictationStart = { [weak self] wallClock, clean in
            guard let self = self else { return }
            if wallClock {
                // The recorder's clock, stood in for by the wall clock. Real
                // enough for a desk: with nothing recording, the two differ only
                // by the microphone's own open, which is the thing not happening.
                self.markerClock = { [weak self] moment in
                    self?.dictationStartedAt.map { moment.timeIntervalSince($0) }
                }
            }
            // **In Replace Wispr it opens a *caret* dictation**, which is the
            // only way the mode's new half — the shutter and the picker, live
            // here since 2026-09-08 — is reachable from a desk. Without this the
            // route falls at `captureContext`'s first gate whenever nothing is
            // bound, which is exactly the state this mode is designed to be used
            // in. It mirrors `startLocalRecording(paste:)`: the flag first,
            // because `hasDestination` (gone 2026-11-22) is what the gates below ask, then the
            // bookkeeping that makes a shot attach rather than fly off on its
            // own, and no context frame and no ⌘C.
            // **`clean`: the plain sentence 🔽 → opens** (2026-10-08) — at the
            // caret, no context frame, every attachment refused until 🔼 → / 🔼 ↑
            // makes it a prompt (`refusesAttachment`).
            if clean { self.hotkeys.ownCleanSentence = true }
            let paste = self.replaceWispr || clean
            if paste {
                self.pasteMode = true
                self.stateLock.lock()
                self.dictationInFlight = true
                self.dictationStartedAt = Date()
                self.pendingShotOffsets = []
                self.stateLock.unlock()
                self.armOrphanFlush()
            } else {
                self.captureContext()
            }
            // **Every AppKit call here is on the main queue, including the chip's
            // destination row.** This closure runs on `ElementPicker`'s listener
            // thread, and `setSpawnDestination` reaches `layoutContent`, which
            // sets a window frame — done off main it took the whole app down with
            // a `SIGTRAP` inside `NSWMWindowCoordinator` the first time this
            // branch ran. The `captureContext` path never had the problem
            // because it does its own hop; this one had to be given one.
            DispatchQueue.main.async {
                if clean {
                    self.cleanSentence = true
                    self.caretPrompt = false
                    self.cleanRedirected = false
                    self.cleanAutoBound = false
                }
                if paste {
                    self.overlay.setSpawnDestination("caret", icon: RelayWindow.pinGlyph)
                }
                self.listening = true
                // **The ten-minute ceiling arms here too**, although this route
                // opens a dictation below `dictationBegan`: a route that skips it
                // is a route the ceiling cannot be watched from a desk on, and
                // this one is the only way to hold a sentence open without
                // talking for ten minutes. With no microphone behind it the
                // ceiling takes its *no recogniser* branch, which is the half
                // this route is honest about.
                self.armDictationCeiling()
                self.syncBorrowedGestures()
                self.overlay.setListening(true)
                self.publishShotCount()
            }
        }
        // A highlight, filed against the dictation in flight without one being
        // made on screen. `fileSelection` is the shared door — this route only
        // supplies the words a `SelectionCapture` read would have returned, so
        // everything downstream of the read is the real thing: the offset from
        // the dictation's zero, the window `WindowContext` names, the frozen
        // slot taking the first one and the extras taking the rest.
        picker.onTestSelection = { [weak self] text in
            guard let self = self else { return nil }
            self.stateLock.lock()
            let opened = self.dictationStartedAt
            self.stateLock.unlock()
            guard let opened = opened else { return nil }
            let offset = Date().timeIntervalSince(opened)
            self.selectionQueue.async {
                self.fileSelection(text, at: offset, opened: opened, announceOnRepeat: false)
            }
            return ["ok": true, "at": Self.envelopeStamp(offset), "chars": text.count]
        }
        picker.onTestDictation = { [weak self] text, words, engine in
            guard let self = self else { return }
            // `VoiceAffect` as `deliver` runs it, for the envelope a real
            // sentence would get (not for the legacy caret line below).
            var said = text
            var words = words
            self.pendingAffect = nil
            if !self.replaceWispr, !words.isEmpty {
                let a = self.applyingAffect(text: said, words: words, hops: nil, language: nil)
                said = a.text
                words = a.words ?? words
                self.pendingAffect = a.report
            }
            let text = self.resolvingMarkers(said, words: words.isEmpty ? nil : words)
            // **It goes to the caret when that is where a real one would go.**
            // The route's whole claim is that a fabricated transcript enters
            // exactly where a spoken one does, and after 2026-09-08 that stopped
            // being true for Replace Wispr: the caret path now builds an envelope
            // of its own (`caretLine`), and routing the test straight into `send`
            // meant the one branch that had just grown a shape nobody could look
            // at was also the one branch no test could reach.
            //
            // `replaceWispr` (the mode) rather than `pasteMode` (this sentence's
            // destination): nothing has opened a microphone here, so there is no
            // sentence in flight to have decided anything.
            guard !self.replaceWispr else {
                let line = self.caretLine(words: text)
                // Consumed here the way `stopLocalRecording` consumes it, so a
                // route that opened a caret dictation does not leave the flag —
                // and with it `hasDestination` (gone 2026-11-22) — standing after the words land.
                self.pasteMode = false
                DispatchQueue.main.async {
                    self.listening = false
                    self.syncBorrowedGestures()
                    self.overlay.setListening(false)
                    self.overlay.setSpawnDestination(nil)
                    self.overlay.clearSelection()
                    // Recorded here for the same reason the spoken caret path
                    // records: no outbox line is written, so without this the
                    // one route a desk can drive leaves nothing for
                    // `/test/state` to assert on. `via: "test"` says the words
                    // came from nowhere.
                    self.recordDelivery(via: "test", kind: .route, to: "caret")
                    self.pasteText(line)
                    // As the spoken caret path does, so the desk sees it too.
                    self.pasteHint.pulse(reason: "a caret sentence has just landed (test)")
                }
                return
            }
            // The last read of the sentence, exactly as `stopLocalRecording`
            // makes it — otherwise the one part of the watcher that only runs at
            // the close is the one part no route can reach.
            self.finalSelectionRead {
                // As `deliver` sets it for a real sentence; `send` takes it.
                if let engine = engine { self.pendingEngine = engine }
                self.pendingHeard = self.heardLine(via: "test", engineLabel: engine ?? "")
                self.send(kind: "dictation", text: text, app: "test")
            }
        }
        // The spawn's transcript, entering where a spoken one does — with the
        // destination armed first, exactly as the ⇧-wheel press arms it.
        picker.onTestSpawn = { [weak self] text in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spawnPending = true
                self.send(kind: "dictation", text: text, app: "test")
            }
        }
        // The folder menu on its own — the one stretch of the spawn gesture no
        // fabricated transcript passes through. `spawnPending` is armed with it,
        // since the pick is refused without it and refusing is exactly what is
        // being checked here.
        // A row of the spawn menu's *Active Terminals* (or a folder's sessions)
        // clicked — `redirectSpawn`, the one stretch of 🔼 ↑ a desk cannot click.
        picker.onTestSpawnPick = { [weak self] tty in
            var out: [String: Any] = ["ok": false, "error": "no spawn pending"]
            DispatchQueue.main.sync {
                guard let self, self.spawnPending else { return }
                self.redirectSpawn(toTTY: tty)
                out = ["ok": true, "tty": tty]
            }
            return out
        }
        picker.onTestSpawnFolders = { [weak self] in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spawnPending = true
                self.offerSpawnFolders()
            }
        }
        picker.onTestReplaceWispr = { [weak self] on in
            DispatchQueue.main.async { self?.setReplaceWispr(on) }
        }
        // In the middle of the screen the pointer happens to be on, rather than
        // at the pointer: nothing at a desk moves the mouse, and a panel drawn
        // under a cursor parked in a corner is one shoved back onto the screen
        // by its own edge clamp.
        picker.onTestResumeSession = { [weak self] session, directory in
            self?.resumeSession(session, in: directory)
        }
        picker.onTestRebindPanel = { [weak self] query in
            DispatchQueue.main.async {
                guard let self = self else { return }
                let area = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
                self.status.showRebindPanel(at: NSPoint(x: area.midX, y: area.midY + 200),
                                            query: query)
            }
        }
        // One mouse gesture, posted as the chord Options+ makes for it. The names
        // come from `HotkeyTap`'s own table, so the refusal cannot list a
        // vocabulary the tap does not have.
        picker.onTestGestureNames = hotkeys.gestureNames
        // **`{"direct": true}`** (batch 4): the gesture's own handler, no chord on
        // the wire — for a desk whose screen is locked (Secure Input hides every
        // posted key from the tap). Only the dictation toggles.
        picker.onTestGestureDirect = { [weak self] name in
            guard let self else { return nil }
            var out: [String: Any]?
            DispatchQueue.main.sync {
                switch name {
                case "forward-right":
                    if !self.toggleCoalescedByStall() { self.toggleDictation(flipsDestination: true) }
                    out = ["direct": "toggleDictation"]
                case "forward-click":
                    self.forwardClickToggle()
                    out = ["direct": "forwardClickToggle"]
                case "forward-down":
                    self.hotkeys.onGestureKamikaze?()
                    out = ["direct": "onGestureKamikaze"]
                case "forward-up" where self.listening:
                    self.convertDictationToSpawn()
                    out = ["direct": "convertDictationToSpawn"]
                // 🧠 The model mark of a recording prompt (2026-11-22), with what it left.
                case "back-right" where self.listening:
                    self.toggleModelPick()
                    out = ["direct": "toggleModelPick", "model": self.modelPick?.label ?? ""]
                default:
                    out = nil
                }
            }
            if let out { Log.info("🖱️ POST /test/gesture \(name) direct — \(out["direct"] ?? "")() called, no chord posted") }
            return out
        }
        picker.onTestGesture = { [weak self] name in
            guard let posted = self?.hotkeys.postGesture(name) else { return nil }
            var out: [String: Any] = ["posted": posted.label, "gesture": name, "what": posted.what]
            // A chord posted while Secure Input / the lock screen hides keys
            // reaches no tap (2026-09-28: the 07:07 posts that "started nothing").
            if let hidden = HotkeyTap.keyboardHidden() { out["hidden"] = hidden; out["warning"] = "keys are hidden from every event tap — this chord will not be seen" }
            return out
        }
        // **Everything an assertion needs, read on the main thread.** The chip's
        // rows and the halo's state are AppKit's, and this closure runs on the
        // listener queue — the same asymmetry that took the app down with a
        // `SIGTRAP` the first time `setSpawnDestination` was called from here
        // (see `onTestDictationStart`). The hop is a wait rather than a callback
        // because an HTTP reply has to carry the answer; two seconds is far past
        // anything a main thread doing this app's work could be busy with, and a
        // timeout answers with what it has rather than hanging the listener.
        picker.describeState = { [weak self] in
            guard let self else { return [:] }
            // **Nothing is described while the app is leaving** (2026-10-26): the
            // restart gate polls this through the quit, and a snapshot taken
            // mid-teardown is what crashed the 12:47 instance (`respond`).
            if self.terminating { return ["ok": false, "quitting": true, "quitPending": false, "busy": false] }
            let box = StateBox()
            let done = DispatchSemaphore(value: 0)
            DispatchQueue.main.async {
                box.value = self.stateSnapshot()
                done.signal()
            }
            guard done.wait(timeout: .now() + 2) == .success else {
                return ["ok": false, "error": "the main thread did not answer in 2 s"]
            }
            return box.value
        }
        // **The sink is not wired into any real dictation** (2026-09-13) and must
        // not be until the loop has measured which of the two timing hypotheses
        // holds — see `WisprSink`. These four are the whole of its surface.
        picker.onTestSink = { [weak self] command in
            // **The sink may not take the keyboard during a Scratchpad
            // dictation** (2026-09-14). The `bound` scenario opens the sink and
            // makes it key, and in Scratchpad mode that dictation never came
            // back: the row stayed non-terminal through the whole 30 s capture
            // and the relay reported *No words came back*. Wispr appears to
            // choose its target from the key window, and a test instrument
            // holding it while the Scratchpad chord is down is a test measuring
            // itself. Refused with a sentence rather than obeyed, because the
            // failure it produces looks exactly like Wispr being broken.
            if command == .key, let self {
                let box = StateBox()
                let done = DispatchSemaphore(value: 0)
                DispatchQueue.main.async {
                    box.value = ["scratchpad": self.wisprSource.startedMode == .scratchpad
                                    && (self.wisprSource.isRecording || self.wisprSource.capturing)]
                    done.signal()
                }
                _ = done.wait(timeout: .now() + 2)
                if box.value["scratchpad"] as? Bool == true {
                    return ["error": "a Scratchpad dictation is in flight — the sink may not take the key window, "
                            + "because Wispr chooses its target from it and the sentence would be lost",
                            "wrapMode": "scratchpad"]
                }
            }
            DispatchQueue.main.async {
                switch command {
                case .open:    WisprSink.shared.open()
                case .close:   WisprSink.shared.close()
                case .key:     WisprSink.shared.becomeKey()
                case .restore: WisprSink.shared.restoreFocus()
                }
            }
            return nil
        }
        picker.onTestSinkClear = { DispatchQueue.main.async { WisprSink.shared.clear() } }
        picker.describeSink = {
            let box = StateBox()
            let done = DispatchSemaphore(value: 0)
            DispatchQueue.main.async {
                box.value = WisprSink.shared.describe()
                done.signal()
            }
            guard done.wait(timeout: .now() + 2) == .success else {
                return ["ok": false, "error": "the main thread did not answer in 2 s"]
            }
            return box.value
        }
        // The Gesture Guide from a desk (`POST /test/about`, the About panel's
        // route — the guide replaced it on 2026-11-12), answering the size it came
        // up at and whether its page loaded. Hops to main: it builds AppKit views.
        picker.onPermissionsChanged = { [weak self] in self?.status.applyPermissionsRow() }
        picker.onTestAbout = { [weak self] in
            guard self != nil else { return ["shown": false] }
            var out: [String: Any] = [:]
            DispatchQueue.main.sync { out = GestureGuide.describe() }
            return out
        }
        picker.onPickEngine = { [weak self] id in
            DispatchQueue.main.sync { self?.setEngine(id) }
        }
        picker.describeEngine = { [weak self] in
            guard let self else { return [:] }
            var out: [String: Any] = ["source": self.source.name,
                                      // The menu's own word for the same fact,
                                      // so a test can assert the pick landed
                                      // without matching a display name.
                                      "engine": self.engineId,
                                      // The Engine list's Wispr row, as the
                                      // menu would build it now
                                      // (`WT_WISPR_ENGINE`, 2026-09-28).
                                      "wisprRowShown": self.status.wisprRowShown,
                                      "ready": self.source.isReady,
                                      "wrapWispr": self.wisprSource.wrapWispr,
                                      // **And how**, not only whether — a wrap
                                      // that quietly fell back to the sink is
                                      // exactly what nobody notices.
                                      "wrapMode": self.wisprSource.wrapMode.rawValue,
                                      "wrapWhy": self.wisprSource.wrapReason,
                                      "scratchpadChord": HotkeyTap.scratchpadChord()
                                          .map(String.init).joined(separator: "+")]
            // **Which microphone, for the same reason `engine` is here**: the
            // chip's `Listening(🎙️/E)...` and the menu's tick are both read off
            // `InputDevice.resolve()`, and a harness that could not ask the
            // question would have to photograph a menu to answer it.
            out["mic"] = ["chosen": InputDevice.chosenId,
                          "override": InputDevice.testOverride ?? NSNull(),
                          "resolved": InputDevice.resolve().known?.id ?? "",
                          "device": InputDevice.currentLabel(),
                          "glyph": InputDevice.currentGlyph(),
                          "available": InputDevice.availableIds().sorted(),
                          "mark": Self.mark(engine: self.engineId),
                          // The menu's own rows, read back off AppKit — see
                          // `StatusItem.micRowsForTest`.
                          "rows": self.status.micRowsForTest()]
            out["whisper"] = self.whisperSource.describe()
            // The Engine list's model rows as the menu would draw them now (2026-10-03).
            out["whisperModels"] = StatusItem.whisperModelRows(engineId: self.engineId)
            // The whole Engine list, rebuilt on main as the menu would draw it.
            var rows: [[String: Any]] = []
            if Thread.isMainThread { rows = self.status.engineRowsForTest() }
            else { DispatchQueue.main.sync { rows = self.status.engineRowsForTest() } }
            out["engineRows"] = rows
            out["whisperModelSelected"] = WhisperModels.selected
            out["whisperModelPending"] = self.whisperModelPending
            // Wispr's own shortcut table (C, W-C7): Q9 is coherent only while
            // Wispr's `ptt` is off Walkie's right ⌘⌥ (54+61) — 61+60 since Q23.
            // `wisprStandalone` is always true since Q9 step 2 (2026-09-28: the
            // flag is gone); kept in the answer for the scripts that read it.
            let shortcuts = HotkeyTap.wisprShortcuts()
            out["wisprShortcuts"] = shortcuts
            out["wisprStandalone"] = true
            out["wisprPttCoherent"] = shortcuts["ptt"].map { $0 != "54+61" } ?? NSNull()
            out["elevenlabs"] = (self.source === self.elevenLiveSource ? self.elevenLiveSource : self.elevenSource).describe()
            return out
        }

        // **Ask for every grant at launch, not at the first press** (2026-10-26).
        // On a fresh Mac the app came up silent: Accessibility missing (no tap),
        // the microphone never requested (no dictation), Screen Recording never
        // requested (black shots) — and nothing on screen said so until the
        // first gesture failed. The three system dialogs are modal and queue up,
        // so one pass here puts the app in all three lists while Victor is
        // looking at it. Each is a no-op once granted; a refusal is only ever
        // reported, never re-asked (macOS asks once). Skipped under the photo
        // run, which is a second, unsigned process that must not be listed.
        if !RelayWindow.shooting { requestGrantsAtLaunch() }
        // What is held, in one log line — read without asking (`Permissions`).
        if !RelayWindow.shooting { Permissions.logAtLaunch() }
        let trusted = AXIsProcessTrusted()
        // **No tap while shooting the state pages** (2026-10-21). The photo run
        // is a second process beside the installed app — `SingleInstance` never
        // matches it (no bundle id, another executable) — and a tap created later
        // sits at the head of the session's chain: for the ~27 s of a shoot, every
        // side-button gesture went to the debug copy, which recorded him with its
        // own engine on windows parked off-screen while the real app saw nothing.
        // Victor, 17:07: *"I was pressing the dictation and had to restart"*.
        let tapped = RelayWindow.shooting ? false : hotkeys.start()
        // **The firewall proves itself** — at launch, and after every wake, the
        // two moments a tap is most likely to be enabled and dead. A dead tap
        // under an always-on drop is not a dead hotkey, it is Wispr's next
        // sentence landing in his document, so the alarm goes on the screen.
        if tapped { tapArmed("launch") }
        if !RelayWindow.shooting { watchPermissions(tapped: tapped) }
        // **And who macOS thinks is asking.** On 2026-09-21 the app went entirely
        // dead — no hotkey, no gesture — while the Accessibility checkbox beside a
        // row called "Walkie Talkie" was still ticked, and this line said only
        // `trusted=false`, which reads as *Victor has not granted it yet*. The
        // truth was that a bundle assembled by two concurrent builds had lost its
        // `Info.plist`, so the process had **no bundle identifier at all** and TCC
        // was attributing it to its executable path, as a second application with
        // none of the grants. `bundle=` is the whole diagnosis in one word: if it
        // is not `ro.victorrentea.wispr-relay`, no checkbox anywhere will help and
        // the fix is `./build-app.sh`, not System Settings.
        Log.info("accessibility trusted=\(trusted) eventTap=\(tapped) bundle=\(Bundle.main.bundleIdentifier ?? "<none>")")
        startListeningForSnapshots()
        routeSIGTERMThroughQuit()
        launchTail()
    }

    /// The canary and its observers — once, whenever the tap first exists
    /// (at launch, or later when Accessibility is granted while running).
    private var tapObserved = false
    /// Alive only while Accessibility is missing — `waitForAccessibility`.
    fileprivate var accessibilityWait: Timer?
    fileprivate func tapArmed(_ why: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in self?.canary(why) }
        guard !tapObserved else { return }
        tapObserved = true
        do {
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { self?.canary("wake") }
            }
            // **And whenever the keyboard can have come back** (2026-09-28): the
            // screens waking, the session becoming active again, the lock screen
            // going away. The 07:06 "dead tap" was a lock screen hiding every
            // key from every tap until 07:13:54 — see `HotkeyTap.keyboardHidden`.
            for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
                NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] n in
                    let why = n.name == NSWorkspace.screensDidWakeNotification ? "screens woke" : "session active"
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { self?.canary(why) }
                }
            }
            DistributedNotificationCenter.default().addObserver(
                forName: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { self?.canary("unlock") }
            }
        }
    }

    /// The rest of `applicationDidFinishLaunching`, below the tap.
    private func launchTail() {
        // The chip's `Listening...` bar fills on speech, not on elapsed time —
        // see `RelayWindow.listenWarmth`. This is the whole of the wiring: the
        // overlay pulls the number when it wants it and never learns what a
        // recorder is.
        overlay.voicedSeconds = { [weak self] in self?.source.meter.voicedSeconds ?? 0 }
        // The same seam, one row down: how many frames the recording has written
        // so far. Asked when the row is about to be drawn — see
        // `ScreenFilm.frameCount` for why it counts what is on disk rather than
        // what was captured.

        picker.start()
        // The same seam the chip's warmth ramp is fed through one line up, and
        // the same reason: the ring lights on his voice, and which recorder is
        // holding the microphone is this delegate's business, not its own.
        caretHalo.level = { [weak self] in self?.liveMeter?.level ?? 0 }
        // And it asks a second question of the same recorder, because the drop
        // arrow is triggered by silence rather than by volume — see
        // `MicRecorder.quietSeconds` for why that is not read off `level`.
        caretHalo.quietSeconds = { [weak self] in self?.liveMeter?.quietSeconds ?? 0 }
        // **And the samples themselves** (2026-09-20), for the halos ported
        // from the `voice-halo` page, which deform on the shape of a syllable
        // and not only on its loudness. Nil while no meter is running —
        // `/test/dictation/start` opens no microphone — so the effect idles on
        // its own wave rather than on a stale buffer.
        caretHalo.samples = { [weak self] in self?.liveMeter?.recentSamples }
        // The corner's wheel starts as the pointer's dust arrives (2026-11-16).
        caretHalo.onCornerFlight = { [weak self] arrives in self?.cornerTunnel.notBefore = arrives }
        // …or rather it *is* that dust: the corner draws nothing while it turns there.
        // The wheel turns until the text is in: keystrokes, a new window, the caret's paste.
        cornerTunnel.stillDelivering = { [weak self] in
            guard let self else { return false }
            return self.panelsComing > 0 || self.deliveriesInFlight > 0 || self.spawnsInFlight > 0 || self.caretLanding != 0
        }
        // ⏸ **A sentence waiting for a question to be answered** (2026-11-25,
        // `DialogGate`): said once, when the wait starts. It goes by itself.
        TerminalBinding.onDialogHold = { [weak self] tty, held in
            guard held else { return }
            DispatchQueue.main.async {
                Log.info("⏸ \(tty): the flash says a question is open")
                self?.overlay.flash(DialogGate.held, duration: 6)
            }
        }
        cornerTunnel.standIn = (adopt: { [weak self] in self?.caretHalo.adoptCornerOrbit() ?? false },
                                end: { [weak self] in self?.caretHalo.endCornerOrbit() })
        edgeDust.samples = { [weak self] in self?.liveMeter?.recentSamples }
        // The edge stays while anything of the sentence is on its way: its words,
        // its held panel, its keystrokes, its new window.
        edgeDust.stillPending = { [weak self] in
            guard let self else { return false }
            return self.settling || self.panelsComing > 0 || self.deliveriesInFlight > 0 || self.spawnsInFlight > 0
                || self.spawnPending || self.overlay.sentPromptFrame != nil || self.caretLanding != 0
        }
        // **The ⚡ question's edge stays while its reply pop-up is being written** (2026-11-20;
        // *until it is closed* until 2026-11-24): through the transcription, the answer, 🌐, 😠
        // and every 🪏 more — then it drains out by itself (`EdgeDust.questionHolds`).
        edgeDust.holds = { edge in
            EdgeDust.questionHolds(edge, shown: ReplyPanel.quickShown, writing: ReplyPanel.liveOpen)
        }
        ReplyPanel.onClosed = { [weak self] in
            // A follow-up (🔼 → over it) closes the pop-up and opens the next question at
            // once — that sentence takes the edge back; only a close with nothing after it ends it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                guard let self, !self.listening, !self.source.isRecording, !ReplyPanel.quickShown else { return }
                self.edgeDust.release(.left, why: "the ⚡ reply pop-up is closed")
            }
        }
        // The F7/F9 preview listens to the room rather than to a clip — a meter
        // of its own, so it never touches a dictation's recorder.
        caretHalo.previewMic = MicRecorder()

        // **The ring covers Wispr Flow's dictations too, since 2026-09-11.**
        // Replace Wispr is off most days, and with it off Wispr Flow is what he
        // dictates into everywhere — *"în orice context în care dictez … că este
        // la cursor, peste tot"*. A beacon dark for the commonest dictation of
        // the day is worth nothing on the rare one, so there is no gate: not on
        // the tick, not on a binding.
        //
        // The relay opens its own microphone alongside Wispr's for the length of
        // it, because the ring breathes on `level` and a CoreAudio boolean only
        // knows *open* or *closed* — and since 2026-09-12 that session writes the
        // WAV the corpus is built from. See `WisprFlowSource`.
        wireDictationSource()

        // **And Wispr's microphone is watched whichever engine is wired up**,
        // for the back button's stop — see `wisprMic`. Read from the tap
        // thread, where the sample is the only thing cheap enough to ask.
        wisprMic.start()
        // **…and by the source itself, for the ring** (2026-09-21). Same fact,
        // a second subscriber, because the two want it in two different ways:
        // `wisprMic` is sampled by the tap and reports nothing, while the
        // source's own watch drives `edge(_:measured:)` and therefore
        // `hearingChanged`, which is what raises the halo. Its `start()` used
        // to be reached only through `prepare()` — i.e. only when Wispr was the
        // wired engine — and that was the whole of *"nu intră Walkie să
        // deseneze"*: a dictation started any way other than the tap's two
        // chords had no witness at all. See `WisprFlowSource.watchMicrophone`.
        wisprSource.watchMicrophone()
        hotkeys.wisprMicIsOpen = { [weak self] in self?.wisprMic.sampleIsRunningInput() ?? false }
        // **A refused gesture has to say so**, or it is indistinguishable from a
        // gesture the mouse dropped — and the one thing he would then do is make
        // it again, harder. Raised on the tap thread; the hop is here because
        // the tap may not touch AppKit.
        hotkeys.onEngineBusy = { [weak self] why in
            DispatchQueue.main.async { self?.overlay.flash("⚠️ \(why)", duration: 5) }
        }
        // The bare 🔽 ended the plain dictation: the words go in clean, then
        // Return — see `submitAfterClean`. 🔽 → and 🔽 ↓ stop it without one
        // (2026-10-07; 🔽 → asked for it 2026-10-05 → 10-07).
        hotkeys.onBackSubmit = { [weak self] in
            DispatchQueue.main.async { self?.submitAfterClean = true }
        }
        // **The back click on the Engine, when the Engine is not Wispr**
        // (2026-09-25) — see `HotkeyTap.onCleanToggle`. `onPasteToggle`'s shape:
        // a stop while this clean sentence is open, nothing while its words are
        // in flight, a start otherwise; never a stop of the forward click's
        // sentence, which the tap has already refused.
        hotkeys.onCleanToggle = { [weak self] in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if self.listening || self.source.isRecording {
                    if self.cleanSentence { self.endDictation() }
                } else if self.settling || self.source.phase.isWaitingForWords, let why = self.queueRefusal() {
                    Log.info("⬅️ back click while the words are still in flight — nothing to start, nothing to stop (\(why))")
                    self.hotkeys.notePlainStartRefused()   // C: the next 🔽 → is this one's stop
                    if why.hasPrefix("two sentences") {
                        self.overlay.flash("⏳ Two sentences in flight — wait for one to land", duration: 3)
                    }
                } else {
                    Log.info("🧼 a plain dictation (🔽 / 🔽 →) on \(self.source.name) — clean words at the caret, nothing added")
                    self.startDictation(paste: true, clean: true)
                    // C: a start the blocker refused leaves the toggle where it was.
                    if !self.listening, !self.speculative, !self.source.isRecording { self.hotkeys.notePlainStartRefused() }
                    else { self.bindClaudeInFront() }
                }
            }
        }
        // **Held right ⌘⌥ on the Engine, when the Engine is not Wispr**
        // (2026-09-25) — see `HotkeyTap.onCleanHold`. The back click's clean
        // sentence, held: the press starts it (never over another sentence), the
        // release ends it, and a key under the pair — or a tap too short to
        // have been speech — throws it away without a word on the chip.
        hotkeys.onCleanHold = { [weak self] edge in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch edge {
                case .press:
                    guard !self.listening, !self.source.isRecording, !self.speculative,
                          (!self.settling && !self.source.phase.isWaitingForWords) || self.queueRefusal() == nil else {
                        Log.info("🧼 right ⌘⌥ while another sentence is open or in flight — left alone")
                        if self.source === self.wisprSource, self.settling || self.source.phase.isWaitingForWords {
                            self.overlay.flash("⏳ Wispr Flow takes one sentence at a time", duration: 3)
                        }
                        return
                    }
                    // **Q21 (2026-09-28): on Engine = Wispr the hold was the local
                    // model's** — fn ⌃ Space under a held ⌘⌥ is ignored by Wispr.
                    // **Since 2026-09-29 the hold is Wispr's** (Victor: *"it should
                    // use the same engine for transcription everywhere"*) when Wispr
                    // has right ⌘⌥ + F19 as a hands-free shortcut; without it, Q21.
                    if self.source === self.wisprSource {
                        if HotkeyTap.heldPairChordIsConfigured {
                            self.wisprSource.startUnderHeldPair = true
                        } else {
                            self.borrowEngine(self.whisperSource, for: "right ⌘⌥ held on Engine = Wispr (Q21 — Wispr has no right ⌘⌥ + F19 hands-free shortcut)")
                        }
                    }
                    Log.info("🧼 a plain dictation (right ⌘⌥ held) on \(self.source.name) — clean words at the caret, nothing added")
                    self.cleanHoldAt = CFAbsoluteTimeGetCurrent()
                    self.startDictation(paste: true, clean: true)
                    self.wisprSource.startUnderHeldPair = false
                    if !self.listening, !self.speculative, !self.source.isRecording { self.returnBorrowedEngine("the start was refused") }
                case .release, .shortcut:
                    guard self.cleanHoldAt > 0 else { return }
                    let held = CFAbsoluteTimeGetCurrent() - self.cleanHoldAt
                    self.cleanHoldAt = 0
                    guard self.cleanSentence else { return }
                    if edge == .shortcut || held < Self.cleanHoldFloor {
                        self.cancelDictationInFlight(reason: edge == .shortcut
                            ? "right ⌘⌥ was a shortcut"
                            : String(format: "right ⌘⌥ tapped (%.2f s) — too short to be speech", held),
                                                     quiet: true)
                    } else {
                        self.endDictation()
                    }
                }
            }
        }
        // **A chord this app posts for a gesture has to announce itself**
        // (2026-09-18) — the tap filters its own posts out of the keyboard
        // branch, so without this a 🔽 → dictation reaches `WisprState` through
        // no witness at all and the ⚡ ring never goes up for it. See
        // `HotkeyTap.onWisprRawChord`. Wired to `wisprSource` and not to
        // `source`: the flick posts Wispr's chord whichever engine is live.
        hotkeys.onWisprRawChord = { [weak self] closing in
            DispatchQueue.main.async { self?.wisprSource.noteRawChord(closing: closing) }
        }
        hotkeys.onWisprRawStop = { [weak self] in self?.wisprSource.rawStop() }
        // …and watched for the length of one, so the arm cannot be left
        // standing over a sentence that ended some other way.
        hotkeys.onWisprRawGesture = { [weak self] armed in
            // …and parked on disk with it, so a restart in the middle of that
            // sentence does not take the stop out from under his thumb — see
            // `Relaunch.stashBackStop`.
            Relaunch.stashBackStop(armed: armed)
            DispatchQueue.main.async { self?.watchBackStop(armed) }
        }
        restoreBackStopAfterRestart()

        // The ring's panel is built here rather than on the first dictation —
        // see `CaretHalo.prewarm`.
        caretHalo.prewarm()
        // …and from here on nothing of its may stand at the pointer between
        // sentences — see `CaretHalo.startIdleSweep` (2026-09-15).
        caretHalo.startIdleSweep()
        // The heads converge on the receiving caret, which only the outline's
        // reads can name (2026-10-13).
        focusFrame.onCaret = { [weak self] caret in self?.caretHalo.headsAt = caret }
        focusFrame.onNoCaret = { [weak self] spot in self?.caretHalo.noCaretAt = spot }

        // Nothing is bound yet, and a marker left by a relay that was killed
        // rather than quit would claim otherwise until the first bind.
        Outbox.publishBound(tty: nil)
        // …unless this launch *is* the restart, in which case the instance that
        // asked for it left the tty it was pointed at behind — see `Relaunch`.
        // After `picker.start()`, so the loopback is already up: a bind that
        // takes a couple of seconds of `osascript` must not be the thing holding
        // the control surface closed.
        if let tty = Relaunch.takePendingBinding() {
            Log.info("↻ restarted — putting the binding to \(tty) back")
            restoreBinding(tty: tty)
        }
        Log.info("ready — label \(SessionLabel.value), outbox at \(Outbox.outboxURL.path)")
        CrashAgent.checkAtLaunch()
        Log.info("voice corpus at \(VoiceCorpus.root.path)")

        // **The model comes up here, at launch, not on the first gesture.**
        // Loading it lazily meant the first dictation of the day paid ten
        // seconds for the weights, and paid them in the worst place available:
        // between Victor deciding to talk and the microphone opening. The relay
        // is a login item that is up before he is, so the same ten seconds cost
        // nothing at all when they are spent here — by the time the first ⌘⌃B
        // happens the helper has been warm for minutes.
        //
        // What it buys back is the whole `Preparing…` state, which no longer
        // exists on the chip: a wait nobody is waiting on does not need to be
        // narrated. `startWhisper` stays idempotent and the two gestures still
        // call it, so a load that *failed* here — no `mlx_whisper`, most likely —
        // is retried at the next bind rather than leaving the relay deaf until
        // it is restarted.
        //
        // Not while shooting the state pages: `RELAY_SHOOT` draws every view and
        // quits, and 1.5 GB of weights is a long detour to take for a picture.
        // **The weights are no longer loaded at launch** (2026-09-12). They were,
        // so the first dictation of the day cost nothing — and there is no first
        // local dictation of the day any more: Wispr Flow is the source, and 1.5
        // GB resident for a fallback nobody reaches is 1.5 GB of a laptop that is
        // not this app's to spend. `startDictation` brings it up on demand when
        // the local source is selected.

        // **And the spawn menu's *Workspace ›* listing**, in the background: the
        // ~9 s walk is free here and would otherwise leave the first spawn after
        // a launch saying `Looking…` — see `WorkspaceFolders`.
        if ProcessInfo.processInfo.environment["RELAY_SHOOT"] == nil { WorkspaceFolders.refreshIfStale() }

        if ProcessInfo.processInfo.environment["RELAY_DEMO"] == "1" { runDemo() }
        // Photograph every state and quit — see `OverlayStates`, and
        // `docs/shoot-overlay-states.sh`, which is what actually runs this.
        if let dir = ProcessInfo.processInfo.environment["RELAY_SHOOT"] {
            OverlayStates.shoot(overlay: overlay, into: dir)
        }
        // The `CaptureEffect` tryout — see `CaptureEffects.swift`. Fires once,
        // on the whole app's normal running state, so Victor can watch all
        // six live without anything else being disturbed. WALKIE_EFFECT_ONLY
        // / _REPS / _SPEED narrow that to "replay #1, 3 times, 1.5x slower".
        if ProcessInfo.processInfo.environment["WALKIE_EFFECT_DEMO"] == "1" {
            let env = ProcessInfo.processInfo.environment
            let only = env["WALKIE_EFFECT_ONLY"].flatMap { CaptureEffect(rawValue: $0) }
            let reps = env["WALKIE_EFFECT_REPS"].flatMap { Int($0) } ?? 3
            let speed = env["WALKIE_EFFECT_SPEED"].flatMap { Double($0) } ?? 1.0
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                CaptureEffectDemo.runOne(only, reps: reps, speed: speed)
            }
        }
    }

    // MARK: - The dictation source

    /// **Wire whichever recogniser is live into the one lifecycle below.**
    ///
    /// Five events and no branches: the source says *a gesture was seen*, *the
    /// microphone is open*, *it closed*, *here are the words*, *it is over*, and
    /// everything this app does about a dictation hangs off those. Which source
    /// produced them is not asked anywhere past this method — see
    /// `DictationSource` for why that is the whole point.
    /// See `HotkeyTap.proveAlive`. The verdict goes to the log either way and to
    /// the overlay only when it is bad.
    ///
    /// **A dead verdict is acted on, not only reported** (2026-09-28). Two
    /// answers: *blind* — Secure Input or the lock screen hides every key from
    /// every tap (`HotkeyTap.keyboardHidden`); nothing to rebuild, so the app
    /// watches for that to end (every 2 s, no synthetic event) and asks again.
    /// *Dead* — no such reason: the tap is torn down and created afresh
    /// (`rebuildTap`) and the canary re-run, backing off 2 / 5 / 10 / 30 s and
    /// then every 30 s, each attempt logged. One heal at a time.
    private func canary(_ why: String) {
        guard !tapHealing else { Log.info("🛡️ canary (\(why)): a heal is already running — it re-checks on its own"); return }
        hotkeys.proveAlive(why) { [weak self] alive in
            guard !alive else { return }
            DispatchQueue.main.async { self?.healTap(why, attempt: 0, since: Date()) }
        }
    }

    private var tapHealing = false
    private static let tapHealBackoff: [Double] = [2, 5, 10, 30]

    private func healTap(_ why: String, attempt: Int, since: Date) {
        // Dead because Accessibility is gone: nothing to rebuild until it is back.
        guard AXIsProcessTrusted() else {
            tapHealing = false
            accessibilityMayHaveChanged("the canary")
            return
        }
        tapHealing = true
        if let hidden = HotkeyTap.keyboardHidden() {
            if attempt == 0 || attempt % 30 == 0 {
                Log.info("🛡️ tap heal (\(why)): waiting — \(hidden); re-checking every 2 s, no event posted")
            }
            // A password prompt in some app is his to see: the gestures and the
            // firewall are off until it lets go. The lock screen is not — nobody
            // is typing into a document behind it.
            if attempt == 0, let holder = HotkeyTap.secureInputHolderName(), holder != "loginwindow" {
                overlay.flash("⌨️ Secure Input is on (\(holder) is in front) — the gestures and the Wispr firewall are blind until it ends", duration: 12)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.healTap(why, attempt: attempt + 1, since: since) }
            return
        }
        // Keys are visible (again). Ask once more before touching anything:
        // the end of a lock is the common way out, and the tap is fine then.
        let rebuildNo = attempt < 0 ? -attempt : 0
        if rebuildNo > 0 { hotkeys.rebuildTap("\(why), attempt \(rebuildNo)") }
        hotkeys.proveAlive(rebuildNo > 0 ? "after rebuild \(rebuildNo)" : "\(why), keys visible") { [weak self] alive in
            DispatchQueue.main.async {
                guard let self else { return }
                if alive {
                    self.tapHealing = false
                    Log.info(String(format: "🛡️ tap heal (%@): alive again after %.1f s, %d rebuild(s)", why, Date().timeIntervalSince(since), rebuildNo))
                    return
                }
                if HotkeyTap.keyboardHidden() != nil {
                    self.healTap(why, attempt: 0, since: since)
                    return
                }
                // The first rebuild at once; then 2 / 5 / 10 / 30 s, and 30 s on.
                let next = rebuildNo + 1
                let delay = rebuildNo == 0 ? 0 : Self.tapHealBackoff[min(rebuildNo - 1, Self.tapHealBackoff.count - 1)]
                Log.error(String(format: "🛡️ tap heal (%@): still dead — rebuild %d in %.0f s", why, next, delay))
                if rebuildNo == 1 {
                    self.overlay.flash("⚠️ the event tap is dead (\(why)) — rebuilding it; Wispr's ⌘V would reach your document meanwhile", duration: 20)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    self?.healTap(why, attempt: -next, since: since)
                }
            }
        }
    }

    /// **The chip does not say `Prompting` over a microphone that has not
    /// opened** (2026-11-22): `MicFailure.openingAfter` into a sentence whose
    /// recorder has not confirmed, the row reads `Opening microphone...` — until
    /// it confirms (`didConfirmOpen`) or the sentence fails at
    /// `MicFailure.openTimeout` with `MicFailure.didNotOpen`.
    private func watchMicOpening() {
        let take = source.take
        DispatchQueue.main.asyncAfter(deadline: .now() + MicFailure.openingAfter) { [weak self] in
            guard let self, self.listening, !self.wisprMicSentence, self.source.isRecording,
                  self.source.take == take, !self.source.micConfirmedOpen else { return }
            Log.error(String(format: "🎙️ the microphone has not opened %.1f s after the gesture — the chip says %@",
                             MicFailure.openingAfter, MicFailure.openingRow))
            self.overlay.setOpening(true, saying: MicFailure.openingRow)
        }
    }

    private func wireDictationSource() {
        source.didMaybeBegin = { [weak self] why in self?.wisprMicSentence = false; self?.dictationMaybeBeginning(why) }
        source.didBegin = { [weak self] in self?.wisprMicSentence = false; self?.dictationBegan(); self?.watchMicOpening() }
        source.didStopListening = { [weak self] in self?.dictationStoppedListening() }
        source.didConfirmOpen = { [weak self] in
            guard let self, self.overlay.opening, !self.wisprMicSentence else { return }
            Log.info("🎙️ the microphone is open — the chip says so now")
            self.overlay.setOpening(false)
        }
        // **Each answer goes to the sentence it belongs to, in the order spoken**
        // (Q12) — the take the source labels it with, else the live sentence.
        source.didTranscribe = { [weak self] result in
            guard let self else { return }
            self.runAnswer(for: self.sentence(forTake: self.source.answeringTake)) { self.deliverGuarded(result) }
        }
        source.didEnd = { [weak self] end in
            guard let self else { return }
            // A cancel, a take too short to keep, a microphone that never opened:
            // nothing to deliver, nothing to order (Q12).
            var cancel = false
            switch end {
            case .cancelled, .silent: cancel = true
            case .failed(_, let audio, _) where audio == nil: cancel = true
            default: break
            }
            self.runAnswer(for: self.sentence(forTake: self.source.answeringTake), immediate: cancel) {
                self.dictationEnded(end)
            }
        }
        source.didHearLive = { [weak self] committed, partial, gentle in
            self?.overlay.setLiveCaption(committed, partial: partial, gentle: gentle)
        }
        // **The band opens when the sentence's live session is up** (batch 5,
        // TL30), not at the gesture: with no key, or a socket that never
        // opened, it sat open and empty for the whole sentence.
        source.didOpenLive = { [weak self] in
            guard let self, self.listening, self.source.isRecording, self.source.streamsLive else { return }
            self.overlay.setLiveCaptionOpen(true)
        }
        source.prepare()
        // The back click follows the Engine (2026-09-25) — see
        // `HotkeyTap.onCleanToggle`. **On Wispr too since 2026-10-20** (Victor:
        // *"every time Wispr Flow hangs, we fall back to the local model … in any
        // path we ever use Wispr Flow"*): the raw hands-free toggle was a sentence
        // the relay did not own — no start gates, no 3 s mic watch, no
        // `holdOwnTake`, no `verifyStopTook`, and at 12 s with no row its WAV was
        // thrown away (10-18 20:39:36, 10-20 12:14:52). As a relay sentence it has
        // every one of them. A sentence on Wispr's own chord still stops with it.
        hotkeys.backUsesOwnEngine = true
        // **Wispr Flow is wired whichever engine is picked** (2026-09-22): the
        // firewall in `HotkeyTap` drops its paste for every sentence, including
        // one Victor starts with Wispr's own chord while the engine is
        // ElevenLabs, so its words have to come through here or nowhere. The
        // same five handlers, and the same routing — **the motivating case is
        // app1 in front with the relay bound to terminal 2: Wispr must not
        // insert into app1, the words go to terminal 2** — so a hand-started
        // sentence follows the binding exactly as a relay-started one, and
        // goes to the caret only when nothing is bound. When Wispr *is* the
        // engine this repeats the generic wiring above, harmlessly.
        // Assigned after the generic five, so when Wispr *is* the engine these
        // win — and `wisprMicSentence` is **whose gesture it was, not whose
        // microphone** (2026-09-22, an hour after the line above said the
        // opposite). With Wispr picked as the Engine every ⌘⌃D / 🔼 sentence
        // came through here and wore Mosaic; the up gesture opened a new claude
        // under Wispr's dress and Victor said so from the projector (*"am făcut
        // gestul de sus … Mosaic … trebuie Sparks"*). Mosaic is the raw chord's:
        // 🔽 → and his own keyboard, `relayStarted == false`. A sentence the
        // relay started wears its destination's dress whichever recogniser
        // hears it, the way the chip's `(W)` is the only thing that says which.
        wisprSource.didMaybeBegin = { [weak self] why in
            guard let self else { return }
            self.wisprMicSentence = !self.wisprSource.relayStarted
            self.noteCleanStart()
            self.dictationMaybeBeginning(why)
        }
        wisprSource.didBegin = { [weak self] in
            guard let self else { return }
            self.wisprMicSentence = !self.wisprSource.relayStarted
            self.noteCleanStart()
            self.dictationBegan()
            // Q20: `Opening Wispr Flow...` until its microphone is open (W11).
            if !self.wisprSource.micSeen { self.overlay.setOpening(true) }
        }
        wisprSource.didStopListening = { [weak self] in self?.overlay.setOpening(false); self?.dictationStoppedListening() }
        // Q12 (2026-10-21): a take that waited for Wispr gets its countdown when
        // Wispr has it — the stop chord after the replay, not his stop.
        wisprSource.onHandedToWispr = { [weak self] take, audio, waited in
            guard let self, self.source === self.wisprSource else { return }
            let owner = self.sentence(forTake: take)
            guard owner != nil || take == nil else {
                Log.info("⏱ take \(take ?? 0) has no sentence left — no countdown")
                return
            }
            Log.info(String(format: "⏱ take %d's countdown starts at Wispr's stop chord — %.1f s after his stop", take ?? 0, waited))
            self.armAutoLocal(audio: audio, for: owner, take: take)
        }
        // Batch 4: Wispr is out of this sentence — the relay's recording carries it.
        wisprSource.onOwnTake = { [weak self] why in
            guard let self else { return }
            self.overlay.setOpening(false)
            self.overlay.flash("💻 \(why) — this Mac keeps recording; stop as usual", duration: 4)
        }
        wisprSource.micOpened = { [weak self] in
            guard let self, self.overlay.opening else { return }
            Log.info("🎙️ Wispr Flow's microphone is open — the chip says Listening now (Q20)")
            self.overlay.setOpening(false)
        }
        wisprSource.didTranscribe = { [weak self] result in
            guard let self else { return }
            // Q15: through the order rule, like every other engine's answer —
            // behind a held, paused or edited prompt panel, not over it. **By take
            // since 2026-10-21** (Q12 for Wispr): unlabelled, the live sentence.
            self.runAnswer(for: self.sentence(forTake: self.wisprSource.answeringTake)) { self.deliverGuarded(result) }
        }
        // Q19 (2026-09-28): his own right ⌥⇧ sentence whose ⌘V the firewall
        // dropped because the relay's row was in flight — pasted at the caret,
        // where Wispr would have put it.
        // E (lab wave 3): the ghost microphone dismissed — said on the chip.
        wisprSource.onNotice = { [weak self] text in self?.overlay.flash(text, duration: 6) }
        wisprSource.foreignSentence = { [weak self] text in
            guard let self else { return }
            // B2/TX8b (lab wave 3): nothing landed in TextEdit — say where the caret is.
            let front = NSWorkspace.shared.frontmostApplication
            Log.info("📍 Wispr's own sentence (\(text.count) chars) arrived while the relay's was in flight — pasted at the caret (Q19); front: \(front?.bundleIdentifier ?? "?") pid \(front?.processIdentifier ?? 0)")
            self.pasteText(text, settles: false)
            self.pasteHint.pulse(reason: "Wispr's own sentence, pasted by the relay (Q19)")
        }
        // **D2 (lab wave 3, 2026-09-28): the end goes through the order rule too.**
        // `didTranscribe` above waits its turn behind a parked sentence (Q12/Q15),
        // and the `.delivered` that follows it ran at once: `dictationEndedForGood`
        // marked the waiting sentence finished, `drainSentences` skips a finished
        // one, and its words stayed queued for ever (TW33: 151 s, then dropped).
        // Same split as `wireDictationSource`: a cancel or an end with nothing to
        // deliver is never held.
        wisprSource.didEnd = { [weak self] end in
            guard let self else { return }
            var cancel = false
            switch end {
            case .cancelled, .silent: cancel = true
            case .failed(_, let audio, _) where audio == nil: cancel = true
            default: break
            }
            self.runAnswer(for: self.sentence(forTake: self.wisprSource.answeringTake), immediate: cancel) {
                self.dictationEnded(end)
            }
        }
        // **One letter on the chip, saying which recogniser is listening**
        // (2026-09-18) — `Listening(W)...`. Pushed from here because here is the
        // one place in the app that is allowed to know there are three of them;
        // the overlay renders the string and cannot ask what it means.
        overlay.setEngineMark(Self.mark(engine: engineId))
        pushMicMark()
        // **The shutter runs on `DispatchQueue.global()`, not the main thread**
        // (`HotkeyTap.onScreenshot`), so `reserveMarker` may not read `source` —
        // `setEngine` reassigns it from the main thread and that is a race on a
        // gesture Victor presses mid-sentence. What the marker needs of a source
        // is two facts that only change when the source does, so they are
        // published here, under the lock the shutter already takes.
        stateLock.lock()
        // **Spoken only where it was measured to work** (2026-09-30): on Wispr
        // Flow by default (`ShotMarker.wisprSpoken`, `evals/wispr-markers/`), on
        // every engine only under the old `WT_SHOT_MARKERS=1`. ElevenLabs and the
        // local model place pictures by the clock and must hear nothing.
        let speaks = source.acceptsAudioMarkers
            && (ShotMarker.isEnabled || (ShotMarker.wisprSpoken && source is WisprFlowSource))
        markMarker = speaks
            ? { [weak source] kind, index in source?.mark(kind, index: index) } : nil
        markerClock = { [weak source] moment in source?.audioOffset(of: moment) }
        stateLock.unlock()
        Log.info("dictation source: \(source.name)")
    }

    /// **The ring is up on the keystroke, before the microphone.**
    ///
    /// The CoreAudio edge is the truth about the microphone and it is not the
    /// first observable thing about the dictation: between Victor's finger and a
    /// recorder in another process sit Electron waking, an overlay window and a
    /// device open. Victor sees that gap (2026-09-12: *the ring still comes up
    /// late*), so the ring goes up on the gesture and the source takes it back
    /// if no microphone follows.
    /// **A Wispr sentence 🔽 → opened is a plain one** (2026-09-23 on the back
    /// click, 🔽 → since 2026-09-28) — see `cleanSentence`. Read off the arm,
    /// which the tap raises at the gesture before the chord's announcement
    /// reaches the main queue, and which is retired at the stop — so it is
    /// latched here, at the begin, and
    /// carried to `deliver` on the flag.
    private func noteCleanStart() {
        guard !wisprSource.relayStarted, hotkeys.backStopsWispr else { return }
        if !cleanSentence { Log.info("🧼 a plain dictation (🔽 →) — clean words at the caret, nothing added") }
        cleanSentence = true
        caretPrompt = false
        pasteMode = true
    }

    private func dictationMaybeBeginning(_ why: String) {
        let t0 = CFAbsoluteTimeGetCurrent()
        guard !listening, !speculative else { return }
        speculative = true
        transcriptDisowned = false
        caretLanding = 0
        endSettling(reason: "a new dictation started", quiet: true)
        syncBorrowedGestures()
        Log.info(String(format: "⚡ ring up %.1f ms after %@ (speculative — waiting for the microphone)",
                        (CFAbsoluteTimeGetCurrent() - t0) * 1000, why))
    }

    /// **The microphone is open — open the sentence.**
    ///
    /// Everything `startLocalRecording` used to do *after* `mic.start` returned
    /// lives here, because the two sources reach this moment differently: the
    /// local one arrives inside its own `start()`, Wispr Flow's arrives when
    /// CoreAudio says its input is running, which may be a second later and may
    /// be a dictation Victor started with his own keyboard chord and this app
    /// never asked for. A sentence the relay did not start is still a sentence
    /// it must dress, book and route — that is what *Wispr Flow everywhere*
    /// means.
    private func dictationBegan() {
        guard !listening else { return }
        // 🙂 The camera, for a sentence to an agent only (2026-11-12, `FaceRead`).
        if !cleanSentence { FaceRead.shared.begin() }
        // **The sentence this microphone is** (Q12). A live one still here was
        // not parked by `startDictation`, so nothing is waiting for it.
        if let stale = liveSentence, !stale.finished {
            // **D (2026-09-28): never closed under its own local decode** — a
            // start that did not come through `startDictation` (a raw chord)
            // parks it here instead.
            if fallingBack, Self.sentenceQueueOn, fallbackParkRefusal() == nil {
                parkLiveSentence()
            } else {
                if fallingBack {
                    Log.error("🧾 sentence #\(stale.id) is still being transcribed locally and cannot be parked (\(fallbackParkRefusal() ?? "?")) — its answer will be dropped")
                    // Its fallback ends with it, as a cancel ends one: the flag
                    // would otherwise ride into the new sentence and refuse
                    // every start after it; the recording goes to *Recover*.
                    fallingBack = false
                    fallbackToken += 1
                    if let kept = fallbackAudio { keepCancelled(wav: kept.wav, duration: kept.duration) }
                    fallbackAudio = nil
                    syncLocalNow()
                } else {
                    Log.info("🧾 sentence #\(stale.id) had no answer left to wait for — closed")
                }
                stale.finished = true
            }
        }
        sentenceSerial += 1
        // 📻 The other radio for a sentence bound for the terminal (2026-11-26) —
        // asked as `boundSentenceOpen` will answer once `listening` is up; the
        // destination flags were all set by the gesture before the mic opened.
        closingOnCancel = false
        if muteNextChime {
            muteNextChime = false
            chimedOpen = false
        } else {
            chimedOpen = true
            StartChime.play(bound: InterruptGate.bound(listening: true, isBound: isBound, quick: quickAsk, spawn: spawnPending,
                                                       caret: pasteMode || caretPrompt, plainAtCaret: cleanSentence))
        }
        // The take only for the Engine's own recording — a Wispr sentence begun by
        // hand beside it must not answer to the Engine's last take.
        liveSentence = Sentence(id: sentenceSerial,
                                take: source.queuesSentences && source.isRecording ? source.take : nil)
        liveSentence?.target = "recording"
        cleanRedirected = false
        cleanAutoBound = false
        // **Nothing latched survives into a new sentence** (F1, batch 4): TW4's
        // Q14 answer was delivered with the previous sentence's `latchedAtCaret`
        // (a cancelled clean caret sentence) because its own close never came.
        // A parked sentence carries its latch in its `Envelope`.
        latchedAtCaret = false
        latch = nil
        closedForHimAt = nil
        // A 🔼 ↓ belongs to the sentence it was made in; one whose sentence
        // came back empty must not ride along on the next.
        kamikaze = false
        modelPick = nil
        interrupt = false; interruptTouched = false
        carriedQuestions = []
        // 🧠 The bound session's model, if Walkie switched it (2026-12-09): shown on the chip from
        // the start. `ps` only for a tty Walkie switched.
        sessionModel = {
            guard !(pasteMode || caretPrompt || spawnPending || quickAsk || cleanSentence),
                  let tty = terminal.target?.handle.tty, ModelSwitch.knows(tty: tty) else { return nil }
            return ModelSwitch.current(tty: tty, session: TerminalBinding.agentProcess(onTTY: tty))
        }()
        // **A prompt that opens while the ⚡ conversation is still on screen takes it
        // along** (2026-12-08, Victor: *"când trec din modul de întrebare în modul de
        // acțiune, vreau să pasezi tot ce s-a vorbit în mai multe tururi, răspunsul și
        // întrebarea, tot"*): 🔼 ↑ at rest after an answer made a new session that knew
        // nothing — `dropQuestion` only carries a question converted *while recorded*.
        // Not a question itself, not a plain dictation.
        if !quickAsk, !cleanSentence, ReplyPanel.quickShown, !quickThread.isEmpty {
            carriedQuestions = Array(quickThread.suffix(QuickAsk.turnsKept))
            Log.info("⚡ the pop-up is still up — \(carriedQuestions.count) earlier question(s) go with this prompt")
        }
        speculative = false
        transcriptDisowned = false
        caretLanding = 0
        endSettling(reason: "a new dictation started", quiet: true)

        // **The microphone half of the mark is re-read here** (2026-09-19), not
        // only when the engine is wired: a receiver is plugged in and unplugged
        // between sentences, and the glyph that matters is the one true for
        // *this* sentence. `InputDevice.resolve()` is two CoreAudio reads and
        // the chip relayouts only when the string actually changes.
        overlay.setEngineMark(Self.mark(engine: engineId))
        pushMicMark()

        // **The chip says where these words are going.** A spawn names its
        // folder (armed at the gesture), a caret sentence says so and outranks
        // the bound terminal for its own length. (A bound prompt with nothing
        // bound never opens — 2026-11-22 — so the `bind to send` row is gone.)
        // **Just `Asking`** (2026-10-15, Victor: *"the tooltip … should just say
        // asking"*) — it said `quick answer — opus`.
        if quickAsk { overlay.setSpawnDestination(Self.askingRow, mark: RelayWindow.questionMark) }
        else if pasteMode { overlay.setSpawnDestination("caret", icon: RelayWindow.pinGlyph) }
        else if !spawnPending { overlay.setSpawnDestination(nil) }

        localRecordingApp = NSWorkspace.shared.frontmostApplication?.localizedName

        // **A new sentence never inherits the last one's subject.** The
        // microphone just opened, so anything still pending belongs to something
        // that is over.
        abandonDictation("a new dictation started")

        // **A picture is taken for somebody who will read it.** A sentence bound
        // for an agent gets the screen and the ⌘C probe; one bound for the caret
        // gets neither — there is no agent, and the probe would post a keystroke
        // into the very field he is dictating into, which is the whole subject
        // of a caret dictation. The sentence is booked either way, or a shot
        // taken mid-dictation would be named by wall-clock and dropped for want
        // of a destination.
        //
        // **`pasteMode` first** (2026-09-12): the forward click now opens a caret
        // dictation with a terminal bound, and `isBound` alone would have taken
        // the picture and posted the ⌘C into the field he is about to dictate
        // into.
        //
        // **No *unconditional* selection probe at the gesture** (2026-09-16),
        // and since 2026-09-18 a conditional one. The 2026-09-16 probe stashed
        // whatever was already highlighted as "the subject", on every dictation.
        // Victor: *"să nu mai preia automat selecția la începutul dictării,
        // pentru că deseori rămâne selectat textul care nu are treabă cu ce am
        // spus. Să preia doar textul selectat în timpul dictării."* A highlight
        // left over from whatever he was doing a minute ago is not what he is
        // dictating about just because it happens to still be on screen.
        //
        // What came back is gated on **when he selected it**, not on what is on
        // screen: `probeRecentSelection` reads the highlight only if `HotkeyTap`
        // saw a selection gesture — a drag, a double-click, a ⇧-arrow, a ⌘A —
        // inside the last five seconds. A stale selection leaves no such stamp
        // and is as invisible as it has been since 2026-09-16.
        //
        // The selection watcher (`syncSelectionWatch`, started below from
        // `syncBorrowedGestures`) is the other door: it seeds itself with
        // whatever is already highlighted the moment it arms, so a stale
        // selection is never filed there either — only a highlight that
        // *changes* during the sentence, or one he deliberately takes with the
        // shutter, becomes part of the message.
        //
        // **The forward click's caret prompt takes the picture too** (2026-09-23,
        // reversing 2026-09-19's *"if I'm dictating at caret, we still don't do
        // an initial screenshot"*): Victor, *"The forward click should be …
        // prompting, at the caret. There will be those metadata, the screenshot
        // of the screen, the fact that is dictated"*. The ⌘C probe that kept
        // caret sentences picture-less went on 2026-09-16, so the frame costs
        // the field he is dictating into nothing. **A plain sentence never
        // does**, whatever is bound (`cleanSentence`).
        if !cleanSentence, caretPrompt || (!pasteMode && (isBound || spawnPending)) {
            if contextAtWheelRelease {
                bookDictation()
            } else {
                captureContext()
            }
        } else {
            bookDictation()
        }

        // **After the booking, before the watcher arms.** It needs
        // `dictationStartedAt`, which both branches above have just set, and it
        // has to reach `selectionQueue` ahead of `syncSelectionWatch`'s seed or
        // the highlight it files would be read back as one already seen.
        // Not for a plain sentence: nothing it files would be delivered.
        if !cleanSentence { probeRecentSelection() }

        listening = true
        // **The `💬` row belongs to a sentence the streaming engine is
        // recording** — not to a Wispr dictation that happens to run while it
        // is the pick, whose words the stream never hears — **and whose live
        // session is up** (batch 5, TL30); a session that comes up later opens
        // it through `didOpenLive`, one that never does leaves it closed.
        overlay.setLiveCaptionOpen(source.streamsLive && source.isRecording && source.liveOpen)
        // **The clock on this sentence starts with the microphone**, not with
        // the gesture: a Wispr dictation begins when Electron wakes up, and a
        // ceiling armed at the chord would spend that gap counting.
        armDictationCeiling()
        syncBorrowedGestures()
        overlay.setListening(true)
        publishShotCount()
    }

    /// Open the sentence without taking a picture of it: `dictationInFlight` is
    /// what makes a shutter press attach a frame rather than send it off on its
    /// own, and `dictationStartedAt` is the zero every shot is named from.
    private func bookDictation() {
        stateLock.lock()
        dictationInFlight = true
        if dictationStartedAt == nil { dictationStartedAt = Date() }
        pendingShotOffsets = []
        stateLock.unlock()
        armOrphanFlush()
    }

    /// **The microphone closed and the words are in flight.**
    ///
    /// This is where the destination is latched — *"the recipient is whoever the
    /// relay is pointed at when the microphone closes"* — and it matters far
    /// more here than it did when the relay owned the recogniser: with a round
    /// trip in another process the close and the transcript are seconds apart,
    /// and a bind made in those seconds is a bind he made *about this sentence*.
    private func dictationStoppedListening() {
        guard listening else { return }
        // 📻 **The squelch when the microphone closes too** (2026-12-04, Victor: *"un sunet
        // de radio squelch și când închid dictarea, cu sau fără … acel bip adițional,
        // dacă e bound"*): the start's own radio, picked by where the sentence is going
        // *now* (a 🔼 → mid-sentence flips it). Asked before `listening` drops, as the
        // start asks it; only for a sentence whose opening was heard.
        // ❌ **A cancel tears paper instead** (2026-12-04, Victor: *"când promptarea este
        // anulată sau dictarea sau orice, dau Cancel să fie asta la final"*).
        let cancelled = closingOnCancel
        closingOnCancel = false
        if chimedOpen && cancelled {
            chimedOpen = false
            StartChime.play(cancelled: true)
        } else if chimedOpen {
            chimedOpen = false
            StartChime.play(bound: InterruptGate.bound(listening: true, isBound: isBound, quick: quickAsk, spawn: spawnPending,
                                                       caret: pasteMode || caretPrompt, plainAtCaret: cleanSentence),
                            closing: true)
        }
        listening = false
        FaceRead.shared.end()
        // The microphone is shut, however it got shut — the ceiling has nothing
        // left to end, and a deadline left standing would fire into whatever
        // sentence is open ten minutes from now.
        disarmDictationCeiling()
        // **The orphan clock starts again here** (2026-09-26, TL1/TD8): its two
        // minutes are *no transcript since the stop* — see `orphanTimerFired`.
        stateLock.lock()
        let booked = dictationInFlight
        stateLock.unlock()
        if booked { armOrphanFlush() }
        // **One last look at what is highlighted**, before `syncBorrowedGestures`
        // takes the watcher down — a highlight made in the last seconds of a
        // sentence never gets its three settling reads, and that is exactly when
        // he selects the thing he has just described.
        finalSelectionRead()
        RingDown.note("the microphone closed — the words are in flight")
        // Still `⚡ ring down:` in the log, for `RingDown` and every grep since
        // 09-13; what the ring does on screen now is coast (`CaretHalo`).
        Log.info("⚡ ring down: the microphone closed — the words are in flight (the ring coasts, fading)")
        // **Only an explicit caret sentence goes to the caret** (2026-09-26, Q1).
        // A bound sentence that finds nothing bound at its close — unbound while
        // he spoke — is not pasted wherever the focus is and, since 2026-11-22,
        // not held for a bind either: `latch` nil, `commit` → `keepUndelivered`
        // (Prompt History + the clipboard, said on the chip). The caret is the
        // forward click, F7 (`pasteMode`) and the back click's clean sentence.
        latchedAtCaret = pasteMode
        // **And which terminal — the whole recipient, not only *not the caret***
        // (2026-09-26, Victor's Q2). Until then the close latched the caret
        // question alone and `commit` asked `terminal.target` when the words
        // came back, 1–7 s later: a bind to B in the settle or under the panel
        // sent A's sentence to B (TD4, TR24, TG19), an unbind held it for
        // whatever came next (TD29). Nil for a spawn, and for an *Active
        // Terminals* pick whose bind has not landed: the pick is the recipient.
        latch = Latch(target: latchedAtCaret || spawnPending || spawnPickInFlight != nil
                              ? nil : terminal.target)
        if let live = liveSentence {
            live.state = "transcribing"
            live.target = latchedAtCaret ? "caret"
                : (spawnPending || spawnPickInFlight != nil) ? "new session"
                : latch?.target.map { "terminal:\($0.label)" } ?? "nothing bound"
        }
        // **Every destination's take, not only the caret's** (2026-09-30). The
        // rewind has run for all of them since 2026-09-23 (`syncBorrowedGestures`),
        // but this kept the caret's alone, so a bound sentence logged `⏪ no
        // rewind — only 0 samples` and only coasted in its own dress.
        settleTake = lastTake()
        aimRewind()
        // **And where he was looking when he stopped talking** — the screen a
        // spawned window opens on (`SpawnTerminal.board(preferring:)`). Latched
        // here with the destination and for the same reason: the window is
        // opened seconds later, after the round trip, and by then the pointer
        // has moved on to whatever he did next. The close is the last instant
        // that is still about this sentence.
        latchedMouse = NSEvent.mouseLocation
        // **The ring waits for the words** (2026-09-12), on every source: the
        // microphone closing is not the end of the dictation, the words landing
        // is. A **bound** sentence is settled too now that the relay inserts it
        // itself — the settle ends at `⚡ ring down: routed to …`, which is the
        // one line that says the wrap worked.
        beginSettling(atCaret: latchedAtCaret || plainAutoBoundHere)
        syncBorrowedGestures()
        overlay.setListening(false)
        // **The chip says the words are coming**, now that the ring no longer
        // does. `Transcribing...` beside the cursor is the same claim the ring
        // used to make by standing, minus the lie that a microphone is open.
        //
        // **With how long he spoke for, which is the whole of the progress bar**
        // (2026-09-14). `setTranscribing(_:audio:)` turns that into a decode
        // estimate through `DecodeRate` and fills the word left to right as it
        // runs; called with the default `audio: 0` it takes the early exit, sets
        // no deadline and starts no ticker, so the row simply sat there grey.
        // Victor: *"mi-a dispărut Progres Bar-ul … ca să mă prind când e gata,
        // cam cât mai am de așteptat și dacă transcrierea merge"* — the last of
        // those is the one that matters, because a row that cannot move cannot
        // distinguish a slow decode from a dead one.
        //
        // The wall clock of the sentence, not the recorder's file: it is what
        // `DecodeRate` has always been fitted against, and it is known here
        // whatever the source is.
        let spokenFor = spokenSoFar
        overlay.setTranscribing(true, audio: spokenFor)
        if let at = chipStoppedAt {
            chipStoppedAt = nil
            let ahead = CFAbsoluteTimeGetCurrent() - at
            if ahead > 0.02 { Log.info(String(format: "⏳ the chip said Transcribing %.0f ms before the microphone closed", ahead * 1000)) }
        }
        // The auto fallback's budget for this length, on this engine (2026-09-28).
        armAutoLocal(audio: spokenFor)
    }

    /// The wall clock of the sentence so far.
    private var spokenSoFar: TimeInterval {
        stateLock.lock()
        defer { stateLock.unlock() }
        return max(0, dictationStartedAt.map { Date().timeIntervalSince($0) } ?? 0)
    }

    /// When his stop put `Transcribing` on the chip ahead of the close.
    private var chipStoppedAt: CFAbsoluteTime?

    /// Where this sentence is going, decided at the close and read when the words
    /// arrive seconds later.
    private var latchedAtCaret = false

    /// 🔼 → took this clean sentence off the caret — see `aimAtBoundTerminal`.
    private var cleanRedirected = false

    /// **…or the app did, binding the Claude Code tab under it**
    /// (`bindClaudeInFront`), and then it stays plain to the hand (2026-10-28).
    /// Victor: *"În timpul unei dictări normale, începută cu … butonul de back,
    /// … n-ar trebui să pot să fac poze … Butonul de back ar trebui să opresc
    /// dictarea."* The words still go to the bound tab (`cleanRedirected`), but
    /// the tap reads it as plain — 🔽 its stop, no shutter, nothing attached —
    /// until a gesture makes it a prompt (⌃P, 🔼 ↑) or 🔼 → turns it.
    private var cleanAutoBound = false

    /// A plain sentence, as the hand knows it: not redirected, or redirected
    /// only by the auto-bind.
    private var plainToTheHand: Bool { cleanSentence && (!cleanRedirected || cleanAutoBound) }

    /// **A plain sentence the auto-bind turned still lands under the caret** (2026-12-02,
    /// Victor: *"mi-a dispărut iarăși caretul în mijlocul dictării … a apărut inițial …
    /// doar apoi a dispărut"*). `bindClaudeInFront` aims it at the tab that holds the
    /// caret, so the outline and the red pin keep standing on that caret instead of
    /// going ~1 s in (`🟧 focus frame off` at the auto-bind, 15:54:22). Display only:
    /// routing still reads `pasteMode` / `latchedAtCaret`.
    private var plainAutoBoundHere: Bool { cleanSentence && cleanRedirected && cleanAutoBound }

    /// **The terminal half of the same decision** — see `Message.target`. Set at
    /// the close, taken (and cleared) by `deliver`, which hands it to `send`; a
    /// sentence that never had a close on this side (`POST /test/dictation`, a
    /// Wispr row) has none, and is addressed to the binding as it is at `send`.
    fileprivate struct Latch { let target: TerminalBinding.Target? }
    private var latch: Latch?

    /// The pointer at the close, in Cocoa screen coordinates — which display a
    /// spawn prefers. Nil until a microphone has closed, and the spawn reads the
    /// live pointer then, so `POST /test/dictation` (which never opens one)
    /// still gets the honest answer rather than a stale one.
    private var latchedMouse: CGPoint?

    /// **The words — put them where the close said they were going.**
    ///
    /// The one router, for both sources. Nothing here asks which recogniser
    /// produced the text: a transcript is a transcript, and the only question
    /// left is the one the chip has been answering all along.
    /// **Turn the markers Wispr heard back into `[shot N]`** — see `ShotMarker`.
    ///
    /// Called from `deliver` for a spoken sentence and from `onTestDictation`
    /// for a fabricated one, because that route's whole claim is that a made-up
    /// transcript enters exactly where a real one does — and it enters *below*
    /// `deliver`, so a rewrite living only there would be the one thing no test
    /// could reach.
    private func resolvingMarkers(_ text: String, words: [TimedWord]? = nil,
                                  inline: Bool = true,
                                  said: [ShotMarker.Said] = [], asr: String? = nil,
                                  duration: TimeInterval? = nil) -> String {
        stateLock.lock()
        // **The tokens, built here because here is where the facts are** — the
        // pointer, the dragged rectangle and the number the file is named by.
        // `ShotMarker` decides where they go and never what they say.
        var marked: [Int: String] = [:]
        for path in ([pendingScreen].compactMap { $0 } + pendingShots) {
            guard let n = ScreenCapture.number(of: path) else { continue }
            if let box = shotAreas[path] {
                marked[n] = ShotMarker.Token.area(n, box, movedTo: ScreenCapture.moveTarget(for: path))
            } else {
                marked[n] = ShotMarker.Token.shot(n, mouse: shotMice[path] ?? nil,
                                                copied: ScreenCapture.isCopied(path))
            }
        }
        let cues = markerCues
        // **The highlight as it was at that moment, not as it is now.** Both
        // slots are still pending here — `send` and `caretLine` drain them a
        // beat later — and each carries the number this app said out loud when
        // it filed it. Clamped exactly as the list below the words clamps, for
        // the same reason: a selection can be an entire file, and this one is
        // going into the middle of a sentence he has to be able to read back.
        var selections: [Int: String] = [:]
        // **The highlight he was already holding goes in front of the words**
        // (2026-09-14). Victor: *"why did you put 'text selected during
        // dictation' AFTER the prompt text. it should be INLINE"* — and he is
        // right, but this one could not be, for a reason worth writing down: it
        // is the **frozen** selection, made *before* he started talking, so no
        // marker was ever spoken for it and there is no word inside the sentence
        // it belongs beside.
        //
        // There is still an honest position for it, and it is the first: it was
        // already on screen when the sentence began, which is what *the subject
        // he is talking about* means. The old bracketed clause said that by
        // standing first; this says it in his own line.
        //
        // Only when nothing spoke for it: a frozen highlight that *did* get a
        // marker — he re-made it mid-sentence — belongs at the marker like any
        // other. And never for the corpus copy (`inline` false), which must say
        // what the audio says.
        var frozenHead: String?
        if let selection = pendingSelection {
            let app = Self.appName(of: pendingSelectionIn)
            if let marker = pendingSelectionMarker {
                selections[marker] = ShotMarker.Token.selection(
                    Self.clampForTerminal(selection), app: app)
            } else if inline {
                frozenHead = ShotMarker.Token.selection(
                    Self.clampForTerminal(selection), app: app)
            }
        }
        for extra in pendingExtraSelections {
            guard let marker = extra.marker else { continue }
            if extra.source == Self.typedSource {
                selections[marker] = ShotMarker.Token.typed(extra.text)
                continue
            }
            if extra.source == Self.clickSource {
                selections[marker] = "[\(extra.text)]"
                continue
            }
            if let window = Self.copiedWindow(extra.source) {
                selections[marker] = ShotMarker.Token.copied(
                    Self.clampForTerminal(extra.text), app: Self.appName(of: window))
                continue
            }
            selections[marker] = ShotMarker.Token.selection(
                Self.clampForTerminal(extra.text), app: Self.appName(of: extra.source))
        }
        stateLock.unlock()

        // **Which locator runs, and never both** (2026-09-19). A sentence that
        // happens to contain the words *screenshot one* must not be rewritten
        // twice, and the timestamp path has already placed everything it knows
        // about — running the regex after it would be the relay guessing at a
        // phrase it no longer needs to guess at.
        //
        // **Cues and no timings is neither, and that is deliberate.** It is the
        // reply that came back without `words[]` — a vendor default that moved,
        // an older model — and the tempting fallback is to let `resolve` have a
        // go at the text. It must not: with the spoken marker retired there is
        // no phrase in that audio to find, so every match `resolve` could make
        // would be words Victor really said, rewritten into a reference to a
        // picture. That is the precise failure the spoken marker was retired
        // for, arriving by the back door. The frames keep the rows under the
        // sentence, which is the fallback that has always been there.
        let resolved: (text: String, shots: [Int], selections: [Int], elements: [Int])
        if cues.isEmpty, !said.isEmpty {
            // **Spoken into Wispr's stream: every marker back, or none**
            // (2026-09-30, `ShotMarker.resolveStrict`). The corpus copy only loses
            // the phrases — the relay's words, not his.
            if !inline {
                let kinds = Set(said.map(\.kind))
                let ours = ShotMarker.found(in: text).filter { kinds.contains($0.kind) && $0.index <= ShotMarker.maximumIndex }
                return ShotMarker.stripping(ours, from: text)
            }
            let strict = ShotMarker.resolveStrict(text: text, asr: asr, said: said, shots: marked,
                                                  selections: selections, duration: duration)
            let placed = !strict.shots.isEmpty || !strict.selections.isEmpty
            Log.info("📣 markers \(strict.clean ? "placed" : placed ? "placed, some by the clock" : "NOT placed — the footer carries them"): "
                     + "\(strict.why) (said \(said.map { "\($0.kind.rawValue) \($0.index)" }.joined(separator: ", ")); "
                     + "read from \(asr?.isEmpty == false ? "asrText" : "the delivered words"))")
            resolved = (strict.text, strict.shots, strict.selections, strict.elements)
        } else if cues.isEmpty, !ShotMarker.isEnabled {
            // **Nothing was said into this audio, so nothing in it is ours to
            // rewrite** (2026-09-30). `resolve` over a transcript no marker was
            // spliced into can only ever match words he really said — *attach
            // screenshot two* becoming a reference.
            if !inline { return text }
            resolved = (text, [], [], [])
        } else if cues.isEmpty {
            resolved = ShotMarker.resolve(text: text, shots: marked, selections: selections,
                                          inline: inline)
        } else if let words = words, !words.isEmpty {
            // Nothing was put into this audio, so the corpus copy has nothing to
            // have taken out of it. (The spoken path *did* put something in,
            // which is why it still has to be asked.) → `deliver`
            if !inline { return text }
            resolved = ShotMarker.place(words: words, cues: cues, shots: marked,
                                        selections: selections, inline: inline)
        } else {
            Log.error("markers: \(cues.count) cue(s) and no word timings from the "
                      + "recogniser — the frames stay listed under the sentence")
            if !inline { return text }
            resolved = (text, [], [], [])
        }
        guard inline else { return resolved.text }
        if !resolved.shots.isEmpty {
            Log.info("📣 \(resolved.shots.count) shot marker(s) placed in the words: "
                     + resolved.shots.map(String.init).joined(separator: ", "))
        }
        if !resolved.selections.isEmpty {
            Log.info("📣 \(resolved.selections.count) selection(s) spliced into the words at the "
                     + "marker: " + resolved.selections.map(String.init).joined(separator: ", "))
        }
        // **What the marker did NOT reach is the fallback, and it is the
        // absence that says so.** Anything not in here keeps its line under the
        // sentence; anything in here has already been said inline.
        stateLock.lock()
        shotMarkersInlined.formUnion(resolved.shots)
        selectionMarkersInlined.formUnion(resolved.selections)
        if frozenHead != nil { frozenSelectionInlined = true }
        stateLock.unlock()
        guard let head = frozenHead else { return resolved.text }
        return resolved.text.isEmpty ? head : head + " " + resolved.text
    }

    private func deliver(_ result: DictationResult) {
        // **👂 A wake sentence waits for its gapless head** (2026-11-12): the
        // helper's first seconds decide question or task, and they are still
        // being decoded — at most `wakeHeadWait`, then it goes as the words say.
        if wakeTake, wakeHeadPending {
            Log.info("👂 the wake sentence waits for its head's words")
            parkedWake = result
            return
        }
        // Taken here, before any early return, so a caret sentence or one the
        // source inserted itself cannot leave its latch for the next sentence.
        let latched = latch
        latch = nil
        guard !transcriptDisowned else {
            transcriptDisowned = false
            Log.info("🗑️ a transcript arrived for the sentence cancelled in flight — dropped, nothing delivered")
            if let wav = result.audio { keepCancelled(wav: wav, duration: result.duration) }
            return
        }
        var result = result
        deliveryLock.lock()
        pendingStockCut = result.stockCut
        deliveryLock.unlock()
        // The sentence's outcome, for the `📊 fallback:` line (2026-09-29).
        if AutoLocal.Trace.outcome(via: result.via) == "engine" { noteEngineAnswered() }
        finishTrace(outcome: AutoLocal.Trace.outcome(via: result.via))
        // **The spoken markers come out of the words first of all, and before
        // the corpus** (2026-09-14). The relay's own recording is on the physical
        // microphone and never heard them — they were played into the Loopback
        // device Wispr listens to — so filing `Screenshot one.` against that
        // audio would put a pair in the corpus whose transcript says words the
        // WAV does not contain, which is the one thing that corpus must never
        // hold. Everything downstream (the outbox, the panel, the envelope, the
        // agent) reads the cleaned text for free by being downstream of here.
        // **The rewrite first, but the corpus does not always get its result.**
        // A pair is only worth keeping if the transcript says what the audio
        // contains, and the two marker mechanisms fail that test in opposite
        // directions: Wispr's recording never heard the marker, so the corpus
        // takes the **cleaned** words; the local model spliced it into the very
        // file it transcribed, so that pair keeps the **raw** ones and stays
        // honest about a clip with two seconds in it he did not say.
        // → `DictationResult.markersInAudio`
        let spokenText = result.text
        // **A plain sentence is the words he said and nothing else** (2026-09-23)
        // — taken off the flags here, once, so nothing below can read them twice.
        let clean = cleanSentence && !cleanRedirected
        let prompt = caretPrompt && !cleanRedirected
        let submitClean = clean && submitAfterClean
        // Headed for the Claude Code tab under it only because the app bound it
        // (`cleanAutoBound`): still his plain sentence, so it keeps the formatted words.
        let autoBoundPlain = cleanSentence && cleanRedirected && cleanAutoBound
        // A question redirected to a terminal or a spawn mid-sentence lost its
        // flag there (`retarget`, `convertDictationToSpawn`).
        var quick = quickAsk
        // **👂 "Hey Claude, I have a question …" is a ⚡ question** (2026-11-12);
        // any other wake sentence stays the spawn it was started as. Decided on
        // the words as heard, before any marker or `[?]` is put into them.
        let wake = wakeTake
        wakeTake = false
        var wakeQuestion: String?
        let head = wakeHeadText
        wakeHeadText = nil
        if wake, !quick {
            let headSaysQuestion = head.map { WakeWord.question(in: $0) != nil } ?? false
            if WakeWord.question(in: result.text) != nil || headSaysQuestion {
                let asked = WakeWord.withoutQuestionRemnant(result.text)
                Log.info("👂 the wake sentence is a ⚡ question\(headSaysQuestion ? " (its head: \"\(head!.prefix(60))\")" : "") — not a new session")
                quick = true
                wakeQuestion = asked
                clearSpawn()
                overlay.setSpawnDestination(nil)
            } else {
                if let head { Log.info("👂 the wake sentence's head: \"\(head.prefix(60))\" — a task for a new session") }
                result.text = WakeWord.withoutWakeWord(result.text)
            }
        }
        if wake { closeWake(wakeQuestion != nil ? "question" : "session", text: [head, spokenText].compactMap { $0 }.joined(separator: " | ")) }
        let followUp = quickFollowUp
        let google = quick && quickGoogle
        let googleToo = quick && quickGoogleToo && !google
        let room = quick ? quickRoom : nil
        quickRoom = nil
        if quick, !answeringInBackground { RoomPick.close() }
        quickAsk = false
        quickFollowUp = false
        quickGoogle = false
        quickGoogleToo = false
        cleanSentence = false
        caretPrompt = false
        submitAfterClean = false
        cleanRedirected = false
        cleanAutoBound = false
        // **What the transcript lost** (2026-09-27, `VoiceAffect`): `[?]` where
        // he paused unusually long, and the verdict for the footer. Only on an
        // envelope for an agent — a bound terminal, a spawn, the forward
        // click's caret prompt — never on a plain sentence or a legacy caret
        // one, which are *what he says is what gets typed*. On this sentence's
        // own words and take (Q12). Before the markers are placed, so a `[?]`
        // is a token `place` walks past and never lands inside a marker; after
        // `spokenText`, so the corpus copy is his words untouched.
        let originalWords = result.words
        let envelope = !clean && (prompt || !(latchedAtCaret || pasteMode))
        // **A prompt carries Wispr's recogniser, not its formatter** (2026-10-06,
        // `DictationResult.unformatted`): the rewrite reframes what he asked and
        // the agent is left to read his own words. A plain sentence keeps the
        // formatted text — **also one the app bound to a Claude Code tab** (2026-10-28,
        // Victor: *"vreau să preiei varianta redactată de la Wispr Flow, cea curățată"*;
        // 10-27 19:54 such a 🔽 sentence went in as `asrText`). The corpus keeps
        // `spokenText`. `WT_WISPR_RAW_PROMPTS=0` off.
        if envelope, !autoBoundPlain, let raw = result.unformatted?.trimmingCharacters(in: .whitespacesAndNewlines),
           !raw.isEmpty, ProcessInfo.processInfo.environment["WT_WISPR_RAW_PROMPTS"] != "0" {
            Log.info("🎙️ prompt carries Wispr's asrText (\(raw.count) chars) instead of its formatted \(result.text.count)")
            result.text = raw
        } else if autoBoundPlain, result.unformatted != nil {
            Log.info("🎙️ a plain sentence bound to Claude Code keeps Wispr's formatted words (\(result.text.count) chars)")
        }
        pendingAffect = nil
        if envelope {
            // **Not on the local model's words** (2026-10-04): they exist only
            // when a marker was cued, and `VoiceAffect`'s thresholds were fitted
            // on Scribe's (spacing tokens, fillers kept) — a `[?]` on some local
            // sentences and not others would be the timings' accident.
            let localWords = result.engine == "whisper-local"
            let a = applyingAffect(text: result.text, words: localWords ? nil : result.words,
                                   hops: result.voiceHops, language: result.language)
            result.text = a.text
            if !localWords { result.words = a.words }
            pendingAffect = a.report
        }
        // No marker rewrite for it either: that is what splices a highlight
        // into the middle of the words.
        result.text = clean ? spokenText : resolvingMarkers(result.text, words: result.words,
                                                            said: result.said, asr: result.asr,
                                                            duration: result.duration)
        // **😡 from the sound alone** (2026-11-05, `VoiceTension`), on every engine:
        // the take's WAV, not its words.
        if envelope, VoiceAffect.isEnabled, let wav = result.audio {
            let began = CFAbsoluteTimeGetCurrent()
            if let reading = VoiceTension.read(wav: wav) {
                Log.info(String(format: "😡 voice tension %+.2f (bar %.2f) on %d pitched frames, %.0f ms%@",
                                reading.score, VoiceTension.bar, reading.frames,
                                (CFAbsoluteTimeGetCurrent() - began) * 1000, reading.tense ? " — tagged" : ""))
                if reading.tense {
                    var report = pendingAffect ?? VoiceAffect.analyse(words: [])
                    report.verdict.tense = true
                    report.verdict.why.append(String(format: "voice tension %+.2f", reading.score))
                    pendingAffect = report
                }
            }
        }
        // **🙂 What the face did** (2026-11-12, `FaceRead`): the reading of the
        // take that just closed, on a sentence for an agent only.
        if envelope, let face = FaceRead.shared.take() {
            if face.tag != nil || pendingAffect != nil {
                var report = pendingAffect ?? VoiceAffect.analyse(words: [])
                report.verdict.face = face
                pendingAffect = report
            }
        } else if !envelope {
            FaceRead.shared.discard()
        }
        // **The corpus gets neither the marker nor the paragraph.** Wispr's
        // recording heard the marker and the relay's did not; *neither* of them
        // heard the text he had highlighted, which this app has just written
        // into the middle of the sentence. So the pair filed beside the audio is
        // the one with the selection markers taken out and nothing put in their
        // place — the words as he actually said them.
        let corpusText = result.markersInAudio
            ? spokenText : resolvingMarkers(spokenText, words: originalWords, inline: false, said: result.said)
        // 🔼 ↓ — after the corpus copy is taken, because he never said it.
        // Never on a plain sentence: it is a word for an agent.
        if clean || quick { kamikaze = false }
        if kamikaze {
            kamikaze = false
            result.text += "\n\nkamikaze"
        }

        // **The corpus first, and before anything can fail.** Filing a recording
        // is not *acting* on a dictation, so nothing that stops a delivery stops
        // this — and with the local model retired this is the only path by which
        // `~/.walkie-talkie/voice-corpus/` goes on growing. The bytes are read on
        // this thread so the staged WAV can go immediately after.
        if let wav = result.audio {
            if !testSkipsCorpus {
                corpus.captureLocal(wav: wav, text: corpusText, language: result.language,
                                    duration: result.duration, app: localRecordingApp,
                                    engine: result.engine)
            }
            testSkipsCorpus = false
            try? FileManager.default.removeItem(at: wav)
        }
        lastDictation = result.text
        lastAnswerWasWispr = result.engine == "wispr-flow"
        // **⚡ The words are a question for the quick model** — before any
        // caret or terminal route: nothing is typed anywhere.
        if quick {
            localRecordingApp = nil
            pasteMode = false
            latchedAtCaret = false
            endSettling(reason: "asking the quick model")
            recordDelivery(via: result.via, engine: result.engineLabel, kind: result.delivery, to: "quick")
            // **The envelope, as the caret prompt's** (2026-10-15) — minus the
            // `walkie-reply` hint, which is an agent's — and its pictures: each
            // frame's 800 px copy, a crop's cut-out instead. Read before
            // `caretLine` drains them.
            stateLock.lock()
            let frames = [pendingScreen].compactMap { $0 } + pendingShots
            stateLock.unlock()
            pendingVia = result.via
            pendingEngine = result.engineLabel
            if let asked = wakeQuestion { result.text = asked }
            let line = caretLine(words: result.text, full: true)
                .components(separatedBy: "\n").filter { $0 != Self.questionHint && $0 != Self.dictionaryHint }.joined(separator: "\n")
            pendingVia = nil
            pendingEngine = nil
            let pictures = frames.map { ScreenCapture.zoom(for: $0) ?? ScreenCapture.handover(for: $0) }
            if !answeringInBackground {
                overlay.setSpawnDestination(nil)
                overlay.clearSelection()
            }
            holdOnClipboard(line, why: "a ⚡ quick question")
            let asked = wakeQuestion ?? spokenText
            // 🎙️ A window of the room picked in the modal: the topic, his words the question.
            settledRoom(room) { [weak self] room in
                guard let self else { return }
                let header = room.map { $0.header(asked: asked) } ?? asked
                let framed = room.map { $0.prompt(question: line) } ?? line
                if google { self.googleQuestion(header, prompt: framed, images: pictures) }
                else { self.askQuick(header, prompt: framed, images: pictures, followUp: followUp, google: googleToo) }
            }
            return
        }
        pendingPromptWarning = result.warning
        // A caret sentence whose microphone close this side never saw — the
        // held right ⌘⌥, confirmed by Wispr's row — reaches here with the latch
        // still holding the previous sentence's answer.
        if pasteMode || clean { latchedAtCaret = true }

        // Somebody else already put the words on screen — Wispr Flow with the
        // wrap off, and nothing else today. Filed above, delivered by nobody.
        if case .alreadyInserted = result.delivery {
            recordDelivery(via: result.via, engine: result.engineLabel, kind: result.delivery,
                           to: destinationLabel(atCaret: latchedAtCaret))
            endSettling(reason: "\(source.name) inserted it")
            clearSpawn()
            abandonDictation("the source delivered it itself")
            if submitClean { submitAfterCleanWords() }
            holdOnClipboard(result.text, why: "\(source.name) inserted it itself")
            // Landed all the same, and wherever the focus was — which is the
            // likeliest place of all to be the wrong one (2026-09-23).
            pasteHint.pulse(reason: "\(source.name) inserted a sentence itself")
            return
        }
        // **Inserted where the focus was, by a route the tap never saw**
        // (2026-09-12). At the caret that was the destination and the words are
        // there; at a terminal they still have to travel, and the copy at the
        // focus is a stray this app cannot take back — said in the log, and
        // the sentence goes on to where he pointed it.
        if case .insertedElsewhere = result.delivery {
            if latchedAtCaret {
                recordDelivery(via: result.via, engine: result.engineLabel, kind: result.delivery, to: "caret")
                endSettling(reason: "\(source.name) inserted it at the caret, with no ⌘V")
                clearSpawn()
                abandonDictation("the source delivered it itself")
                if submitClean { submitAfterCleanWords() }
                holdOnClipboard(result.text, why: "\(source.name) inserted it at the caret")
                pasteHint.pulse(reason: "\(source.name) inserted a caret sentence itself")
                return
            }
            Log.info("⚠️ \(source.name) inserted the words at the focus on its own — routing them to the terminal as well; the copy at the focus stays")
        }

        let app = localRecordingApp
        localRecordingApp = nil
        let atCaret = latchedAtCaret
        pasteMode = false
        // From here the route travels with the sentence — `send` moves it onto
        // the `Message` and `commit` writes it beside the words.
        pendingVia = result.via
        pendingEngine = result.engineLabel
        pendingHeard = heardLine(via: result.via, engineLabel: result.engineLabel)
        pendingDeliveryKind = result.delivery

        // **The ring goes down when the words land**, and for a bound sentence
        // that is here: the relay has just taken Wispr's paste and is putting
        // the words through the prompt panel instead. `⚡ ring down: routed to
        // …` is the one line in the file that says the wrap worked.
        let landing = atCaret && !answeringInBackground ? holdPinUntilLanded() : 0
        endSettling(reason: atCaret ? "pasting at the caret"
                                    : "routed to \((latched.map { $0.target } ?? terminal.target)?.label ?? "the next bind")")
        guard !atCaret else {
            // **The caret's envelope**: the words, plus whatever he attached
            // while speaking. No outbox line, no terminal, no prompt panel and no
            // countdown — the words are wanted in the field he is looking at, and
            // a panel between the sentence and the caret is exactly the ceremony
            // this path exists to remove.
            //
            // **Three envelopes since 2026-09-23** — see `caretPrompt` /
            // `cleanSentence`: the forward click's is the terminal's whole
            // envelope, the back click's is the words alone, anything else keeps
            // the old caret envelope.
            let lines = prompt && !clean ? caretPromptLines(words: result.text) : nil
            let line = lines?.long ?? (clean ? cleanLine(words: result.text)
                                             : caretLine(words: result.text, full: prompt))
            // **Addressed, when the source says so.** A recogniser that opens
            // windows of its own can be holding the keyboard at this instant —
            // see `DictationResult.focusPid` — and the pid it remembered is the
            // app he was looking at when he asked.
            // **No outbox line here and there never was one** — a caret sentence
            // is wanted in the field he is looking at and is not addressed to a
            // watcher. The record is the only trace it leaves.
            recordDelivery(via: result.via, engine: result.engineLabel, kind: result.delivery, to: "caret")
            pendingVia = nil
            pendingHeard = nil
            pendingDeliveryKind = nil
            if !answeringInBackground {
                overlay.setSpawnDestination(nil)
                overlay.clearSelection()
            }
            // **`🤷 Misheard? ⚠️` on the chip when the local model was unsure**
            // (`DictationResult.unsure`, a plain dictation only). Until 2026-12-04 the
            // pasted words ended with 🎤 (2026-10-22); Victor: *"în loc de acel microfon
            // vreau, în tooltip-ul de lângă mouse, … acel „I don't know” emoji. După să
            // zici „misheard?” … pentru 2 secunde … După semnul întrebării pui și un
            // emoji de warning sign"*. Nothing is added to the words any more. Hopped,
            // so it stands over the landing's other flashes (`recordDelivery`).
            let warnMisheard = { [weak self] in
                guard clean, result.unsure else { return }
                Log.info("🤷 the local model was unsure of this plain sentence — `\(Self.misheardNotice)` for \(Self.misheardSeconds) s")
                DispatchQueue.main.async { self?.overlay.flash(Self.misheardNotice, duration: Self.misheardSeconds) }
            }
            if prompt {
                deliverCaretPrompt(line, short: lines?.short, needs: lines?.needs ?? AgentRules.version,
                                   to: result.focusPid, landing: landing)
            } else if clean, DictationEditor.applies(toEngine: result.engine) {
                // **✍️ Edited against the screen first** (2026-10-22,
                // `DictationEditor`): the paste waits for it, never past its budget.
                let submit = submitClean, pid = result.focusPid
                // **`✍️ Redacting...` while it does** (2026-11-22): up after the
                // request has left, down after the paste — never ahead of either.
                let shown = !answeringInBackground && DictationEditor.asksModel(line)
                DictationEditor.shared.edit(line, pid: pid, language: result.language) { [weak self] edited in
                    guard let self else { return }
                    // `deliver` ended this settle; one standing now is the next sentence's.
                    self.pasteText(edited, to: pid, settles: false)
                    self.pinLanded(landing, "the edited words were pasted")
                    if submit { self.submitAfterCleanWords() }
                    self.pasteHint.pulse(reason: "an edited plain sentence has just landed")
                    if shown { self.overlay.setRedacting(false) }
                    warnMisheard()
                }
                if shown { overlay.setRedacting(true, span: DictationEditor.typical) }
                return
            } else {
                pasteText(line, to: result.focusPid)
                pinLanded(landing, "the words were pasted")
                if submitClean { submitAfterCleanWords() }
                warnMisheard()
            }
            // **The key that says it again, at the instant the ⌘V goes out.**
            // Until 2026-09-23 this was the only delivery that got it, as the
            // one this app cannot check; now every delivery does (`commit` for
            // the terminal and the spawn) — see `PasteHint`.
            pasteHint.pulse(reason: "a caret sentence has just landed")
            return
        }
        send(kind: "dictation", text: result.text, app: app, latched: latched)
    }

    /// **Words in a language nobody spoke wait for a second listen** (2026-11-04,
    /// `TranscriptGuard`). The source calls `didTranscribe` and `didEnd(.delivered)`
    /// back to back, and a delivery cannot wait inside the first: the second would
    /// end the sentence under it. So the words are held across that one gap, and
    /// `dictationEnded` turns the end into the fallback path a failed engine takes
    /// — same settle, same destination, same flags, same cancel.
    ///
    /// Only words the relay still has to deliver (text already on screen cannot be
    /// taken back), with their WAV, and with someone ready to listen: a sentence is
    /// never made to wait 10 s of weights for this.
    private func deliverGuarded(_ result: DictationResult) {
        guard TranscriptGuard.isOn, case .route = result.delivery, !transcriptDisowned,
              !fallingBack, guardHeld == nil,
              let wav = result.audio, FileManager.default.fileExists(atPath: wav.path),
              let verdict = TranscriptGuard.judge(result), canHearAgain(result) else {
            return deliver(result)
        }
        Log.error("🌐 \(result.engine)'s words look wrong — \(verdict.why): they get a second listen")
        noteEngineAnswered()
        guardHeld = result
    }

    /// The key, while the network is there.
    private var scribeKey: String? {
        guard Connectivity.shared.isOnline else { return nil }
        // Filled at an engine pick or a menu open; Wispr may be all he has picked.
        _ = elevenSource.reloadKey()
        return elevenSource.apiKey
    }

    /// Scribe can hear anything; the local model cannot overrule itself.
    private func canHearAgain(_ r: DictationResult) -> Bool {
        scribeKey != nil || (r.engine != "whisper-local" && whisperSource.isReady)
    }

    /// **The second listen: Scribe pinned to `ro`, then the local model**
    /// (`TranscriptGuard`). Scribe has `scribeBudget`, and an answer `accepts`
    /// refuses counts as none. Nil means nobody did better — for the local model's
    /// own words, Scribe is the only one who can say so.
    private func listenAgain(to held: DictationResult, wav: URL, duration: TimeInterval, said: [ShotMarker.Said],
                             _ done: @escaping (DictationResult?) -> Void) {
        var answered = false
        func standIn(_ why: String) {
            guard !answered else { return }
            answered = true
            guard held.engine != "whisper-local" else {
                Log.info("🌐 \(why) — the local words stand")
                return done(nil)
            }
            Log.info("🌐 \(why) — the local model listens")
            transcribeLocally(wav: wav, duration: duration, standingInFor: held.engine, forced: true, said: said, done)
        }
        guard let key = scribeKey else { return standIn("no key or no network for Scribe") }
        DispatchQueue.main.asyncAfter(deadline: .now() + TranscriptGuard.scribeBudget(duration: duration)) {
            standIn("Scribe is late")
        }
        ElevenLabsSource.transcribe(wav: wav, key: key, languageCode: TranscriptGuard.scribeLanguage) { [weak self] outcome in
            DispatchQueue.main.async {
                guard let self, !answered else { return }
                switch outcome {
                case .success(let r) where TranscriptGuard.accepts(retry: r.text, duration: duration):
                    answered = true
                    Log.info("🌐 Scribe heard it as \(r.text.count) chars of \(r.language ?? "?")")
                    done(DictationResult(
                        text: r.text, language: r.language, audio: wav, duration: duration,
                        engine: "elevenlabs", warning: nil, delivery: .route, via: TranscriptGuard.scribeVia,
                        markersInAudio: true, engineLabel: self.elevenSource.displayModelName, words: r.words, said: said))
                case .success(let r): standIn("Scribe's \(r.text.count) chars are no better")
                case .failure(let why): standIn("Scribe failed: \(why)")
                }
            }
        }
    }

    /// The session is over, whichever way it ended.
    private func dictationEnded(_ end: DictationEnd) {
        if let held = guardHeld {
            guardHeld = nil
            if case .delivered = end, let wav = held.audio {
                latchIfNeverClosed("the words were held for the local model")
                if fallBackToLocal(why: "\(held.engine)'s foreign words", wav: wav, duration: held.duration, held: held) { return }
            }
            finishGuard(held, retry: nil)
        }
        // **A cloud engine that failed with the recording in hand is not the
        // end of the sentence** (2026-09-25) — the local model gets the WAV.
        // Not for `heardNothing`: the recogniser answered, and the local model on
        // a take with no speech invents one (2026-09-26) — that WAV goes to Recover.
        // Q8 (batch 6): ElevenLabs sends an empty answer on a take with ≥ 2 s
        // voiced as an ordinary failure instead, so it does fall back here.
        // Batch 7: the same floor on **every** Scribe failure (401/quota, 429,
        // 5xx, timeout, transport) — under 2 s voiced it arrives as
        // `heardNothing`, so a silent take never reaches the local model.
        if case .failed(let why, let audio?, let duration) = end, why != DictationEnd.heardNothing,
           !why.hasPrefix(DictationEnd.recorderDeaf) {
            latchIfNeverClosed(why)
            if fallBackToLocal(why: why, wav: audio, duration: duration) { return }
        }
        dictationEndedForGood(end)
    }

    /// **A sentence whose words are coming with no close ever seen on this side
    /// is latched now** (F1, batch 4 — the belt behind `holdOwnTake`): its
    /// recording has ended, and *the recipient is whoever the relay is pointed at
    /// when the microphone closes* (Q2). Until this, `listening` stood through
    /// the local decode, nothing was latched, and `deliver` read whatever the
    /// previous sentence had left. The stop gesture that follows is taken as
    /// said (`closedForHimAt`).
    private func latchIfNeverClosed(_ how: String) {
        guard listening, !answeringInBackground else { return }
        Log.error("📍 the sentence's recording ended (\(how)) with no close on this side — its recipient is latched now (Q2, F1)")
        dictationStoppedListening()
        closedForHimAt = CFAbsoluteTimeGetCurrent()
    }

    /// **The local model transcribes what the selected engine could not.**
    /// Victor: *"in case the transcription model selected is unavailable,
    /// fallback to the local model, rather than giving up on the
    /// transcription"*. Only for a source whose WAV is ours
    /// (`recordsOwnAudio`) — Wispr's audio never reaches this app. Nothing is
    /// torn down while it runs: the settle, the destination and the sentence's
    /// flags are the ones the failed engine left, so `deliver` sends the words
    /// exactly where they would have gone. If the local model fails too, the
    /// failure goes on as before: WAV staged for *Recover Cancelled Dictation*.
    ///
    /// **`held`: the engine answered, in a language nobody spoke** (2026-11-04).
    /// No failure — no warning, `lastFailure` untouched, as ⌘⌃X — and whatever the
    /// local model says, the sentence goes out: `finishGuard` decides with what.
    private func fallBackToLocal(why: String, wav: URL, duration: TimeInterval,
                                 held: DictationResult? = nil) -> Bool {
        // Wispr since Q14 (2026-09-28): the WAV is the relay's own meter recording.
        guard held != nil || source.recordsOwnAudio || source === wisprSource,
              held?.engine == "whisper-local" || source !== whisperSource, !fallingBack,
              FileManager.default.fileExists(atPath: wav.path) else { return false }
        // **⌘⌃X is not a failure** (2026-09-28): asked for, so no warning rides
        // the words and `lastFailure` keeps the last real one.
        let forced = why == DictationEnd.localForced || held != nil
        // (A clock presses ⌘⌃X again since 2026-10-06 — `handOverAtBudget`,
        // `via: local-auto`; it is the same request, not a failure.)
        if !forced {
            lastFailure = (why, engineId, Date())
            // **A hard failure, not a timeout** — Q14 stays automatic (2026-09-29:
            // noted in the journal for Victor to object to).
            noteEngineAnswered(failed: true)
        }
        let failed = source.name
        fallingBack = true
        fallbackToken += 1
        let token = fallbackToken
        fallbackAudio = (wav, duration)
        if held != nil {
            Log.info("🌐 a second listen to the \(String(format: "%.1f", duration))s recording")
        } else if forced {
            Log.info("💻 ⌘⌃X — transcribing the \(String(format: "%.1f", duration))s recording on this Mac, as asked\(whisperSource.isReady ? "" : " (the weights are loading — the WAV waits for them)")")
        } else {
            Log.error("↪️ \(why) — transcribing the \(String(format: "%.1f", duration))s recording on this Mac instead")
        }
        syncLocalNow()
        DecodeRate.activeEngine = DecodeRate.whisperLocal
        // A parked sentence's fallback (Q12) leaves the live one's chip alone.
        if !answeringInBackground {
            overlay.setEngineMark(Self.mark(engine: held != nil && scribeKey != nil ? "elevenlabs" : "whisper"))
            overlay.setTranscribing(false)
            overlay.setTranscribing(true, audio: duration)
        }
        // **Its answer goes to the sentence that failed** (Q12), in its turn.
        let owner = contextSentence
        // **Wispr's spoken markers are in this WAV too** (2026-10-12): without
        // them on the result the local words keep `Screenshot one` and the frames
        // go to the footer. `resolveStrict` reads them off the local text.
        let said = source === wisprSource ? wisprSource.saidSpliced(into: wav) : []
        let hear: (@escaping (DictationResult?) -> Void) -> Void = { [weak self] answer in
            guard let self else { return }
            if let held {
                self.listenAgain(to: held, wav: wav, duration: duration, said: said, answer)
            } else {
                self.transcribeLocally(wav: wav, duration: duration, standingInFor: failed, forced: forced,
                                       said: said, answer)
            }
        }
        hear { [weak self] result in
            guard let self else { return }
            if let owner, owner.finished {
                Log.info("🗑️ the local model answered for sentence #\(owner.id), which is over — dropped")
                // Still the fallback standing (nothing ended it): end it here.
                if token == self.fallbackToken, self.fallingBack {
                    self.fallingBack = false
                    self.fallbackAudio = nil
                    self.syncLocalNow()
                }
                return
            }
            self.runAnswer(for: owner) { [weak self] in
                guard let self else { return }
                guard token == self.fallbackToken else {
                    Log.info("🗑️ the local model answered a fallback that was cancelled — dropped")
                    return
                }
                self.fallbackAudio = nil
                self.fallingBack = false
                self.syncLocalNow()
                if !self.answeringInBackground { self.overlay.setEngineMark(Self.mark(engine: self.engineId)) }
                if let held {
                    self.finishGuard(held, retry: result)
                    self.dictationEndedForGood(.delivered)
                    return
                }
                guard let result else {
                    self.dictationEndedForGood(.failed(why: "\(why); the local model could not transcribe it either",
                                                       audio: wav, duration: duration))
                    return
                }
                // **The local model's words pass the same door** (2026-11-04, whichever
                // road brought them here: a failed engine, ⌘⌃X, the clock).
                if TranscriptGuard.isOn, let v = TranscriptGuard.judge(result), self.canHearAgain(result),
                   self.fallBackToLocal(why: "the local model's words: \(v.why)", wav: wav, duration: duration, held: result) {
                    return
                }
                self.deliver(result)
                self.dictationEndedForGood(.delivered)
            }
        }
        return true
    }

    /// **The held sentence goes out**, mended or as it came, and both sides of the
    /// decision go to `transcript-guard.jsonl`.
    private func finishGuard(_ held: DictationResult, retry: DictationResult?) {
        let (sentence, outcome) = TranscriptGuard.resolve(held, retry: retry)
        let why = TranscriptGuard.judge(held)?.why ?? ""
        Log.info("🌐 \(outcome): \(why)")
        TranscriptGuard.record(engine: held.engine, duration: held.duration, why: why, outcome: outcome,
                               original: held.unformatted ?? held.text, retry: retry?.text,
                               sent: sentence.unformatted ?? sentence.text)
        deliver(sentence)
        // `replaced` says it through `localNotice`, when the words land.
        if outcome == "spliced" || outcome == "cut" {
            DispatchQueue.main.async { [weak self] in self?.overlay.flash(TranscriptGuard.notice, duration: 3) }
        }
    }

    // MARK: - ⌘⌃X: the local model, now (2026-09-28)

    /// **Whether ⌘⌃X has a take to hand the local model, and why not.** Victor,
    /// 2026-09-28: *"To compensate as a backup for slow transcriptions, I want a
    /// local fallback that I can access during the dictation, at any point,
    /// through a key combination displayed in the tooltip … Sometimes even
    /// ElevenLabs takes a lot to transcribe and I want this quick exit."*
    /// Available while the source records and while its words are in flight —
    /// never on the local engine itself, nor while the local model is already
    /// standing in.
    func localNowAvailability() -> (available: Bool, why: String) {
        if source === whisperSource { return (false, "the engine is the local model already") }
        if fallingBack { return (false, "the local model is already transcribing it") }
        // Not `listening` alone: with another engine picked it can be a Wispr
        // sentence his own chord opened, which is Wispr's and not ours to hand over.
        if source.isRecording || (source === wisprSource && (speculative || wisprSource.isRecording)) {
            return (true, "recording")
        }
        if settling || source.phase.isWaitingForWords || source.answersPending > 0 {
            return (true, "waiting for \(source.name)")
        }
        return (false, "nothing is recording or in flight")
    }

    /// ⌘⌃X, the menu row, `POST /test/local-now`, and the budget running out
    /// (`handOverAtBudget`, 2026-10-06) — main queue. True when the take was
    /// handed over. With the words already decoded ahead, they go in at once.
    @discardableResult
    func transcribeLocallyNow(from gesture: String) -> Bool {
        let a = localNowAvailability()
        guard a.available else {
            Log.info("💻 \(gesture) — nothing to hand the local model (\(a.why))")
            overlay.flash(fallingBack ? "💻 Already transcribing on this Mac"
                          : source === whisperSource && (listening || settling) ? "💻 Already on the local model"
                          : "Nothing to transcribe locally", duration: 2)
            return false
        }
        // The weights start coming up at the press, not after the close: on a
        // cold model that is seconds off the wait (the WAV is banked for them).
        let cold = !whisperSource.isReady
        if cold { whisperSource.bringUpModel() }
        guard source.handToLocal() else {
            Log.info("💻 \(gesture) — \(source.name) had no take to hand over (\(a.why))")
            overlay.flash("Nothing to transcribe locally", duration: 2)
            return false
        }
        let ahead = spec.map { $0.phase == .ready ? " — its words were decoded ahead, they go in at once"
                                 : $0.phase == .running ? " — the decode ahead is running, its words are the ones" : "" } ?? ""
        Log.info("💻 \(gesture) — \(a.why): the take goes to the local model now\(cold ? " (cold — the weights are loading)" : "")\(ahead)")
        syncLocalNow()
        return true
    }

    /// The chip's `💻 Local now  ⌘⌃X` row follows `localNowAvailability`, **from
    /// one second into the transcription** (2026-09-28, Victor: *"cmd-ctrl-x
    /// should only be displayed after 1 s after starting the transcribing, if any
    /// other engine is used (wispr or 11labs)"*): never while the microphone is
    /// open, and not for a sentence the engine answers within the second — the
    /// key itself works from the first sample. **With *Prepare local transcript*
    /// ON it is `💻 Use local  ⌘⌃X` instead, and only once the words decoded
    /// ahead are in hand** (2026-09-29) — `AutoLocal.row`.
    static let localNowRowDelay: TimeInterval = 1
    private var localNowWaitingSince: CFAbsoluteTime?

    private func syncLocalNow() {
        // A parked sentence's answer (Q12) runs on its fields: the row is the live one's.
        guard !answeringInBackground else { return }
        let a = localNowAvailability()
        let waiting = a.available && a.why != "recording"
        let now = CFAbsoluteTimeGetCurrent()
        if waiting {
            if localNowWaitingSince == nil { localNowWaitingSince = now }
        } else {
            localNowWaitingSince = nil
        }
        let pastDelay = waiting && now - (localNowWaitingSince ?? now) >= Self.localNowRowDelay - 0.05
        // **Offline after the close, Wispr cannot answer: the local model takes
        // it now** (2026-10-20, the Wispr hang audit — 10-19 22:54:27 went offline
        // 6 s into a sentence and waited 27 s for Wispr's `error`). The start's
        // offline borrow (`startDictation`) only covers a sentence begun offline.
        if waiting, source === wisprSource, offlineHandOverAt < settlingFrom,
           let offline = Connectivity.shared.offlineReason {
            offlineHandOverAt = now
            Log.info("🌐 offline while Wispr Flow has the words (\(offline)) — the local model takes the take now")
            DispatchQueue.main.async { [weak self] in _ = self?.transcribeLocallyNow(from: "🌐 offline mid-sentence") }
        }
        // **The speculative decode's clock** (2026-09-29): started at
        // `budget − localEta`, held when done. **The budget running out puts the
        // local words in** (2026-10-06), and the row counts down to it.
        var specPhase: AutoLocal.SpecPhase?
        var left: TimeInterval = 0
        if let w = autoLocalWait, !w.settled {
            // Only its own sentence settles it (wave 3): with a newer sentence live
            // (a deferred Wispr take handed to the local model, say), the live
            // envelope's "not available" says nothing about the parked one's words.
            let ownSentence = w.sentence == nil || w.sentence === liveSentence
            if (w.sentence?.finished ?? false) || (ownSentence && (!a.available || source === whisperSource)) {
                // The words landed (or the sentence ended, or the local model took it).
                autoLocalWait?.settled = true
                if !fallingBack {
                    Log.info(String(format: "⏱ %@ answered %.1f s after the close — %@ its %.1f s budget",
                                    w.budget.engine, now - w.since, w.expired ? "past" : "inside", w.budget.seconds))
                }
            } else if waiting, AutoLocal.isOn, let sp = spec, sp.sentence === w.sentence {
                let elapsed = now - w.since
                left = w.budget.seconds - elapsed
                if !w.expired, elapsed >= w.budget.seconds {
                    autoLocalWait?.expired = true
                    withTrace(w.sentence) { $0.budgetExpired = elapsed }
                    let local: String
                    switch sp.phase {
                    case .ready: local = "the local words are ready — they go in now"
                    case .running: local = "the local decode is still running — its words go in when it is done"
                    case .planned: local = "the local decode has not started (no WAV yet)"
                    case .failed: local = "the local model gave no words — the engine's are the only ones coming"
                    case .skipped: local = "no local decode (under the voiced floor)"
                    case .discarded: local = "the local words were discarded"
                    }
                    Log.info(String(format: "⏱ %@ over budget — %.1f s since the close, budget %.1f s: %@",
                                    w.engineName, elapsed, w.budget.seconds, local))
                }
                learnSpecAudio(sp)
                if AutoLocal.shouldStart(elapsed: elapsed, startAt: sp.startAt, phase: sp.phase, wavKnown: sp.wav != nil) {
                    startSpec(sp)
                }
                specPhase = sp.phase
                if AutoLocal.shouldHandOver(expired: autoLocalWait?.expired == true, phase: sp.phase,
                                            handedOver: w.handedOver) {
                    autoLocalWait?.handedOver = true
                    // Off this tick: the hand-over re-enters `syncLocalNow` and
                    // tears the wait down under the lines below.
                    let sentence = w.sentence
                    DispatchQueue.main.async { [weak self] in self?.handOverAtBudget(sentence) }
                }
            }
        }
        // The caret pin's ring fills over the same budget (2026-10-20).
        if let w = autoLocalWait, !w.settled, AutoLocal.isOn {
            caretHalo.setLocalClock(since: w.since, seconds: w.budget.seconds)
        } else {
            caretHalo.clearLocalClock()
        }
        let row = AutoLocal.row(waiting: waiting, pastDelay: pastDelay, spec: specPhase, left: left)
        if row.shown, row.countdown != nil, let w = autoLocalWait {
            var first = false
            withTrace(w.sentence) { t in
                if t.rowShown == nil { t.rowShown = now - w.since; first = true }
            }
            if first {
                Log.info(String(format: "💻 the countdown to the local words is on the chip — %.2f s after the close, budget %.1f s", now - w.since, w.budget.seconds))
            }
        }
        overlay.setLocalNow(row.shown, loading: !whisperSource.isReady, countdown: row.countdown)
        // **At `now` the engine on the Transcribing line is this Mac** (2026-10-22,
        // Victor: *"când treci la modelul local, în transcribing să înlocuiești …
        // cu calculatorul … zici now și efectiv înlocuiești motorul cu local"*):
        // the budget is out and the local words are the ones going in.
        if row.shown, let c = row.countdown, c <= 0 {
            overlay.setEngineMark(Self.mark(engine: "whisper"))
            markedLocalNow = true
        } else if markedLocalNow, !fallingBack {
            // No longer at `now` — the words landed, the decode ahead failed, or a
            // new sentence took the row (tester 2026-10-22: a failed decode left 💻 up).
            // The wait is over and the local words did not take it (the engine's
            // landed first): the next sentence must not wear 💻 (review 2026-10-22).
            markedLocalNow = false
            if !answeringInBackground { overlay.setEngineMark(Self.mark(engine: engineId)) }
        }
        if a.available, localNowTick == nil {
            // 0.1 s: the decode's start is read here.
            let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.syncLocalNow() }
            localNowTick = t
            RunLoop.main.add(t, forMode: .common)
        } else if !a.available {
            localNowTick?.invalidate()
            localNowTick = nil
        }
    }
    private var localNowTick: Timer?
    /// The engine mark was turned to 💻 at the countdown's `now` — put back when the wait ends.
    private var markedLocalNow = false
    /// When the last offline hand-over fired — once per sentence (`settlingFrom`).
    private var offlineHandOverAt: CFAbsoluteTime = 0

    /// **The budget ran out and the local words are in hand: they go in**
    /// (2026-10-06) — ⌘⌃X pressed by the clock, `via: local-auto`. Only for the
    /// sentence the clock was running for, and only while its words are still out.
    private func handOverAtBudget(_ sentence: Sentence?) {
        guard let w = autoLocalWait, w.sentence === sentence, !w.settled else { return }
        // Q12 on Wispr: the clock's sentence, not a take recorded behind it.
        // A newer take already released on Wispr: its words are in hand (the release
        // waited for them), nothing to hand over — and no flash for a key he never
        // pressed (wave 12).
        if source === wisprSource, wisprSource.takeWasOvertaken(sentence?.take) {
            autoLocalWait?.settled = true
            Log.info("⏱ the budget of take \(sentence?.take ?? 0) ran out after a newer take was released — nothing to hand over")
            return
        }
        if source === wisprSource { wisprSource.handOverTake = sentence?.take }
        localAutoTake = true
        if !transcribeLocallyNow(from: "⏱ the budget ran out") {
            localAutoTake = false
            // Not read by a hand-over that never happened — a later ⌘⌃X must not
            // find it (review wave 2).
            if source === wisprSource { wisprSource.handOverTake = nil }
        }
    }
    /// The hand-over in flight is the clock's, not his ⌘⌃X — `via: local-auto`.
    private var localAutoTake = false

    // MARK: - Prepare local transcript (p95): decoded ahead, offered, never inserted (2026-09-29)

    /// **This sentence's budget on the cloud engine** — armed at the close
    /// (`dictationStoppedListening`), read by `syncLocalNow`'s tick. The budget
    /// is `DecodeRate.budget` (the engine's p95 for this length, clamped to
    /// [1.5 s, 0.3 × audio + 1 s]). It schedules the decode ahead and is logged
    /// when it runs out; **then the local words go in** (2026-10-06, Victor:
    /// *"when the timer expires, the local dictation is automatically injected"*
    /// — the 09-29 *only a human inserts* reversed). Kept after the words land, for
    /// `/test/state.localAuto`, until the next close.
    private struct AutoLocalWait {
        let budget: DecodeRate.Budget
        let since: CFAbsoluteTime
        let sinceDate: Date
        /// `ElevenLabs` · `Wispr Flow` — for the row and the log.
        let engineName: String
        /// The sentence this close belongs to — its `Sentence.fallback` is the trace.
        let sentence: Sentence?
        /// The words landed (or the sentence ended some other way).
        var settled = false
        /// The budget ran out with the words still out.
        var expired = false
        /// The clock handed the local words over (2026-10-06, `via: local-auto`).
        var handedOver = false
    }
    private var autoLocalWait: AutoLocalWait?

    /// **One sentence's local decode, run ahead and held** (2026-09-29).
    /// Victor: *"by the time p95 elapses from the start of the transcription, I
    /// must ALREADY have the local model's transcription ready … Only when the
    /// local transcription is ready do you show the … hint"*. Never two local
    /// decodes of one take: ⌘⌃X and Q14 take this one's words (or wait for them,
    /// `waiters`) through `transcribeLocally`.
    private final class SpecLocal {
        let sentence: Sentence?
        let take: Int
        let closeAt: CFAbsoluteTime
        /// Seconds after the close: `AutoLocal.specStart(budget:localEta:)`.
        let startAt: TimeInterval
        var phase: AutoLocal.SpecPhase = .planned
        var wav: URL?
        var duration: TimeInterval = 0
        var result: LocalWhisper.Result?
        var startedAt: CFAbsoluteTime?
        var readyAt: CFAbsoluteTime?
        /// ⌘⌃X or Q14 took (or is waiting for) its words.
        var consumed = false
        var waiters: [(LocalWhisper.Result?) -> Void] = []
        init(sentence: Sentence?, take: Int, closeAt: CFAbsoluteTime, startAt: TimeInterval) {
            self.sentence = sentence; self.take = take; self.closeAt = closeAt; self.startAt = startAt
        }
    }
    private var spec: SpecLocal?
    /// The trace of a sentence with no `Sentence` object (none should exist; the belt).
    private var looseTrace: AutoLocal.Trace?

    /// `POST /test/local-auto {"budget": s｜null, "localEta": s｜null}` — the next
    /// closes' budget and local ETA, forced, so a desk case can place the decode
    /// ahead against a fake engine's delay.
    private var testBudget: TimeInterval?
    private var testLocalEta: TimeInterval?

    /// `DecodeRate`'s key for the engine `source` is — the close is ours only
    /// when the source filed that key as the one in flight (a Wispr sentence his
    /// own chord opened files `wispr-flow` under any engine).
    private var sourceDecodeKey: String {
        if source === whisperSource { return DecodeRate.whisperLocal }
        if source === wisprSource { return DecodeRate.wisprFlow }
        return DecodeRate.elevenLabs
    }

    /// At the close: the budget and the decode ahead, logged. Never on the local
    /// engine (nothing to fall back to), never with the checkbox off.
    private func armAutoLocal(audio: TimeInterval, for owner: Sentence? = nil, take: Int? = nil) {
        // **A Wispr take still queued behind the sentence before it** (Q12,
        // 2026-10-21): no countdown while it waits or replays — Wispr cannot
        // answer it yet. `wisprSource.onHandedToWispr` arms it at its stop chord;
        // the countdown of the sentence before it runs on.
        if source === wisprSource, wisprSource.closingDeferred {
            Log.info("⏱ the take is queued behind the previous sentence — no countdown until Wispr Flow has it")
            return
        }
        autoLocalWait = nil
        if let old = spec { retireSpec(old, why: "a newer sentence closed") }
        spec = nil
        guard AutoLocal.isOn, source !== whisperSource, DecodeRate.activeEngine == sourceDecodeKey else { return }
        var b = DecodeRate.budget(for: audio, engine: sourceDecodeKey)
        if let forced = testBudget {
            b = DecodeRate.Budget(seconds: forced, unclamped: forced, samples: b.samples, cap: b.cap,
                                  engine: b.engine, audio: b.audio)
        }
        // **A clean sentence on Wispr waits for the formatted words** (2026-10-10,
        // `AutoLocal.wisprCleanFloor`), and every Wispr budget is 10 % longer
        // (2026-10-27, `AutoLocal.wisprPatience`).
        let sentence = owner ?? liveSentence
        let clean = sentence === liveSentence ? cleanSentence : (sentence?.env?.cleanSentence ?? cleanSentence)
        let floored = AutoLocal.budgetSeconds(b.seconds, clean: clean, wispr: source === wisprSource,
                                              forced: testBudget != nil)
        if floored > b.seconds {
            Log.info(String(format: "⏱ Wispr Flow — budget %.1f s raised to %.1f s (%@× %.1f patience)", b.seconds, floored,
                            clean && b.seconds < AutoLocal.wisprCleanFloor ? "clean floor, " : "", AutoLocal.wisprPatience))
            b = DecodeRate.Budget(seconds: floored, unclamped: b.unclamped, samples: b.samples, cap: b.cap,
                                  engine: b.engine, audio: b.audio)
        }
        let typical = DecodeRate.typical(for: audio, engine: DecodeRate.whisperLocal)
        let eta = testLocalEta ?? AutoLocal.localEta(typical: typical)
        let now = CFAbsoluteTimeGetCurrent()
        let name = source === wisprSource ? "Wispr Flow" : "ElevenLabs"
        autoLocalWait = AutoLocalWait(budget: b, since: now, sinceDate: Date(), engineName: name, sentence: sentence)
        var trace = AutoLocal.Trace(budget: b, localEta: eta)
        trace.test = testBudget != nil || testLocalEta != nil
            || (source === wisprSource ? WisprFlowDB.overridePath != nil : ElevenLabsSource.batchOverridden)
        // How long it waited for Wispr before this clock could start (Q12).
        if source === wisprSource { trace.deferred = wisprSource.deferral(take: take ?? source.take) }
        if let sentence { sentence.fallback = trace } else { looseTrace = trace }
        spec = SpecLocal(sentence: sentence, take: take ?? source.take, closeAt: now, startAt: trace.specPlanned)
        Log.info(b.logLine + String(format: " — the local transcript is prepared from +%.2f s (localEta %.2f s%@); it goes in when the budget runs out, ⌘⌃X sooner",
                                    trace.specPlanned, eta, testLocalEta != nil || testBudget != nil ? ", forced by POST /test/local-auto" : ""))
        syncLocalNow()
    }

    /// The closed take's WAV, once the source has it — or the reason there will
    /// be no decode ahead (under the voiced floor: the local model would invent
    /// a sentence, and a ⌘⌃X there is Recover).
    private func learnSpecAudio(_ sp: SpecLocal) {
        guard sp.phase == .planned, sp.wav == nil, let t = source.closedTakeAudio(take: sp.take) else { return }
        guard t.voiced >= ElevenLabsSource.fallbackVoicedFloor else {
            sp.phase = .skipped
            let why = String(format: "no local decode ahead — only %.1f s voiced (under %.1f s)", t.voiced, ElevenLabsSource.fallbackVoicedFloor)
            withTrace(sp.sentence) { $0.specNote = why }
            Log.info("🔮 \(why)")
            return
        }
        sp.wav = t.url
        sp.duration = t.duration
    }

    /// Runs the local model on the take now, delivering nothing: the words are
    /// held on `sp` and offered on the row (`Use local  ⌘⌃X`).
    private func startSpec(_ sp: SpecLocal) {
        guard sp.phase == .planned, let wav = sp.wav else { return }
        sp.phase = .running
        let now = CFAbsoluteTimeGetCurrent()
        sp.startedAt = now
        withTrace(sp.sentence) { $0.specStart = now - sp.closeAt }
        Log.info(String(format: "🔮 local transcript: decoding ahead from +%.2f s after the close (planned +%.2f s), %.1f s of audio — held, not inserted%@",
                        now - sp.closeAt, sp.startAt, sp.duration, whisperSource.isReady ? "" : " (the weights are loading)"))
        localDecode(wav: wav, duration: sp.duration) { [weak self] r in
            guard let self else { return }
            let done = CFAbsoluteTimeGetCurrent()
            sp.readyAt = done
            let words = (r?.text.isEmpty ?? true) ? nil : r
            sp.result = words
            let wasRunning = sp.phase == .running
            if wasRunning { sp.phase = words != nil ? .ready : .failed }
            self.withTrace(sp.sentence) { t in
                t.localReady = done - sp.closeAt
                if words == nil, t.specNote == nil { t.specNote = "the local model gave no words" }
            }
            let waiters = sp.waiters
            sp.waiters = []
            if !waiters.isEmpty {
                Log.info(String(format: "🔮 local transcript done +%.2f s after the close (%.2f s) — its words go where they were asked for", done - sp.closeAt, done - now))
            } else if !wasRunning {
                Log.info(String(format: "🔮 local transcript done +%.2f s after the close (%.2f s) — discarded already: wasted", done - sp.closeAt, done - now))
            } else if let words {
                Log.info(String(format: "🔮 local transcript ready +%.2f s after the close (decoded in %.2f s), %d chars — held for the budget (or ⌘⌃X)",
                                done - sp.closeAt, done - now, words.text.count))
            } else {
                Log.error(String(format: "🔮 local transcript: the local model gave no words (+%.2f s) — nothing to offer", done - sp.closeAt))
            }
            waiters.forEach { $0(words) }
            self.syncLocalNow()
        }
    }

    /// A decode ahead nobody will take — the engine answered first, a cancel,
    /// a newer sentence. Its words, if they come, are dropped.
    private func retireSpec(_ sp: SpecLocal, why: String) {
        guard !sp.consumed, sp.phase != .discarded else { return }
        let was = sp.phase
        sp.phase = .discarded
        sp.result = nil
        switch was {
        case .running: Log.info("🔮 local transcript discarded while decoding — \(why): wasted")
        case .ready: Log.info("🔮 local transcript discarded — \(why); its words were never inserted: wasted")
        case .planned: Log.info("🔮 local transcript not needed — \(why) before it started")
        default: break
        }
    }

    /// Runs `body` on the trace of `sentence` (or the loose one).
    private func withTrace(_ sentence: Sentence?, _ body: (inout AutoLocal.Trace) -> Void) {
        if let sentence {
            guard var t = sentence.fallback else { return }
            body(&t)
            sentence.fallback = t
        } else if var t = looseTrace {
            body(&t)
            looseTrace = t
        }
    }

    /// The engine's words (or its failure) reached the relay — once per sentence.
    private func noteEngineAnswered(failed: Bool = false) {
        let s = contextSentence
        let close = (autoLocalWait?.sentence === s ? autoLocalWait?.since : nil) ?? spec.flatMap { $0.sentence === s ? $0.closeAt : nil }
        guard let close else { return }
        let at = CFAbsoluteTimeGetCurrent() - close
        withTrace(s) { t in
            if t.engineAnswer == nil { t.engineAnswer = at; t.engineFailed = failed }
        }
    }

    /// **The sentence's outcome: one `📊 fallback:` line and one JSON line**
    /// (`AutoLocal.Trace`) — at the delivery, a Recover staging, a cancel. The
    /// decode ahead of a sentence whose words were not the local ones is
    /// discarded here, and counted `wasted` when it had started.
    private func finishTrace(outcome: String) {
        let s = contextSentence
        var trace: AutoLocal.Trace?
        if let s { trace = s.fallback } else { trace = looseTrace }
        guard var t = trace, t.outcome == nil else { return }
        let close = (autoLocalWait?.sentence === s ? autoLocalWait?.since : nil)
            ?? spec.flatMap { $0.sentence === s ? $0.closeAt : nil }
        let now = CFAbsoluteTimeGetCurrent()
        t.outcome = outcome
        if let close { t.toWords = now - close }
        if outcome == "engine", t.engineAnswer == nil, let close { t.engineAnswer = now - close }
        let mine = spec.flatMap { $0.sentence === s ? $0 : nil }
        let started = t.specStart != nil
        t.wasted = AutoLocal.Trace.wasted(specStarted: started, outcome: outcome)
        if let sp = mine, !outcome.hasPrefix("local-") { retireSpec(sp, why: "the sentence ended \(outcome)") }
        if let s { s.fallback = t } else { looseTrace = t }
        Log.info(t.logLine)
        AutoLocal.append(t)
    }

    /// **The local weights stay up while the decode ahead may need them** — ON
    /// and another engine picked. At launch, on every engine pick and on the
    /// checkbox; `bringUpModel` is a no-op when they are up or coming.
    private func keepLocalWarm(_ why: String) {
        guard AutoLocal.isOn, source !== whisperSource || borrowedFrom != nil, !RelayWindow.shooting else { return }
        guard !whisperSource.isReady else { return }
        Log.info("💻 prepare local transcript on — bringing the local weights up (\(why)), so the words can be ready by the budget")
        whisperSource.bringUpModel()
    }

    /// The Engine submenu's checkbox (and `POST /test/local-auto {"on"}`).
    /// **A local model picked from the Engine list** (2026-10-03). The pick is
    /// written at once (the tick follows it); the helper is replaced only if it
    /// is up (or coming up) with other weights, and only when nothing is in
    /// flight — `applyWhisperModelWhenIdle`. A helper that is down simply loads
    /// the new weights the next time anything brings it up.
    private func pickWhisperModel(_ id: String, from: String) {
        guard WhisperModels.isLoadable(id) else {
            Log.error("💻 local model pick refused (\(from)) — no weights at \(id)")
            return
        }
        WhisperModels.select(id)
        Log.info("💻 local model picked (\(from)): \(WhisperModels.displayName(id))")
        applyWhisperModelWhenIdle()
    }

    /// Whether a model switch is waiting for an idle moment — `GET /engine.whisperModelPending`.
    private(set) var whisperModelPending = false

    /// **Never under a sentence.** `restartBlockers` is the restart gate's own
    /// list (every engine dictating or transcribing, the local fallback, a
    /// sentence queued, audio staged for Recover); while it is not empty, or the
    /// helper is still loading, ask again in a second. The helper's own queue
    /// would finish a decode before the stop anyway; the gate is so the next
    /// sentence does not meet a cold model it did not ask for.
    private func applyWhisperModelWhenIdle() {
        let want = WhisperModels.selected
        let helperUp = whisperSource.isReady || whisperSource.isLoading
        guard helperUp, whisperSource.isLoading || whisperSource.loadedModel != want else {
            if whisperModelPending { Log.info("💻 local model switch: nothing left to do") }
            whisperModelPending = false
            return
        }
        let why = restartBlockers + (whisperSource.isLoading ? ["the helper is still loading"] : [])
        guard why.isEmpty else {
            if !whisperModelPending {
                Log.info("💻 local model switch waits for idle — \(why.joined(separator: ", "))")
            }
            whisperModelPending = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.applyWhisperModelWhenIdle() }
            return
        }
        whisperModelPending = false
        Log.info("💻 local model switch: \(whisperSource.loadedModel ?? "?") → \(want) — replacing the helper")
        whisperSource.restartHelper()
    }

    private func setAutoLocal(_ on: Bool, from: String) {
        AutoLocal.isOn = on
        Log.info("⏱ prepare local transcript (p95) \(on ? "ON" : "OFF") — \(from)")
        if on {
            keepLocalWarm("the checkbox")
        } else {
            if let sp = spec { retireSpec(sp, why: "the checkbox went off") }
            autoLocalWait = nil
        }
        status.refreshAutoLocal()
        syncLocalNow()
    }

    // Item 4: **a Wispr sentence never waits for Wispr Flow to start.**

    /// When the relay last launched Wispr Flow itself.
    private var wisprLaunchedAt: CFAbsoluteTime?
    private var wisprLaunches = 0
    /// `POST /test/local-auto {"wisprDown": true}` — Wispr read as not running at a start.
    private var testWisprDown = false
    /// `POST /test/local-auto {"fakeLaunch": true}` — the launch logged, not executed.
    private var testFakeWisprLaunch = false

    /// Why Wispr Flow cannot take a sentence now — not running, or launched by
    /// the relay under `AutoLocal.wisprStartupGrace` ago. Nil = it can.
    private func wisprNotUpForAutoLocal() -> String? {
        if testWisprDown { return "is not running (POST /test/local-auto wisprDown)" }
        // Item 4 (batch 4): the process's age too, whoever launched it (TX9).
        let running = wisprSource.isReady
        let age = testWisprAge ?? wisprProcessAge()
        let why = AutoLocal.wisprNotUp(running: running, processAge: age,
                                       launchedByRelayAgo: wisprLaunchedAt.map { CFAbsoluteTimeGetCurrent() - $0 })
        if let why, testWisprAge != nil { return why + " (POST /test/local-auto wisprAge)" }
        return why
    }

    /// Seconds since Wispr Flow's main process started — nil when it is not running.
    private func wisprProcessAge() -> TimeInterval? {
        let pid = WisprFlowSource.wisprMainPid
        return pid > 0 ? ProcessClock.age(pid) : nil
    }
    /// `POST /test/local-auto {"wisprAge": s｜null}` — Wispr's process read as this old.
    private var testWisprAge: TimeInterval?

    /// Wispr Flow opened in the background for the next sentence — by its
    /// bundle path, never `open -a` (the nested helper) and never activated.
    private func launchWisprInBackground() {
        if let at = wisprLaunchedAt, CFAbsoluteTimeGetCurrent() - at < 30 { return }
        wisprLaunchedAt = CFAbsoluteTimeGetCurrent()
        wisprLaunches += 1
        if testFakeWisprLaunch {
            Log.info("🚀 Wispr Flow would be launched in the background now (fake — POST /test/local-auto fakeLaunch)")
            return
        }
        if wisprSource.isReady {
            Log.info("🚀 Wispr Flow is already running — not launched again")
            return
        }
        Log.info("🚀 launching Wispr Flow in the background for the next sentence (as a login item — no hub window)")
        WisprWedge.launchHidden { _, error in
            if let error { Log.error("🚀 Wispr Flow did not launch — \(error)") }
        }
    }

    /// **Nothing of the relay's is on Wispr Flow** — what `WisprWedge` waits for
    /// before it kills a wedged Wispr: no engine recording, no sentence being
    /// transcribed, queued or falling back, and Wispr's own microphone shut.
    private var wisprQuietForRestart: Bool {
        let engines: [DictationSource] = [elevenSource, elevenLiveSource, whisperSource, wisprSource]
        if engines.contains(where: { $0.isRecording }) { return false }
        if source.phase.name != "idle" || fallingBack { return false }
        if [parkedSentence, liveSentence].contains(where: { $0.map { !$0.finished } == true }) { return false }
        return !wisprSource.wisprMicOpenNow
    }

    /// `GET /test/state.localAuto`.
    private func describeAutoLocal() -> [String: Any] {
        var out: [String: Any] = ["on": AutoLocal.isOn]
        if let w = autoLocalWait {
            out["budget"] = w.budget.seconds
            out["p95"] = w.budget.unclamped
            out["quantile"] = DecodeRate.budgetQuantile
            out["cap"] = w.budget.cap
            out["samples"] = w.budget.samples
            out["engine"] = w.budget.engine
            out["audio"] = w.budget.audio
            out["since"] = Outbox.iso(w.sinceDate)
            out["left"] = w.settled ? NSNull() : max(0, w.budget.seconds - (CFAbsoluteTimeGetCurrent() - w.since))
            out["expired"] = w.expired
            out["settled"] = w.settled
        } else {
            for k in ["budget", "since", "left", "engine"] { out[k] = NSNull() }
            out["expired"] = false
        }
        // **Never true since 2026-09-29** — nothing inserts on a clock any more.
        out["fired"] = false
        if let sp = spec {
            func rel(_ t: CFAbsoluteTime?) -> Any { t.map { $0 - sp.closeAt } ?? NSNull() }
            out["spec"] = ["startAt": sp.startAt, "startedAt": rel(sp.startedAt), "readyAt": rel(sp.readyAt),
                           "phase": sp.phase.rawValue, "wasted": (sp.phase == .discarded && sp.startedAt != nil),
                           "consumed": sp.consumed, "chars": sp.result?.text.count ?? NSNull(),
                           "wav": sp.wav?.lastPathComponent ?? NSNull()] as [String: Any]
        } else {
            out["spec"] = NSNull()
        }
        let t = autoLocalWait?.sentence?.fallback ?? looseTrace
        out["trace"] = t?.json ?? NSNull()
        out["forced"] = ["budget": testBudget ?? NSNull(), "localEta": testLocalEta ?? NSNull()] as [String: Any]
        out["wispr"] = ["down": testWisprDown, "fakeLaunch": testFakeWisprLaunch, "launches": wisprLaunches,
                        "processAge": wisprProcessAge() ?? NSNull(), "fakeAge": testWisprAge ?? NSNull(),
                        "notUp": wisprNotUpForAutoLocal() ?? NSNull(),
                        "launchedAgo": wisprLaunchedAt.map { CFAbsoluteTimeGetCurrent() - $0 } ?? NSNull()] as [String: Any]
        out["localReady"] = whisperSource.isReady
        out["network"] = Connectivity.shared.json().merging(["offline": Connectivity.shared.offlineReason ?? NSNull()]) { a, _ in a }
        return out
    }

    /// **The WAV through the local model, as the result the failed engine
    /// would have handed over** — brings the weights up if they are down
    /// (polled, as `LocalWhisperSource.whenModelUp` does; 90 s, then nil). On
    /// the main queue.
    /// `POST /test/local-fallback` calls it with a corpus WAV, delivering nothing.
    ///
    /// **The words decoded ahead are this take's words** (2026-09-29): ready →
    /// handed over at once; running → waited for; planned → started now. Never
    /// a second decode of one take.
    private func transcribeLocally(wav: URL, duration: TimeInterval, standingInFor failed: String,
                                   forced: Bool = false, said: [ShotMarker.Said] = [],
                                   _ done: @escaping (DictationResult?) -> Void) {
        // Read once, at the hand-over: the flag is the clock's, for this take only.
        let byClock = forced && localAutoTake
        localAutoTake = false
        func finish(_ r: LocalWhisper.Result?, ahead: String?) {
            guard let r, !r.text.isEmpty else {
                Log.error("↪️ the local model heard no words in it")
                return done(nil)
            }
            // **A sign-off alone is silence** (2026-11-12, `TranscriptGuard.stockPhrases`).
            if TranscriptGuard.isOn, TranscriptGuard.stockOnly(r.text) {
                Log.error("↪️ the local model said only \"\(r.text.prefix(60))\" — the sign-off it invents on silence; no words heard")
                return done(nil)
            }
            Log.info("↪️ transcribed on this Mac instead of \(failed)\(byClock ? " (the budget ran out)" : forced ? " (⌘⌃X)" : "")\(ahead.map { " — \($0)" } ?? "") — \(r.text.count) chars")
            var sentence = DictationResult(
                text: r.text, language: r.language, audio: wav, duration: duration,
                engine: "whisper-local",
                warning: forced ? nil : "⚠️ \(failed) was unavailable — transcribed on this Mac",
                delivery: .route, via: forced ? (byClock ? "local-auto" : "local-forced") : "local-fallback",
                // The failed engine spliced its markers into this very file.
                markersInAudio: true,
                engineLabel: LocalWhisperSource.modelLabel,
                // Same WAV the failed engine recorded, so its cues share the ruler.
                words: r.words,
                // …and the markers it spoke into it, read back off these words.
                said: said,
                unsure: LocalWhisper.isUnsure(r))
            if let cut = TranscriptGuard.cutStockTail(&sentence) {
                Log.info("✂️ \"\(cut)\" cut off the end of the local words — the sign-off Whisper invents")
            }
            done(sentence)
        }
        if let sp = spec, !sp.consumed, sp.phase != .discarded,
           sp.wav.map({ $0.standardizedFileURL.path == wav.standardizedFileURL.path })
               ?? (sp.phase == .planned && sp.sentence === contextSentence && sp.sentence != nil) {
            switch sp.phase {
            case .ready:
                sp.consumed = true
                let r = sp.result
                let age = sp.readyAt.map { CFAbsoluteTimeGetCurrent() - $0 } ?? 0
                DispatchQueue.main.async { finish(r, ahead: String(format: "decoded ahead, ready %.1f s before it was asked for", age)) }
                return
            case .running:
                sp.consumed = true
                sp.waiters.append { r in finish(r, ahead: "the decode ahead, waited for") }
                return
            case .planned:
                sp.consumed = true
                sp.wav = wav
                sp.duration = duration
                sp.waiters.append { r in finish(r, ahead: "the decode ahead, started at the request") }
                startSpec(sp)
                return
            case .failed, .skipped, .discarded:
                break
            }
        }
        localDecode(wav: wav, duration: duration) { r in finish(r, ahead: nil) }
    }

    /// **One local decode of a WAV** — the weights brought up if they are down
    /// (polled, 90 s, then nil), a helper found dead brought back once, the
    /// round trip filed with `DecodeRate`. The result as the model gave it
    /// (empty text included). Main queue in, main queue out.
    private func localDecode(wav: URL, duration: TimeInterval, _ done: @escaping (LocalWhisper.Result?) -> Void) {
        whisperSource.bringUpModel()
        var asked = Date()
        var revived = false
        func decode() {
            guard whisperSource.isReady else {
                guard Date().timeIntervalSince(asked) < 90 else {
                    Log.error("↪️ the local model did not come up in 90 s")
                    return done(nil)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { decode() }
                return
            }
            let started = Date()
            whisperSource.transcribe(wav: wav.path, words: forceLocalWords || wantsLocalWordTimings) { r in
                DispatchQueue.main.async {
                    // **A helper found dead by this very request is brought back
                    // and asked again** (2026-09-26, the test plan's TR10). A
                    // SIGKILLed helper still read `ready`, so the write hit a
                    // closed pipe, `markDead` fired, and the fallback gave up
                    // 35 ms after it started — the sentence staged for Recover
                    // while a model was ten seconds from answering. `ready` false
                    // after a nil answer is exactly that case; once, with the
                    // 90 s load window started over.
                    if r == nil, !revived, !self.whisperSource.isReady {
                        revived = true
                        asked = Date()
                        Log.error("↪️ the local helper was dead — bringing it back up and asking again")
                        self.whisperSource.bringUpModel()
                        return decode()
                    }
                    if let r, !r.text.isEmpty {
                        DecodeRate.record(audio: duration, decode: Date().timeIntervalSince(started),
                                          chars: r.text.count, compression: r.compressionRatio)
                    }
                    done(r)
                }
            }
        }
        decode()
    }

    private func dictationEndedForGood(_ end: DictationEnd) {
        // **The sentence is over** (Q12) — whichever one's fields are in.
        if let s = contextSentence { s.finished = true; s.state = "done" }
        // A parked sentence's end (Q12): its fields only — the microphone, the
        // chip and the gestures are the live sentence's.
        let bg = answeringInBackground
        // **A guess that was never confirmed ends here too.** The source drops a
        // speculative ring 1.5 s after a chord no microphone followed, and the
        // flag it raised lives on this side of the protocol.
        if !bg { speculative = false }
        // ☠️ with no words — read before the resets below put the flags down.
        let wordless: Bool
        switch end {
        case .silent: wordless = true
        case .failed(let why, _, _): wordless = why == DictationEnd.heardNothing
        default: wordless = false
        }
        let kamikazeAlone = wordless && kamikaze && !quickAsk && !spawnPending
            && !(cleanSentence && !cleanRedirected)
        // 🎙️ A window of the room picked, nothing said: the window alone is the question.
        let roomAlone = wordless && quickAsk ? quickRoom : nil
        let roomFollowUp = quickFollowUp
        if quickAsk, !bg { RoomPick.close() }
        let aloneAtCaret = latchedAtCaret, aloneTo = latch?.target
        // A sentence that never reached `deliver` must not hand its kind to the
        // next one (`caretPrompt` / `cleanSentence`, 2026-09-23).
        if case .delivered = end {} else {
            caretPrompt = false
            cleanSentence = false
            quickAsk = false
            quickFollowUp = false
            quickGoogle = false
            quickGoogleToo = false
            quickRoom = nil
            submitAfterClean = false
        }
        if !bg { hotkeys.ownCleanSentence = false }
        switch end {
        case .delivered:
            break
        case .silent(let why):
            finishTrace(outcome: "silent")
            endSettling(reason: why.isEmpty ? "nothing was recorded" : why)
            // No words, so no `deliver` to consume a caret sentence's flag.
            pasteMode = false
            if !why.isEmpty { overlay.flash(why, duration: 8) }
            if !bg { overlay.setTranscribing(false) }
            clearSpawn()
            abandonDictation("the source returned nothing")
        case .cancelled(let audio, let duration):
            finishTrace(outcome: "cancelled")
            endSettling(reason: "cancelled", quiet: true)
            if let audio { keepCancelled(wav: audio, duration: duration) }
            else { Log.info("🗑️ dictation cancelled — nothing had been recorded yet") }
            clearCancelledDictationState()
        case .failed(let why, let audio, let duration):
            finishTrace(outcome: "recover")
            lastFailure = (why, engineId, Date())
            // **Both halves of `DictationEnd.failed`.** The banner is long
            // because the recovery is a menu row he has to go and click, and the
            // staging area holds the WAV for five minutes: a networked
            // recogniser that could not be reached has left the only copy of a
            // sentence he has already said.
            endSettling(reason: why)
            // A device turned down to nothing is said first (2026-10-15,
            // `InputDevice.silencedReason`): Recover cannot fix a take at -60 dB.
            if roomAlone != nil {
                Log.info("🎙️ \(why) — no words over the picked window; it is asked alone")
            } else if let silenced = InputDevice.silencedReason() {
                Log.error("🔇 \(why) — \(silenced)")
                overlay.flash("⚠️ \(why) — \(silenced). Turn it up, then recover it from the menu", duration: 12)
            } else if audio == nil {
                // Nothing was recorded (a microphone that never opened or
                // closed, 2026-11-22): there is nothing in the menu to recover.
                overlay.flash("⚠️ \(why)", duration: 12)
            } else {
                overlay.flash("⚠️ \(why) — recover it from the menu", duration: 12)
            }
            if !bg { overlay.setTranscribing(false) }
            if let audio { keepCancelled(wav: audio, duration: duration) }
            clearSpawn()
            abandonDictation("the recogniser could not be reached")
            clearCancelledDictationState()
        }
        if kamikazeAlone { kamikazeWithoutWords(atCaret: aloneAtCaret, to: aloneTo) }
        if let room = roomAlone {
            Log.info("🎙️ nothing said — the room's \(RoomTranscript.label(room.seconds)) goes to the quick model alone")
            settledRoom(room) { [weak self] room in
                guard let self, let room else { return }
                self.askQuick(room.header(asked: nil), prompt: room.prompt(question: nil), followUp: roomFollowUp)
            }
        }
        guard !bg else { return }
        if listening {
            // ❌ A cancelled sentence whose engine never reported the close still tears.
            if closingOnCancel && chimedOpen { StartChime.play(cancelled: true) }
            closingOnCancel = false
            chimedOpen = false
            listening = false
            // No close came, so no `FaceRead.end()`: the camera goes off now.
            FaceRead.shared.discard()
            overlay.setListening(false)
            // A sentence that ended before its close: `endDictation` may have
            // put the row up, and no settle was opened to take it down.
            overlay.setTranscribing(false)
            chipStoppedAt = nil
        }
        syncBorrowedGestures()
    }

    // MARK: - The settle

    /// **The ring goes down when the words land, not when the microphone shuts.**
    ///
    /// Between the two is the transcription — another app's round trip for Wispr
    /// Flow, the model's for the local one — and it is exactly the stretch in
    /// which Victor is waiting and the beacon used to be already dark.
    ///
    /// - Parameter atCaret: what the ring was saying about the destination when
    ///   the microphone closed, kept so the chevrons do not disarm underneath the
    ///   settle.
    /// **The recording that just closed, from whichever recorder held it** —
    /// the relay's own, or the meter beside a Wispr sentence (the only recorder
    /// open for one Wispr's chord started, or for Wispr as the Engine).
    private func lastTake() -> [Int16] {
        if let live = liveMeter { return live.lastTake }
        return (wisprMicSentence ? wisprSource.meter : source.meter).lastTake
    }

    /// **Point the rewind at the window this sentence lands in** (2026-09-30):
    /// the latched terminal's, or the focused window for a caret sentence. Read
    /// off the main thread (AppleScript for a Terminal tab); an answer that
    /// comes back after another sentence has closed is dropped.
    ///
    /// **No window to aim at — the middle of the pointer's screen** (2026-10-01).
    /// Victor: *"când n-ai pe ce centra tunelul … pe centrul ecranului pe care e
    /// mouse-ul"* — a new session (🔼 ↑: its terminal does not exist yet), a
    /// sentence whose terminal is no longer bound, or a window that did not answer.
    private func aimRewind() {
        rewindAimToken &+= 1
        let token = rewindAimToken
        let target = latch?.target
        let screenAim = Self.pointerScreenMiddle()
        caretHalo.rewindOrbitRadius = nil
        caretHalo.rewindCaret = nil
        caretHalo.rewindLanding = nil
        caretHalo.spawnLanding = nil
        guard latchedAtCaret || target != nil else {
            Log.info(String(format: "⏪ the rewind aims at the middle of the pointer's screen (%.0f, %.0f) — no window to land in",
                            screenAim.x, screenAim.y))
            settleAim = screenAim
            // **A spawn's Sparks flies into the corner where the prompt panel is
            // about to come up** (2026-10-14, Victor: *"the stars effect … should
            // go into the corner … where the preview prompt window appears in a
            // moment … Rather than going directly to where the new terminal will
            // land, you don't know where the new terminal is going to land"*).
            // Supersedes 2026-10-10's `SpawnTerminal.predictedFrame` — a guess at
            // Terminal's placement that it did not always honour. The dock then
            // fits the stars onto the real panel; the send flight carries the
            // panel on to the window.
            if spawnPending, let corner = overlay.promptCornerEstimate() {
                Log.info(String(format: "⏪ the stars fly to the prompt panel's corner — (%.0f, %.0f)", corner.midX, corner.midY))
                caretHalo.spawnLanding = NSPoint(x: corner.midX, y: corner.midY)
            }
            return
        }
        settleAim = nil
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let frame = TerminalBinding.receivingWindowFrame(target)
            let caret = frame.flatMap { TerminalBinding.receivingCaret(target, in: $0) }
            DispatchQueue.main.async {
                guard let self, token == self.rewindAimToken, self.settling else { return }
                guard let frame else {
                    Log.info(String(format: "⏪ the rewind aims at the middle of the pointer's screen (%.0f, %.0f) — no window found for %@",
                                    screenAim.x, screenAim.y, target?.address ?? "the caret"))
                    self.settleAim = screenAim
                    self.caretHalo.rewindAim = screenAim
                    return
                }
                Log.info(String(format: "⏪ the rewind aims at the middle of %@ (%.0f, %.0f)%@",
                                target?.address ?? "the focused window", frame.midX, frame.midY,
                                caret.map { String(format: " — its caret at (%.0f, %.0f)", $0.x, $0.y) } ?? " — no caret found in it"))
                self.settleAim = NSPoint(x: frame.midX, y: frame.midY)
                self.caretHalo.rewindOrbitRadius = RewindTimeline.orbitRadius(for: frame.size)
                self.caretHalo.rewindCaret = caret
                self.caretHalo.rewindLanding = frame
                self.caretHalo.rewindAim = self.settleAim
            }
        }
    }
    private var rewindAimToken = 0

    /// The middle of the screen the pointer is on, in Cocoa global space (the
    /// space `NSEvent.mouseLocation` and `NSScreen.frame` share).
    private static func pointerScreenMiddle() -> NSPoint {
        let p = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(p) }) ?? NSScreen.main
        else { return p }
        return NSPoint(x: screen.frame.midX, y: screen.frame.midY)
    }

    private func beginSettling(atCaret: Bool) {
        settling = true
        settlingAtCaret = atCaret
        settlingFrom = CFAbsoluteTimeGetCurrent()
        stateLock.lock()
        let spokenFor = dictationStartedAt.map { Date().timeIntervalSince($0) } ?? 0
        stateLock.unlock()
        settleEstimate = DecodeRate.seconds(for: max(0, spokenFor))
        syncBorrowedGestures()
        // The tap's back click reads `sentenceQueueAccepts`, which the same-click
        // window keeps false for 0.8 s after the stop (Q12): pushed again after it.
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.queueStartAfterStop + 0.05) { [weak self] in
            self?.syncBorrowedGestures()
        }

        armSettleGiveUp()
    }

    /// **The backstop, and it steps aside for a recogniser that is still
    /// answering** (2026-09-13).
    ///
    /// Eight seconds is Wispr's p99 and it is the right number for *nothing has
    /// come back*. It is the wrong number for a row that says `processing`:
    /// Wispr's own tail runs to 22.8 s, and giving up on a sentence that is
    /// visibly arriving is how an 81-second dictation was lost once already. So
    /// the give-up asks the source first and re-arms while the answer is *still
    /// working*.
    ///
    /// **With no ceiling of its own since 2026-09-26** (the test plan's R1:
    /// TL8, TL15, TR11, TL25). It gave up at 30 s — 180 s for the fallback —
    /// while an upload or a decode was still running, and a new sentence could
    /// then start under the old one's late reply, which took the new one's
    /// flags, pictures and destination. The recognisers bound themselves now:
    /// Scribe's 20 s request timeout and one retry, the local model's 90 s for
    /// the weights and 300 s for a decode (after which its helper is killed),
    /// so *still working* always ends. A cancel still ends it at once.
    private func armSettleGiveUp() {
        settleGiveUp?.cancel()
        let giveUp = DispatchWorkItem { [weak self] in
            guard let self, self.settling else { return }
            let waited = CFAbsoluteTimeGetCurrent() - self.settlingFrom
            if self.fallingBack {
                Log.info(String(format: "the settle waits: the local model is standing in — %.0f s in", waited))
                return self.armSettleGiveUp()
            }
            if let live = self.liveSentence, !live.waiting.isEmpty {
                // D2: nothing older in flight any more — its turn is now, not never.
                if self.parkedSentence.map({ $0.finished }) ?? true {
                    Log.error(String(format: "🧾 sentence #%d's words were still waiting with nothing before them — delivering them now (D2), %.0f s in", live.id, waited))
                    self.drainSentences()
                    if self.settling { self.armSettleGiveUp() }
                    return
                }
                Log.info(String(format: "the settle waits: sentence #%d's words wait for the one before — %.0f s in", live.id, waited))
                return self.armSettleGiveUp()
            }
            if self.source.phase.isWaitingForWords || self.source.answersPending > 0 {
                Log.info(String(format: "the settle waits: %@ is still %@ — %.0f s in",
                                self.source.name,
                                self.source.phase.status.isEmpty ? "working" : self.source.phase.status,
                                waited))
                return self.armSettleGiveUp()
            }
            self.endSettling(reason: "timed out waiting for the text")
        }
        settleGiveUp = giveUp
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleTimeout, execute: giveUp)
    }

    /// The words landed, or gave up, or a new dictation overtook this one.
    /// Says which, and how long after the microphone closed — the one line that
    /// makes *"the ring went away too early"* answerable from the file.
    private func endSettling(reason: String, quiet: Bool = false) {
        guard settling else { return }
        settling = false
        settlingAtCaret = false
        settleTake = []
        settleAim = nil
        // The give-up on the clock is the live sentence's (Q12): a parked one's
        // was put down when it was parked.
        if !answeringInBackground {
            settleGiveUp?.cancel()
            settleGiveUp = nil
        }
        // The promise is kept (or given up on), so the row goes with it —
        // `setTranscribing` is idempotent and this is the one place the wait
        // ends, whichever way it ended. Not a parked sentence's (Q12): the row
        // on screen is the live one's.
        if !answeringInBackground { overlay.setTranscribing(false) }
        if !quiet {
            RingDown.noteSettled(reason)
            // **No longer `⚡ ring down`** (2026-09-13): the ring came down at the
            // microphone's close, and this line is the *words* landing. The two
            // used to be the same instant and the day they stopped being one is
            // the day the log started lying about which.
            Log.info(String(format: "✍️ the words landed: %@ — %.0f ms after the microphone closed",
                            reason, (CFAbsoluteTimeGetCurrent() - settlingFrom) * 1000))
        }
        syncBorrowedGestures()
    }


    /// When the held right ⌘⌥ opened the clean sentence it owns — 0 when it
    /// owns none (2026-09-25, `HotkeyTap.onCleanHold`).
    private var cleanHoldAt: CFAbsoluteTime = 0 {
        didSet { overlay.setHeldPair(cleanHoldAt > 0) }
    }
    /// A hold shorter than this is a brushed modifier, not a sentence: thrown
    /// away rather than uploaded.
    private static let cleanHoldFloor: CFAbsoluteTime = 0.35

    /// A note the next panel should carry under its transcript — set by the
    /// source's confidence gate, consumed by the `showSentPrompt` that follows it.
    private var pendingPromptWarning: String?

    // MARK: - The relay's own microphone

    /// Whether the wheel may open the microphone.
    ///
    /// **On whether or not anything is bound, since 2026-09-11.** It was
    /// `isBound`, and it was the one gate *Unbound is inert* deliberately
    /// refused to widen when the spawn and the caret were let through: those two
    /// bypass the flag in the tap, where the bare wheel cannot. The argument was
    /// that a recording with nowhere to go is a room taped for nobody, and
    /// `holdsForBind` took the premise away (the words waited for the terminal).
    /// The hold went on 2026-11-22 — a bound prompt with nothing bound is refused
    /// in `startDictation` — and the wheel stays captured: its double click is
    /// the new session, bound or not (`onWheelDoubleSpawn`).
    ///
    /// **It has a price and the price is outside this app**: with *Use Logi
    /// Gestures* unticked, the wheel is the relay's for as long as the relay is
    /// running, so middle-click stops opening links in Chrome and closing tabs
    /// in VS Code — which is exactly the cost Victor named when he moved the
    /// gestures onto the side buttons (*"folosesc middle click sa inchid de ex
    /// taburi chrome/vsc"*). In the **default** mode it costs nothing at all:
    /// `HotkeyTap` hands every mouse button straight back there and the dictate
    /// gesture is a chord on the side buttons. If it grates, this line is the
    /// one to put back to `isBound`.
    private func syncLocalCapture() {
        hotkeys.localCapture = true
        // Deliberately its own flag: the unbind chord is the one gesture that
        // still applies to a relay that is not listening, because what it acts on
        // is the binding rather than the microphone.
        hotkeys.bound = isBound
    }

    /// The forward click (F7): a caret prompt, or the stop of the one open —
    /// `hotkeys.onPasteToggle`, and `POST /test/gesture {"name": "forward-click",
    /// "direct": true}` with no key on the wire (batch 4).
    private func forwardClickToggle() {
        if listening || source.isRecording { endDictation() }
        else if settling || source.phase.isWaitingForWords, let why = queueRefusal() {
            Log.info("🔼 forward click while the words are still in flight — nothing to start, nothing to stop (\(why))")
            if why.hasPrefix("two sentences") {
                overlay.flash("⏳ Two sentences in flight — wait for one to land", duration: 3)
            }
        }
        else { startDictation(paste: true) }
    }

    /// **When the relay closed the live sentence for him** — its recording ended
    /// by something other than his stop, the recipient latched then (F1, batch 4:
    /// `latchIfNeverClosed`). The stop gesture he gives a moment later is for
    /// that sentence: it is taken as said, and it neither re-routes the words nor
    /// opens a new sentence. Nil once used, and at every new sentence.
    private var closedForHimAt: CFAbsoluteTime?
    private static let lateStopWindow: CFAbsoluteTime = 30

    /// Start a dictation, or finish the one that is open.
    ///
    /// A **toggle**, not a push-to-talk: the dictations that go to an agent run
    /// to a minute or more, and a mouse button held for a minute is a hand that
    /// cannot do anything else — including take the screenshots (mouse 4) that
    /// the same minute is for.
    private func toggleDictation(flipsDestination: Bool = false) {
        // **F1 (lab wave 4): the late stop of a sentence the relay closed for
        // him** — nothing re-routed, nothing opened (a new sentence here would be
        // parked behind the decode and run on to the ceiling).
        if !listening, !source.isRecording, let at = closedForHimAt {
            closedForHimAt = nil
            let age = CFAbsoluteTimeGetCurrent() - at
            if age < Self.lateStopWindow, fallingBack || settling || liveInFlight {
                Log.info(String(format: "🧷 a stop gesture %.1f s after the relay closed this sentence for him — "
                                + "taken as its stop: its words still go where it was latched, nothing opened (F1)", age))
                return
            }
        }
        guard listening || source.isRecording else { return startDictation() }
        // **🔼→ during a caret dictation aims it at the terminal rather than
        // ending it** (2026-09-14). Victor: *"if I am bound but I start a
        // transcription at caret, if I do the gesture to start a bound
        // transcription … then it should turn into a bound transcription to the
        // terminal that is currently bound instead of being a free transcription
        // at the caret"*. It is the rule the relay already keeps — *the recipient
        // is whoever the relay is pointed at when the microphone closes*.
        //
        // **…and 🔼 → on a bound sentence takes it to the caret, so the gesture
        // is a toggle** (2026-10-05). Victor: *"If, during a bound dictation, I
        // do the gesture again to start a bound dictation, that dictation
        // becomes a caret. If I'm repeating it one more time, it gets back to
        // the bound status, so it's a toggle, just like kamikaze is."* 🔼 is the
        // stop; the wheel's toggle keeps its own (`flipsDestination` is the
        // gesture's alone), and a spawn is not a bound sentence — 🔼 ↑ owns its
        // destination. **Whether or not its terminal is still bound**
        // (2026-11-22): unbound under him is when he most needs the caret.
        //
        // **…and with nothing bound a caret sentence stays at the caret**
        // (2026-11-22, Victor: *"Să nici nu pornească în modul de bound dacă
        // n-am terminal legat"*). From 2026-10-01 this re-bound the terminal
        // bound last and aimed the sentence at it, the words held for that bind
        // if it was slow or failed (`aimAtPreviousTerminal`, gone with the
        // hold). Now nothing flips into *bound* without a binding: the sentence
        // goes on as it was — caret prompt, plain words or ⚡ question — and the
        // chip says which key would give it a terminal. ⌘⌃B mid-sentence still
        // redirects it (`showBound`, deliberate).
        //
        // The table is `BoundPromptGate.flip` (unit-tested).
        switch BoundPromptGate.flip(gesture: flipsDestination, atCaret: pasteMode, spawn: spawnPending,
                                    pickInFlight: spawnPickInFlight != nil, bound: isBound) {
        case .toBound:
            aimAtBoundTerminal()
        case .toCaret:
            aimAtCaret()
        case .stay:
            Log.info("↪️ 🔼 → mid-sentence with nothing bound — the sentence stays where it was going (no flip to a terminal that is not there)")
            overlay.flash(BoundPromptGate.nothingBound, duration: 3)
        case .end:
            endDictation()
        }
    }

    /// **A plain dictation started over a Claude Code terminal binds it and goes
    /// there** (2026-10-22, Victor: *"când apăs dictare simplă la caret și se
    /// întâmplă să ai sub focus un terminal cu Claude, să te și legi la acest
    /// terminal … fără animația de a trage terminalul … ca și cum aș fi apăsat
    /// click forward și apoi dictare legată"*). The microphone opens at once, as
    /// for any plain sentence; the question — Terminal.app in front, a live Claude
    /// Code on its tab (`frontClaudePromptTTY`, `osascript` + `ps`) — is asked
    /// beside it, and a yes binds that tab with no flight and turns the sentence
    /// to it the way 🔼 → does (`aimAtBoundTerminal`): 🔽 is still its stop.
    /// VS Code's terminal is not bound this way — a binding there is the IDE's.
    private func bindClaudeInFront() {
        guard !quickAsk else { return }
        let sentence = liveSentence
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        // Still this plain sentence, still open, not redirected — asked on main,
        // before the binding moves and again after (review 2026-10-22: the bind
        // used to happen first and a failed check left the chip on the old one).
        let stillOurs: () -> Bool = { [weak self] in
            guard let self else { return false }
            return (sentence == nil || self.liveSentence === sentence) && (self.listening || self.source.isRecording)
                && self.cleanSentence && !self.cleanRedirected && !self.quickAsk
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self, let tty = TerminalBinding.frontClaudePromptTTY(bundleID: front) else { return }
            let short = (tty as NSString).lastPathComponent
            var ours = false
            var already: TerminalBinding.Target?
            DispatchQueue.main.sync {
                ours = stillOurs()
                already = self.terminal.target.flatMap { $0.handle.tty == short ? $0 : nil }
            }
            guard ours else { return }
            guard let bound = already ?? self.terminal.bind(tty: tty) else {
                Log.info("📍 a plain dictation over Claude Code on \(short) — it could not be bound; the words stay at the caret")
                return
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                // A binding that moved is always shown, whatever the sentence did since.
                if already == nil {
                    self.boundAt = Date()
                    self.showBound(bound)
                }
                guard stillOurs() else {
                    Log.info("📍 bound to Claude Code on \(short), but the plain sentence ended or turned meanwhile — it keeps its course")
                    return
                }
                Log.info("📍 a plain dictation over Claude Code on \(short) — \(already == nil ? "bound to it (no flight)" : "already bound"), the words go there; still plain to the hand (🔽 stops it, no shutter)")
                self.aimAtBoundTerminal()
                self.cleanAutoBound = true
                self.syncBorrowedGestures()
            }
        }
    }

    /// Point a sentence aimed at the bound terminal at the caret instead — the
    /// other half of `aimAtBoundTerminal`, see `toggleDictation`. It becomes
    /// what 🔼 would have opened: the caret **prompt**, envelope and all (a
    /// plain sentence that was redirected goes back to being plain words —
    /// unless something is attached to it by now: then it stays a prompt).
    private func aimAtCaret() {
        pasteMode = true
        var stillPrompt = false
        if cleanSentence {
            // **Once it carries an attachment there is no way back to plain**
            // (2026-10-08). Victor: *"once I'm in the prompting mode, then I
            // have any of these attached … It will be unable for me to get back
            // into the plain dictation mode."* Plain words would drop them, so
            // it becomes what 🔼 would have opened: the caret prompt.
            if hasAttachments {
                stillPrompt = true
                cleanSentence = false
                cleanRedirected = false
                submitAfterClean = false
                caretPrompt = true
            } else {
                cleanRedirected = false
            }
            cleanAutoBound = false
        } else {
            caretPrompt = true
        }
        overlay.setSpawnDestination("caret", icon: RelayWindow.pinGlyph)
        syncBorrowedGestures()
        overlay.flash(stillPrompt ? "↩️ to the caret — still a prompt (it has attachments)" : "↩️ to the caret",
                      duration: stillPrompt ? 2.5 : 1.5)
        Log.info("↩️ redirected mid-sentence — these words go to the caret, not the bound terminal"
                 + (stillPrompt ? "; a plain sentence turned prompt keeps its attachments, so it stays a prompt" : ""))
    }

    /// Anything attached to the open sentence — pictures (taken or on their
    /// way), a film, highlights, typed notes.
    private var hasAttachments: Bool {
        if film != nil || !filmsStopping.isEmpty || !pendingFilms.isEmpty { return true }
        stateLock.lock()
        defer { stateLock.unlock() }
        return picturesTaken > 0 || !pendingShots.isEmpty || pendingScreen != nil
            || pendingSelection != nil || !pendingExtraSelections.isEmpty
    }

    /// Take a sentence already in flight off the caret and point it at the bound
    /// terminal — see `toggleDictation`.
    ///
    /// `pasteMode` is the whole of the change: the destination is latched at the
    /// microphone's close (`latchedAtCaret`), which has not happened yet, so
    /// clearing the flag now is enough for the words to go the other way. The
    /// ring is re-synced because its `atCaret` reading is what tells him which
    /// of the two he is talking into, and a ring that goes on saying *caret*
    /// after he has redirected is the kind of lie this app takes seriously.
    private func aimAtBoundTerminal() {
        retarget(to: terminal.target?.label ?? "the terminal")
        Log.info("↪️ redirected mid-sentence — these words go to the bound terminal, not the caret")
    }

    /// The caret sentence's aim moved to a terminal — `aimAtBoundTerminal`.
    private func retarget(to label: String) {
        pasteMode = false
        dropQuestion(for: label)
        // **A clean sentence goes too** (2026-09-26, TG13): `deliver` sends a
        // `cleanSentence` to the caret whatever `pasteMode` says, so the flash
        // said `↪️` and the words landed at the caret. `cleanSentence` itself
        // stays — the back click is still this sentence's stop — and `deliver`
        // reads this instead.
        if cleanSentence { cleanRedirected = true; submitAfterClean = false }
        cleanAutoBound = false
        overlay.setSpawnDestination(nil)
        syncBorrowedGestures()
        overlay.flash("↪️ to \(label)", duration: 1.5)
    }

    /// **A ⚡ question sent to an agent instead is that agent's prompt** — the
    /// envelope it already is, delivered where the gesture pointed; no answer
    /// pop-up (2026-10-15).
    private func dropQuestion(for label: String) {
        guard quickAsk else { return }
        // A follow-up's earlier turns go with it — the agent continues the conversation.
        if quickFollowUp, !quickThread.isEmpty {
            carriedQuestions = Array(quickThread.suffix(QuickAsk.turnsKept))
            Log.info("⚡ \(carriedQuestions.count) earlier question(s) go with it")
        }
        quickAsk = false
        quickFollowUp = false
        quickGoogle = false
        quickGoogleToo = false
        quickRoom = nil
        RoomPick.close()
        Log.info("⚡ the question goes to \(label) as a prompt — no quick answer")
    }

    /// **Ask the source for a microphone**, and dress the gesture while it opens.
    ///
    /// This is `startLocalRecording` with the recorder taken out of it: what is
    /// left is the destination the gesture is arming (a spawn, the caret) and the
    /// question of whether the source can serve it at all. Everything that used
    /// to follow `mic.start` — the context shot, the chip, the bookkeeping — has
    /// moved into `dictationBegan`, because with Wispr Flow the microphone opens
    /// a beat later and may open without ever being asked.
    ///
    /// `spawn` is ⬆️: this dictation carries its own destination, so it is
    /// allowed through the one gate a bare one is not — having a binding.
    ///
    /// There is no *resumed* second run any more (2026-09-26): a cold local
    /// model records at once and its WAV waits for the weights, so one gesture
    /// is one call.
    ///
    /// `deferContext` is the bare wheel at rest, reachable only with *Use Logi
    /// Gestures* off: its context shot is taken at the **release**, not the
    /// press, so the picture is of the screen his finger left.
    private func startDictation(spawn: Bool = false, paste: Bool = false,
                                deferContext: Bool = false, clean: Bool = false, quick: Bool = false,
                                followUp: Bool = false, wake: Bool = false, noContext: Bool = false) {
        // **☎️ Claude Desktop's voice call holds the room** (2026-12-09, `ClaudeVoice`):
        // both apps would hear him, so no Walkie sentence opens until the call ends.
        if ClaudeVoice.shared.isBusy, !(listening || source.isRecording) {
            Log.info("🚫 start refused — a Claude Desktop voice call is on (☎️)")
            overlay.flash("☎️ Claude voice call on — end it first", duration: 3)
            return
        }
        // **A bound prompt needs a bound terminal** (2026-11-22, Victor: *"Să nici
        // nu pornească în modul de bound dacă n-am terminal legat"*) — asked
        // before anything else, so nothing is parked, flagged or opened for a
        // gesture that has nowhere to send. A bind still resolving (⌘⌃B pressed
        // a second ago, `osascript` not back yet) banks the press instead: the
        // bind's landing opens the microphone, its failure drops it with its
        // own flash.
        if !(listening || source.isRecording) {
            switch BoundPromptGate.start(spawn: spawn, paste: paste, bound: isBound, bindInFlight: bindInFlight) {
            case .open: break
            case .bank:
                recordWhenBound = true
                Log.info("🎙️ a bound prompt asked while the bind is still resolving — banked; the microphone opens when it lands")
                return
            case .refuse:
                return refuseUnbound("bound prompt not started")
            }
        }
        // **Never twice.** Every caller is a gesture that means "start", and two
        // of them arriving in one turn — a hold timer and a release racing for
        // the same press, the menu row clicked on a session already opening —
        // used to reach the recorder twice.
        // **`settling` is in the guard since 2026-09-13**, and it is the same
        // fact `onPasteToggle` above states in its own words: between the
        // microphone closing and the words landing there is a sentence in flight,
        // and a second one opened on top of it takes the first one's swallow
        // window with it. Every caller here is a gesture that means *start*, and
        // none of them means *start another one over the last*.
        //
        // **And `phase.isWaitingForWords`, and never silently** (2026-09-26, the
        // test plan's R1 and §3.19). A start while the last sentence's words
        // were still in flight let the late reply take this one's flags,
        // pictures and destination (TL8, TL15 — the side-button start already
        // refused there, this one did not); and a refusal said nothing, so a
        // flag left standing looked like a dead gesture (TR18). The line names
        // the flag and its age; a `listening` with no recorder behind it for
        // longer than `stuckListeningAfter` is put down here and the start goes
        // on.
        if let why = startBlocker() {
            guard clearStuckListening(by: "a start gesture"), startBlocker() == nil else {
                Log.info("🚫 start refused — \(why)")
                // **A third sentence is refused out loud** (Q12).
                if why.hasPrefix(Self.localStillWorking) {
                    overlay.flash("⏳ The previous sentence is still being transcribed locally", duration: 3)
                } else if why.hasPrefix("two sentences") {
                    overlay.flash("⏳ Two sentences in flight — wait for one to land", duration: 3)
                } else if source === wisprSource {
                    // Q16 (2026-09-28): Wispr does not queue — said on the chip,
                    // not only in the log (W9).
                    overlay.flash("⏳ Wispr Flow takes one sentence at a time", duration: 3)
                }
                return
            }
        }
        // **And not over a Wispr sentence this app is not running** (2026-09-18).
        //
        // The guard above is the relay asking itself; this one asks the other
        // application. They are different questions exactly when the Engine is
        // **not** Wispr: 🔽 → posts Wispr's chord raw in every engine, and a
        // dictation Victor starts with Wispr's own keyboard chord is invisible
        // here too — so with the local model or ElevenLabs wired up, nothing
        // above knows Wispr is already listening, and ⌘⌃D would open a second
        // microphone on the same voice. Victor, 2026-09-18: *"E absurd să
        // pornesc două motoare de transcriere simultan. Trebuie exclusiv, ba
        // unu, ba altu."*
        //
        // **Asked only when the live source is not the Wispr one.** With Wispr
        // as the Engine its own `isRecording` is the better answer — it is the
        // state machine with four witnesses behind it — and three CoreAudio
        // reads on the way into every dictation buy nothing there.
        // **Since 2026-09-28 (W6) asked on Engine = Wispr too**: under Q9 his own
        // right ⌥⇧ sentence never sets `isRecording`, so this is the only thing
        // that stops ⌘⌃D / 🔼 posting the hands-free toggle into it.
        // **Not for a start Wispr will defer** (Q12, 2026-10-21): no chord goes
        // out now, and the release asks W6 again before its own.
        // **No microphone, no sentence** (2026-11-22): refused here, said on the
        // chip, instead of a ring over a recording of silence. Not for Wispr's
        // own microphone, and not while macOS has yet to ask.
        if source !== wisprSource, Permissions.denied(.microphone) {
            Log.error("dictate gesture refused — the Microphone permission is missing")
            Permissions.hint(.microphone, every: 2)
            return
        }
        let wisprDefers = source === wisprSource && wisprSource.wouldDeferStart
        if !source.isRecording, !wisprDefers, wisprMic.sampleIsRunningInput() {
            Log.error("dictate gesture refused — Wispr Flow's microphone is already open")
            overlay.flash("⚠️ Wispr Flow is listening — one engine at a time", duration: 5)
            return
        }
        // **No engine borrow over a sentence still in flight** (review 2026-10-22):
        // a borrow swaps `source` to the local model, and every check that reads
        // `source` then asks the wrong engine about the parked Wispr sentence —
        // its Q14 fallback refused (Recover), ⌘⌃X and the countdown refused, and
        // `dropDeadParked` letting it go while Wispr still works on it. Refused
        // out loud instead; the next start after its words land borrows as before.
        if noBorrowOverInFlight(wisprDefers: wisprDefers) {
            Log.error("dictate gesture refused — Wispr Flow cannot take it and the previous sentence is still in flight (no borrow over it)")
            overlay.flash("⏳ The previous sentence is still being transcribed", duration: 3)
            return
        }
        // **The sentence in flight steps aside** (Q12): its fields are parked in
        // it before this one's flags are set — see `Sentence`.
        let parkedHere: Bool
        if Self.sentenceQueueOn, source.queuesSentences || fallingBack, let live = liveSentence, !live.finished {
            if liveInFlight { parkLiveSentence(); parkedHere = parkedSentence === live }
            else { live.finished = true; parkedHere = false }
        } else { parkedHere = false }
        // Set before the gate below and before anything reads `hasDestination` (gone 2026-11-22):
        // it *is* the answer for a spawn.
        spawnPending = spawn
        // A folder chosen for a previous sentence must never ride this one.
        spawnFolder = nil
        pasteMode = paste
        // Every caller that passes `paste` is the forward click (or its route
        // from a desk) — the caret **prompt** (2026-09-23). A relay-started
        // sentence is never a plain one.
        caretPrompt = paste && !clean
        // **Except the back click on an Engine that is not Wispr** (2026-09-25,
        // `HotkeyTap.onCleanToggle`): the relay's own source, the clean
        // envelope — words only, at the caret, whatever is bound.
        cleanSentence = clean
        quickAsk = quick
        quickFollowUp = quick && followUp
        quickGoogle = false
        quickGoogleToo = false
        quickRoom = nil
        wakeTake = wake
        // A wake whose sentence ended with neither words nor a cancel.
        if !wake { closeWake("lost") }
        hotkeys.ownCleanSentence = clean
        submitAfterClean = false
        contextAtWheelRelease = deferContext
        noContextShot = noContext
        // **W19 (2026-09-28): the folder menu only for a start the source took**
        // — with Wispr quit, 🔼 ↑ opened the menu and left `spawnPending` up for
        // a sentence that never started (TW15, 4/4 in the lab).
        let offerFolders = spawn

        // A source that records its own WAV opens the microphone unready: the
        // cloud engine with no key (the local model transcribes what it cannot,
        // `fallBackToLocal`), and the local model with its weights still loading
        // (the WAV waits for them at the stop — 2026-09-26, *"le bufferizezi
        // tu"*). Only Wispr Flow can be not-ready here, and its own `start()`
        // says so (`Wispr Flow is not running`) in the flash below.

        // **A Wispr sentence never waits for Wispr Flow to start** (auto fallback,
        // 2026-09-28 — Victor: *"10 s startup time is killing"*). Not running, or
        // launched by the relay moments ago: this sentence is the local model's
        // (Q21's one-sentence borrow — the relay's own microphone, decoded at the
        // close), and Wispr is launched in the background for the next one.
        var borrowedForWispr = false
        // Not the checkbox's since 2026-09-29: it governs only the decode ahead
        // and its row; a Wispr that is not up is a hard failure, like Q14.
        if source === wisprSource, let down = wisprNotUpForAutoLocal() {
            borrowEngine(whisperSource, for: "Wispr Flow \(down) — auto fallback")
            if source === whisperSource {
                borrowedForWispr = true
                launchWisprInBackground()
                overlay.flash(AutoLocal.wisprStartingFlash, duration: 3)
            }
        }
        // **Nor for a Wispr still finishing the take the relay gave up on**
        // (2026-10-06): it would ignore the chord, and the sentence found out 12 s
        // in. Same engine for every gesture — this is the hard-failure borrow,
        // decided here, once, for all four (bound, caret, new session, clean).
        // **Nor offline** (2026-10-19, Victor: *"walkie talkie should default to
        // local when wisprflow is selected without internet"*): Wispr transcribes
        // in the cloud, takes the sentence, and fails it after its own *Is your
        // internet connected?*. The Engine stays Wispr; the next sentence online
        // is Wispr's again.
        if source === wisprSource, !borrowedForWispr, let offline = Connectivity.shared.offlineReason {
            borrowEngine(whisperSource, for: "Wispr Flow needs the internet — \(offline)")
            if source === whisperSource {
                borrowedForWispr = true
                Connectivity.shared.recheck()
                overlay.flash(AutoLocal.wisprOfflineFlash, duration: 3)
            }
        }
        // **Unless Wispr defers the start** (Q12, 2026-10-21, Victor: *"buffer the
        // wav and then hand it to Wispr whenever it's ready"*): the relay records
        // now and posts the chord once the row is done — still Wispr's sentence.
        if source === wisprSource, !borrowedForWispr, !wisprDefers, let row = wisprSource.stillFinishingAbandonedRow {
            borrowEngine(whisperSource, for: "Wispr Flow is still finishing row \(row), the take handed to this Mac — it would ignore the chord")
            if source === whisperSource {
                borrowedForWispr = true
                overlay.flash(AutoLocal.wisprBusyFlash, duration: 3)
            }
        }
        if let why = source.start() {
            if borrowedForWispr { returnBorrowedEngine("the start was refused") }
            cleanSentence = false
            quickAsk = false
            quickFollowUp = false
            quickGoogle = false
            quickGoogleToo = false
            wakeTake = false
            hotkeys.ownCleanSentence = false
            // W19: none of this gesture's flags outlive its refusal.
            clearSpawn()
            pasteMode = false
            caretPrompt = false
            contextAtWheelRelease = false
            noContextShot = false
            overlay.flash("⚠️ \(why)", duration: 6)
            Log.error("\(source.name) did not start: \(why) — the gesture's flags cleared (spawnPending, pasteMode)")
            if parkedHere { liveSentence = nil; unparkIfIdle() }
            return
        }
        if offerFolders {
            overlay.setSpawnDestination("✨ \(Self.spawnFolderName)", mark: "✨")
            // **As early as the press allows** — Victor's ask, 2026-09-04. Its
            // clock is his reading time, which starts at the accepted start.
            // **Not for a wake** (2026-11-12): he may be across the room, and
            // the menu's default is the folder anyway.
            if !wake { offerSpawnFolders() }
        }
        // **And now nothing happens until the microphone is open.** For the local
        // model that is this same turn; for Wispr Flow it is Electron waking up.
        // `dictationBegan` is where the sentence is actually opened.
    }

    /// End the dictation that is open — the words follow when the source has
    /// them.
    private func endDictation() {
        guard listening || source.isRecording else { return }
        // **Every stop of a plain dictation ends in a Return** (2026-11-22, Victor:
        // *"toate stopurile să dea și enter la final"*) — 🔼, right ⌘ ×2, the menu,
        // whatever called this; the bare 🔽 asked for it already (`onBackSubmit`).
        // Not a cancel, which never comes through here. The shell-prompt guard
        // (Q18, `submitAfterCleanWords`) still holds the Return back at a shell.
        if cleanSentence, !cleanRedirected { submitAfterClean = true }
        // **The wave leaves before the source is told to stop** (2026-11-22): the local
        // recorder's `stop()` drops `isRecording` in the call, so the check below never
        // passed on the local engine and the wave had not been seen since 2026-11-16.
        if listening, recorderBehindListening { stopWaveOnce() }
        source.stop()
        // **A stop with nothing behind it says so** (2026-09-26, TR18): the
        // relay's `listening` with no microphone under it used to swallow the
        // gesture without a line until the ten-minute ceiling.
        if listening, !recorderBehindListening { clearStuckListening(by: "a stop gesture") }
        // **The chip answers the press, not the close** (2026-11-04, Victor: *"un
        // lag între apăsarea pe butonul … și momentul când se vede … că trece în
        // transcribing"*). On Wispr the close waits for the bridge to drain —
        // 171 ms at the median, 925 ms at p90, 6.5 s at worst — and the chip kept
        // saying `Listening` through it, though his voice was cut at the press
        // (`WisprFlowSource.stopMachine`). Only the chip moves: the recipient, the
        // ring and the budget still belong to the close.
        if listening, recorderBehindListening {
            if chipStoppedAt == nil {
                chipStoppedAt = CFAbsoluteTimeGetCurrent()
                // **And so does the whole screen, once a sentence** (2026-11-05):
                // a second press during the bridge's drain is not a second stop.
                stopWaveOnce()
            }
            overlay.setListening(false)
            overlay.setTranscribing(true, audio: spokenSoFar)
        }
    }

    // MARK: - Flags that refuse a gesture, named (2026-09-26, TR18)

    /// When `listening` last went up — the age a refusal reports.
    private var listeningSince: CFAbsoluteTime = 0
    /// When `speculative` last went up.
    private var speculativeSince: CFAbsoluteTime = 0

    /// A `listening` with no recorder behind it this long is put down by the
    /// next gesture that meets it (or by the check that gesture arms). 30 s is
    /// Wispr's `captureTimeout`: past it nothing is listening for these words.
    /// The ten-minute ceiling stays as the backstop for a flag no gesture meets.
    private static let stuckListeningAfter: CFAbsoluteTime = 30

    /// A microphone that answers for `listening`: the source's, Wispr's (a
    /// sentence his own chord started while another engine is picked), or a
    /// chord still waiting for Wispr's microphone.
    /// The stop's wave, once a sentence: it wipes the pointer's dust (never the edge,
    /// which stays until the words are in). Victor, 2026-11-22: *"un semn vizual evident
    /// că am terminat de vorbit"*.
    private var stopWaveAt: CFAbsoluteTime = 0
    private func stopWaveOnce() {
        let now = CFAbsoluteTimeGetCurrent()
        guard now - stopWaveAt > 2 else { return }
        stopWaveAt = now
        StopWave.fire(at: NSEvent.mouseLocation)
        if !caretHalo.flyToCorner() { caretHalo.wipeWithTheWave() }
    }

    private var recorderBehindListening: Bool {
        source.isRecording || wisprSource.isRecording || speculative
    }

    /// What stands in the way of a new sentence, with its age — nil when nothing does.
    private func startBlocker() -> String? {
        let now = CFAbsoluteTimeGetCurrent()
        if listening {
            return String(format: "`listening` (%.1f s old%@)", now - listeningSince,
                          recorderBehindListening ? "" : ", no recorder behind it")
        }
        if source.isRecording { return "`isRecording` (\(source.name)'s microphone is open)" }
        if speculative {
            return String(format: "`speculative` (%.1f s old — waiting for a microphone)", now - speculativeSince)
        }
        // **D (lab wave 2, 2026-09-28): a sentence the local model is still
        // decoding steps aside, whatever the engine** — parked like a Q12
        // sentence (`fallbackParks`), its words delivered to its latched
        // destination when the decode returns. Where it cannot be parked, the
        // start is refused out loud; it is never closed under its decode (two
        // answers were dropped that way in the lab, silently).
        if fallingBack {
            // No ledger entry to park it in (a sentence opened below `dictationBegan`'s
            // guard): refused, never opened over its fields.
            guard let live = liveSentence, !live.finished else {
                return "\(Self.localStillWorking) (it has no sentence to park it in)"
            }
            if let why = fallbackParkRefusal() { return "\(Self.localStillWorking) (\(why))" }
            // The same click twice is still not a new sentence (Q12's window).
            let sinceStop = now - settlingFrom
            if settling, sinceStop < Self.queueStartAfterStop {
                return String(format: "%.2f s after the stop — the same click, not a new sentence", sinceStop)
            }
            return nil
        }
        // **Q12 (2026-09-26 batch 6): a start while the words are in flight is
        // queued, not refused** — unless two sentences are already in flight, the
        // engine takes one at a time, or the one in flight cannot be parked
        // (`queueRefusal`). Batch 3's refusal below stands for those.
        let inFlight = settling || source.phase.isWaitingForWords || source.answersPending > 0
            || parkedSentence != nil || !(liveSentence?.waiting.isEmpty ?? true)
        if inFlight, Self.sentenceQueueOn, source.queuesSentences {
            guard let why = queueRefusal() else { return nil }
            if why.hasPrefix("two sentences") { return "two sentences are already in flight (Q12: max 2)" }
            return String(format: "the words are still in flight (%.1f s since the microphone closed) — %@",
                          now - settlingFrom, why)
        }
        if settling {
            return String(format: "`settling` (%.1f s since the microphone closed — the words are still in flight)",
                          now - settlingFrom)
        }
        if source.phase.isWaitingForWords {
            let status = source.phase.status.isEmpty ? "transcribing" : source.phase.status
            return "the last sentence's words are still in flight (\(source.name): \(status))"
        }
        return nil
    }

    /// The live sentence is still on its way (Q12): the evidence, not the flag
    /// — a `Sentence` whose end was never reported must not hold anything up.
    fileprivate var liveInFlight: Bool {
        guard let live = liveSentence, !live.finished else { return false }
        return settling || fallingBack || source.phase.isWaitingForWords
            || source.answersPending > 0 || !live.waiting.isEmpty
    }

    /// The refusal a start meets while the local model decodes the last sentence (D).
    static let localStillWorking = "the previous sentence is still being transcribed locally"

    /// **Can the sentence the local model is decoding be parked?** Nil = yes.
    /// What the park cannot carry is `queueRefusal`'s list: a second sentence
    /// already parked, a spawn's folder menu, a film still recording.
    fileprivate func fallbackParkRefusal() -> String? {
        guard Self.sentenceQueueOn else { return "the sentence queue is off" }
        if parkedSentence.map({ !$0.finished }) ?? false { return "two sentences are already in flight" }
        if spawnPending || spawnPickInFlight != nil { return "it is opening a new session" }
        if film != nil || !filmsStopping.isEmpty { return "it is still filming" }
        return nil
    }

    private var stuckCheck: DispatchWorkItem?

    /// **A `listening` no microphone answers for.** Older than
    /// `stuckListeningAfter`: put down now, with a line — returns true. Younger:
    /// said, and a check armed for the moment it turns that old, so the gesture
    /// that found it is enough (a legitimate sentence has a recorder by then and
    /// the check leaves it alone). Main queue.
    @discardableResult
    private func clearStuckListening(by gesture: String) -> Bool {
        guard listening, !recorderBehindListening else { return false }
        let since = listeningSince
        let age = CFAbsoluteTimeGetCurrent() - since
        guard age > Self.stuckListeningAfter else {
            Log.error(String(format: "🧷 stuck `listening`? %@ met it %.1f s old with no recorder behind it — "
                             + "it is put down at %.0f s unless a microphone opens", gesture, age,
                             Self.stuckListeningAfter))
            stuckCheck?.cancel()
            let check = DispatchWorkItem { [weak self] in
                guard let self, self.listening, self.listeningSince == since else { return }
                self.clearStuckListening(by: "the check \(gesture) armed")
            }
            stuckCheck = check
            DispatchQueue.main.asyncAfter(deadline: .now() + (Self.stuckListeningAfter - age) + 0.2, execute: check)
            return false
        }
        Log.error(String(format: "🧹 `listening` stuck %.0f s with no recorder behind it — put down (%@)", age, gesture))
        _ = cancelDictationInFlight(reason: String(format: "a stuck `listening` (%.0f s, no recorder)", age), quiet: true)
        return !listening
    }

    /// **Ten minutes, and the sentence ends wherever it was going** — Victor,
    /// 2026-09-20: *"Uneori se întâmplă să rămână pornit microfonul în dictare.
    /// Vreau să implementăm un hard stop la zece minute … la minutul zece,
    /// efectiv se întrerupe dictarea și se termină. Orice ar fi fost, legată,
    /// nelegată, se termină."*
    ///
    /// The failure it closes is a microphone nobody is talking into: a gesture
    /// that opened a dictation he walked away from, a Wispr window that never
    /// sent its terminal row, a recogniser that died with its input running.
    /// Until now the only thing that ended those was Victor noticing, and what
    /// he noticed by was the ring — which is to say, minutes later.
    ///
    /// **It stops, it does not cancel.** *"Injectează la cursor sau trimite la
    /// terminalul legat sau deschide terminalul nou, dacă e un terminal nou"* —
    /// so this is `source.stop()`, the ordinary end of every sentence, and the
    /// words go through the destination the dictation already had. Ten minutes
    /// of speech is not something to throw away because a clock ran out; a
    /// cancel here would be the ceiling deciding the sentence was worthless.
    ///
    /// **The chip has been saying so for two minutes.** `RelayWindow` washes the
    /// `Listening...` row from the eighth minute and blinks it through the
    /// ninth, off `RelayWindow.overrunCeiling` — this reads the same constant so
    /// the warning cannot end up being about a different minute than the stop.
    private var dictationCeilingDeadline: TimeInterval { RelayWindow.overrunCeiling }

    /// Armed in `dictationBegan`, put down in `dictationStoppedListening`. A
    /// `DispatchWorkItem` rather than a `Timer` for the reason
    /// `wisprHearingCap` is one: it is a single deadline that is far more often
    /// cancelled than reached.
    private func armDictationCeiling() {
        dictationCeiling?.cancel()
        let cap = DispatchWorkItem { [weak self] in self?.dictationCeilingReached() }
        dictationCeiling = cap
        DispatchQueue.main.asyncAfter(deadline: .now() + dictationCeilingDeadline, execute: cap)
    }

    private func disarmDictationCeiling() {
        dictationCeiling?.cancel()
        dictationCeiling = nil
    }

    private func dictationCeilingReached() {
        dictationCeiling = nil
        guard listening || source.isRecording else { return }
        Log.info("⏱️ ten minutes — the ceiling ends this dictation and delivers what it has")
        // **A recogniser with nothing to stop leaves the relay's own state
        // standing**, which is the failure `cancelDictationInFlight` documents
        // at length: `listening` is the relay's claim, `isRecording` is the
        // source's, and they come apart exactly when this ceiling is most likely
        // to be the thing that fires. With a microphone open there is a sentence
        // to deliver; with none there is only a ring to put down, and nothing to
        // deliver it to.
        guard source.isRecording else {
            _ = cancelDictationInFlight(reason: "the ten-minute ceiling, with no recogniser behind it")
            return
        }
        // Said out loud, because the one thing worse than a dictation that runs
        // for ten minutes is one that ends without him knowing why — the panel
        // that follows is about the words, not about the clock.
        overlay.flash("⏱️ 10 min — dictation stopped", duration: 3)
        endDictation()
    }

    /// **Ask which folder, without making it a question he has to answer.**
    ///
    /// The menu appears where the mouse was when he started talking, names the
    /// repos he pinned plus the five he has most recently been working in, and
    /// takes itself off screen three seconds later. Not answering it is the
    /// ordinary case and costs nothing: the spawn opens in `~/workspace`, which
    /// is what it has always done.
    ///
    /// **The pick is only taken while the spawn is still pending.** The menu
    /// outlives short sentences — three seconds is longer than some dictations —
    /// and `send` consumes the destination on its way onto the `Message`. A click
    /// after that belongs to nothing: the words are already in flight, and
    /// silently moving a folder under them would be worse than ignoring it.
    /// **Turn the dictation already in flight into a spawn.** Same recording, same
    /// words — only the destination changes: the terminal it lands in does not
    /// exist yet, so the folder menu is offered exactly as at a fresh spawn press.
    ///
    /// Two gestures reach it: the wheel clicked a second time (`onWheelDoubleSpawn`,
    /// Wheel mode) and **🔼 ↑ made while a sentence is open** (`onGestureSpawn`,
    /// Logi mode — 2026-09-22). The side button used to be a spawn *only at rest*:
    /// mid-sentence the guard dropped it on the floor, so the one moment the
    /// decision is actually made — half a sentence in, realising this belongs in a
    /// new terminal — was the one moment the gesture did nothing at all. Victor:
    /// *"atunci când, în timpul unei dictări, mă hotărăsc să pornesc într-un
    /// terminal nou, să meargă în continuare gestul"*.
    ///
    /// **A caret sentence converts as well** (2026-10-04, reverses Q7 of
    /// 2026-09-26). Victor: *"o dictare la caret se poate transforma într-o
    /// dictare în terminal nou, făcând gestul în sus. Să îmi arate atunci din nou
    /// dialogul cu unde vreau să pornesc."* The caret is taken off it the way
    /// 🔼 → takes it off for a terminal (`retarget`): `pasteMode` cleared, a
    /// clean sentence marked `cleanRedirected` so it carries the agent's envelope.
    ///
    /// **A sentence already headed for a new session gets the menu again**
    /// (2026-10-05) — it used to be ignored. Victor: *"I should be able to do the
    /// gesture of forward and swipe up to choose another target … Even if I
    /// already am in the state of opening in a new terminal, I might be able to
    /// choose a new one, or I may just as well leave it in a new terminal."* The
    /// spawn stays as it is — folder already picked included — until a row is
    /// clicked; letting the menu fade changes nothing.
    ///
    /// Returns false when there is nothing to convert.
    @discardableResult
    private func convertDictationToSpawn() -> Bool {
        guard listening else { return false }
        if spawnPending {
            Log.info("✨ 🔼 ↑ on a sentence already headed for a new session — folder menu again")
            offerSpawnFolders()
            return true
        }
        if pasteMode {
            pasteMode = false
            if cleanSentence { cleanRedirected = true; submitAfterClean = false }
            cleanAutoBound = false
            dropQuestion(for: "a new session")
            Log.info("✨ 🔼 ↑ on a caret sentence — off the caret, into a new session")
        }
        spawnPending = true
        spawnFolder = nil
        overlay.setSpawnDestination("✨ \(Self.spawnFolderName)", mark: "✨")
        // The ring's halo is per destination — it stops saying *caret* now.
        syncBorrowedGestures()
        offerSpawnFolders()
        return true
    }

    private func offerSpawnFolders() {
        SpawnFolderMenu.show(at: NSEvent.mouseLocation,
                             bound: terminal.target?.handle.tty) { [weak self] choice in
            // **A late pick is refused, terminal rows included**: `send` clears
            // `spawnPending` as it takes the words, so a click after that
            // belongs to a sentence already delivered.
            guard let self = self, self.spawnPending else { return }
            // **A session closed earlier, taken back** (2026-12-05) — resumed
            // under the pointer, and the sentence goes to it.
            if let closed = choice.closed {
                self.resumeIntoSpawn(closed)
                return
            }
            // **A session line is not a folder: it is the session
            // he wants, already running** (2026-09-23, *"a submenu opens that
            // lets me bind this prompt to that terminal"*).
            if let tty = choice.tty {
                self.redirectSpawn(toTTY: tty)
                return
            }
            self.spawnFolder = choice.path
            // **The folder he picked gets a row of its own, behind the ✨** —
            // the shape a binding has (*"ca și cum aș fi fost deja bind-uit la
            // un alt astfel de terminal"*, 2026-09-07), with the ✨ where
            // Terminal's icon was since 2026-10-07 (*"the new [✨] should be
            // there instead of that console icon"*). The ✨ then leaves
            // `Listening...`: it says *not yet running* once, on the row that
            // names the folder. See `RelayWindow.spawnCollapsed`.
            self.overlay.setSpawnDestination(choice.name, mark: "✨", icon: RelayWindow.sparkleGlyph,
                                             logo: ProjectLogo.logo(forDirectory: choice.path))
            Log.info("✨ spawn folder chosen — \(choice.path)")
        }
    }

    /// **The spawn's sentence goes to a session that is already running** — a
    /// pick from the spawn menu's *Active Terminals* submenu (2026-09-23).
    ///
    /// Same effect as ⌘⌃B on that terminal, and the words then leave through
    /// the ordinary bound-terminal delivery (`deliverToTerminal` →
    /// `writeToTerminalApp`, its Return and its review-paste Return) — there is
    /// no second delivery path for this.
    ///
    /// **The spawn is taken back here, synchronously, not in `showBound`.**
    /// `showBound` drops a spawn only while the microphone is open (`listening`),
    /// and the menu is still answering for a second or two after it closes —
    /// the settle. A pick made there would bind the terminal and let the words
    /// open a new session anyway. Cleared at the click, `send` can no longer
    /// read the sentence as a spawn whenever it arrives.
    ///
    /// **And the words wait for the bind** (`spawnPickInFlight`): the bind is an
    /// `osascript` off the main thread, and words arriving inside it would
    /// otherwise go to whatever was bound *before* — a terminal he did not pick.
    /// `commit` parks them in `pickWaiting` and the bind's answer here sends
    /// them. One sentence, one destination: nothing is dropped, nothing is
    /// sent twice.
    ///
    /// **A pick that cannot bind leaves the spawn standing.** The terminal can
    /// close between the listing and the click; then the sentence goes where it
    /// was going before he touched the submenu — a new session, in the folder
    /// he had picked if he had — rather than into the terminal bound before.
    private func redirectSpawn(toTTY tty: String) {
        Log.info("🖥️ spawn → \(tty), picked from the folder menu (\(listening ? "mid-sentence" : "during the settle"))")
        let folder = spawnFolder
        clearSpawn()
        spawnPickInFlight = tty
        pickWaiting = []
        DispatchQueue.global(qos: .userInitiated).async {
            let bound = self.terminal.bind(tty: tty)
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                var waiting: [Message] = []
                if self.spawnPickInFlight == tty {
                    self.spawnPickInFlight = nil
                    waiting = self.pickWaiting
                    self.pickWaiting = []
                }
                guard let bound = bound else {
                    self.spawnAfterFailedPick(tty: tty, folder: folder, waiting: waiting)
                    return
                }
                Log.info("📍 re-bound to \(bound.address) from the folder menu")
                // **Bound, not raised** (Victor, 2026-10-08: *"the terminal
                // application pops in front. It should not … I usually don't
                // care where it is"*). The words reach it wherever it sits.
                self.showBound(bound)
                // The words that arrived while the bind resolved go to the pick.
                for var m in waiting {
                    Log.info("🖥️ the pick's bind landed — sending the sentence that waited for it")
                    m.target = bound
                    self.commit(m)
                }
            }
        }
    }

    /// The fallback `redirectSpawn` promises: the spawn back, however far the
    /// sentence has got — held (its words arrived during the pick), still being
    /// spoken or being transcribed, or already gone somewhere (nothing to do).
    private func spawnAfterFailedPick(tty: String, folder: String?, waiting: [Message]) {
        Log.error("🖥️ \(tty) could not be bound — the sentence stays a new session")
        // Its words arrived while the bind resolved: they open the session.
        if !waiting.isEmpty {
            overlay.flash("⚠️ no terminal on \(tty) — opened a new session", duration: 4)
            for var m in waiting {
                m.spawn = true
                m.directory = folder ?? Self.spawnDirectory
                commit(m)
            }
            return
        }
        guard listening || settling else {
            overlay.flash("⚠️ no terminal on \(tty)", duration: 3)
            return
        }
        spawnPending = true
        spawnFolder = folder
        if let folder = folder {
            overlay.setSpawnDestination((folder as NSString).lastPathComponent, mark: "✨",
                                        icon: RelayWindow.sparkleGlyph, logo: ProjectLogo.logo(forDirectory: folder))
        } else {
            overlay.setSpawnDestination("✨ \(Self.spawnFolderName)", mark: "✨")
        }
        overlay.flash("⚠️ no terminal on \(tty) — still a new session", duration: 4)
    }

    /// **A session closed earlier, resumed and made the sentence's destination**
    /// — a row of the spawn menu's *💀 Recently closed ›* (2026-12-05, Victor:
    /// *"când dau click pe ea din acel meniu, deja să o resuscitezi, să o
    /// pornești, să faci resume, să mă uit ce avea. Sub mouse. Dictarea rămâne
    /// pornită ca să pot să continui eu discuția cu el"*).
    ///
    /// **At the click, not at the end of the sentence**: `claude --resume <id>`
    /// opens in a window of its own (`SpawnTerminal.resumeClaude`, the Rebind
    /// search's ⏎) and that window is brought **under the pointer**
    /// (`presentAtPointer`) so he reads what it had while he is still talking.
    /// The microphone stays open.
    ///
    /// **The words wait for the session, not only for the bind**: the window
    /// exists at once but Claude Code takes seconds to load a long transcript,
    /// and a sentence typed before it would reach the launcher's shell (refused
    /// by the guard, kept undelivered). So `spawnPickInFlight` stays raised
    /// until `RecentlyClosed.waitForSession` answers (≤ 30 s), and `commit`
    /// parks whatever arrives in `pickWaiting` — the *Active Terminals* pick's
    /// own wait, reused. Then the bind, and the parked words go to it.
    /// A resume that fails puts the spawn back (`spawnAfterFailedPick`).
    private func resumeIntoSpawn(_ session: RecentlyClosed.Session) {
        let name = session.name
        Log.info("💀 spawn → resume \(session.id.prefix(8)) «\(name)» in \(session.directory), closed \(RecentlyClosed.ago(session.closedAt)) — picked from the folder menu (\(listening ? "mid-sentence" : "during the settle"))")
        let folder = spawnFolder
        clearSpawn()
        let marker = "resume:\(session.id)"
        spawnPickInFlight = marker
        pickWaiting = []
        // The chip names where the words are going while the session loads.
        overlay.setSpawnDestination("💀 \(name)", mark: "💀", icon: RelayWindow.sparkleGlyph,
                                    logo: ProjectLogo.logo(forDirectory: session.directory))
        let near = NSEvent.mouseLocation
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let opened = SpawnTerminal.resumeClaude(session: session.id, directory: session.directory, near: near)
            guard case .opened(let tty) = opened else {
                if case .failed(let why) = opened { Log.error("💀 resume failed: \(why)") }
                DispatchQueue.main.async { self.landResumedPick(marker: marker, tty: "a resumed session", folder: folder, bound: nil) }
                return
            }
            // Under the pointer, to read what it had (a Terminal.app window;
            // an Orca tab stays where Orca keeps it).
            if !TerminalBinding.presentAtPointer(tty: tty) {
                Log.info("💀 \(tty) not centred on the pointer — not a Terminal.app window")
            }
            let started = Date()
            let ready = RecentlyClosed.waitForSession(onTTY: tty)
            Log.info("💀 \(tty): the resumed session \(ready ? "is up" : "did not register") after \(String(format: "%.1f", Date().timeIntervalSince(started))) s")
            let bound = self.terminal.bind(tty: tty, spawned: true)
            DispatchQueue.main.async { self.landResumedPick(marker: marker, tty: tty, folder: folder, bound: bound) }
        }
    }

    /// The end of `resumeIntoSpawn`: the bind shown, the parked words sent to it
    /// — or, with no bind, the spawn put back.
    private func landResumedPick(marker: String, tty: String, folder: String?, bound: TerminalBinding.Target?) {
        var waiting: [Message] = []
        let mine = spawnPickInFlight == marker
        if mine {
            spawnPickInFlight = nil
            waiting = pickWaiting
            pickWaiting = []
            overlay.setSpawnDestination(nil)
        }
        guard let bound = bound else {
            if mine { spawnAfterFailedPick(tty: tty, folder: folder, waiting: waiting) }
            return
        }
        Log.info("📍 bound to the resumed session on \(bound.address)")
        // A newer pick or bind took over meanwhile: its sentence is not ours.
        guard mine else { return }
        showBound(bound)
        for var m in waiting {
            Log.info("💀 the resumed session is up — sending the sentence that waited for it")
            m.target = bound
            commit(m)
        }
    }

    /// The tty an *Active Terminals* pick is binding right now — see
    /// `redirectSpawn`. Main thread only.
    private var spawnPickInFlight: String?
    /// The pick's own sentence, when its words arrived before the pick's bind
    /// (one or two seconds of `osascript`) — sent to the pick when the bind
    /// lands, opened as the new session it was when it fails (`redirectSpawn`).
    /// The only wait left for a binding since 2026-11-22: bounded by that bind,
    /// no clock, no chip row. Main thread only.
    private var pickWaiting: [Message] = []

    /// **A rebind picked from a list — `Rebind to…`, or the spawn menu's open
    /// terminals — and the window it names brought forward, focused** (Victor,
    /// 2026-09-23: *"acel terminal … trebuie să-mi vină din nou în față, focusat,
    /// ca să văd dacă am trimis cui trebuie"*).
    ///
    /// **The same route the restart takes** (`picker.onBindTTY`), and for the
    /// same reason: this is a binding being *chosen*, not a gesture pointing at
    /// the window in front. So no toggle — finding it already bound must not let
    /// go of it — and the bind runs off the main thread, because it spends itself
    /// in `osascript`. The chip is updated first and the raise follows: the chip
    /// is where he is looking, and it must not wait on a second round trip.
    /// `fly`: the terminal's border flies into the chip, the receipt a mouse bind
    /// gives (Victor, 2026-10-08, on the answer panel's link: *"bring the border
    /// of the receiving window zooming into the mouse … the same effect as when I
    /// bind"*). A plain outline, not a picture: the window may be under others.
    /// **🔼 → over the reply pop-up answers its sender** (2026-10-09, Victor: *"If
    /// I do the gesture for … bound prompting while my mouse is over the tooltip
    /// with the reply, that should … close the bubble … first rebind me to the
    /// sender terminal, just like if I would press the pin button … an easy way
    /// to chat back with the agent this way, whatever I'm doing"*). At rest only;
    /// the pop-up goes, the 📍's bind (flight and all) runs unless that terminal
    /// is already bound, and the bound prompt opens once the bind has landed.
    /// A sender that is gone flashes like the 📍 and opens nothing.
    /// **It goes in TV snow** (2026-12-03, `ReplyBurst.Style.snow`) — an old set losing its
    /// signal, with the bound start's radio squelch as the microphone opens.
    private func replyBack(to tty: String) {
        ReplyPanel.shatter(.snow)
        if ReplyPanel.isBound?(tty) == true {
            Log.info("💬 🔼 → over the reply pop-up — already bound to \(tty), pop-up closed, dictating at it")
            return startDictation()
        }
        Log.info("💬 🔼 → over the reply pop-up — binding \(tty), pop-up closed, then dictating at it")
        rebindFromMenu(tty: tty, from: "🔼 → over the reply pop-up", fly: true) { [weak self] in
            guard let self, !self.listening, !self.source.isRecording else { return }
            self.startDictation()
        }
    }

    /// **🔼 → over a ⚡ answer asks it a follow-up** (2026-10-15, Victor: *"if I
    /// do the gesture for forward … right … on the surface of the little panel,
    /// that would follow up a question on that, so it would be again in the ask
    /// mode … preserve the conversation context … two or three such turns"*).
    /// **The pop-up goes, ❓ bursting over it** (2026-10-22, Victor: *"să apară semne
    /// de întrebare peste acest dialog pe măsură ce el dispare"* — it stayed up
    /// while he asked until then); the new answer opens a pop-up of its own.
    /// **Into the left edge's dotted question marks** since 2026-12-03, not red ❓
    /// (`ReplyBurst.Style.questions`).
    private func askFollowUp() {
        Log.info("⚡ 🔼 → over the quick answer — a follow-up, \(quickThread.count) turn(s) before it; the pop-up dissolves into the edge's question marks")
        ReplyPanel.shatter(.questions)
        startDictation(paste: true, quick: true, followUp: true)
        offerRoom()
    }

    /// **A ⚡ quick question opens** — 🔼 ← at rest (`onLocalCancel`) and
    /// `POST /question/toggle` (the DJI Link ×2) share it; each caller has
    /// already found nothing to cancel and no words in flight.
    private func openQuickQuestion(by gesture: String) {
        Log.info("⚡ \(gesture) — a quick question for \(QuickAsk.shared.model)")
        startDictation(paste: true, quick: true)
        offerRoom()
    }

    /// **🎙️ The modal: the room's last 30 s or 60 s as the question's topic**
    /// (2026-11-25, `RoomPick`). Asked of Victor Mac as the question opens — the
    /// windows hold what was said *before* he spoke. A click ends the question.
    private func offerRoom() {
        guard quickAsk else { return }
        RoomPick.offer(at: NSEvent.mouseLocation, still: { [weak self] in
            // Not `listening`: Wispr's microphone opens a beat after the gesture, and
            // Victor Mac may answer first. A question that ended has put `quickAsk` down.
            guard let self else { return false }
            return self.quickAsk
        }, pick: { [weak self] room in
            guard let self, self.quickAsk, self.listening || self.source.isRecording else { return }
            Log.info("🎙️ the room's last \(room.seconds) s (\(room.words) words) is the ⚡ question's topic — the question ends")
            self.quickRoom = room
            self.overlay.flash("🎙️ \(RoomTranscript.label(room.seconds))", duration: 1.5)
            self.endDictation()
        })
    }

    /// **🎙️ Just heard waits for the room up to the click** (2026-11-27,
    /// `RoomSettle`, started by the click): the question goes once whisper has
    /// caught up, with that window — or with the one offered, if the settled one
    /// came back empty. Any other window (or none) goes at once.
    private func settledRoom(_ room: RoomTranscript?, _ go: @escaping (RoomTranscript?) -> Void) {
        guard let room, room.isJustHeard else { go(room); return }
        overlay.flash("🎙️ Just heard — waiting for the room's last words…", duration: RoomSettle.maxWait)
        RoomSettle.wait { [weak self] settled in
            self?.overlay.clearFlash()
            let use = settled.flatMap { $0.words > 0 ? $0 : nil } ?? room
            Log.info("🎙️ Just heard: \(use.words) words up to the click\(use == room ? " (as offered)" : "")")
            go(use)
        }
    }

    /// **The question, as a Google search** (2026-10-25, `quickGoogle`): the
    /// waiting quick model turns the envelope and its pictures into a query
    /// (`QuickAsk.searchQuery`), and the default browser opens it. Its words as
    /// they are when the model fails or is slow. No reply pop-up, no checks.
    private func googleQuestion(_ question: String, prompt: String, images: [String],
                                open: Bool = true, done: ((String, URL) -> Void)? = nil) {
        // Abroad, the query is English and about the workshop's country (WorkshopCountry).
        let place = WorkshopCountry.today()
        let prompt = place.map { prompt + "\n" + $0.clause } ?? prompt
        QuickAsk.shared.searchQuery(prompt, images: images) { query, error in
            Self.google(query, error: error, said: question, open: open, done: done)
        }
    }

    /// The query, or the words as said when the model gave none, as a Google
    /// search URL — opened in the default browser when `open`. On main.
    static func google(_ query: String?, error: String?, said: String, open: Bool = true,
                       done: ((String, URL) -> Void)? = nil) {
        let q = query ?? said
        if let error { Log.info("🔎 no query from the model (\(error)) — Googling the words as said") }
        var c = URLComponents(string: "https://www.google.com/search")!
        c.queryItems = [URLQueryItem(name: "q", value: q)] + (WorkshopCountry.today()?.googleItems ?? [])
        guard let url = c.url else { return }
        Log.info("🔎 Google: \"\(q)\"")
        if open { NSWorkspace.shared.open(url) }
        done?(q, url)
    }

    /// The `Asking` row on the chip while a question is spoken.
    static let askingRow = "Asking"

    /// **The ⚡ conversation on screen** — the turns a follow-up carries
    /// (`QuickAsk.Turn`). A fresh 🔼 ← question starts it again; each turn's
    /// answer is the best one so far, rewritten as the checks come in.
    private var quickThread: [QuickAsk.Turn] = [] { didSet { saveQuickThreadSoon() } }

    /// **The thread outlives a restart** (2026-12-03 — a deploy at 19:15:43 wiped a
    /// four-turn conversation 16 s after its last answer; the restart gate waits for
    /// dictation, not for reading). `<home>/quick-thread.json`: the turns, and whether
    /// the ⚡ pop-up was up when the app quit — then it opens again on the last answer
    /// at launch, so 🔼 → over it follows up where he was (`restoreQuickThread`).
    private struct SavedThread: Codable {
        var turns: [QuickAsk.Turn]
        var shownAtQuit: Bool
        var savedAt: Date
    }
    private static var quickThreadFile: URL { Outbox.home.appendingPathComponent("quick-thread.json") }
    private var quickThreadSaveQueued = false

    private func saveQuickThreadSoon() {
        guard !quickThreadSaveQueued else { return }
        quickThreadSaveQueued = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.quickThreadSaveQueued = false
            self.saveQuickThread(shown: false)
        }
    }

    private func saveQuickThread(shown: Bool) {
        let saved = SavedThread(turns: quickThread, shownAtQuit: shown, savedAt: Date())
        guard let data = try? JSONEncoder().encode(saved) else { return }
        try? data.write(to: Self.quickThreadFile, options: .atomic)
    }

    /// At launch: the turns back, and the last answer's pop-up if it was up at quit
    /// within the last 30 minutes.
    private func restoreQuickThread() {
        guard let data = try? Data(contentsOf: Self.quickThreadFile),
              let saved = try? JSONDecoder().decode(SavedThread.self, from: data), !saved.turns.isEmpty else { return }
        quickThread = saved.turns
        let fresh = Date().timeIntervalSince(saved.savedAt) < 30 * 60
        Log.info("⚡ the question thread is back — \(saved.turns.count) turn(s)\(saved.shownAtQuit && fresh ? ", its pop-up reopened" : "")")
        guard saved.shownAtQuit, fresh, let last = saved.turns.last, !last.answer.isEmpty else { return }
        ReplyPanel.quickOpensAtCorner = true
        ReplyPanel.show(last.answer, from: last.label ?? ReplyPanel.quickMark + ReplyPanel.bsMark + "↳ …")
    }

    /// **⚡ The question goes to `QuickAsk`, the answer streams into the reply
    /// pop-up** (2026-10-09) — the header is the question, so he sees what was
    /// heard. `done` is the desk route's: the answer, or why not, and the clocks.
    /// **Signed, then checked** (2026-10-10): `— Opus 5.5` under the answer, then
    /// `🔎 Searching the internet…` → the web's verdict and sources, then
    /// `🧐 Reviewing…` → an adversarial reviewer's, all in the same pop-up; its ✕
    /// stops them. `checked` is the desk route's too, once everything is over.
    private var quickToken = 0
    static let quickPlaceholder = "Replying from training data" + ReplyPanel.dots
    private func askQuick(_ question: String, prompt: String? = nil, images: [String] = [], followUp: Bool = false,
                          google: Bool = false, openGoogle: Bool = true,
                          googled: ((String, URL) -> Void)? = nil,
                          done: ((String?, String?, TimeInterval?, TimeInterval) -> Void)? = nil,
                          checked: ((_ web: String?, _ review: String?) -> Void)? = nil) {
        quickToken += 1
        let token = quickToken
        // A follow-up's header says so: `⚡ (BS detector) ↳ <the question>`.
        let label = ReplyPanel.quickMark + ReplyPanel.bsMark + (followUp ? "↳ " : "") + question
        // **Abroad, the question says where and asks for English** (2026-11-19,
        // `WorkshopCountry`): every stage — answer, 🌐, 😠, 🪏, the Google query — reads it.
        let place = WorkshopCountry.today()
        let asked = (prompt ?? question) + (place.map { "\n" + $0.clause } ?? "")
        if let place { Log.info("⚡ 🌍 workshop in \(place.name) today (Victor Mac' pick) — the question asks for English") }
        let history = followUp ? Array(quickThread.suffix(QuickAsk.turnsKept)) : []
        quickThread = history + [QuickAsk.Turn(question: asked, images: images, answer: "", label: label)]
        let turn = quickThread.count - 1
        func remember(_ best: String) {
            guard quickToken == token, turn < quickThread.count else { return }
            quickThread[turn].answer = best
        }
        let started = CFAbsoluteTimeGetCurrent()
        // **The pop-up holds the best answer so far** (2026-10-10, Victor: *"un
        // răspuns imediat, apoi unul căutat, apoi unul criticat"*): the 🔎 and 🧐
        // answers each replace the one before; the footer says which one it is
        // and what is still running, so ✕ at any moment keeps a whole answer.
        // **One line, under it** (same day, Victor: *"totul inline, nu pe rânduri
        // separate"*): `— Opus 5.5 · 🌐 searching…` → `· 🌐 searched · 🧐
        // adversarial reviewing…` → `· 🧐 adversarial reviewed` (*"instead of
        // reviewed, say adversarial reviewed"*, 2026-10-14), the running one's dots animated
        // (`ReplyPanel.dots`); ✏️ after a step that changed the answer. **🌐, not
        // 🔎** (2026-10-14, Victor: *"stick with searching and then put the globe
        // to mean searching internet"*). **`+` between the steps, not `·`**
        // (2026-10-15, Victor: *"replace the dot between them with a plus"*).
        // **🤖 for the —, an angry 🤖 for the 🧐, `Internet` for `searching`/`searched`**
        // (2026-10-22, Victor: *"în loc de Search pune Internet. Lasă plusuri între"*)
        // — `ReplyPanel.signed` / `.adversary`, drawn by the pop-up.
        var answer = Self.quickPlaceholder, signature = QuickAsk.shared.answererName
        var steps: [String] = []
        var searched: String?, reviewed: String?
        // **The searches and sites under the footer** (2026-11-09, Victor: *"după ce
        // termini un search de internet … domeniile și căutările pe net, termenii …
        // într-o listă cu font mic … la jumătate … cu scrollbar"*): each check's
        // `QuickAsk.Trail`, listed once that check is done. **Only the web check's
        // sites, by domain, every round's merged** (same day, later: *"doar numele
        // domeniului … review-urile nu mă interesează"*).
        var webTrail = QuickAsk.Trail(), trail = ""
        // **⏹ after the running step** (2026-12-04): `running` is a check still at work —
        // the placeholder's dots are the answer's own, not a step's.
        var running: Bool { steps.contains { $0.hasSuffix(ReplyPanel.dots) } }
        func compose() -> String {
            guard !signature.isEmpty else { return answer }
            return answer + "\n" + ReplyPanel.signed + " " + ([signature] + steps).joined(separator: " + ")
                + (running ? " " + ReplyPanel.stop : "")
                + (trail.isEmpty ? "" : ReplyPanel.trailMark + trail)
        }
        // **The pop-up opens the moment he has asked** (2026-10-14, Victor:
        // *"immediately after asking a question, the reply window should
        // immediately show … replying from training data placeholder until the
        // response comes"* — reverses 2026-10-09's *no pop-up until the answer
        // starts*): `Replying from training data` + the running dots, replaced
        // by the first words — **already signed** (*"I don't know who's
        // answering me"*): `— Opus 5.5` under it from the first frame.
        var painted: CFAbsoluteTime = 0
        func paint(force: Bool = false) {
            // ≤ 20 repaints a second; the last words of each stage are forced.
            let now = CFAbsoluteTimeGetCurrent()
            guard force || now - painted > 0.05 else { return }
            painted = now
            ReplyPanel.live(compose(), from: label, question: token)
        }
        ReplyPanel.live(compose(), from: label, question: token)
        ReplyPanel.onLiveDismissed = {
            if QuickAsk.shared.cancel() { Log.info("⚡ ✕ on the quick answer — the checks are stopped") }
        }
        // A stage's words are not shown as they come — the search narrates —
        // only its finished answer, or that it failed under the last good one.
        // **`reviewing` / `reviewed`, no `adversarial`** (2026-10-22, Victor: *"fața
        // acelui robot sugerează că e adversar"*). **`🌐 More` after `Internet`**
        // once the checks are over (same day — `ReplyPanel.more`): one more web
        // round from other sources, then the review again; `Internet ×2` says it.
        // **Offered the moment the web has answered, while the reviewer works, and
        // a click cuts the review short** (2026-10-23, Victor: *"link-ul de dig
        // more trebuie să apară imediat după ce internet termină, în timp ce
        // reviewer-ul lucrează și să întrerupă reviewer-ul dacă apăs butonul"*) —
        // `QuickAsk.more` ends the round still running. `digOffered` is the link on screen.
        // **🪏 4 Sonnets, then 8, then no more** (2026-11-19, Victor: *"dispatch 4
        // sonnets … If I click dig more again, dispatch 8. 3rd time is not possible"*
        // — `QuickAsk.diggers`): the link is offered while `round < lastRound`; the
        // footer counts the researchers back (`4 × Sonnet digging 2/4…`), then merging.
        var round = 1, digOffered = false, checkedSent = false
        // **A stop and what 🪏 more does after it** (2026-12-04, Victor: *"să pot să dau stop
        // și să opresc și căutarea în curs și review adversarial, când îmi e suficient
        // răspunsul din training data-ul lui. Apoi să pot să apăs Dig more ca să continue
        // căutările"*). `runID` names the checks allowed to paint: a ⏹ or a 🪏 more raises it,
        // so a callback already on its way from a stopped run paints nothing. `resumable` =
        // the ⏹ came before this round's web answer — 🪏 more then runs the same round again
        // (the web check, or the same team), whatever `lastRound` says; after the web has
        // answered it is the next round, as before.
        // **It glides to the corner once, at the first search or page** (`glided`,
        // `ReplyPanel.glideToCorner`) — an answer from memory stays under the pointer.
        var runID = 0, resumable = false, glided = false
        ReplyPanel.moreSays = ReplyPanel.moreTip
        var moreLink: String { round < QuickAsk.lastRound ? " " + ReplyPanel.more : "" }
        func internet(_ running: Bool) -> String {
            "🌐 Internet" + (round > 1 ? " ×\(round)" : "") + team + (running ? ReplyPanel.dots : moreLink)
        }
        var team: String { QuickAsk.diggers(round: round).map { " · \($0) × \(QuickAsk.shared.digName)" } ?? "" }
        func digging(_ done: Int, _ of: Int) -> String {
            "🌐 \(of) × \(QuickAsk.shared.digName) " + (done < of ? "digging \(done)/\(of)" : "merging") + ReplyPanel.dots
        }
        func sendChecked() {
            guard !checkedSent else { return }
            checkedSent = true
            checked?(searched, reviewed)
        }
        func makeChecks(first: Bool) -> QuickAsk.Checks {
            runID += 1
            let mine = runID
            return QuickAsk.Checks(web: { text, isDone in
                // A round a dig more has replaced paints nothing more (its answer was already in flight).
                guard isDone, mine == runID else { return }
                digOffered = true
                if !webTrail.isEmpty {
                    trail = webTrail.text
                    Log.info("⚡ 🌐 sites (round \(round)): " + ReplyPanel.trailSites(trail).map(\.domain).joined(separator: ", "))
                }
                if text.hasPrefix("⚠️") {
                    steps = ["🌐 Internet" + (round > 1 ? " ×\(round)" : "") + team + " failed" + moreLink,
                             ReplyPanel.adversary + " reviewing" + ReplyPanel.dots]
                } else {
                    let c = QuickAsk.cited(text)
                    answer = c.text
                    // No ✏️ on the search (same day, *"scoate creionul din Search"*).
                    steps = [internet(false), ReplyPanel.adversary + " reviewing" + ReplyPanel.dots]
                    searched = ReplyPanel.plain(c.text)
                    remember(searched ?? "")
                }
                Log.info(String(format: "⚡ 🔎 web answer (round %d) at %.1f s — %@", round, CFAbsoluteTimeGetCurrent() - started,
                                String(text.prefix(80)).replacingOccurrences(of: "\n", with: " ")))
                paint(force: true)
            }, review: { text, isDone in
                guard isDone, mine == runID else { return }
                if text.hasPrefix("⚠️") {
                    steps[steps.count - 1] = ReplyPanel.adversary + " failed"
                } else {
                    let c = QuickAsk.cited(text)
                    answer = c.text
                    steps[steps.count - 1] = ReplyPanel.adversary + (c.changed ? " reviewed ✏️" : " reviewed")
                    reviewed = ReplyPanel.plain(c.text)
                    remember(reviewed ?? "")
                }
                Log.info(String(format: "⚡ 🧐 reviewed answer (round %d) at %.1f s — %@", round, CFAbsoluteTimeGetCurrent() - started,
                                String(text.prefix(80)).replacingOccurrences(of: "\n", with: " ")))
                paint(force: true)
            }, end: {
                // A round that a More click has already replaced ends nothing
                // (tester 2026-10-22: its late `finishLive` closed the new round's pop-up).
                guard mine == runID else { return }
                // Whatever still says it is running did not finish (a check that never
                // started froze the footer on `reviewing…`), and More is offered after
                // every round — a failed one most of all.
                steps = steps.map { $0.hasSuffix(ReplyPanel.dots) ? String($0.dropLast(ReplyPanel.dots.count)) + " stopped" : $0 }
                if let firstStep = steps.first, firstStep.hasPrefix("🌐"), !firstStep.contains(ReplyPanel.more) {
                    steps[0] = firstStep + moreLink
                }
                digOffered = true
                paint(force: true)
                ReplyPanel.finishLive(question: token)
                if first { sendChecked() }
            }, step: { stage, step in
                guard mine == runID else { return }
                if stage == .web { webTrail.add(step) }
                if !glided, self.quickToken == token { glided = ReplyPanel.glideToCorner(question: token) }
            }, dug: { done, of in
                guard mine == runID, !steps.isEmpty else { return }
                steps[0] = digging(done, of)
                paint(force: true)
            })
        }
        let checks = makeChecks(first: true)
        ReplyPanel.onStop = { [weak self] in
            guard let self, self.quickToken == token, running else { return }
            QuickAsk.shared.cancel()
            runID += 1
            // Before this round's web answer: 🪏 more goes on with the same round.
            (steps, resumable) = QuickAsk.stopped(steps: steps, webAnswered: digOffered, dots: ReplyPanel.dots,
                                                  more: ReplyPanel.more, nextRound: moreLink)
            Log.info("⚡ ⏹ stop on the quick answer (round \(round)) — the checks are stopped, the answer stays; "
                     + (resumable ? "🪏 more continues the web search" : "the web had answered"))
            ReplyPanel.moreSays = resumable ? ReplyPanel.resumeTip : ReplyPanel.moreTip
            digOffered = true
            paint(force: true)
            ReplyPanel.finishLive(question: token)
            sendChecked()
        }
        ReplyPanel.onMore = { [weak self] in
            guard let self, self.quickToken == token, digOffered else { return }
            // **After a ⏹ that cut the web search short, the same round again** (2026-12-04).
            if resumable {
                guard ReplyPanel.reopenLive(question: token) else { return }
                resumable = false
                digOffered = false
                ReplyPanel.moreSays = ReplyPanel.moreTip
                if HaloStyle.promptsWearDust,
                   FxHold.why(battery: BatteryFx.holdsEffects, filming: self.film != nil) == nil {
                    self.edgeDust.hold(.left, why: "🪏 more on the ⚡ answer")
                }
                Log.info("⚡ 🪏 more after a stop — round \(round) again")
                if round == 1 {
                    steps = ["🌐 Internet" + ReplyPanel.dots]
                    paint(force: true)
                    QuickAsk.shared.recheck(asked, images: images, history: history, answer: ReplyPanel.plain(answer),
                                            checks: makeChecks(first: false))
                } else if let agents = QuickAsk.diggers(round: round) {
                    steps = [digging(0, agents)]
                    paint(force: true)
                    QuickAsk.shared.more(asked, images: images, history: history, answer: ReplyPanel.plain(answer),
                                         sources: Self.pages(in: answer), agents: agents, checks: makeChecks(first: false))
                }
                return
            }
            guard let agents = QuickAsk.diggers(round: round + 1),
                  ReplyPanel.reopenLive(question: token) else { return }
            if QuickAsk.shared.isAnswering { Log.info("⚡ 🪏 dig more while the reviewer works — the review is stopped") }
            // The first round's desk caller is answered now: its `end` will not come.
            sendChecked()
            digOffered = false
            // The question's edge is back for the round (it left when the last one ended).
            if HaloStyle.promptsWearDust,
               FxHold.why(battery: BatteryFx.holdsEffects, filming: self.film != nil) == nil {
                self.edgeDust.hold(.left, why: "🪏 more on the ⚡ answer")
            }
            round += 1
            steps = [digging(0, agents)]
            paint(force: true)
            QuickAsk.shared.more(asked, images: images, history: history, answer: ReplyPanel.plain(answer),
                                 sources: Self.pages(in: answer), agents: agents,
                                 checks: makeChecks(first: false))
        }
        // 🔼 ↓ over the question (2026-11-11, `quickGoogleToo`): the browser on
        // its query too, made by a process of its own beside the answer's.
        let search: ((String?, String?) -> Void)? = google ? { query, error in
            Self.google(query, error: error, said: question, open: openGoogle, done: googled)
        } : nil
        QuickAsk.shared.ask(asked, images: images, history: history, checks: checks, search: search, onText: { text in
            answer = text
            paint()
        }, onDone: { text, error, first, model in
            let total = CFAbsoluteTimeGetCurrent() - started
            answer = text ?? "⚠️ \(error ?? "no answer")"
            signature = model
            if let text { steps = ["🌐 Internet" + ReplyPanel.dots]; remember(text) }
            paint(force: true)
            if let text {
                Log.info(String(format: "⚡ quick answer (%@) — first word %@, whole %.2f s, %d chars",
                                model, first.map { String(format: "%.2f s", $0) } ?? "–", total, text.count))
            } else {
                Log.error("⚡ quick answer failed: \(error ?? "?")")
            }
            done?(text, error, first, total)
        })
    }

    /// The pages an answer cites, each once, without the quote's fragment — what 🪏 more looks past.
    private static func pages(in answer: String) -> [URL] {
        var seen = Set<URL>()
        return ReplyPanel.parseLinks(answer).links.map { l -> URL in
            var c = URLComponents(url: l.url, resolvingAgainstBaseURL: false)
            c?.fragment = nil
            return c?.url ?? l.url
        }.filter { seen.insert($0).inserted }
    }

    private func rebindFromMenu(tty: String, from origin: String = "the menu", fly: Bool = false,
                                then andThen: (() -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async {
            guard let bound = self.terminal.bind(tty: tty) else {
                DispatchQueue.main.async { [weak self] in
                    self?.overlay.flash("⚠️ no terminal on \(tty)", duration: 3)
                }
                return
            }
            Log.info("📍 re-bound to \(bound.address) from \(origin)")
            let frame = fly ? (bound.sourceFrame ?? TerminalBinding.terminalWindowFrame(tty: tty)) : nil
            DispatchQueue.main.async { [weak self] in
                self?.showBound(bound)
                andThen?()
                guard let frame else { return }
                BindFlight.fly(from: frame, to: { [weak self] in
                    self?.overlay.bindLanding ?? CGRect(origin: NSEvent.mouseLocation, size: .zero)
                }, outlined: true)
            }
            TerminalBinding.bringToFront(bound)
        }
    }

    /// End the open dictation and throw it away — no decode, nothing delivered.
    ///
    /// Deliberately not `stopLocalRecording` with a flag: that one's whole body
    /// after the microphone closes is about getting a transcript somewhere, and
    /// the difference here is that none of it should happen. What the two share
    /// is closing the microphone and putting the overlay back, which is the part
    /// written out again rather than shared, because a `cancel` that fell through
    /// into the send path by accident is the one bug this must not have.
    ///
    /// Everything the dictation had gathered goes with it. Shots are
    /// stamped against `dictationStartedAt`, so leaving them behind would attach
    /// them to the *next* sentence, timed from a clock that no longer exists.
    /// **Throw away whatever is being dictated right now, whoever is hearing
    /// it** — the ✕ on the overlay, the menu bar's *Cancel Dictation*, the ⬅️
    /// flick and `POST /test/cancel` all come here.
    ///
    /// **One cancel, because there is one source.** It used to be two — the
    /// relay's own recorder, thrown away from the inside, and Wispr Flow's, which
    /// is not this app's to end from the inside and so is ended with a chord on
    /// the wire (`postWisprCancel`, Wispr's own ⌃Escape *discard this, paste
    /// nothing*). Both are `source.cancel()` now, and which of the two it is has
    /// stopped being a question anything outside the source asks.
    ///
    /// Everything the dictation had gathered goes with it: shots are
    /// stamped against `dictationStartedAt`, so leaving them behind would attach
    /// them to the *next* sentence, timed from a clock that no longer exists.
    /// That clearing happens in `dictationEnded`, on the `.cancelled` the source
    /// sends back — a cancel Wispr ignores therefore leaves the beacon
    /// truthfully lit rather than lying about a dictation that is still running.
    ///
    /// - Returns: whether there was anything to cancel — the ✕ falls through to
    ///   ending the session when there was not.
    @discardableResult
    private func cancelDictationInFlight(reason: String, quiet: Bool = false) -> Bool {
        guard listening || source.isRecording || speculative || settling else { return false }
        FaceRead.shared.discard()
        Log.info("🗑️ dictation cancelled via \(reason)")
        // **Everything drawn goes at once, with no wave** (2026-11-16, *"la cancel
        // dispare brusc toată grafica de pe ecran (fără inel)"*): the pointer's
        // effect, the prompt's edge, the corner's wheel.
        caretHalo.vanishForCancel()
        edgeDust.cut("cancelled")
        cornerTunnel.cut()
        if wakeTake { closeWake("cancelled", why: reason) }
        // **A recogniser with nothing to cancel leaves the relay's own state
        // standing, and until now nothing could take it down** (2026-09-14,
        // Victor, twice: *"the lightning circle keeps rotating around the mouse
        // … but I can't really cancel it somehow. It stays there. Blocked in the
        // dictating state"*).
        //
        // `listening` is the relay's claim that a sentence is in flight;
        // `isRecording` is the source's claim that a microphone is open. They
        // come apart whenever the relay opens a dictation the recogniser knows
        // nothing about — `/test/dictation/start` does exactly that, and so does
        // any source that dies between the chord and the words. `source.cancel()`
        // then returns without doing anything, because from its side there is
        // nothing to cancel, and the ring goes on turning over a sentence that
        // does not exist. The escape hatch has to be on **this** side of the
        // protocol, keyed on the source having been idle *before* the call so an
        // ordinary cancel still takes its ordinary path.
        let sourceWasIdle = !source.isRecording && !speculative
        // ❌ The tear (2026-12-04): a cancel with the microphone open closes on it
        // (`dictationStoppedListening`, however late the recogniser reports the
        // stop); one after the close — the words in flight — tears now, over the
        // sparkle the close already played. Not for a quiet cancel (a stuck state,
        // a rejected wake candidate): he did not cancel anything.
        if !quiet {
            if listening { closingOnCancel = true }
            else if settling || fallingBack { StartChime.play(cancelled: true) }
        }
        // **The words may already be on their way** (2026-09-26, R2): after the
        // microphone closed a cancel used to cancel nothing — `🗑️ Cancelled`,
        // then the words landed. Disowned here before the source is told, so
        // whatever still arrives is dropped (`deliver`, the fallback's token),
        // and the recording goes to *Recover* like a mid-sentence cancel.
        let inFlight = settling || fallingBack
        if inFlight {
            transcriptDisowned = true
            Log.info("🗑️ cancelled in flight (\(fallingBack ? "the local model is standing in" : source.phase.status.isEmpty ? "transcribing" : source.phase.status)) — the transcript on its way is disowned")
        }
        if fallingBack {
            fallingBack = false
            fallbackToken += 1
            overlay.setEngineMark(Self.mark(engine: engineId))
            if let kept = fallbackAudio { keepCancelled(wav: kept.wav, duration: kept.duration) }
            fallbackAudio = nil
        }
        // **The live sentence's own take** (Q12): the source's newest upload
        // may belong to it or, while it waits its turn, to the one before.
        if Self.sentenceQueueOn, source.queuesSentences, let t = liveSentence?.take { source.cancelTake(t) }
        else { source.cancel() }
        if sourceWasIdle {
            if !inFlight { Log.info("🗑️ …and the recogniser had nothing to cancel — putting the ring down here") }
            // `quiet`, because `endSettling`'s ordinary line is `✍️ the words
            // landed` and they did not — this is the wait being abandoned.
            if settling { endSettling(reason: "cancelled with no recogniser behind it", quiet: true) }
            dictationStoppedListening()
            // …which opens a settle for words that are not coming (it is the
            // ordinary close). Put down at once, not by its 8 s give-up: a
            // gesture that cleared a stuck `listening` to start a sentence
            // (`clearStuckListening`) must not then be refused by `settling`
            // (2026-09-26; TL2 measured the same 2 s linger).
            if settling { endSettling(reason: "cancelled with no recogniser behind it", quiet: true) }
            // **`clearCancelledDictationState`, never `abandonDictation`** (found
            // in review, 2026-09-14). The second one *releases* what the sentence
            // had gathered — `flushOrphaned` sends the pictures on to the bound
            // terminal as a screenshot message — which is the right thing for a
            // dictation that produced no transcript and exactly the wrong thing
            // for one he cancelled: two frames arriving in his terminal a moment
            // after `🗑️ Cancelled`. A cancel takes everything with it.
            clearCancelledDictationState()
        }
        // **A sentence that had landed and was waiting its turn** (Q12): its
        // answer is run now, out of turn — disowned above, so `deliver` drops
        // the words and keeps the WAV for Recover — and it ends, so the one
        // before it is the live sentence again (and the next 🔼← reaches it).
        if Self.sentenceQueueOn, transcriptDisowned, let live = liveSentence, !live.waiting.isEmpty {
            let late = live.waiting
            live.waiting = []
            late.forEach { $0() }
            if !live.finished { live.finished = true; live.state = "done" }
            liveSentence = nil
            DispatchQueue.main.async { [weak self] in self?.unparkIfIdle() }
        }
        if !quiet { overlay.flash("🗑️ Cancelled", duration: 1.5) }
        return true
    }

    /// **Cancel while the prompt panel is held cancels the panel** (Victor, Q6,
    /// 2026-09-26: *"cancel (🔼←, ✕, menu) while the prompt panel is held:
    /// cancels the panel"*). 🔼 ←, 🔽 ← and the menu's Cancel Dictation used to
    /// reach only `cancelDictationInFlight`, which found nothing in flight and
    /// did nothing — the panel then sent itself (TG10). Now they take the ✕'s
    /// own path (`RelayWindow.cancelHeldPrompt` → `releaseHeld(send: false)`),
    /// so a cancelled panel is exactly what ✕ / ⎋ leave: nothing written, the
    /// words still `lastDictation` for ⌘⇧P.
    ///
    /// **Decided here:** a microphone open on a newer sentence outranks the
    /// panel — the flick is made during that sentence, and the panel keeps
    /// counting as it always has (the panel has ⎋ and ✕ of its own).
    /// True when there was something to cancel.
    @discardableResult
    // MARK: - 👂 "Hey Claude" (2026-11-12, `WakeWord`)

    /// The menu row's new value.
    func setWakeWord(_ on: Bool) {
        WakeWord.enabled = on
        Log.info("👂 wake word \(on ? "on" : "off") from the menu")
        applyWakeTicks()
    }

    /// The wake row clicked on battery while the battery holds it off
    /// (2026-11-27): it listens anyway, the switch on, until the next unplug.
    func overrideWakeOnBattery() {
        WakeWord.batteryOverride = true
        WakeWord.enabled = true
        Log.info("🔋 👂 wake word on from the menu — on battery anyway, until the Mac is next unplugged")
        applyWakeTicks()
    }

    private func applyWakeTicks() {
        wakeListening = WakeWord.listens
        if WakeWord.listens { WakeWord.shared.start() } else { WakeWord.shared.stop() }
    }

    /// **The charger decides whether it listens** (2026-11-13, `WakeWord.listens`):
    /// unplugged → the helper is stopped and the microphone let go; plugged in
    /// → it is started again if the switch is on. Called on every power-source
    /// flip. A sentence a wake already opened keeps the helper until it closes —
    /// only the helper's silence ends it.
    func syncWakeWordToPower() {
        guard ProcessInfo.processInfo.environment["RELAY_SHOOT"] == nil else { return }
        // The menu's battery override lasts until the next unplug (2026-11-27).
        if BatteryFx.onBattery, WakeWord.batteryOverride {
            WakeWord.batteryOverride = false
            Log.info("🔋 unplugged — the wake word's battery override is cleared")
        }
        let wants = WakeWord.listens
        guard wants != wakeListening else { return }
        if !wants, wakeTake, listening || source.isRecording {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.syncWakeWordToPower() }
            return
        }
        wakeListening = wants
        if wants {
            Log.info("🔌 on power — 👂 the wake word listens again")
            WakeWord.shared.start()
        } else if WakeWord.enabled {
            Log.info("🔋 on battery — 👂 the wake word is off until the Mac is plugged in")
            WakeWord.shared.stop()
        }
    }
    /// What `syncWakeWordToPower` last left it at. **Set at launch, never lazy**
    /// (2026-11-27, Victor: *"The wake word doesn't work. Hey Santa, hey Claude,
    /// nothing works"*): a lazy one was first read inside the first power flip,
    /// after `BatteryFx.onBattery` had already moved, so it equalled `wants` and
    /// the flip did nothing — launched on battery at 07:26, plugged in at 08:29,
    /// the helper never came up.
    private var wakeListening = false

    /// **A wake opens a sentence for a new session; his silence ends it.**
    /// Refused — said in the log only, he may be across the room — whenever a
    /// gesture would be: a microphone open, words in flight, a held panel.
    private func wakeEvent(_ event: WakeWord.Event) {
        switch event {
        case .ready(let device):
            Log.info("👂 wake word listening on \(device)")
        case .candidate(let score, let word, let id):
            // **Open on the detector's hit, silently** (2026-11-27, Victor: *"wake
            // up when the audio seems to be the right one … cancel back the
            // misfired"*; chosen: *open at once, quietly*). The halo now; the
            // squelch only when the decode confirms (`.wake`); a rejection takes
            // it all down without a sound.
            // **The chip says `Hey Santa...` behind Santa Claude, filling over the
            // decode's usual time** (2026-12-05 — `RelayWindow.setWakeCandidate`),
            // in place of the `🎅 Hey Santa — listening` flash, which borrowed the
            // chip for 2 s and hid that row.
            wakeVerdictClock = (id, CFAbsoluteTimeGetCurrent(), BatteryFx.onBattery)
            guard WakeWord.listens, WakeWord.enabled else { return }
            // **☎️ Claude Desktop's voice opens only on a confirmed wake** (2026-12-09,
            // `ClaudeVoice`): an app switch, full screen and a call cannot be rolled
            // back the way a silent sentence can, so the hit opens nothing.
            if ClaudeVoice.enabled { return }
            guard !wakeOpenBusy, startBlocker() == nil else { return }   // `.wake` says busy, as before
            Log.info(String(format: "👂 \"%@\" (%.2f) heard — opening now, the decode decides whether it stays", word, score))
            muteNextChime = true
            startDictation(spawn: true, wake: true)
            muteNextChime = false
            if listening || source.isRecording {
                wakeUnconfirmed = id
                wakeLive = (id, word, score, CFAbsoluteTimeGetCurrent())
                let span = WakeWord.ConfirmClock.span()
                overlay.setWakeCandidate(WakeWord.phrase(word), span: span)
                Log.info(String(format: "🎅 \"%@...\" on the chip — its bar fills over %.1f s, the decode's usual time%@",
                                WakeWord.phrase(word), span, BatteryFx.onBattery ? " on battery" : ""))
            }
        case .wake(let score, let word, let id):
            timeWakeVerdict(id)
            if let pending = wakeUnconfirmed, pending == id {
                wakeUnconfirmed = nil
                guard wakeTake, listening || source.isRecording else { overlay.setWakeCandidate(nil); return }
                Log.info(String(format: "👂 \"%@\" (%.2f) confirmed — the sentence opened on the hit stays", word, score))
                overlay.confirmWake()
                chimedOpen = true
                StartChime.play()
                return
            }
            guard WakeWord.listens, WakeWord.enabled else { return }
            if wakeOpenBusy || startBlocker() != nil || ClaudeVoice.shared.isBusy {
                Log.info(String(format: "👂 \"%@\" (%.2f) while busy — ignored", word, score))
                WakeWord.note(id: id, word: word, score: score, outcome: "busy")
                return
            }
            if ClaudeVoice.enabled {
                Log.info(String(format: "👂 \"%@\" (%.2f) — ☎️ Claude Desktop's voice mode", word, score))
                WakeWord.note(id: id, word: word, score: score, outcome: "claude-voice")
                ClaudeVoice.shared.start(why: String(format: "\"%@\" (%.2f)", word, score))
                return
            }
            Log.info(String(format: "👂 \"%@\" (%.2f) — a sentence for a new session", word, score))
            startDictation(spawn: true, wake: true)
            if listening || source.isRecording {
                wakeLive = (id, word, score, CFAbsoluteTimeGetCurrent())
                overlay.flash(word == "hey santa" ? "🎅 Hey Santa — listening" : "👂 Hey Claude — listening", duration: 2)
            } else {
                WakeWord.note(id: id, word: word, score: score, outcome: "refused")
            }
        case .rejected(let score, let word, let id, let heard):
            // The detector fired on talk; the decode of that audio says so.
            Log.info(String(format: "👂 \"%@\" (%.2f) rejected — the decode heard \"%@\"", word, score, heard))
            timeWakeVerdict(id)
            guard let pending = wakeUnconfirmed, pending == id else {
                WakeWord.note(id: id, word: word, score: score, outcome: "rejected", text: heard)
                return
            }
            // The sentence its hit opened goes, without a sound (2026-11-27).
            wakeUnconfirmed = nil
            overlay.setWakeCandidate(nil)
            guard wakeTake, listening || source.isRecording else {
                WakeWord.note(id: id, word: word, score: score, outcome: "rejected", text: heard)
                return
            }
            closeWake("rejected", text: heard)
            _ = cancelDictationInFlight(reason: "👂 the decode did not hear the wake word", quiet: true)
            wakeTake = false
            clearSpawn()
            overlay.setSpawnDestination(nil)
        case .speech:
            break
        case .silence(let head, let voiced):
            guard wakeTake, listening || source.isRecording else { return }
            Log.info(String(format: "👂 the wake sentence ended in silence (%.1f s of voice) — stopping", voiced))
            if let head { decodeWakeHead(head) }
            endDictation()
        case .timeout:
            guard wakeTake, listening || source.isRecording else { return }
            Log.info("👂 nothing (or under 0.6 s of voice) said after \"Hey Claude\" — cancelled")
            closeWake("silent")
            _ = cancelDictationInFlight(reason: "👂 no words after the wake word", quiet: true)
            wakeTake = false
            clearSpawn()
            overlay.setSpawnDestination(nil)
        case .error(let why):
            Log.error("👂 wake word helper: \(why)")
        }
    }

    /// The candidate whose verdict is being timed (`WakeWord.ConfirmClock`).
    private var wakeVerdictClock: (id: String?, at: CFAbsoluteTime, onBattery: Bool)?

    /// Candidate → `wake`/`rejected`, kept per power source: the `Hey Santa...`
    /// bar's length follows what the decode really takes on this Mac.
    private func timeWakeVerdict(_ id: String?) {
        guard let clock = wakeVerdictClock, clock.id == id else { return }
        wakeVerdictClock = nil
        let seconds = CFAbsoluteTimeGetCurrent() - clock.at
        WakeWord.ConfirmClock.record(seconds, onBattery: clock.onBattery)
        Log.info(String(format: "🎅 the decode answered %.2f s after the hit%@ — the bar is now %.1f s",
                        seconds, clock.onBattery ? " (battery)" : "",
                        WakeWord.ConfirmClock.span(onBattery: clock.onBattery)))
    }

    /// A wake finds the app busy: a microphone open, words in flight, a held panel.
    private var wakeOpenBusy: Bool {
        listening || source.isRecording || speculative || settling
            || source.phase.isWaitingForWords || held != nil
    }

    /// The open wake's outcome goes into the ledger, once.
    private func closeWake(_ outcome: String, why: String? = nil, text: String? = nil) {
        guard let w = wakeLive else { return }
        wakeLive = nil
        WakeWord.note(id: w.id, word: w.word, score: w.score, outcome: outcome,
                      after: CFAbsoluteTimeGetCurrent() - w.at, why: why, text: text)
    }

    /// The head through the local model, beside the take's own decode. Its
    /// words land in `wakeHeadText`; a delivery parked on them goes on then,
    /// or after `wakeHeadWait` without them (a cold or absent local model).
    private func decodeWakeHead(_ path: String) {
        wakeHeadToken += 1
        let token = wakeHeadToken
        wakeHeadPending = true
        wakeHeadText = nil
        let began = CFAbsoluteTimeGetCurrent()
        func release(_ text: String?, why: String) {
            guard token == wakeHeadToken, wakeHeadPending else { return }
            wakeHeadPending = false
            wakeHeadText = text
            Log.info(String(format: "👂 head %@ in %.2f s", why, CFAbsoluteTimeGetCurrent() - began))
            if let parked = parkedWake { parkedWake = nil; deliver(parked) }
        }
        whisperSource.transcribe(wav: path) { r in
            DispatchQueue.main.async { release(r?.text, why: "decoded: \"\((r?.text ?? "").prefix(60))\"") }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.wakeHeadWait) { release(nil, why: "not decoded in time — the words decide") }
    }

    private func cancelSentenceOrPanel(reason: String) -> Bool {
        let micOpen = listening || source.isRecording || speculative
        if held != nil, !micOpen, overlay.isHoldingPrompt {
            heldCancelReason = reason
            overlay.cancelHeldPrompt()
            return true
        }
        return cancelDictationInFlight(reason: reason)
    }
    /// Named in `releaseHeld`'s one `✕ cancelled` line; nil for ✕ / ⎋.
    private var heldCancelReason: String?

    /// **🔼 ↓ on the held panel marks that prompt** (2026-09-26, TG16): it is
    /// not committed yet, so the word can still go on — or come off. Same word
    /// and place as `deliver` puts it, and the panel's words are replaced too,
    /// or its (unedited) text would be handed back without it at the release.
    private func toggleHeldKamikaze() {
        guard var m = held else { return }
        let marker = "\n\nkamikaze"
        let text = m.text ?? ""
        let on = !text.hasSuffix(marker)
        m.text = on ? text + marker : String(text.dropLast(marker.count))
        held = m
        overlay.replacePromptWords(m.text ?? "")
        Log.info(on ? "☠️ kamikaze — the prompt on the panel closes its agent when done"
                    : "☠️ kamikaze taken back off the prompt on the panel")
    }

    /// **A start and its own stop, both queued behind a frozen main thread,
    /// are neither acted on** (2026-09-26, TL21 / R10). Two 🔼 → made 1.2 s
    /// apart during a 6 s stall arrived on main back to back: the microphone
    /// opened and shut in the same millisecond, the take was thrown away as
    /// *under 0.35 s*, and nothing on screen said a word. The tap stamps every
    /// toggle it hands over (`HotkeyTap.takeToggle`); a start that waited more
    /// than `stallCoalesceSeconds` with another toggle already queued behind it
    /// is dropped with that toggle, the recorder is never opened, and the chip
    /// says why. True when this run is one of the pair.
    private func toggleCoalescedByStall() -> Bool {
        guard let t = hotkeys.takeToggle() else { return false }
        if t.ticket.dropped { return true }   // the stop of a pair already said
        let wouldStart = !(listening || source.isRecording)
        guard wouldStart, let next = t.next, !next.dropped, t.waited > Self.stallCoalesceSeconds else { return false }
        hotkeys.dropNextToggle()
        Log.info(String(format: "⏸ a start and its stop were both queued behind a frozen main thread "
                        + "(the start made %.1f s ago, the stop %.1f s after it) — neither acted on; the recorder was never opened",
                        t.waited, next.madeAt - t.ticket.madeAt))
        overlay.flash("⏸ ignored — the Mac was frozen", duration: 6)
        return true
    }
    /// Main answers a toggle in milliseconds; a second's wait is a stall.
    private static let stallCoalesceSeconds: TimeInterval = 1.0

    /// **A bind is a dictation coming**, so whatever the source needs time for
    /// is started now: the ten seconds a cold local model costs overlap him
    /// settling into the session. Wispr Flow needs nothing — it is running or it
    /// is not, and this app does not launch it on his behalf.
    ///
    /// **The load only.** Arming the microphone here was wrong: a bind is Victor
    /// pointing the relay at a terminal, not Victor starting to talk, and the two
    /// can be minutes apart.
    private func prepareSourceForBind() {
        (source as? LocalWhisperSource)?.bringUpModel()
    }

    /// Everything a cancelled sentence had gathered, put down.
    ///
    /// Shots are stamped against `dictationStartedAt`, so leaving them
    /// behind would attach them to the *next* sentence, timed from a clock that
    /// no longer exists.
    private func clearCancelledDictationState() {
        kamikaze = false
        modelPick = nil; sessionModel = nil
        interrupt = false; interruptTouched = false
        carriedQuestions = []
        pasteMode = false
        clearSpawn()
        localRecordingApp = nil

        // **A recording still running is thrown away with the sentence** — it was
        // made *of* something he cancelled, and the frames are a hundred
        // megabytes of a moment he asked to forget.
        // A parked sentence (Q12) never has a film running — `queueRefusal`
        // does not park one — and the one on screen is the live sentence's.
        if !answeringInBackground {
            film?.discard()
            film = nil
            overlay.setFilming(false)
            overlay.clearFilmsCarried()
        }
        for stale in pendingFilms { try? FileManager.default.removeItem(at: stale.dir) }
        pendingFilms = []
        // One still being finished is deleted when it is (`filmFinished`).
        if !answeringInBackground {
            filmsStopping.forEach { $0.discarded = true }
            filmsStopping = []
        }

        stateLock.lock()
        pendingShots = []
        pendingShotOffsets = []
        pendingSelection = nil
        pendingSelectionAt = nil
        pendingSelectionIn = nil
        pendingSelectionMarker = nil
        pendingExtraSelections = []
        shotSources = [:]
        shotMice = [:]
        shotAreas = [:]
        shotSizes = [:]
        picturesTaken = 0
        shotMarkerNumbers = [:]
        markersSpoken = [:]
        markerCues = []
        shotMarkersInlined = []
        selectionMarkersInlined = []
        frozenSelectionInlined = false
        dictationStartedAt = nil
        pendingScreen = nil
        dictationInFlight = false
        contextShotPending = false
        contextAtWheelRelease = false
        noContextShot = false
        stateLock.unlock()

        guard !answeringInBackground else { return }
        publishShotCount()
        // **And the highlight comes off the chip with it.** `pendingSelection` is
        // cleared above, but the row showing it is the overlay's own copy and
        // nothing else here puts it down. Reported 2026-09-04: *"once I have a
        // selected text it sometimes remains into the tooltip even if there is no
        // current dictation"*.
        overlay.clearSelection()
    }

    /// Move the cancelled audio somewhere it will survive the next few minutes,
    /// and start the clock that removes it.
    private func keepCancelled(wav: URL, duration: TimeInterval) {
        let fm = FileManager.default
        try? fm.createDirectory(at: Outbox.cancelledDir, withIntermediateDirectories: true)
        // Named by the clock rather than by an offset: there is no sentence for
        // it to be an offset *into* any more, which is the whole of what
        // cancelling did.
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "HH-mm-ss"
        let kept = Outbox.cancelledDir.appendingPathComponent("cancelled-\(stamp.string(from: Date())).wav")
        // **Only one is kept.** A second cancel inside the five minutes replaces
        // the first: the row says *the* cancelled dictation, and a menu that had
        // to ask which one is a menu answering a question nobody has.
        discardCancelled()
        do {
            try fm.moveItem(at: wav, to: kept)
        } catch {
            Log.error("could not keep the cancelled audio: \(error)")
            try? fm.removeItem(at: wav)
            return
        }
        cancelledAudio = (url: kept, at: Date(), duration: duration)
        Log.info(String(format: "🗑️ dictation cancelled — %.1fs of audio kept for %.0f min",
                        duration, Self.cancelledGrace / 60))
        let sweep = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            Log.info("🗑️ the cancelled audio's five minutes are up")
            self.discardCancelled()
        }
        cancelledSweep = sweep
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.cancelledGrace, execute: sweep)
    }

    /// Take the kept audio away — the clock ran out, it has been recovered, or a
    /// newer cancel has replaced it. Idempotent, and the only place the file is
    /// removed.
    private func discardCancelled() {
        cancelledSweep?.cancel()
        cancelledSweep = nil
        if let kept = cancelledAudio { try? FileManager.default.removeItem(at: kept.url) }
        cancelledAudio = nil
    }

    /// **The menu's undo for a cancel.** Transcribe the audio that was kept and
    /// send it exactly as the sentence would have gone had it not been thrown
    /// away — into the bound terminal, or at the caret when that is where this
    /// app is currently typing.
    ///
    /// It is deliberately **not** a gesture. Cancelling is the deliberate act
    /// and this is the second thought about it, which happens at the speed of
    /// deciding rather than at the speed of a hand: a chord for it would be one
    /// more thing the wheel could be misread as doing.
    private func recoverCancelledDictation() {
        guard let kept = cancelledAudio, FileManager.default.fileExists(atPath: kept.url.path) else {
            overlay.flash("⚠️ nothing to recover")
            return
        }
        guard !listening else {
            // A sentence is in the air; two transcripts arriving at one panel is
            // the ordering problem `send` already has to solve, and there is no
            // reason to create it from a menu.
            overlay.flash("⚠️ finish this dictation first")
            return
        }
        Log.info(String(format: "↩️ recovering %.1fs of cancelled audio", kept.duration))
        overlay.setTranscribing(true, audio: kept.duration)
        let decodeStartedAt = Date()
        whisperSource.transcribe(wav: kept.url.path) { [weak self] result in
            guard let self = self else { return }
            DispatchQueue.main.async { self.overlay.setTranscribing(false) }
            guard let r = result, !r.text.isEmpty else {
                Log.error("the recovered audio produced no transcript")
                DispatchQueue.main.async { self.overlay.flash("No words detected", duration: 8) }
                return
            }
            DecodeRate.record(audio: kept.duration, decode: Date().timeIntervalSince(decodeStartedAt),
                              chars: r.text.count)
            Log.info("↩️ recovered \(r.text.count) chars")
            // It is a real sample of his voice with a transcript beside it, which
            // is the only thing the corpus is for — and it was never filed,
            // because the cancel path files nothing.
            self.corpus.captureLocal(wav: kept.url, text: r.text, language: r.language,
                                     duration: kept.duration, app: "recovered")
            DispatchQueue.main.async {
                self.discardCancelled()
                // **Where it goes is decided now, not then.** The destination the
                // cancelled sentence had is minutes stale — he may have bound
                // something else since, or switched the mode — so this asks the
                // same question a fresh dictation asks at the moment it ends.
                if self.isBound {
                    self.send(kind: "dictation", text: r.text, app: "recovered")
                } else {
                    self.pasteText(r.text, settles: false)
                }
            }
        }
    }

    /// The take `Replay Last Dictation` would play. Nil while a sentence is open
    /// or still being read: its audio is not filed yet, so the newest file on
    /// disk would be the dictation before the one he means.
    private var replayableTake: URL? {
        guard !listening, sentencesInFlight == 0 else { return nil }
        return LastTakeReplay.latest(corpusRoot: VoiceCorpus.root,
                                     cancelled: cancelledAudio.map { (url: $0.url, at: $0.at) })
    }

    /// The menu row: plays the last take, or stops the one playing.
    private func replayLastDictation() {
        if lastTakeReplay.playing != nil {
            lastTakeReplay.stop()
            return
        }
        guard let take = replayableTake else {
            overlay.flash("⚠️ nothing to replay")
            return
        }
        if !lastTakeReplay.play(take) { overlay.flash("⚠️ could not play the last dictation") }
    }

    /// Register the app as a login item, once, quietly.
    ///
    /// **The relay has to be up before Victor starts talking**, and since ⌘⌃B
    /// moved into this app there is nothing else left to launch it: the key that
    /// starts a session is served by the very process that has to be running to
    /// hear it. A login item is the whole of what that requires — the app is an
    /// accessory with no window, so starting it costs a menu bar icon and 56 MB.
    /// **The model comes up with it** (see `applicationDidFinishLaunching`):
    /// paying for the weights at login is what makes the first dictation of the
    /// day cost nothing, and login is the one moment nobody is waiting.
    ///
    /// `SMAppService` rather than a LaunchAgent plist: it registers the bundle
    /// that is running, so a copy moved or renamed cannot leave a stale plist
    /// pointing at a path with nothing behind it — and Victor can turn it off in
    /// System Settings → General → Login Items, which is where he would look.
    /// Already-registered is not an error, and a failure is logged rather than
    /// shown: an app that cannot register is still an app that runs.
    ///
    /// **Only the installed bundle registers** (2026-09-12). The debug binary in
    /// `.build/` — every `RELAY_SHOOT` and `WT_SHOOT_*` run — went through here
    /// too, and with an ad-hoc signature whose cdhash changes on every build,
    /// `SMAppService` saw a *new* app each time: `sfltool dumpbtm` listed dozens
    /// of `WalkieTalkie` items pointing at the same `.build/…/debug/WalkieTalkie`,
    /// and macOS posted *"Login Item Added — WalkieTalkie"* on every rebuild.
    /// Victor: *"apare întruna acest mesaj login item added, la fiecare
    /// reinstall — e chiar necesar să-l văd?"*. It is not: a binary that is not
    /// `/Applications/Walkie Talkie.app` has no business starting at login.
    ///
    /// **The guard stops new ones, it does not remove the old ones** (2026-10-06).
    /// The 32 already registered survived until a reboot: a login item that is a
    /// bare executable opens in Terminal, so login brought up 32 Terminal windows
    /// that quit seconds later when they found the installed app already running.
    /// To clean them up, delete them through System Events, where `path contains
    /// "/.build/"`, then check that `sfltool dumpbtm` lists none.
    private static func startAtLogin() {
        guard #available(macOS 13, *) else { return }
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            Log.info("not an installed bundle — not registering as a login item")
            return
        }
        let service = SMAppService.mainApp
        guard service.status != .enabled else {
            Log.info("already a login item")
            return
        }
        do {
            try service.register()
            Log.info("registered as a login item")
        } catch {
            Log.error("could not register as a login item: \(error.localizedDescription)")
        }
    }

    /// `kill -USR1 <pid>` writes what is on screen right now to
    /// `<home>/snapshot.png` — the documentation screenshot the window itself
    /// refuses to appear in, and the only way to review a layout change without
    /// standing behind Victor.
    ///
    /// A `DispatchSourceSignal` on the main queue rather than a C handler: drawing
    /// a view has to happen on the main thread, and almost nothing is legal inside
    /// a real signal handler. `SIG_IGN` first, or the default action kills us
    /// before the source ever sees it.
    private func startListeningForSnapshots() {
        // **SIGPIPE is ignored for the life of the process** (2026-09-26): a
        // write into the dead whisper helper's stdin, or into a socket the
        // other side closed, then *throws* where the code already catches it,
        // instead of killing the app with a held sentence in it.
        signal(SIGPIPE, SIG_IGN)
        signal(SIGUSR1, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        source.setEventHandler { [weak self] in
            let path = Outbox.home.appendingPathComponent("snapshot.png").path
            self?.overlay.snapshot(to: path)
        }
        source.resume()
        snapshotSignal = source
    }

    /// Walk the overlay through its states with canned content, for documentation
    /// screenshots. Nothing here touches the outbox: `held` stays nil, so the
    /// displayed prompt resolves into nothing.
    private func runDemo() {
        Log.info("demo mode — driving the UI with canned content")
        let selection = "public Order placeOrder(Cart cart) {"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.overlay.setQuotes(.init(highlights: 1))
            self?.overlay.setListening(true)
        }
        // The automatic context shot, then one taken with the back button — the two ways the
        // count moves in a real dictation.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            self?.overlay.setShotCount(1)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in
            self?.overlay.setShotCount(2)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6.0) { [weak self] in
            self?.overlay.setListening(false)
            // Built by the real formatter, so a documentation shot cannot drift
            // from what the panel actually renders.
            let body = Self.promptPreview(text: "extract the tax calculation out of this method",
                                          selection: selection) ?? ""
            self?.overlay.showSentPrompt(body, hold: 25)
        }
    }

    // MARK: - Dictation window

    /// Everything that must be true at the instant dictation starts: confirm it
    /// on screen, open the window for attaching shots, grab the selection, and
    /// photograph the screen being talked about.
    ///
    /// Runs on both the Mouse 5 press and the CoreAudio transition, which can
    /// fire within a few hundred ms of each other. That is deliberate and
    /// harmless — but the screen is only captured once per dictation, since a
    /// second capture would cost a megabyte for an identical frame.
    private func captureContext() {
        // **A clean dictation takes no picture** (Victor, 2026-09-23: *"butonul
        // de Back trebuie să pornească dictarea simplă, fără poze, fără
        // nimic"*). The back click's sentence is armed (`backStopsWispr`) from
        // the click on, so it is told apart here without a second flag. The
        // ring still grows — `grow` is the only thing below that is not a
        // picture or its receipt.
        if hotkeys.cleanSentenceOpen {
            Log.info("context screen skipped — a clean dictation from the back button")
            DispatchQueue.main.async { [weak self] in self?.caretHalo.grow() }
            return
        }

        // Where he was pointing when he started talking. Taken here and carried
        // down: by the time the capture actually runs, a clipboard probe and a
        // subprocess later, the pointer has moved on.
        let cursor = NSEvent.mouseLocation
        // And what he was looking at, for the same reason and at the same
        // instant. This is the frame he means by "uite ce e aici" — reading the
        // title after the subprocess would name whatever he switched to while
        // still talking about this.
        let source = WindowContext.describe()
        // **Capture: Screen at Start** (2026-10-15): off, the sentence
        // is booked exactly as before — the selection cleared, the clock
        // started, the ring grown — and 📸0 is simply not taken.
        let takesPicture = AutoAttach.isOn(.screenshot) && !noContextShot
        if noContextShot {
            Log.info("context screen skipped — the sentence was opened by the bind chord (◀️ held + 🔼)")
        } else if !takesPicture { Log.info("context screen skipped — Capture: Screen at Start is off") }

        stateLock.lock()
        let alreadyOpen = dictationInFlight
        dictationInFlight = true
        // A new dictation is a new subject. Clear the old one before probing, so
        // a selection stranded by a dictation that never produced a transcript
        // cannot ride along with the next thing he says.
        if !alreadyOpen {
            pendingSelection = nil
            pendingSelectionAt = nil
            pendingSelectionIn = nil
            pendingSelectionMarker = nil
            pendingExtraSelections = []
            contextShotPending = takesPicture
            // The zero of every offset in this dictation, set the moment the
            // context shot is booked.
            if dictationStartedAt == nil {
                dictationStartedAt = Date()
                pendingShotOffsets = []
            }
        }
        // How far into the sentence this frame is taken: 0 for every path that
        // captures at the press, the hold's length for a wheel that was still
        // being judged when it was let go.
        let offset = dictationStartedAt.map { Date().timeIntervalSince($0) } ?? 0
        if !alreadyOpen, takesPicture, let coverage = ScreenCapture.coverage(at: cursor) {
            noteCoverageLocked(0, coverage)
        }
        stateLock.unlock()

        // Say `📸 ×1` now, not when the subprocess returns.
        publishShotCount()

        // The receipt comes FIRST — before the AX probe, before screencapture.
        // Those take the best part of a second between them, and a flash that
        // lands after the work is a flash that no longer means "now": it was
        // firing long after the frame it confirms had already been taken.
        if !alreadyOpen, takesPicture { CaptureFlash.announce(cursor: cursor, cycleMarker: true) }
        // …and the ring comes out of the point the bubble has just marked. A
        // hop of its own, like the flash's: `captureContext` is reached from the
        // loopback's listener thread too, and the halo is layers and timers.
        DispatchQueue.main.async { [weak self] in self?.caretHalo.grow() }

        armOrphanFlush()

        // Off the caller's thread on purpose. The clipboard probe sleeps up to
        // 400ms and screencapture is a subprocess we wait on; left on the event
        // tap or the main queue, that is the flash frozen mid-fade.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            guard !alreadyOpen, takesPicture else { return }
            // Named by its offset — 0:00 for a capture at the press, the hold's
            // length when the wheel path deferred it to the release.
            // **Index 0, because it is picture zero of the enumeration.** He did
            // not press a shutter for it — he took it by starting to talk — so it
            // gets the number in front of the ones he did, and the list can carry
            // it as a row rather than as a separate sentence underneath.
            // This dictation's own folder — read under the lock, because the
            // capture runs a subprocess later and the sentence may be over by
            // then. → `Outbox.dictationDir`
            self.stateLock.lock()
            let opened = self.dictationStartedAt
            self.stateLock.unlock()
            let frame = ScreenCapture.grab(cursor: cursor, offset: offset, index: 0,
                                           into: Outbox.dictationDir(opened))
            let path = frame?.path
            self.stateLock.lock()
            self.pendingScreen = path
            if let frame = frame {
                self.shotMice[frame.path] = frame.mouse
                self.shotSizes[frame.path] = frame.size
            }
            if let path = path, let source = source { self.shotSources[path] = source }
            self.contextShotPending = false
            self.stateLock.unlock()
            // Either way: the promised picture is now a file, or it never will be
            // and the count has to come back down to the truth.
            self.publishShotCount()
            guard let path = path else { return }
            Log.info("context screen captured: \((path as NSString).lastPathComponent)")
            // …but the `📸 ×1` row flashes once it is on disk (2026-10-22) —
            // queued behind `publishShotCount`'s hop, so the row is laid out.
            DispatchQueue.main.async { [weak self] in self?.overlay.flashShots() }
            // **No flight for picture zero** (2026-09-23, Victor: *"poza
            // inițială din gesturile de prompting nu o mai anima ca vine spre
            // mouse. pune doar bulina galbenă"*). He did not press a shutter
            // for it, so the ripple at the press is its whole receipt; the
            // frame flying into the chip stays for the shots he takes on
            // purpose (⌃⌥P, the dragged area).
        }
    }

    /// **The frame he just took, shrinking into the chip's `📸`** (2026-09-23) —
    /// the shutter's receipt since the yellow vignette went. Off the caller's
    /// (background) thread for the decode, then onto the main queue **behind**
    /// the `publishShotCount` that preceded it, so the row it lands on is already
    /// laid out with the new count. No chip on screen, no flight: the ripple at
    /// the pointer is the receipt that never depends on the chip.
    /// → `CaptureFlash.flyIntoChip`. The full-screen shutter does not fly since
    /// 2026-10-29 — its picture is shown back in place (`CaptureFlash.echo`).
    private func flyShotIntoChip(_ path: String, from source: CGRect?) {
        guard let source = source, let picture = CaptureFlash.loadPicture(path) else { return }
        DispatchQueue.main.async { [weak self] in
            guard let target = self?.overlay.shotLanding else { return }
            CaptureFlash.flyIntoChip(picture, from: source, to: target)
        }
    }

    /// The frame of the display a shot at `point` photographs — the one
    /// `ScreenCapture.grab` picks by the same test — or, under the macOS
    /// magnifier, the part of it he can see (2026-10-28), which the magnifier
    /// then draws at the edges of the glass.
    private static func screenFrame(at point: NSPoint) -> CGRect? {
        MagnifierViewport.visibleFrame(at: point)
    }

    /// Keep the overlay's `📸 ×N` honest. N is what this dictation would carry if it
    /// were sent right now: the automatic context screen counts as the first
    /// picture, because that is what it is — he took it by starting to talk.
    private func publishShotCount() {
        stateLock.lock()
        let context = (pendingScreen != nil || contextShotPending) ? 1 : 0
        let count = context + pendingShots.count
        stateLock.unlock()
        DispatchQueue.main.async { [weak self] in self?.overlay.setShotCount(count) }
    }

    private func armOrphanFlush() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.orphanFlush?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.orphanTimerFired() }
            self.orphanFlush = work
            DispatchQueue.main.asyncAfter(deadline: .now() + self.orphanTimeout, execute: work)
        }
    }

    /// **The two minutes are counted from the stop, not from the start**
    /// (2026-09-26, the test plan's §3.6 / R6: TL1, TD8). The timer is armed
    /// when a sentence is booked, and a sentence still open at 120 s — a long
    /// one, or one held open from a desk — had its envelope wiped under it:
    /// context, selection, markers, `dictationStartedAt`, and its shots sent to
    /// the terminal on their own while he was still talking. Now a sentence in
    /// flight (open, settling, or its words on their way) is left alone and the
    /// timer re-armed; `dictationStoppedListening` re-arms it from the stop.
    /// Main queue.
    private func orphanTimerFired() {
        if listening || settling || fallingBack || source.phase.isWaitingForWords {
            Log.info("orphan timer: the sentence is still in flight — its envelope stays; re-armed")
            return armOrphanFlush()
        }
        flushOrphaned()
    }

    /// No transcript came. Release deliberate shots so they are never lost; the
    /// automatic context screen is dropped, since without a transcript there is
    /// nothing for it to be context *for*.
    private func flushOrphaned() {
        // On main at once when it can be: a hop would land after a parked
        // sentence's fields (Q12) have been put away, on the live one's flag.
        if Thread.isMainThread { kamikaze = false } else { DispatchQueue.main.async { self.kamikaze = false } }
        stateLock.lock()
        let shots = pendingShots
        pendingShots = []
        pendingShotOffsets = []
        dictationStartedAt = nil
        pendingScreen = nil
        pendingSelection = nil
        pendingSelectionAt = nil
        pendingSelectionIn = nil
        pendingSelectionMarker = nil
        pendingExtraSelections = []
        shotSources = [:]
        shotMice = [:]
        shotAreas = [:]
        shotSizes = [:]
        picturesTaken = 0
        shotMarkerNumbers = [:]
        markersSpoken = [:]
        markerCues = []
        shotMarkersInlined = []
        selectionMarkersInlined = []
        frozenSelectionInlined = false
        dictationInFlight = false
        contextShotPending = false
        stateLock.unlock()

        if !answeringInBackground { DispatchQueue.main.async { [weak self] in self?.overlay.clearSelection() } }
        guard !shots.isEmpty else { return }
        Log.info("no transcript within \(Int(orphanTimeout))s — releasing \(shots.count) shot(s) on their own")
        send(kind: "screenshot", paths: shots)
    }

    /// A dictation ended without ever becoming a message. Let go of everything it
    /// gathered, now, instead of waiting out the two-minute orphan timer.
    ///
    /// **This is what kept quoting him at himself.** The selection is read once
    /// per dictation and frozen — `fileSelection`'s `fillsTheBlank` rule only
    /// writes the slot while it is still empty, and `captureContext` only empties
    /// it when `dictationInFlight` says a *new* dictation is opening. So a
    /// dictation that gathered a selection
    /// and then never produced a transcript left both behind: the flag stayed up,
    /// the next press was therefore not a new dictation as far as the reset was
    /// concerned, no fresh read was taken, and the old highlight went out attached
    /// to the next sentence — and the one after that, since every press re-armed
    /// the orphan timer that would eventually have cleared it.
    ///
    /// Three routes end a dictation this way and all three now come here: audio
    /// under `MicRecorder.minimumDuration` (which is *every* wheel double-click,
    /// the bind gesture — the common case), a decode that returned nothing, and a
    /// message dropped for want of a destination.
    ///
    /// Routed through `flushOrphaned` so deliberate shots are still released
    /// rather than dropped; only the timer is different, and it is cancelled here.
    /// **🔽 ↑ — start the recording, or stop the one running** (2026-09-18).
    ///
    /// **The gate is *a dictation is open*, and nothing more.** Victor,
    /// 2026-09-18: *"poți să faci video oricând dictarea e pornită. Da, legată,
    /// nelegată, cu folder nou, nu contează."* So it is deliberately **not**
    /// a question about the binding: a film made during a caret prompt or a new
    /// session travels with it exactly as its screenshots do. The only thing a
    /// recording needs is a sentence to belong to.
    ///
    /// The settle is excluded on purpose — between the microphone closing and
    /// the words landing the sentence is over, and a film started there would
    /// attach to whatever came next.
    private func toggleFilm() {
        if film != nil { stopFilm(); return }
        startFilm(area: nil, on: nil)
    }

    /// **🔽 ↑ with the wheel still down on a box: that box is what is filmed**
    /// (2026-11-22). Victor: *"dau drag cu wheel la un chenar și la final, înainte
    /// de a ridica wheel-ul, fac gestul de back + swipe up … e complicat să știu că
    /// rămân cu record pe zona PRECEDENT cropuită"* — it supersedes 2026-11-21's
    /// *🔽 ↑ after a crop films the previous box* (`filmArea`, gone): outside a
    /// live drag 🔽 ↑ films the whole display, always.
    ///
    /// The tap owns the button and has stopped pushing the drag
    /// (`HotkeyTap.onAreaFilm`); the box is frozen at `corner` — where the pointer
    /// was before the swipe's own travel (`FilmCorner`) — and ended here, as the
    /// wheel's release would end it. Its selection comes back through
    /// `areaShot`'s completion, which reads the deadline: **the film only, no
    /// picture** (Victor: *"doar filmul"*). Main.
    private func filmTheBoxUnderTheWheel(cornerCG corner: CGPoint) {
        Log.info(String(format: "🎬 the box under the wheel ends at %.0f,%.0f and is filmed, not filed", corner.x, corner.y))
        cropEndsAsFilmUntil = CFAbsoluteTimeGetCurrent() + 2
        CropSelectionOverlay.endDrag()
        CropSelectionOverlay.dragMoved(toCG: corner)
    }

    /// The film ends here, at once — `film` nil, the REC border down, the effects
    /// back (`FxHold`); its video, last frames and sheet are finished off main
    /// (2026-11-25) and land in `filmFinished`.
    private func stopFilm() {
        if let running = film {
            film = nil
            overlay.setFilming(false)
            filmsStopping.append(running.stop { [weak self] in self?.filmFinished($0) })
            // The effects held for the film come back (`FxHold`).
            syncBorrowedGestures()
        }
    }

    /// A film `stopFilm` handed off main is finished. Main. Not in
    /// `filmsStopping` any more: the delivery took it (`takeFilms`) or a cancel
    /// threw it away.
    private func filmFinished(_ stopping: ScreenFilm.Stopping) {
        guard let i = filmsStopping.firstIndex(where: { $0 === stopping }) else {
            if stopping.discarded, let dir = stopping.wait()?.dir {
                try? FileManager.default.removeItem(at: dir)
                Log.info("🎬 a film finished after its sentence was cancelled — deleted")
            }
            return
        }
        filmsStopping.remove(at: i)
        guard let result = stopping.wait() else {
            overlay.flash("⚠️ the recording caught no frames", duration: 5)
            return
        }
        pendingFilms.append(result)
        // **The row stays, with the finished pair on it** (2026-09-18). The
        // sentence is carrying the film now, and the icon column read
        // downwards is exactly *what this message is carrying* — `📸 ×3` does
        // not vanish when the shutter stops either.
        overlay.addFilmCarried(seconds: result.duration, frames: result.frames.count)
        publishShotCount()
        overlay.flash(String(format: "🎥 %.1fs, %d frames", result.duration, result.frames.count),
                      duration: 2)
    }

    /// `area` (AppKit global points) on `screen`: that box alone, ringed by
    /// `● REC`; nil: the whole display under the pointer.
    private func startFilm(area: NSRect?, on screen: NSScreen?) {
        guard listening || source.isRecording || speculative else {
            // Said rather than ignored: a free side button that does nothing is
            // indistinguishable from one Options+ has lost the mapping for, and
            // that is a thing he would go and debug in the wrong place.
            overlay.flash("🎬 start dictating first — a recording rides a sentence", duration: 4)
            return
        }
        if refusesAttachment("🎬 the screen recording") { return }
        // **Not over a ⚡ question** (2026-10-25, the hint audit): its envelope
        // carries pictures, never a film — one started here was never sent and
        // kept running after the answer. The corner hints leave 🔽 ↑ grey.
        if quickAsk {
            overlay.flash("🎬 No screen recording in a question — 📸 takes a picture", duration: 3)
            return
        }
        // A click on the `● REC` badge is the stop (2026-10-20) —
        // the gesture is the one he forgets, the badge is the one he sees.
        FilmBorder.onClick = { [weak self] in
            guard let self, self.film != nil else { return }
            self.toggleFilm()
        }
        // **An area film carries the whole display once, beside it** (2026-12-10,
        // Victor: *"if I crop … an area … and I record that area, please make sure
        // the entire screen is also screenshotted once … where exactly am I looking,
        // for more context"*). Taken before the film's ring goes up, quietly — the
        // ring and badge are out of every capture anyway (`sharingType = .none`).
        if let area {
            let centre = NSPoint(x: area.midX, y: area.midY)
            Log.info("🎬 📸 the whole display beside the area film, for context")
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.plusOneShot(cursor: centre, quiet: true)
            }
        }
        guard let started = ScreenFilm.start(area: area, on: screen) else {
            overlay.flash("⚠️ could not start the recording", duration: 5)
            return
        }
        film = started
        // The 30 s ceiling is a stop like any other: the row, the hold, the flash.
        started.onCeiling = { [weak self, weak started] in
            guard let self, let started, self.film === started else { return }
            Log.info("🎬 the ceiling ended the film — stopping it as 🔽 ↑ would")
            self.stopFilm()
        }
        overlay.setFilming(true)
        // Nothing else is drawn while the REC corners are up (`FxHold`, 2026-11-22).
        Log.info("🎬 filming — the halo, the dust and the edge stay down until it stops")
        // **At once** (2026-11-23): what is already in the air is taken off in this
        // turn — the sync below would only start the collapse, the drain, the spiral.
        vanishEffectsForFilm()
        syncBorrowedGestures()
    }

    /// The ring and the pin, the edge, the corner's wheel: ordered out in this call,
    /// no drain and no fade (2026-11-23). The halo first — the corner's wheel may be
    /// the pointer's own dust (`standIn`), and its end must find the flight gone.
    private func vanishEffectsForFilm() {
        caretHalo.vanishForFilm()
        edgeDust.vanish("the screen is being filmed")
        cornerTunnel.vanish()
    }

    /// **Hand the finished recording to the message being built, and let go of
    /// it** — and stop one still running first.
    ///
    /// A film is a fact about a sentence, so the sentence takes it whole: a
    /// recording still going when he finishes talking is **stopped and
    /// attached** rather than abandoned, because the alternative is a folder of
    /// frames on disk belonging to a message that has already gone.
    ///
    /// Main thread — `film` and `pendingFilm` are main's, and this is called from
    /// the same place the rest of the pending state is drained.
    private func takeFilms() -> [ScreenFilm.Result] {
        // **A film still being finished is waited for**: the sentence carries it
        // whole, never half-written, and never leaves it to land on the next one.
        if !answeringInBackground, !filmsStopping.isEmpty {
            let finishing = filmsStopping
            filmsStopping = []
            Log.info("🎬 the sentence ended while \(finishing.count) film(s) were being finished — waiting for them")
            pendingFilms += finishing.compactMap { $0.wait() }
        }
        // A parked sentence's delivery (Q12) never takes the film the live one
        // is recording — `queueRefusal` never parks one that is filming.
        if !answeringInBackground, let running = film {
            film = nil
            overlay.setFilming(false)
            Log.info("🎬 the sentence ended while recording — stopping and attaching it")
            if let result = running.stop() { pendingFilms.append(result) }
            // The hold ends with the film (`FxHold`) — after this delivery's own steps.
            DispatchQueue.main.async { [weak self] in self?.syncBorrowedGestures() }
        }
        // The sentence is on its way out, so what it was carrying stops being
        // news — the row goes with the rest of the pending state.
        if !answeringInBackground { overlay.clearFilmsCarried() }
        defer { pendingFilms = [] }
        return pendingFilms
    }

    private func abandonDictation(_ reason: String) {
        stateLock.lock()
        let carrying = dictationInFlight || pendingSelection != nil
            || !pendingExtraSelections.isEmpty || !pendingShots.isEmpty
        stateLock.unlock()
        guard carrying else { return }
        Log.info("dictation abandoned (\(reason)) — dropping what it had gathered")
        if !answeringInBackground { DispatchQueue.main.async { [weak self] in self?.orphanFlush?.cancel() } }
        flushOrphaned()
    }

    // MARK: - Actions

    /// The two gestures the relay **borrows from other software**, handed over and
    /// handed back together.
    ///
    /// Mouse 4 is Victor's Return key (LinearMouse types one with it) and ⌘-click
    /// is how a link opens in a new tab; the relay takes both **only while there is
    /// a dictation for them to add to**. Outside that window — at rest, the whole
    /// time nothing is bound — they must
    /// go back to doing what every other app expects, so this is called from all
    /// three edges that can change the answer: a dictation starting or stopping,
    /// a binding appearing or going away (`showBound`).
    ///
    /// One switch for both, so the recording row can never be on screen advertising
    /// a gesture that is no longer live, or off while one still is. Main thread only.
    /// **Watch Wispr's microphone for the length of the dictation 🔽 → started**
    /// (2026-09-17), and tell `HotkeyTap` when it is over.
    ///
    /// For that one sentence the back button is its stop rather than Return, and
    /// the arm that says so has to come down at the end *however* the end
    /// arrives — Wispr's own silence timeout, a ⌃Escape, the relay's stop, or
    /// Victor's keyboard chord. A flag that only ever goes up would survive into
    /// the next Wispr dictation he started some other way and take that one's
    /// back button too.
    ///
    /// **A poll and not the notification.** `WisprWatch`'s CoreAudio
    /// notification is 0–6 s late and produced no edge at all in five of five
    /// successful runs (2026-09-13); the 100 ms sample is the witness the source
    /// itself trusts. A quarter of a second is fast enough here — the cost of
    /// being late is that the back button is still a stop for one more tick —
    /// and it runs only while the arm is up, which is only during a 🔽 →
    /// dictation.
    private func watchBackStop(_ armed: Bool) {
        backStopPoll?.invalidate()
        backStopPoll = nil
        guard armed else { return }
        backStopSawMic = false
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tickBackStop() }
        backStopPoll = t
        RunLoop.main.add(t, forMode: .common)
    }

    /// **A restart that landed inside a 🔽 → dictation gives the back button its
    /// stop back** (2026-09-17).
    ///
    /// Measured that evening: a 🔽 → dictation at 19:29:06 and a relaunch eight
    /// seconds into it, after which the click typed a Return into his terminal
    /// and the sentence could only be ended by making the whole flick again.
    ///
    /// Two conditions, because the marker alone is not enough: `Relaunch` left
    /// one *and* Wispr's microphone is open now. The second is what makes this
    /// safe — a marker from a crashed instance whose sentence is long over finds
    /// a closed microphone and is simply thrown away. Asked a moment after
    /// launch rather than at it, because `WisprWatch` enumerates the audio
    /// process list on its own queue and answers *closed* until it has.
    private func restoreBackStopAfterRestart() {
        guard let age = Relaunch.takePendingBackStop() else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self else { return }
            guard self.wisprMic.sampleIsRunningInput() else {
                Log.info("⌨️ a 🔽 → arm survived the restart but Wispr Flow's microphone is shut — dropped")
                return
            }
            self.hotkeys.restoreWisprStop(armedSecondsAgo: age)
        }
    }

    private func tickBackStop() {
        if wisprMic.sampleIsRunningInput() {
            backStopSawMic = true
            return
        }
        // A microphone that has not opened **yet** is the cold start, and the
        // arm's own grace is what decides how long that is worth waiting for —
        // asked of `HotkeyTap` rather than duplicated here.
        guard backStopSawMic || !hotkeys.backStopsWispr else { return }
        hotkeys.retireWisprStop(backStopSawMic
            ? "Wispr Flow's microphone closed"
            : "Wispr Flow never opened the microphone for that chord")
    }

    /// `WisprFlowSource.hearingChanged` — Wispr's microphone opened or closed on
    /// a dictation that is none of the relay's business except for this.
    ///
    /// Main thread: `WisprState` is main-only and so is everything it calls.
    private func wisprIsHearing(_ on: Bool) {
        guard wisprHearing != on else { return }
        wisprHearing = on
        wisprHearingCap?.cancel()
        wisprHearingCap = nil
        if on {
            let cap = DispatchWorkItem { [weak self] in
                guard let self, self.wisprHearing else { return }
                Log.error("🎵 Wispr Flow has been listening for \(Int(Self.wisprHearingCeiling)) s — taking the ring down; its state machine never left `listening`")
                // **Back through the front door**, rather than undoing by hand
                // the things the rising edge did. It was two — the flag and the
                // music — and since 2026-09-18 it is four; a ceiling that
                // forgets one leaves it standing for ever, which for a ring at
                // the pointer is the 09-15 failure exactly.
                self.wisprIsHearing(false)
            }
            wisprHearingCap = cap
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.wisprHearingCeiling, execute: cap)
        }
        // **And the chip says so in colour** (2026-09-18) — a yellow ring where
        // the relay's own sentence wears an orange one. The ring round the pointer and
        // this are the same fact read twice; see `RelayWindow.walkieWisprGlyph`.
        overlay.setWisprHearing(on)
        pushMicMark()
        // **…and the ⚡ ring goes up round the pointer** (2026-09-18) —
        // `syncBorrowedGestures`, because the halo hangs off that one switch.
        // Nothing else it recomputes has
        // moved, so the rest is a no-op by construction; that is the whole
        // reason every edge of a dictation is made to pass through there.
        syncBorrowedGestures()
    }

    /// **`📻 Ready` on the chip while the words are still in flight**
    /// (2026-10-21) — the same answer `startBlocker` would give a start now:
    /// the queue takes it, or the local model's decode would be parked. Run from
    /// `syncBorrowedGestures` and whenever `settling` / `fallingBack` move.
    /// **A start that would borrow the local model while a Wispr sentence is in
    /// flight** (review 2026-10-22) — refused by `startDictation`, so the Ready
    /// row and the back click must not offer it either. A sentence the local
    /// model is already standing in for (`fallingBack`, rule D) does not count:
    /// its answer runs on its own envelope, whatever `source` is.
    fileprivate func noBorrowOverInFlight(wisprDefers: Bool? = nil) -> Bool {
        guard source === wisprSource else { return false }
        let liveBusy = liveInFlight && !fallingBack
        let parkedBusy = parkedSentence.map { !$0.finished && !($0.env?.fallingBack ?? false) } ?? false
        guard liveBusy || parkedBusy else { return false }
        let defers = wisprDefers ?? wisprSource.wouldDeferStart
        return wisprNotUpForAutoLocal() != nil || Connectivity.shared.offlineReason != nil
            || (!defers && wisprSource.stillFinishingAbandonedRow != nil)
    }

    fileprivate func syncReadyRow() {
        guard !answeringInBackground else { return }
        let queueAccepts = Self.sentenceQueueOn && queueRefusal() == nil && !noBorrowOverInFlight()
        let wordsInFlight = settling || fallingBack || source.phase.isWaitingForWords
            || source.answersPending > 0 || (parkedSentence.map { !$0.finished } ?? false)
        let micOpen = listening || source.isRecording || speculative
        // Rule D parks only a live, unfinished sentence (`startBlocker`, wave 4).
        let parkable = fallingBack && fallbackParkRefusal() == nil && !(liveSentence?.finished ?? true)
            && !(settling && CFAbsoluteTimeGetCurrent() - settlingFrom < Self.queueStartAfterStop)
        let ready = wordsInFlight && !micOpen && (queueAccepts || parkable)
        // Logged on the wanted value's edge — the drawn row may outlive it by the hold.
        if ready != wantedReady {
            wantedReady = ready
            Log.info(ready ? "📻 ready — a new sentence may start while the last one's words are in flight"
                           : "📻 ready row down")
        }
        // **The 2 s hold is only for words that landed** (Fable review 2026-10-22): a
        // sentence started, or a start that would now be refused, takes it down at once.
        overlay.setReadyForNext(ready, hold: !micOpen && (queueAccepts || parkable))
    }
    private var wantedReady = false

    private func syncBorrowedGestures() {
        // A parked sentence's answer (Q12) runs on its fields; `run` syncs after the swap-back.
        guard !answeringInBackground else { return }
        syncLocalNow()
        let live = listening
        // **Replace Wispr borrows them too, since 2026-09-08.** It did not until
        // then, and the argument was that both buttons are taken in order to
        // *add to a message* while that mode has no message — one string, going
        // where the caret is. Victor overruled the premise rather than the
        // conclusion: *"chiar dacă pornesc dictare la caret … să poți să agăți și
        // poze și elemente, exact ca la o dictare țintită către un terminal"*. A
        // paste **is** a message; it is simply one whose recipient is whatever
        // has the caret — routinely another agent, in a web chat or an editor's
        // assistant, where a frame and a selector are worth exactly what they are
        // worth in a terminal.
        //
        // **The price is the back button, and it is the price this app always
        // pays.** In this mode it gave Return (*"pe butonul de Back să dea
        // Enter"*) because nothing was borrowing it; now it is the shutter for
        // the length of a sentence, exactly as it is in every other dictation.
        // The window is the same narrow one — `listening`, not the mode — so
        // outside it LinearMouse and Victor Mac go on typing Return with it.
        hotkeys.dictating = live
        // A ⇧-locked box parked waiting for its destination belongs to this
        // sentence; with the sentence over there is nothing left to attach it to.
        if !live { CropSelectionOverlay.cancelIfParked() }
        // **The wider question, for the engine exclusion** — see
        // `HotkeyTap.ownDictation`. `live` is `listening` (`hasDestination &&` until 2026-11-22) and
        // answers *is mouse 4 ours*; this one answers *would a second recogniser
        // now be listening alongside the first*, so it covers the speculative
        // ring and the settle and does not care where the words are going.
        hotkeys.ownDictation = listening || source.isRecording || speculative || settling
        hotkeys.ownMicOpen = listening || source.isRecording || speculative
        hotkeys.sentenceQueueAccepts = Self.sentenceQueueOn && queueRefusal() == nil && !noBorrowOverInFlight()
        syncReadyRow()
        // **A plain dictation attaches nothing; a prompt attaches everything**
        // (2026-10-08). Victor: *"If I am in plain dictation mode, there
        // shouldn't be possible to take photos … Nor select text … Just plain
        // dictation mode. However … I can switch into the prompting mode."*
        // `relayPromptOpen` is what tells the tap a plain sentence has been
        // turned into a prompt (🔼 →, 🔼 ↑ — `cleanRedirected`), so the same
        // read, `cleanSentenceOpen`, refuses before the switch and lets through
        // after it. Below `ownDictation`, which `cleanSentenceOpen` reads.
        hotkeys.relayPromptOpen = listening && !plainToTheHand
        // …and that one is still plain, in the app's own words: the tap's Wispr arm
        // expires 12 s in when Wispr never opens its microphone, and the shutter
        // then took two pictures into a plain sentence (14:30:34/39, 2026-10-08).
        hotkeys.relayPlainOpen = listening && plainToTheHand
        // 🔽 → over a ⚡ question Googles it (2026-10-25, `onQuickGoogle`).
        hotkeys.relayQuickOpen = listening && quickAsk
        // 🛑 🔽 ← marks only a sentence bound for the terminal (2026-11-22); one turned
        // to the caret or a new session mid-way loses the mark.
        if listening, interrupt, !boundSentenceOpen {
            interrupt = false
            Log.info("🛑 interrupt dropped — the sentence no longer goes to the bound terminal")
        }
        // 🛑 **On by default** (2026-12-09, Victor: *"trebuie să intre by default în modul ăsta …
        // Control X, Control S"*): every bound sentence is an interrupt unless 🔽 ← took it back.
        if listening, boundSentenceOpen, !interrupt, !interruptTouched, InterruptGate.byDefault {
            interrupt = true
        }
        let attachable = live && !hotkeys.cleanSentenceOpen
        // **The ring round the pointer rides the same switch**, and deliberately
        // on `listening` rather than on `live`: since 2026-09-11 it answers *is
        // it hearing me?*, and the microphone is either open or it is not —
        // where the words then go is the chip's question, not this one. That is
        // the switch the 84pt microphone on the bottom edge used to ride, and
        // this is now the whole of what became of it.
        //
        // **`atCaret` is the second half, and it is `pasteMode`** — this
        // sentence's destination rather than the menu tick, so a bind made
        // mid-sentence takes it away and the drop arrow goes with it, which is
        // right: there is a terminal now, and the chip is naming it. The ring
        // itself stays, because the microphone is still open.
        //
        // The ring used to be gated on `pasteMode` outright, and Victor gave
        // that reading up knowingly when he made it the beacon: *"asta va
        // implica și că va trebui să arăți … haloul de fulgi de zăpadă și când
        // dictezi cu țintă. Însă, da?"*. What the caret dictation lost is given
        // back by `DropArrow`, in a shape a ring never had.
        //
        // **Wispr Flow's microphone counts as `listening`** (2026-09-11) and its
        // destination counts as the caret, which is what Wispr pastes into. The
        // relay's own dictation outranks it on `atCaret` only: while a wheel
        // dictation is live the destination is the relay's to name, and the chip
        // is naming it.
        // **Four ways for the ring to be up, and they are four different
        // claims.** `listening` and `wisprDictating` are *a microphone is open*;
        // `wisprSpeculative` is *the key that opens one has just been pressed*
        // (dropped again after `wisprSpeculativeGrace` if no microphone follows);
        // `settling` is *it closed, and the words have not landed yet*.
        // **Every ring grows out of the pointer** (2026-09-14). A bound
        // sentence's has since 2026-09-12, where the yellow bubble marks the
        // point first and `grow()` follows it; Victor asked for the same of all
        // the others — *"să apară din mouse, să se mărească în momentul în care
        // începe să asculte"* — so a caret or a Wispr-started ring blooms the
        // moment it is up instead of arriving full size. `.afterFlash` is the
        // only case that waits, and the only case that has something to wait
        // for: nothing announces a dictation that takes no picture.
        // **The ring is *microphone open*, and nothing else** (Victor,
        // 2026-09-13). It used to stand through the settle as well, on the
        // 2026-09-12 argument that the dictation is not over until the words
        // land. That argument is still true and it is the *chip's* to make: the
        // settle now shows a `Transcribing...` row beside the cursor, which says
        // the same thing without claiming a microphone that is shut.
        //
        // What it cost was the whole of the 09-13 diagnosis: a ring that stands
        // for twelve seconds after a sentence has already been pasted into Word
        // is indistinguishable from a ring that is still hearing him, and he had
        // no way to tell which he was looking at. The ring goes down on the
        // relay's own stop gesture — `WisprFlowSource.closeListening` — rather
        // than on a CoreAudio edge measured at 0–6 s late and sometimes absent.
        //
        // **A fifth way, and it is somebody else's microphone** (2026-09-18).
        // `wisprHearing` is Wispr Flow listening to a sentence this app is not
        // running — he held ⌘⌥, or flicked 🔽 →, or started it from Wispr's own
        // window. Victor: *"când pornesc Wispr Flow cu gestul de mouse back sau
        // cu tastele … să apară același cerc cu fulger în jurul cursorului …
        // fulgerul să arate că cineva ascultă"*.
        //
        // It is a **restoration**, not a new claim: the ring was `listening ||
        // wisprDictating` from 2026-09-11 and lost the second half on 09-12,
        // when Wispr became the *source* and `listening` looked as though it
        // covered everything. It does not: `listening` is the relay's own
        // sentence, so with the Engine on the local model or on ElevenLabs — and
        // on any dictation Victor opens himself — the microphone was open with
        // nothing round the pointer to say so. `wisprHearing` is the witness
        // that works in every engine (`WisprState.listening`, wired at launch),
        // which is why it is the one read here and
        // `WisprWatch` is not.
        let foreignMic = wisprHearing && !listening && !speculative
        // **The ring, and nothing else, for a sentence that is not ours.** The
        // heads say *the words are landing here, do not move the mouse* — a
        // promise about a delivery this app is not making; and their schedule is
        // silence, read off the meter — a promise about a delivery this app is
        // not making either way.
        //
        // **The ring does breathe for one now** (2026-09-21). This note used to
        // go on: *"same reason the ring will not breathe for one — a microphone
        // is open is the whole of what is known"*. That was never true of the
        // audio and only true of where the code looked: `wisprSource.meter` is
        // open for the whole of such a sentence, and it was `source.meter` — the
        // wired engine's, idle — that was being asked. See `liveMeter`.
        // No `listening && !isBound` clause since 2026-09-26 (Q1): a bound
        // sentence unbound under him does not go to the caret (kept instead,
        // 2026-11-22), and the heads promise a caret.
        let atCaret = !foreignMic && (pasteMode
            || (listening && plainAutoBoundHere)
            || (speculative && !listening)
            || (settling && settlingAtCaret))
        // **The heads stay up through the settle of a caret sentence**
        // (2026-09-15) — *"rămân săgețile care curg până când efectiv se inseră
        // textul la caret … să nu plec cu cursorul de acolo"*. The ring is still
        // *microphone open* and still goes down at the stop; what the split of
        // 09-13 left behind was this second or two, in which the pointer is the
        // destination and nothing on screen said so. Only the caret case has
        // anything to ask: a bound sentence's words are addressed to a terminal
        // and the mouse can go where it likes.
        //
        // **Before `setActive`**, because the collapse it triggers is what reads
        // the flag to decide whether the arrow goes with the ring.
        // **Unless the rewind takes their place** (2026-09-23): the sentence he
        // has just said, backwards, on Reverse tunnel — *"în loc de acele
        // săgeți care se duc spre cursor"*. Before `setDelivering`, which asks
        // it whether the heads are still wanted.
        // **Every destination since the same evening** (*"sa apara la finalul
        // dictarii indiferent de tipul dictarii: la caret, bound, unbound"*) —
        // only the heads it replaces are the caret's alone.
        // **Where it converges** (2026-09-30): the window the words land in —
        // pushed only while settling, so the settle's end (which clears the
        // sentence's aim) does not pull the fading tunnel back onto the pointer.
        // **The window the caret sentence lands in wears an orange outline, and
        // the heads converge on its caret** (2026-10-13, Victor: *"highlight in
        // an orange line … the window which is receiving currently my prompt …
        // The same should happen for the plain dictation"*). The prompt at the
        // caret and the plain sentence both, from the first word to the ⌘V; not
        // a ⚡ question (typed nowhere), not Wispr's own sentence (`atCaret`).
        // **Nothing on screen through the settle** (2026-11-09, `CaretHalo.quietSettle`):
        // the outline, the rewind, the heads and the coasting ring are all the
        // dictation's, and the transcription is a background process.
        let quiet = CaretHalo.quietSettle
        // …but it keeps reading the caret through the settle, outline off (2026-11-10):
        // the pin stands on that caret until the words land.
        focusFrame.outlines = !(quiet && settling && !listening && !speculative)
            && !(caretLanding != 0 && !listening && !speculative)
        focusFrame.setActive((atCaret && !quickAsk && (listening || speculative || settling)) || caretLanding != 0)
        if settling { caretHalo.rewindAim = settleAim }
        // **A ⚡ quick question has one effect** (2026-10-09): Reverse tunnel
        // while he asks, then the collapse into the pointer — no rewind, no
        // coast, no heads (`CaretHalo.quick`). Its words are typed nowhere.
        caretHalo.quick = quickAsk
        // **No 𝓯𝔁 on battery** (2026-10-20, `BatteryFx`): the ring, the rewind,
        // the coast and the pin all stay down; the chip and the outline do not.
        // **…and none while the screen is filmed** (2026-11-22, `FxHold`, Victor: *"cât
        // durează recordul de ecran să nu se afișeze niciun alt efect (edge sau mouse
        // dust)"*): the same hold, from 🔽 ↑ to the film's stop — `toggleFilm` and
        // `takeFilms` sync at both edges, so they come back if the sentence is still open.
        let fxHeld = FxHold.why(battery: BatteryFx.holdsEffects, filming: film != nil) != nil
        // The edge too, in whichever phase: `listen(nil)` below only ends one still
        // being said, and an edge waiting for its message would stay through the film.
        // **Off at once, not drained** (2026-11-23, `vanish`): `drop` left the grains
        // in the air to finish, and did nothing for an edge already leaving.
        if film != nil { edgeDust.vanish("the screen is being filmed") }
        caretHalo.setRewind(settling && !listening && !speculative && !quickAsk && !fxHeld && !quiet,
                            take: settleTake, estimate: settleEstimate)
        // **The pin stays through a quiet settle** (2026-11-10, Victor: *"când fac
        // dictare la caret sau promptare la caret, în continuare trebuie să arate
        // pinul acela cu progresbarul interior ca înainte"*): it is not an effect,
        // it says where the words go and how long is left.
        // …and past it, until the delivery says the words are in (2026-11-11, `caretLanding`).
        // …and on battery too (2026-11-27, Victor: *"show me the red pin … even if I'm on
        // battery"*): only a film holds it, where nothing but the film is drawn.
        caretHalo.setDelivering(((settling && settlingAtCaret) || caretLanding != 0) && !quickAsk && film == nil,
                                estimate: settleEstimate)
        // **The ring stays up through the settle, fading** (2026-09-22) — every
        // destination, not only the caret: *"lasă animația să-și continue
        // mersul cât transcrierea e în curs"*. `setCoasting` before `setActive`,
        // like `setDelivering`, so the ring is told to fade rather than to go.
        // **The one picture of a quiet settle is in the prompt's corner** (2026-11-10,
        // `CornerTunnel`): Reverse tunnel on the take backwards, where the atom stands.
        cornerTunnel.held = fxHeld || quickAsk
        // A sentence no press of his ended: its dust leaves for the corner here.
        if quiet, settling, !listening, !speculative, !quickAsk, !fxHeld { caretHalo.flyToCorner() }
        if quiet { cornerTunnel.settle(settling && !listening && !speculative && !quickAsk, take: settleTake) }
        let coasting = settling && !listening && !speculative && !quickAsk && !fxHeld && !quiet
        caretHalo.setCoasting(coasting, estimate: settleEstimate)
        // **The halo dial listens exactly while the ring is up** (2026-09-20)
        // — the same expression, pushed into the tap here so the gesture and
        // the ring cannot come to mean two different things by *dictating*.
        hotkeys.haloUp = !fxHeld && (listening || speculative || wisprHearing || coasting)
        // **Which effect this sentence wears** (2026-09-21) — Tunnel at the
        // caret, Tendrils bound, Sparks into a new claude, Cauldron for a
        // dictation Wispr Flow is running on its own, each of the four his own
        // to change (`HaloDestination`). Read off the same facts `atCaret` is,
        // with one addition: `foreignMic` is its **own** destination and is
        // tested first.
        //
        // It wore the caret's dress until later the same day, on the reading
        // that Wispr types at the caret so the two are one thing. They are not:
        // *"Wispr-ul este o dictare … la fel de dictare. Folosește un efect
        // MilkDrop rămas pentru el"*. Where the words go is the same; whose
        // microphone is open is not, and that is the one the ring answers.
        // It stays deliberately out of `atCaret` either way — that flag arms
        // the arrow, and the arrow promises a delivery this app is not making.
        //
        // Pushed only while the ring is up, so a bind made with nothing being
        // said does not quietly pull an F7 preview off the screen; and on
        // every sync while it is up, so a ⌘⌃B made mid-sentence changes the
        // dress the way it changes the arrow.
        let ringWanted = listening || speculative || wisprHearing || coasting
        let ringUp = ringWanted && !fxHeld
        if ringWanted {
            // **`cleanSentence` wears the clean dictation's dress too** (2026-09-25,
            // Victor: *"you did not preserve the effect that happened when it's a
            // clean dictation"*). On Wispr the back click's sentence was Wispr's
            // own microphone, so `wisprMicSentence` put it here; on the Engine
            // (`6a34a48`, `c3411de`) it is this app's microphone typing at the
            // caret, and it fell through to `.caret` — the prompt's effect.
            let destination: HaloDestination = quickAsk ? .quick
                : (foreignMic || wisprMicSentence || cleanSentence) ? .wispr
                : atCaret ? .caret
                : spawnPending ? .spawn
                : isBound ? .bound : .caret
            if ringUp { caretHalo.setDestination(destination) }
            // **The prompt's edge** (2026-11-16, `EdgeDust`): the top one for a new
            // session, the right one for the bound terminal — from the first word; it
            // outlives the microphone by itself. **The ⚡ question has the left one**
            // (2026-11-19), its dust drawing question marks; **the caret the bottom one**
            // (2026-11-22), its dust drawing the red pin now and then.
            edgeDust.listen(ringUp && listening && HaloStyle.promptsWearDust
                                ? (destination == .spawn ? .top : destination == .bound ? .right
                                   : destination == .quick ? .left : destination == .caret ? .bottom : nil) : nil,
                            micOpen: listening)
            // **A plain sentence 🔼 → / 🔼 ↑ made a prompt is a prompt on the
            // corner hints** (2026-10-25, the hint audit): the halo keeps the clean
            // dress, but the tap already reads it as a prompt (`relayPromptOpen`) —
            // 🔽 is its shutter, 🔼 its stop — and the bar said `⏹️ + ⏎`.
            let plainWords = destination == .wispr && !(cleanSentence && cleanRedirected && !cleanAutoBound)
            overlay.prompting = !plainWords && destination != .quick
            overlay.asking = quickAsk
        } else {
            edgeDust.listen(nil, micOpen: listening)
        }
        caretHalo.setActive(ringUp,
                            atCaret: atCaret && !quickAsk,
                            opening: (listening && !atCaret) ? .afterFlash : .fromPointer)
        // 📍 The ring held on battery, the pin is not (2026-11-27, `CaretHalo.setPinAlone`).
        caretHalo.setPinAlone(ringWanted && !ringUp && atCaret && !quickAsk && film == nil)
        // **A hint about the last sentence has nothing to say over this one.**
        // The showing is five seconds (`PasteHint.hold`), so this
        // fires only when he starts again straight after a delivery — and then
        // the ring is going up at the same pointer the hint is hanging under.
        if ringWanted { pasteHint.hide() }
        // **The watcher runs in Replace Wispr too, since 2026-09-09.** It was
        // `live && !pasteMode`, on the argument that `caretLine` carried no
        // highlight at all so a watcher there would gather text nothing would
        // ever send. Victor took the premise away rather than the conclusion —
        // *"even during the dictation at the caret … I still want to capture
        // selection of text during the dictation"* — and `caretLine` now carries
        // `[selected: …]` exactly as `terminalLine` does. The paste is a message
        // whose recipient is whatever holds the caret, which is routinely another
        // agent; a highlight is worth there what it is worth in a terminal.
        //
        // **The one thing to keep in mind is what the caret is sitting in.** The
        // watcher reads through Accessibility, and in this mode the field with
        // the caret is the field he is dictating *into* — so a selection he made
        // there to be replaced by the dictation is a selection this will file.
        // It has to settle over two seconds first, which is longer than that
        // gesture survives in practice, and the receipt says so on the chip
        // before a word is pasted.
        // **Both switches in `Auto-attach`** (2026-10-15) — ticked off, the
        // watcher stays down; the shutter still reads the highlight under it.
        syncSelectionWatch(attachable && AutoAttach.isOn(.selection))
        // `attachable` again since 2026-11-22: a plain sentence gathered copies from
        // 2026-10-22 for the moment it became a prompt — it can no longer become one
        // (⌃P, 🔼 → and 🔼 ↑ do nothing over it), so nothing is watched for it.
        syncClipboardWatch(attachable && AutoAttach.isOn(.clipboard))
    }

    // MARK: - The bound terminal

    /// ⌘⌃B, arriving over loopback from Victor Mac: point the relay at the
    /// terminal in front and type every later dictation straight into it.
    ///
    /// **Runs on the listener queue** — `TerminalBinding.bind` spends a couple
    /// of `osascript` and `ps` subprocesses working out what it is looking at,
    /// and the main thread is drawing an overlay that follows the cursor at
    /// 60 Hz. Only the one main-thread question — which app is in front — is
    /// asked there, and it is asked first, before any of that work has had the
    /// chance to move the focus it is about to read.
    /// Keep `HotkeyTap.frontIsBindable` current, so the menu can decide whether
    /// a tap is a bind or a plain middle click **without asking the main thread**
    /// — an event tap that blocks is a mouse that stops moving.
    ///
    /// Pushed on every activation rather than polled: app switches are rare and
    /// the notification is exact, where a poll would be a timer running all day
    /// to answer a question that changes a few dozen times.
    private func startWatchingFrontApp() {
        let update: (NSRunningApplication?) -> Void = { [weak self] app in
            let bundle = app?.bundleIdentifier ?? ""
            self?.hotkeys.frontIsBindable = TerminalBinding.isBindable(bundleID: bundle)
        }
        update(NSWorkspace.shared.frontmostApplication)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main) { note in
            update(note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
        }
    }

    /// `toggle` is what makes a second press on the target already bound *let go*
    /// of it. ⌘⌃B and `POST /bind` keep it; **the left-plus-wheel chord does
    /// not**, since 2026-09-01.
    ///
    /// The chord is made while pointing at the terminal, and the ordinary reason
    /// to make it twice is that Victor is not sure the first one landed — so the
    /// answer he wants there is the flight again, not a session let go. Letting go
    /// already has two routes of its own that say nothing else: the right-held
    /// chord and the menu's Disconnect. A toggle is worth having on a key that has
    /// no off switch; it is a trap on a gesture that has two.
    private func bindFrontmostTerminal(toggle: Bool = true) -> [String: Any]? {
        var front: NSRunningApplication?
        DispatchQueue.main.sync {
            front = NSWorkspace.shared.frontmostApplication
            // The next second or two is spent in `osascript`, and `isBound` is
            // false for all of it. See `bindInFlight`.
            bindInFlight = true
        }
        // Read before binding: `bind` replaces the target, and what decides
        // between "point somewhere new" and "stop" is what it *was*.
        let previous = terminal.target?.handle
        guard let front = front, let bound = terminal.bind(app: front) else {
            // The reason rides along (2026-09-28): "Terminal did not answer in
            // 5 s" and "no Terminal window" are different problems, and the chip
            // used to say the same four words for both.
            let why = front == nil ? "no app in front" : terminal.lastBindFailure
            Log.error("bind gesture: nothing bindable in front\(why.map { " — \($0)" } ?? "")")
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.bindInFlight = false
                // A gesture banked on this bind goes with it: there is no
                // terminal for it to have been waiting for, and opening the
                // microphone at nothing is exactly what *Unbound is inert* is.
                self.recordWhenBound = false
                self.overlay.flash("⚠️ nothing bindable in front" + (why.map { " — \($0)" } ?? ""), duration: 3)
            }
            return nil
        }

        // **The answer to this key is drawn where the pointer is, so the pointer
        // has to be there.** ⌘⌃B is pressed mid-typing, in the very terminal it
        // is about to bind — which means macOS has hidden the pointer and the
        // chip has faded out with it, and both of the things this key draws land
        // on empty screen: the flight shrinks onto a label that is not visible,
        // and the unbind burst goes off beside a cursor that is not either.
        // Waking here rather than in each branch is deliberate — it is one key
        // with one problem, and both of its outcomes have it. (See
        // `RelayWindow.wakePointer`.)
        DispatchQueue.main.async { [weak self] in self?.overlay.wakePointer() }

        // **⌘⌃B on the target it is already pointed at lets go of it.**
        //
        // The key had no off. Starting the relay is a keystroke and stopping it
        // was a trip to the menu bar — and the menu bar is a moving target when
        // the reason you are stopping is that you are already elsewhere. Making
        // the same key the off switch also makes it reachable without aiming:
        // whatever app is in front, two quick presses bind it and then stop,
        // because the second press finds the first one's target.
        //
        // Compared by **handle**, not by app: two tabs of Terminal are two ttys,
        // so pressing in a different tab re-points rather than stops. That is the
        // more useful reading of "again" — the thing bound is a session, not an
        // application.
        //
        // **It unbinds; it does not quit.** It used to quit, and the argument was
        // that ⌘⌃B is what *starts* the relay, so its off switch should not leave
        // a process running. That argument died with the two changes underneath
        // it: the app now **starts at login** and is up all day whether or not
        // anything is bound (*⌘⌃B is this app's own key*), and *unbound is inert*
        // made an idle relay cost nothing — it touches no dictation at all. So
        // quitting no longer undoes a launch, it undoes a **binding** plus a
        // login item, and the second half has to be put back by hand before the
        // key works again. The opposite of "point this at that terminal" is
        // "stop pointing at it", which is exactly `unbindTerminal` — the same
        // call `POST /unbind` and the menu's Disconnect make, so all three routes
        // out of a binding now end in the same state instead of two of them
        // leaving the app running and one killing it.
        if toggle, let previous = previous, previous == bound.handle {
            DispatchQueue.main.async { [weak self] in
                BindFlight.cancel()
                Log.info("⌘⌃B on the bound target — unbinding")
                // Letting go is the opposite of naming a destination: whatever
                // the grace and the banked press were about is over.
                self?.bindInFlight = false
                self?.unbindTerminal()
            }
            return ["unbound": true, "label": bound.label, "address": bound.address]
        }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            // **`walkie: started in petclinic@main`** — the folder, and nothing
            // else. The flash used to name the `ttysNNN` address as well, on the
            // grounds that it settles "did it grab the right tab?"; it never was
            // the question Victor asks at this moment, and the device file is
            // noise on a projector. Addons' banner for the same press says the
            // same words, so the two panels read as one event rather than as two
            // announcements of it.
            //
            // It is still where the shell guard's absence is reported, now that
            // the chip no longer distinguishes ⌨️ from 🎯: binding is the moment
            // that fact can still change what Victor does about it, and a warning
            // is not a label — it survives the shortening.
            // **Only the warning survives.** The flash used to read
            // `walkie: started in <folder>`, and the chip beside the cursor
            // changes to that same folder at this exact instant — so it was the
            // one fact said twice, in two places, one of which then sat over his
            // work for three seconds. The missing shell guard has nowhere else
            // to be said, and it is the one thing here that can still change what
            // Victor does about it, so it flashes on its own.
            let unguarded = bound.isGuarded ? nil : "⚠️ no shell guard"

            // **The rectangle hands over to the chip.** It flies from the window
            // that was captured to the cursor, and the label appears there the
            // instant it arrives — so the two are one gesture rather than two
            // announcements, and the shape that lands *becomes* the thing now
            // sitting under his hand.
            //
            // The flash is sized to the flight for the same reason: a flash is a
            // panel, and a panel is not the chip, so an overlay still showing one
            // in the corner has nowhere to put a label beside the pointer. Ending
            // them together is what leaves the cursor free at the exact moment
            // the rectangle gets there.
            //
            // With no window to fly from — nothing resolved a frame — there is no
            // arrival to wait for and the chip is set at once.
            // Ordinarily a no-op — the model has been up since launch. It stays
            // as the retry for a launch load that failed, and a bind is the right
            // moment for one: a dictation is coming, and the ten seconds overlap
            // him settling into the session.
            // **The load only.** Arming the microphone here was wrong: a bind is
            // Victor pointing the relay at a terminal, not Victor starting to
            // talk, and the two can be minutes apart. The wheel remains the only
            // thing that opens it — and if he holds it while this load is still
            // running, `startLocalRecording` remembers the gesture and it fires
            // the moment the weights land.
            self.prepareSourceForBind()
            // **The chip is set first, and the rectangle flies into it.** It used
            // to be the other way round — the label appeared when the rectangle
            // landed — which meant the flight ended on empty screen and the
            // answer arrived a frame later. Showing it up front gives the
            // rectangle something to aim at, and it now slides underneath and
            // disappears there: the window that was captured is *this* label.
            self.bindInFlight = false
            // **The sentence he starts now belongs to this terminal** — see
            // `boundAt`. Stamped on the gesture route only: `picker.onBindTTY`,
            // the restore half of a restart, is not somebody pressing something.
            self.boundAt = Date()
            self.showBound(bound)
            // The press that arrived while this was resolving, honoured now that
            // there is somewhere for it to go — on the next hop, so the chip and
            // the menu are already naming the destination when the microphone
            // opens.
            if self.recordWhenBound {
                self.recordWhenBound = false
                Log.info("🎙️ bind landed — opening the microphone the press was waiting for")
                DispatchQueue.main.async { self.startDictation() }
            }
            guard let frame = bound.sourceFrame else {
                if let unguarded = unguarded { self.overlay.flash(unguarded, duration: 3) }
                return
            }
            // Still sized to the flight when there is one: a flash is a panel,
            // and a panel is not the chip, so an overlay still showing one has
            // nowhere to put a label beside the pointer.
            if let unguarded = unguarded {
                self.overlay.flash(unguarded, duration: BindFlight.duration)
            }
            // `bindLanding`, not `chipFrame`: under a held prompt panel the
            // window flies to the pointer, never into the panel (2026-10-21).
            if self.overlay.bindLanding == nil {
                Log.info("📍 bind flight → the pointer — the prompt panel is up, so there is no chip to land in")
            }
            BindFlight.fly(from: frame, to: { [weak self] in
                self?.overlay.bindLanding ?? CGRect(origin: NSEvent.mouseLocation, size: .zero)
            })
        }
        return Self.describe(bound)
    }

    private func unbindTerminal() {
        terminal.unbind()
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            // **Read before the chip goes**, or the burst is aimed at whatever
            // shape the overlay has already shrunk to.
            let chip = self.overlay.chipFrame
            self.showBound(nil)
            // No sentence any more. `unbound — nothing is relayed now` was a
            // panel appearing in order to announce a disappearance, a few pixels
            // from the thing that disappeared. The chip coming apart where it
            // stood says it in the place it happened, and leaves nothing behind,
            // which is the whole of the message.
            UnbindPop.burst(at: chip)
        }
    }

    /// The bound terminal has been renamed by whatever is running in it — **or
    /// closed under the relay.** Called off the overlay's 10s tick, and doing
    /// the work on a background queue, because reading the title is an
    /// `osascript` round trip and the caller is the main thread in the middle of
    /// a timer.
    ///
    /// **The window closing is the same question as the window being renamed**,
    /// which is why it rides the same tick: both ask whether the line on the
    /// chip is still true. Until this, only a *delivery* could find out — so a
    /// terminal Victor closed left a chip naming a dead session, the wheel and
    /// the shutter borrowed for it, and a microphone on the status line, until
    /// he spoke a whole sentence at it and was told afterwards.
    ///
    /// It lets go the **normal** way (`unbindTerminal`, the chip coming apart
    /// where it stood) rather than with `report(.targetGone)`'s six-second
    /// warning: nothing was lost here, and a panel announcing the tidy-up of a
    /// window he closed himself would be the app reporting his own action back
    /// to him.
    private func refreshBoundTitle() {
        guard terminal.target != nil else { return }
        // **Not while a sentence is in the air.** The delivery asks the same
        // question a beat later and answers it with the words still in hand —
        // a warning, and the transcript kept. Unbinding here would hand the
        // wheel and the microphone back from under a dictation in progress to
        // save it ten seconds. This is the tidy-up for a relay at rest.
        let busy = listening || held != nil
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            if !busy {
                switch self.terminal.checkAlive() {
                case .gone(let what):
                    Log.info("📍 \(what) — letting the binding go")
                    self.unbindTerminal()
                    return
                case .replaced(let what):
                    // **TD21 (2026-09-27): the tty was handed to a new tab.** Said
                    // out loud, unlike a plain close: the chip's `ttysNNN` still
                    // names a live tab, so nothing on screen would show that the
                    // binding is not his any more.
                    Log.info("📍 \(what) — the bound tab was closed; letting the binding go")
                    self.unbindTerminal()
                    DispatchQueue.main.async { self.overlay.flash("⚠️ the bound tab was closed — unbound", duration: 5) }
                    return
                case .alive, .unknown:
                    break
                }
            }
            guard let updated = self.terminal.refreshBinding() else { return }
            // **Not deliberate**: this is the same binding with a fresher name
            // on it, so it must not take a spawn's destination away.
            DispatchQueue.main.async { self.showBound(updated, deliberate: false) }
        }
    }

    /// The one place the binding is put on screen, so the chip and the menu can
    /// never disagree about where the words are going.
    ///
    /// Both show the same line — `walkie-talkie@main` behind the destination app's
    /// own icon — because they answer the same question in two places: the chip is
    /// where he is looking while he talks, and the menu bar is what is left when
    /// the pointer (and with it the chip) is hidden because he started typing.
    /// Main thread only: it draws.
    ///
    /// `deliberate` is false for the 10s poll that only re-reads the name of the
    /// binding already in place — see the spawn branch below, which is the one
    /// thing in here that must not happen on a tick.
    private func showBound(_ target: TerminalBinding.Target?, deliberate: Bool = true) {
        // Binding is also the switch that decides whether the relay touches a
        // dictation at all, and this is the one place every route into it passes
        // through — ⌘⌃B, `/unbind`, and a target found gone at delivery. Doing it
        // here is what keeps a relay that lost its terminal mid-session from
        // going on holding the wheel and the microphone.
        defer { syncLocalCapture(); syncBorrowedGestures() }
        guard let target = target else {
            // Nothing to inherit and nothing to wait for any more.
            boundAt = nil
            recordWhenBound = false
            overlay.setBound(label: nil)
            status.setDestination(nil, icon: nil)
            publishBinding(nil)
            return
        }
        // A target with no readable directory (a blind-paste app) says its own
        // name instead. That is the one case where the icon is not enough on its
        // own — there is nothing else on the line to give it a subject.
        // **A bind mid-sentence changes the recipient.** Rebinding from one
        // terminal to another already did: the delivery asks `terminal.target`
        // when the panel resolves, not when the microphone opened, so the words
        // go where the relay is pointing when the sentence ends. A spawn did not
        // — `spawnPending` was set at the press and nothing took it back — so
        // the spawn chord followed by the left-plus-wheel chord opened a new
        // session anyway and left the terminal he had just pointed at empty.
        //
        // The chord is Victor answering the same question with a destination
        // that exists. Taking the spawn back here rather than at delivery keeps
        // the chip honest too: it stops saying `✨ workspace` the moment it
        // stops being true.
        //
        // **Only a deliberate bind, and that is the whole of this fix.** The
        // branch used to read `spawnPending && localRecording`, and `showBound`
        // is not only the bind route: `refreshBoundTitle` rides the overlay's 10s
        // tick and calls it with the binding that was *already* there, to pick up
        // a renamed window. So a spawn dictation started over an existing binding
        // lost it to the next tick — a couple of seconds in, no button pressed,
        // the chip quietly going from `✨ workspace` back to the terminal bound
        // before it, and the sentence with it. Reported 2026-09-02: *"după 2-3
        // sec de vorbit, fără să apăs niciun buton, tooltipul a arătat că s-a
        // reconectat la unul dintre terminale"*.
        //
        // A poll is not Victor answering anything. The rule is about the gesture,
        // so it is gated on the gesture.
        if spawnPending, listening, deliberate {
            Log.info("✨ spawn dropped — bound mid-sentence, the words go to \(target.label)")
            clearSpawn()
        }
        // **And a caret dictation becomes a terminal one on the same terms**
        // (Victor, 2026-09-09: *"sesiunea de dictare pornită pentru paste …
        // trebuie să se poată converti într-o sesiune legată de un terminal,
        // prin același gest … și într-adevăr să se trimită nu la caret, ci în
        // terminal"*).
        //
        // It is the same rule the spawn branch above is, arrived at from the
        // other side: Replace Wispr's destination is *wherever the caret is*,
        // which is the vaguest destination this app has, and the chord is him
        // naming a precise one while the sentence is still being spoken. The
        // spawn case had to be written because `spawnPending` was decided at the
        // press; this one had to be written for exactly the same reason —
        // `pasteMode` is read at the press and consumed in `stopLocalRecording`,
        // so without this the words went to the caret however deliberately he
        // had just pointed at a terminal.
        //
        // **Only the sentence, never the mode.** `replaceWispr` — the menu tick,
        // the forward button's meaning — is untouched: the *next* press of the
        // forward button opens another caret dictation, which is what the tick
        // says it does. What is taken back is this one dictation's destination.
        // Clearing the mode here would make a bind a hidden way to switch it off,
        // discoverable only by finding it already off.
        //
        // The chip is the other half. `setSpawnDestination(nil)` takes the map
        // pin and `at the caret` down, and the line the bind writes a moment
        // later — the destination app's icon and `petclinic@main` — is then the
        // top row again, which is the honest answer to where the words go.
        if pasteMode, listening, deliberate {
            Log.info("⌨️ caret dictation redirected — bound mid-sentence, the words go to \(target.label)")
            pasteMode = false
            overlay.setSpawnDestination(nil)
        }
        // A destination row left on a sentence that now has a terminal goes, on
        // any bind (it claims nothing about *which* terminal, so there is
        // nothing for the poll to steal).
        if listening, !pasteMode, !spawnPending {
            overlay.setSpawnDestination(nil)
        }
        let line = target.folder ?? target.appName
        overlay.setBound(label: target.label, folder: line, title: target.title,
                         spawned: RebindHistory.shared.isSpawned(address: target.address),
                         icon: Self.appIcon(target.bundleID, height: 18))
        // The project's logo beside the resting walkie (`ProjectLogo`, 2026-11-22).
        ProjectLogo.resolve(label: target.folder) { [weak self] in self?.overlay.setProjectLogo($0) }
        status.setDestination(line, icon: Self.appIcon(target.bundleID, height: 20))
        // Published here for the reason everything else about a binding is
        // published here: this is the one method every route into and out of one
        // passes through, so the file cannot drift from the chip.
        publishBinding(target)
        // (Until 2026-11-22 this is where a sentence held for a bind went out —
        // `releaseAwaitingBind`. Nothing waits for a bind any more.)
    }

    /// Write the marker the status line reads — see `Outbox.publishBound`.
    ///
    /// Called from `showBound`, which every route into and out of a binding
    /// passes through, and which is therefore the only switch that owns the one
    /// fact in the file.
    private func publishBinding(_ target: TerminalBinding.Target?) {
        // `ttysNNN`, or `ttysNNN %N` for tmux — the pane a restore must bind
        // (TD13). The first word stays the tty for every `$1` reader. A
        // Terminal.app tab adds its owner on a second line (TD21, `restoreRecord`).
        Outbox.publishBound(tty: target?.restoreRecord)
    }

    /// The destination app's icon, drawn down to the row height it has to sit in.
    ///
    /// Asked of the installed application rather than of the running one: a
    /// running app answers `nil` for its icon often enough (it is loaded lazily,
    /// and an app that is busy launching has none yet), and the bundle on disk is
    /// the same picture with no timing to it.
    private static func appIcon(_ bundleID: String, height: CGFloat) -> NSImage? {
        guard !bundleID.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let source = NSWorkspace.shared.icon(forFile: url.path)
        let size = NSSize(width: height, height: height)
        let scaled = NSImage(size: size)
        scaled.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        source.draw(in: NSRect(origin: .zero, size: size))
        scaled.unlockFocus()
        return scaled
    }

    /// **The whole of the dictation's state, in one object** — `GET /test/state`.
    ///
    /// Main thread only, and it *reads*: nothing here may set anything, arm
    /// anything or take anything back. Every field is state the app was already
    /// keeping; the only code written for this route is the plumbing that makes
    /// it visible (`private(set)` on three flags and `RelayWindow.renderedRows`).
    ///
    /// It exists because both failures of 2026-09-13 were invisible from
    /// outside. The 2.5 s dictation into Word never armed a swallow window
    /// (`capturing` false while `listening` was true); the phantom second
    /// sentence started because a forward click landed while `settling` was true
    /// and `onPasteToggle` only ever asked about `listening`. Neither fact is on
    /// screen, and reconstructing either from `relay.log` means reading prose
    /// after the event.
    private func stateSnapshot() -> [String: Any] {
        var out: [String: Any] = [
            "at": Outbox.iso(Date()),
            // The relay's own sentence-in-flight flag — *not* the microphone.
            "listening": listening,
            "settling": settling,
            "speculative": speculative,
            // **The recording, because a test has to be able to assert on it**
            // (2026-09-18). `GET /test/state` is this app's one read that answers
            // everything at once, and a feature whose only witness is a row on a
            // chip no screen capture can contain has no test behind it at all.
            "filming": film != nil,
            "filmPending": !pendingFilms.isEmpty,
            "filmCount": pendingFilms.count,
            "filmFrames": pendingFilms.reduce(0) { $0 + $1.frames.count },
            "filmSheet": pendingFilms.last?.sheet?.path ?? "",
            // The swallow window: armed from `didStopListening`, and the flag
            // whose absence let Wispr paste straight into Word.
            "capturing": wisprSource.capturing,
            // The source's: is a microphone actually open.
            "isRecording": source.isRecording,
            "ringUp": caretHalo.live,
            // **Why it is up when nothing else here says it should be**
            // (2026-09-18): Wispr Flow is holding a microphone on a sentence
            // this app is not running, and the ring covers that too. Nothing
            // that rides the pointer can be screenshot, so a ring with no
            // `listening` behind it is otherwise unexplainable from a desk.
            "wisprHearing": wisprHearing,
            // The six heads, held past the ring for a caret sentence still in
            // flight — see `CaretHalo.setDelivering`. Nothing that rides the
            // pointer can be screenshot, so this flag is the only way an
            // assertion can ask whether they are up.
            "arrowsUp": caretHalo.delivering,
            // The two windows as they are, beside the flags as they claim to be
            // (2026-09-15) — the reading the idle sweep acts on.
            "halo": caretHalo.windowsReport(),
            // The orange outline and the caret the heads aim at (2026-10-13).
            "focusFrame": focusFrame.report,
            "stopWave": StopWave.report,
            "pasteHint": pasteHint.report,
            // **Which microphone the halo is breathing on**, because *the effect
            // looks dead* and *the effect is being fed silence* are the same
            // picture from outside the process and were the same bug for two
            // days. `engine` is the wired source's own recorder, `wispr` the one
            // a sentence Wispr started records into; `none` means the effect is
            // idling on its own wave, which is correct outside a dictation.
            "meter": (source.meter.isRecording ? "engine"
                      : wisprSource.meter.isRecording ? "wispr" : "none"),
            // The engine's recorder lanes (2026-11-22, `MicLanes`): calls still
            // stuck in CoreAudio, recorders abandoned since launch, the last why.
            "micLanes": source.micLanes,
            "micHang": MicRecorder.hangOpensForTest,
            "chip": overlay.renderedRows,
            // The destination, in the three flags that decide it plus the one
            // latched at the microphone's close.
            "pasteMode": pasteMode,
            "atCaret": latchedAtCaret,
            "spawnPending": spawnPending,
            "source": source.name,
            "wrapWispr": wisprSource.wrapWispr,
            "wrapMode": wisprSource.wrapMode.rawValue,
            "wrapWhy": wisprSource.wrapReason,
            // Whether *this* dictation is the relay's to take — a dictation
            // Victor started with his own chord is Wispr's and is only drawn.
            "relayStarted": wisprSource.relayStarted,
            // **Is the back button this dictation's stop?** (2026-09-17) Armed
            // by 🔽 → and nothing else, and the only way an assertion can see
            // which of its two meanings the button carries right now — the
            // gesture itself is a keystroke a script can post, but what it did
            // to the button is otherwise invisible from outside the process.
            "backStopsWispr": hotkeys.backStopsWispr,
            "startedMode": wisprSource.startedMode.rawValue,
            // *Does the relay deliver these words* — not the same question as
            // `startedMode`, which says how the chord was posted.
            "intercepting": wisprSource.isIntercepting,
            // The Scratchpad wrap's precondition: a held chord writes no note
            // while this is true (measured 2026-09-13).
            // Where the parked window is, whether Wispr kept it there, and —
            // the one Victor actually asked about — whether it has ever had the
            // keyboard while he was typing.
            "scratchpad": WisprScratchpad.describe(),
            // Whose keyboard the relay is holding, and how many keys it has
            // handed on — the answer to *did one of his keystrokes reach the
            // note*, which is the one question this mode has to keep answering
            // no to.
            // **What the window server believes is held right now.** The stale-⌘
            // bug has surfaced four times in this repo and each time the symptom
            // was something else refusing to work; a standing *flags are clear*
            // check should read the state rather than infer it from the damage.
            "sessionFlags": HotkeyTap.sessionModifierNames(),
            "keyTrace": HotkeyTap.keyTrace,
            "axInsert": HotkeyTap.axInsert,
            "keyGuard": HotkeyTap.redirectEnabled,
            "keyRedirect": ["armed": hotkeys.keyRedirect.armed,
                            "pid": Int(hotkeys.keyRedirect.pid),
                            "seen": hotkeys.keyRedirect.seen,
                            "redirectedAX": hotkeys.keyRedirect.ax,
                            "redirectedKey": hotkeys.keyRedirect.key,
                            "passed": hotkeys.keyRedirect.passed],
            // Kept beside the object above because it is what every assertion
            // written before tonight asks for.
            "scratchpadWindowOpen": WisprScratchpad.windowIsOpen(),
            "sinkOpen": WisprSink.shared.isOpen,
            "sinkKey": WisprSink.shared.isKey,
            // The Scratchpad chord is the one thing this app can leave *held* on
            // the wire, so the read that can say whether it is down matters more
            // than the others here.
            "scratchpadHeld": HotkeyTap.scratchpadIsHeld,
        ]
        if let target = terminal.target {
            var bound: [String: Any] = Self.describe(target)
            bound["tty"] = target.handle.tty ?? ""
            out["bound"] = bound
        } else {
            out["bound"] = NSNull()
        }
        // **The recipient the close latched** (Q2) — while the words are on
        // their way (`latch`), then while the panel holds them (`held`). Null
        // when there is none, or when it is *the next bind* (nothing bound at
        // the close, a spawn); `latchedTargetPending` says a sentence is in the
        // air with that answer.
        let latchedTarget: TerminalBinding.Target?? = latch.map { $0.target } ?? held.map { $0.target }
        if let t = latchedTarget ?? nil {
            out["latchedTarget"] = ["tty": t.handle.tty ?? "", "address": t.address, "label": t.label]
        } else {
            out["latchedTarget"] = NSNull()
        }
        out["latchedTargetPending"] = latchedTarget != nil
        out["historyRow"] = wisprSource.historyRow.map { NSNumber(value: $0) } ?? NSNull()
        out["firewall"] = hotkeys.wisprFirewallOn
        out["transcriptGuard"] = ["on": TranscriptGuard.isOn, "holding": guardHeld != nil]
        out["wisprStandalone"] = true   // Q9 — always, since step 2 (2026-09-28); the flag is gone
        // Q21: the engine a right ⌘⌥ hold borrowed from (null when none).
        out["borrowedFrom"] = borrowedFrom?.name ?? NSNull()
        out["tapAlive"] = hotkeys.lastCanary.map { $0.alive } ?? NSNull()
        out["tapFailingOpen"] = hotkeys.lastCanary.map { $0.failingOpen } ?? NSNull()
        // The held prompt panel (test-plan gap G5): {held, verb, deadline, text, …}.
        out["prompt"] = overlay.promptState
        // **Where the recogniser is in its own round trip** — source-agnostic
        // (`DictationPhase`), beside the Wispr-specific machine that produced it.
        out["phase"] = source.phase.name
        out["phaseStatus"] = source.phase.status
        out["wispr"] = wisprSource.state.snapshot()
        out["wisprWedge"] = WisprWedge.describe()
        out["historyRoute"] = wisprSource.historyIsTheRoute
        out["lastRingDown"] = RingDown.last ?? NSNull()
        out["lastSettled"] = RingDown.lastSettled ?? NSNull()
        deliveryLock.lock()
        out["lastDelivery"] = lastDeliveryRecord ?? NSNull()
        out["lastEngineUsed"] = lastEngineUsed ?? NSNull()
        deliveryLock.unlock()
        // **The restart gate** (2026-09-23) — what `relay-restart.sh` polls.
        let why = restartBlockers
        out["busy"] = !why.isEmpty
        out["busyWhy"] = why
        out["quitPending"] = quitDeferredSince != nil
        out["pid"] = Int(ProcessInfo.processInfo.processIdentifier)
        out["dictationStartedAt"] = dictationStartedAt.map { Outbox.iso($0) } ?? NSNull()
        // **His inactivity** (2026-09-28): *"restart is only possible after 5 secs
        // of inactivity after the last insert of text"*. `restart_gate.py` waits
        // `inactivitySeconds` after the latest of the three.
        let heard = RestartGate.secondsSinceHumanInput()
        let lastInput = RestartGate.latest(HotkeyTap.lastInputAt,
                                           heard.isFinite ? Date().addingTimeInterval(-heard) : nil)
        let inserted = lastInsertAt()
        let wisprRow = WisprHistory.newest().flatMap { $0.startedAt > 0 ? Date(timeIntervalSince1970: $0.startedAt) : nil }
        let edge = RestartGate.latest(lastDictationEdgeAt, wisprRow)
        out["lastInputAt"] = lastInput.map { Outbox.iso($0) } ?? NSNull()
        out["lastInsertAt"] = inserted.map { Outbox.iso($0) } ?? NSNull()
        out["lastDictationEdgeAt"] = edge.map { Outbox.iso($0) } ?? NSNull()
        out["inactivitySeconds"] = RestartGate.inactivity
        out["inactivityLeft"] = RestartGate.inactivityLeft(now: Date(), lastInput: lastInput,
                                                           lastInsert: inserted, lastDictationEdge: edge)
        out["liveCaption"] = overlay.liveCaption.describe()
        // Gap G7 (2026-09-26): what the plan's assertions could not read.
        out["fallingBack"] = fallingBack
        // The launch tab's words (2026-09-28) — what the bottom tab said at start.
        out["startupBanner"] = micAnnouncer.startupText ?? NSNull()
        // ⌘⌃X (2026-09-28): whether the key has a take to hand over, and the row as drawn.
        let localNow = localNowAvailability()
        out["localNow"] = ["available": localNow.available, "why": localNow.why,
                           "loading": !whisperSource.isReady,
                           "row": overlay.localNowRowText ?? NSNull(),
                           "inline": overlay.localNowInlineText ?? NSNull()] as [String: Any]
        out["engineMark"] = overlay.engineMark
        out["heldSkip"] = overlay.heldSkipVisible
        out["heldSkipFrames"] = overlay.heldSkipFrames
        out["editor"] = ["on": DictationEditor.enabled, "inFlight": DictationEditor.shared.inFlight] as [String: Any]
        // The auto fallback (2026-09-28): {on, budget, since, fired, left, engine, samples, wispr…}.
        out["localAuto"] = describeAutoLocal()
        out["autosend"] = autosend
        // Q12 (batch 6): the sentences in flight, oldest first — {id, state, target, startedAt, take, waiting}.
        out["sentences"] = describeSentences()
        out["sentenceQueue"] = Self.sentenceQueueOn
        out["readyForNext"] = overlay.readyForNext
        out["lastFailure"] = lastFailure.map { ["why": $0.why, "engine": $0.engine, "at": Outbox.iso($0.at)] } ?? NSNull()
        out["recoverable"] = cancelledAudio.map { ["path": $0.url.path, "duration": $0.duration,
                                                   "expiresAt": Outbox.iso($0.at.addingTimeInterval(300))] } ?? NSNull()
        out["replay"] = ["playing": lastTakeReplay.playing?.path ?? NSNull(),
                         "take": replayableTake?.path ?? NSNull()] as [String: Any]
        out["live"] = elevenLiveSource.liveDescribe() ?? NSNull()
        let batchFault: Any = ElevenLabsSource.fault?.describe() ?? NSNull()
        let liveFault: Any = ElevenLabsLive.fault ?? NSNull()
        out["elevenFault"] = ["batch": batchFault, "live": liveFault]
        let cost = ElevenLabsCost.summary()
        out["elevenCost"] = ["total": cost.total, "label": ElevenLabsCost.label, "lines": cost.lines]
        // 🧾 what the account has left — the menu row's numbers (2026-09-28).
        out["elevenQuota"] = ElevenLabsQuota.shared.describe()
        out["micOpened"] = MicRecorder.lastOpened.map { ["device": $0.device, "rate": $0.rate, "channels": $0.channels, "at": Outbox.iso($0.at)] } ?? NSNull()
        out["whisper"] = whisperSource.describe()
        // Wispr as an engine (2026-09-28): the relay's belief beside Wispr's truth
        // (H3), and the clipboard's moves (C) — `desk-testing.md`.
        out["wisprLive"] = wisprSource.testDescribe()
        out["pasteboard"] = PasteboardTimeline.describe()
        out["autoAttach"] = AutoAttach.describe
        out["fxOnBattery"] = BatteryFx.describe
        // Why the effects are down right now: "battery", "filming" or "" (`FxHold`).
        out["fxHeld"] = FxHold.why(battery: BatteryFx.holdsEffects, filming: film != nil)?.rawValue ?? ""
        out["edgeDust"] = edgeDust.phaseName
        out["voiceDialog"] = VoiceDialog.shared.describe
        out["claudeVoice"] = ClaudeVoice.shared.describe
        out["djiButton"] = DjiButton.describe
        out["wakeWord"] = ["enabled": WakeWord.enabled, "onBattery": BatteryFx.onBattery,
                           "listens": WakeWord.listens, "running": WakeWord.shared.isRunning,
                           // The `Hey Santa...` row (2026-12-05): its phrase while up, and the bar's length now.
                           "chipPhrase": overlay.wakePhrase ?? NSNull(),
                           "confirmSpan": WakeWord.ConfirmClock.span(),
                           "confirmSamples": WakeWord.ConfirmClock.samples(onBattery: BatteryFx.onBattery).count]
        return out
    }

    private static func describe(_ target: TerminalBinding.Target) -> [String: Any] {
        var obj: [String: Any] = ["label": target.label, "address": target.address,
                                  "guarded": target.isGuarded]
        if let folder = target.folder { obj["folder"] = folder }
        if let title = target.title { obj["title"] = title }
        if let owner = target.owner { obj["owner"] = owner.token }
        return obj
    }

    /// **Open the destination and hand it the words in one gesture.** ⇧ + the
    /// wheel ends here: a new Terminal window, an interactive Claude Code in the
    /// folder that was current when he started talking, and the dictation as its
    /// first prompt.
    ///
    /// **The prompt goes in `argv`, not through the keyboard.** Every other
    /// delivery in this app types into a session that already exists and has to
    /// prove first that a shell is not sitting at the prompt (`wouldRunAsShell`).
    /// Here there is nothing to prove and nothing to wait for — the words are an
    /// argument to the process being started, so they cannot be executed by a
    /// shell, cannot land in an editor window, and cannot arrive before the agent
    /// is ready to read them. That is also why this does not wait for the session
    /// to come up before reporting: there is no readiness to wait for.
    ///
    /// **The binding moves to the new window, since 2026-09-01.** It used to
    /// stay where it was — a spawn was a one-shot destination — and the case
    /// that killed that rule is the commonest one there is: the app starts
    /// unbound, a double click opens a session, the words land, and the relay
    /// is still pointing at nothing, so the next sentence has nowhere to go and
    /// the wheel is inert (*Unbound is inert*). Reported 2026-09-01: *"nu s-a
    /// autolegat de acel terminal … a rămas idle"*.
    ///
    /// Always, not only when unbound — Victor's call. A spawn is him saying the
    /// session he wants does not exist yet, which is the same sentence as "the
    /// one I am pointed at is not it" — the thing the right chord says by
    /// letting the binding go. Two spawns in a row still
    /// each get their own window; the relay ends up on the second, which is the
    /// one he is talking to.
    ///
    /// **A restart blocker from the launch to the bind** (2026-09-26, TD25):
    /// `spawnsInFlight` is up from here until the adoption's bind has been
    /// shown, and the outbox row and `lastDelivery` are written there too — the
    /// window exists by then, which is what the receipt claims (TR22). Main
    /// thread: `commit` hops the quit path's call here.
    private func spawnClaude(_ m: Message, line: String) {
        guard Thread.isMainThread else {
            return DispatchQueue.main.async { [weak self] in self?.spawnClaude(m, line: line) }
        }
        guard !line.isEmpty else { return clearSpawn() }
        spawnsInFlight += 1
        let serial = m.kind == "dictation" ? promptLeaves() : nil

        // Read on the main thread, before the hop: `NSEvent.mouseLocation` is
        // the fallback for a sentence that never closed a microphone, and
        // `latchedMouse` is the next sentence's once its microphone closes.
        let near = latchedMouse ?? NSEvent.mouseLocation
        let launched = Date()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let outcome = SpawnTerminal.launchClaude(prompt: line, directory: m.directory, near: near,
                                                     flags: (m.modelPick ?? ModelSwitch.assumed).cliFlags)
            // 🧠 The session the pick went to, off the main thread (`ps`); nil while its `claude`
            // is not up yet — then nothing is remembered, and its ring starts as an unknown one's.
            let picked: TerminalBinding.TTYOwner? = {
                guard m.modelPick != nil, case .opened(let tty) = outcome else { return nil }
                return TerminalBinding.agentProcess(onTTY: tty)
            }()
            DispatchQueue.main.async {
                // Not `clearSpawn()`: `send` already cleared this sentence's
                // flags, and seconds later they may be the *next* sentence's
                // (a spawn picked while this one's panel was held).
                self.clearSpawnChipIfIdle()
                switch outcome {
                // **Silent**, like every other delivery that landed: the window
                // is in front with the session running in it, which is a whole
                // screen of evidence, and a flash would be a panel thrown over
                // his work to repeat what it already shows.
                case .opened(let tty):
                    if let pick = m.modelPick { ModelSwitch.remember(pick, tty: tty, session: picked) }
                    self.adoptSpawnedWindow(tty: tty, session: (m.directory, launched)) { [weak self] bound in
                        guard let self = self else { return }
                        if let serial, let bound {
                            self.offerKamikaze(already: Self.endsInKamikaze(m.text), at: "spawn:\(bound.address)", serial: serial) { [weak self] in
                                self?.sendKamikazeOnceStarted(to: bound, directory: m.directory, since: launched)
                            }
                        } else if let serial {
                            self.promptWentNowhere(serial, why: "the new window on \(tty) could not be bound")
                        }
                        // The window is there (bound, or at least opened with the
                        // prompt in its `argv`): now it is a delivery.
                        let delivery = m.kind == "dictation"
                            ? self.recordDelivery(via: m.via, engine: m.engine, kind: m.deliveryKind,
                                                  to: self.destinationLabel(atCaret: false, spawn: true,
                                                                            directory: m.directory))
                            : nil
                        self.writeOutbox(m, line: line, delivery: delivery)
                        self.spawnsInFlight -= 1
                        // The top edge swells and goes: the new session has it (2026-11-16).
                        if m.kind == "dictation" { self.edgeDust.sent() }
                    }
                case .failed(let why):
                    self.spawnsInFlight -= 1
                    if let serial { self.promptWentNowhere(serial, why: "the new session never opened") }
                    // Nothing to fly to and nothing to wait for — the dialog goes
                    // now, and the warning below takes the chip.
                    self.overlay.promptFarewell = nil
                    self.overlay.releaseSpawnPanel(fadeOver: 0.2)
                    // No receipt — there is no window. Since 2026-11-22 the prompt
                    // is kept like any other that reached nobody: an `undelivered`
                    // row for Prompt History, the clipboard, and the flash.
                    Log.error("✨ spawn failed: \(why)")
                    if m.kind == "dictation" {
                        self.keepUndelivered(m, line: line, wanted: "spawn:\(m.directory ?? Self.spawnDirectory)",
                                             lost: "No new session", why: why)
                    } else {
                        self.overlay.flash("⚠️ \(why)", duration: 8)
                    }
                }
            }
        }
    }

    /// **A session found in the transcripts whose window has been closed**, put
    /// back on screen — `RebindPanel`'s ⏎ on a row that has no tty to point at.
    ///
    /// The spawn is the one ⇧ + wheel makes, minus the prompt: same tiling, same
    /// flight, same bind at the end, since `adoptSpawnedWindow` does not care
    /// that the session inside the window is an old one. A resumed session is a
    /// destination that did not exist a second ago, which is the same sentence a
    /// spawn says.
    ///
    /// **The flash is not decoration.** `do script` plus a Claude Code starting
    /// up is a couple of seconds during which the panel has closed, the window is
    /// being tiled onto a screen he is not looking at, and the alternative is a
    /// gesture that appears to have done nothing.
    private func resumeSession(_ session: String, in directory: String) {
        let folder = (directory as NSString).lastPathComponent
        // The live pointer, not a latched one: there is no dictation behind this
        // — he has just pressed ⏎ on a row — so *now* is the moment he means.
        let near = NSEvent.mouseLocation
        DispatchQueue.main.async { [weak self] in
            self?.overlay.flash("✨ reopening \(folder)…", duration: 4)
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            switch SpawnTerminal.resumeClaude(session: session, directory: directory, near: near) {
            case .opened(let tty):
                DispatchQueue.main.async { self.adoptSpawnedWindow(tty: tty) }
            case .failed(let why):
                Log.error("✨ resume failed: \(why)")
                DispatchQueue.main.async { self.overlay.flash("⚠️ \(why)", duration: 8) }
            }
        }
    }

    /// **The spawned window becomes the binding, a beat after it appears** — and
    /// gets the bind flight that says so.
    ///
    /// A spawn is the one destination Victor never pointed at: the window opens
    /// on its own, somewhere he was not looking, while his hand is still on the
    /// mouse. Every other way a session becomes a destination answers itself with
    /// a picture of that window flying into the chip (*The bind flight*), and this
    /// one answered with nothing — the sentence went somewhere he had to go and
    /// find. The flight is what connects the gesture to the window it produced.
    ///
    /// **It binds, since 2026-09-01** — see `spawnClaude`. The flight was already
    /// the bind animation played without the claim behind it; now the claim is
    /// true, and the chip names the session that just opened.
    ///
    /// **The flight runs backwards, and starts when the window is on screen.**
    /// Both on Victor's ask, 2026-09-04: *"the animation should be backwards,
    /// from the mouse going to the terminal, and should start as soon as the
    /// terminal window is displayed. Faster a bit."*
    ///
    /// Away from the chip is the honest direction here. A bind is *that window is
    /// now this chip* — he pointed at something and the chip is the answer. A
    /// spawn is the reverse sentence: the words are already spoken, and what he
    /// does not know is **where they went**. Something leaving the words he just
    /// read and arriving on a window he has not looked at yet is a direction to
    /// look in; the same shape flying the other way is an answer to a question
    /// nobody asked.
    ///
    /// **And since 2026-09-09 it is the window itself that travels, not a frame
    /// around nothing** (`spawnSeed`): a little terminal is born under the
    /// dialog, the destination in miniature and carrying its pixels, and grows
    /// over a second until it lands on the real one pixel for pixel. The two
    /// outlined flights refuse a picture because they end on a window he is
    /// *reading*; this one ends on a window that did not exist a second ago.
    ///
    /// **It used to wait a flat 1.25s** — `do script` returns as soon as Terminal
    /// has a window, so the shell is still starting and a picture taken then is a
    /// picture of nothing. A fixed beat is the wrong instrument for that: it is
    /// too long when the window is up in 300ms and too short when the machine is
    /// busy. So the window is polled for instead and the flight goes the moment
    /// it exists, which is also the moment it has finished being tiled.
    ///
    /// **The bind is made after the flight is launched, not before.** It needs
    /// the process on that tty and there may not be one yet; waiting for it is
    /// what put the flight a second late. The chip is renamed when the answer
    /// comes, which lands under the flight rather than ahead of it — and in this
    /// direction the chip is where the rectangle *leaves* from, so nothing is
    /// waiting on the label.
    /// `adopted` runs on main once the bind has been attempted and shown — the
    /// spawn's receipt (`spawnClaude`).
    /// - Parameter session: the folder the session was started in and when —
    ///   the held dialog waits for that session's transcript to show the prompt
    ///   (`releaseWhenSessionStarts`); nil releases it behind the flight, as before.
    private func adoptSpawnedWindow(tty: String, session: (directory: String, since: Date)? = nil,
                                    adopted: ((TerminalBinding.Target?) -> Void)? = nil) {
        // 💸 A spawn's first turn is a prompt Walkie fired too (2026-11-19).
        if let since = session?.since {
            DispatchQueue.main.async { TurnCost.watch(tty: tty, since: since, why: "spawn") }
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            // Off the main thread: this is `osascript` and `ps` subprocesses all
            // the way down, like every other question this app asks Terminal.
            var frame: CGRect?
            let deadline = Date().addingTimeInterval(Self.spawnWindowWait)
            // An Orca tab has no window of its own: Orca's is the landing (2026-11-19).
            if OrcaBridge.enabled, OrcaBridge.app != nil, TerminalBinding.terminalWindowFrame(tty: tty) == nil {
                frame = OrcaBridge.windowFrame()
            } else {
                while Date() < deadline {
                    if let found = TerminalBinding.terminalWindowFrame(tty: tty) { frame = found; break }
                    Thread.sleep(forTimeInterval: 0.08)
                }
            }
            if let frame = frame {
                DispatchQueue.main.async {
                    // Same reason ⌘⌃B wakes it: macOS hides the pointer while he
                    // types, and the chip the dialog collapses back into must be
                    // somewhere he can see it land.
                    self.overlay.wakePointer()
                    // **The outline leaves the dialog, not the chip** (Victor,
                    // 2026-09-07). The panel he read the prompt on is still on
                    // screen — it was held for exactly this moment — so the
                    // flight is the same sentence the send flight says, with the
                    // same call: *these words are now that window over there*.
                    // It used to leave the chip beside the pointer, `reversed`,
                    // because by then the dialog was long gone; holding the
                    // dialog is what makes the honest source available.
                    let farewell = self.overlay.promptFarewell
                    self.overlay.promptFarewell = nil
                    if let farewell = farewell, farewell.width > 1 {
                        // **The panel's own outline, onto the new window** — no
                        // picture (2026-09-23, the send flight's reason: a grab of
                        // the screen is not robust, a rectangle is).
                        BindFlight.fly(from: farewell, to: { frame },
                                       seconds: Self.spawnGrowSeconds,
                                       outlined: true, tail: Self.spawnFlightRest)
                        // **The outline leaves first; the dialog goes after it.**
                        // These two ran on the same instant, and that is exactly
                        // what made the gesture unreadable: at t=0 the outline
                        // lies pixel for pixel on the panel, so a panel already
                        // dissolving underneath it never reads as *a thing
                        // leaving a dialog* — it reads as both of them fading at
                        // once. Victor, 2026-09-07: *"dialogul trebuie abia
                        // atunci să înceapă să facă fade-out … dar doar după ce
                        // conturul lui pleacă în călătorie către terminalul nou
                        // deschis"*.
                        //
                        // A quarter second is what it takes for the rectangle to
                        // clear the panel it came from — a third of the flight,
                        // by which point it is unmistakably somewhere else — and
                        // it lands the panel's half-second fade almost exactly on
                        // the outline's arrival, so the dialog is gone when the
                        // window has it.
                        //
                        // **…and then it waits for the session to have the prompt**
                        // (2026-10-04, Victor: *"să rămână acolo și după ce a fost
                        // lansat terminalul … până când terminalul efectiv primește
                        // și începe să lucreze … un timp în care aș vrea să pot să
                        // mă uit la prompt"*). A new Claude Code takes seconds to
                        // boot after its window exists; the dialog stays, inactive,
                        // until the prompt is in the new transcript.
                        DispatchQueue.main.asyncAfter(deadline: .now() + Self.spawnPanelFadeDelay) { [weak self] in
                            // `releaseSpawnPanel` no-ops unless the hold is still
                            // this one's, so a second dictation that took the chip
                            // in the meantime is not faded out from under itself.
                            guard let self = self else { return }
                            guard let session = session else {
                                return self.overlay.releaseSpawnPanel(fadeOver: Self.spawnPanelFade)
                            }
                            self.releaseWhenSessionStarts(directory: session.directory, since: session.since)
                        }
                    } else {
                        // No panel to leave from, so nothing to hold back for.
                        self.overlay.releaseSpawnPanel(fadeOver: Self.spawnPanelFade)
                        // A spawn that never showed a panel has only the chip to
                        // be born under — the same window growing out of the
                        // pointer instead of out of the dialog, which is where
                        // Victor first put it before he corrected himself.
                        let chip = self.overlay.chipFrame
                        let anchor = chip.isEmpty
                            ? CGRect(origin: NSEvent.mouseLocation, size: .zero) : chip
                        BindFlight.fly(from: Self.spawnSeed(under: anchor, like: frame),
                                       to: { frame },
                                       seconds: Self.spawnGrowSeconds,
                                       outlined: true, tail: Self.spawnFlightRest)
                    }
                }
            } else {
                Log.error("✨ spawned window on \((tty as NSString).lastPathComponent) never appeared — no flight")
                // The dialog was being held for a window that never came. It
                // still has to go: a panel left on screen is worse than a missing
                // receipt.
                DispatchQueue.main.async {
                    self.overlay.promptFarewell = nil
                    self.overlay.releaseSpawnPanel(fadeOver: Self.spawnPanelFade)
                }
            }
        }
        // **The bind keeps the beat it always had, on a queue of its own.**
        // Asking for it the instant the window exists does not make the answer
        // come any sooner — it waits on `claude` appearing as the foreground
        // process either way — and measured, asking early made it *later*: 6s
        // against the 3s the old fixed wait produced, which is 3s more of the
        // chip naming the session the words did **not** go to. So the flight is
        // early and the label is not: the two were only ever sequential because
        // the flight used to need the chip to aim at, and flying the other way
        // it does not.
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 1.25) { [weak self] in
            guard let self = self else { return }
            // A window this app opened that Terminal will not name is a bind that
            // cannot be made — but the sentence still landed there, so the flight
            // is still worth playing on its own.
            // ✨ — this window did not exist a second ago, and the *Rebind to*
            // menu marks the ones this app opened itself.
            let bound = self.terminal.bind(tty: tty, spawned: true)
            // **Not deliberate** (TD6's twin): the window of the *last* spawn
            // arriving must not take `spawnPending` or `pasteMode` off the
            // sentence he has started since.
            DispatchQueue.main.async {
                if let bound = bound { self.showBound(bound, deliberate: false) }
                adopted?(bound)
            }
        }
    }

    /// **The half second the outline spends resting on the new window**, fading
    /// out (Victor, 2026-09-07). The fade starts inside the last sixth of the
    /// travel and finishes here, so the rectangle is already dissolving as it
    /// settles and is gone a beat later — see `BindFlight.tailFadeFraction`.
    ///
    /// A bind ends by sliding under the chip, which is a place for it to *go*;
    /// this direction ends on a window that stays exactly where it is, so
    /// without a fade the last frame is a white rectangle blinking off a
    /// terminal. Landing and dissolving is the same sentence with an ending.
    private static let spawnFlightRest: TimeInterval = 0.5

    /// **The half second the dialog spends dissolving** while the outline that
    /// left it travels to the new terminal (Victor, 2026-09-07). Deliberately the
    /// same number as `spawnFlightRest` at the other end of the same flight: the
    /// panel empties out over half a second here, the outline dissolves over half
    /// a second there, and the travel between them is the 0.7s of
    /// `spawnGrowSeconds` — so the whole gesture is a fade, a flight and a fade
    /// with nothing left hanging at either end.
    private static let spawnPanelFade: TimeInterval = 0.5

    /// **How long the dialog stays solid after the outline has set off.**
    ///
    /// The fade used to start on the same instant as the flight, which is the
    /// one arrangement that cannot show what the flight is for: at t=0 the
    /// outline is lying exactly on the panel's own rectangle, so a panel already
    /// dissolving under it reads as the two of them fading together rather than
    /// as something *leaving* a dialog that is still there.
    ///
    /// A quarter of a second is a third of the flight — far enough that the
    /// rectangle has visibly cleared the panel — and it puts the end of the
    /// half-second fade within a hair of the outline's arrival, so the dialog
    /// finishes emptying out just as the window receives it.
    private static let spawnPanelFadeDelay: TimeInterval = 0.25

    /// The longest the held dialog waits for a spawned session to take its
    /// prompt — past it the dialog goes anyway (a session stuck on a trust
    /// question, or one whose transcript went somewhere unexpected).
    private static let spawnStartWait: TimeInterval = 90

    /// **Release the held dialog once the spawned session shows the prompt**
    /// (2026-10-04). The signal is Claude Code's own transcript: a `.jsonl` in
    /// `~/.claude/projects/<folder>/` created since the launch, holding a
    /// `"type":"user"` line — the prompt from `argv`, written as the session
    /// takes it. Polled off the main thread every quarter second; the folder is
    /// named the way Claude Code names it (every non-alphanumeric → `-`).
    private func releaseWhenSessionStarts(directory: String, since: Date) {
        let dir = Self.transcriptFolder(for: directory)
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let deadline = since.addingTimeInterval(Self.spawnStartWait)
            var took: URL?
            while took == nil, Date() < deadline {
                guard let self = self else { return }
                var holding = true
                DispatchQueue.main.sync { holding = self.overlay.isHoldingSpawnPanel }
                if !holding { return }   // newer state took the chip already
                took = Self.startedTranscript(in: dir, since: since)
                if took == nil { Thread.sleep(forTimeInterval: 0.25) }
            }
            let waited = Date().timeIntervalSince(since)
            if let took = took {
                Log.info(String(format: "✨ the spawned session took the prompt %.1f s after the launch (%@) — the dialog goes", waited, took.lastPathComponent))
            } else {
                Log.error(String(format: "✨ no transcript with the prompt in %@ after %.0f s — the dialog goes anyway", dir.path, waited))
            }
            DispatchQueue.main.async { self?.overlay.releaseSpawnPanel(fadeOver: Self.spawnPanelFade) }
        }
    }

    /// `~/.claude/projects/<folder>/`, named the way Claude Code names it.
    private static func transcriptFolder(for directory: String) -> URL {
        let folder = String((directory as NSString).standardizingPath.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects").appendingPathComponent(folder)
    }

    /// **The kamikaze for a spawn waits until the session has taken its prompt**
    /// (2026-10-07). The offer is armed at the bind, ~1 s after the launch, but
    /// a new Claude Code takes 2–10 s to read its `argv` prompt; the word typed
    /// into it before that sat in a booting TUI and surfaced 16 s later (13:48:46
    /// typed, 13:49:02 queued — Victor: *"didn't really receive … about ten
    /// seconds before it started working"*). The same signal as the held dialog
    /// (`startedTranscript`); once it is there the word queues behind the prompt
    /// and Claude Code hands it to the turn already running. Never past
    /// `spawnStartWait`: a session that never started may be on a trust
    /// question, where `kamikaze` + Return would answer it.
    private func sendKamikazeOnceStarted(to target: TerminalBinding.Target, directory: String, since: Date) {
        let dir = Self.transcriptFolder(for: directory)
        // A restart waits for it, as it does for the word itself.
        deliveriesInFlight += 1
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let deadline = since.addingTimeInterval(Self.spawnStartWait)
            var took: URL?
            while took == nil, Date() < deadline {
                took = Self.startedTranscript(in: dir, since: since)
                if took == nil { Thread.sleep(forTimeInterval: 0.25) }
            }
            let waited = Date().timeIntervalSince(since)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.deliveriesInFlight -= 1
                guard took != nil else {
                    Log.error(String(format: "☠️ kamikaze not sent — the spawned session had not taken its prompt %.0f s after the launch", waited))
                    self.overlay.flash("☠️ Kamikaze not sent — the new session never started", duration: 3)
                    return
                }
                Log.info(String(format: "☠️ kamikaze to the spawned session, %.1f s after the launch — it has its prompt", waited))
                self.sendKamikaze(to: target)
            }
        }
    }

    /// A transcript created in `dir` since `since` that already has a user line.
    private static func startedTranscript(in dir: URL, since: Date) -> URL? {
        let keys: [URLResourceKey] = [.creationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys)
        else { return nil }
        let floor = since.addingTimeInterval(-1)
        for file in files where file.pathExtension == "jsonl" {
            guard let born = try? file.resourceValues(forKeys: Set(keys)).creationDate, born >= floor,
                  let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            if text.contains("\"type\":\"user\"") { return file }
        }
        return nil
    }

    /// How long to keep asking Terminal for the new window before giving up on
    /// the flight. Generous, because it costs nothing when the window is up in
    /// 300ms — the loop exits on the first answer, not on the clock.
    private static let spawnWindowWait: TimeInterval = 4

    /// **A shorter second**, for the flight to a terminal that was already open.
    /// The bind's flight is the answer to a press and is watched; this one is a
    /// receipt for words that have already gone, glanced at on the way back to
    /// work, and at a full second it was still going when he got there.
    ///
    /// The **spawn** used to share it and no longer does — see
    /// `spawnGrowSeconds`: that one is not a receipt, it is the window being
    /// carried to where it now lives, and a thing being carried is watched.
    ///
    /// **0.55 s since 2026-09-23**, down from 0.7: it plays on every sentence
    /// sent, and a plain rectangle needs little of the eye's time to follow.
    private static let sendFlightSeconds: CFTimeInterval = 0.55

    /// **The second the little terminal spends growing** (Victor, 2026-09-09:
    /// *"slowly move it out of the screen in about … one second"*). Longer than
    /// the send flight beside it, because this one is not glanced at: it is the
    /// only thing on screen that says *which* of the monitors around him the
    /// session he just dictated into has gone to, and it says it by travelling
    /// the whole way there.
    private static let spawnGrowSeconds: CFTimeInterval = 1.0

    /// How tall the little terminal is when it is born, and how far under the
    /// dialog it sits. Its **width comes from the window it will become**, so it
    /// is that window in miniature rather than a rectangle of this app's own
    /// proportions — the shape is half of what makes it read as a terminal at
    /// 96 points, the picture inside it being the other half.
    private static let spawnSeedHeight: CGFloat = 96
    private static let spawnSeedGap: CGFloat = 12

    /// **A little terminal window, born just under `anchor`.**
    ///
    /// Victor, 2026-09-09: *"from the dialogue … it creates a terminal right
    /// under it and then slowly move it out of the screen … rather than having
    /// that just the frame flying out"*. A spawn is the one destination he never
    /// pointed at — the window opens on a monitor beside him while he is looking
    /// at the dialog — and an outline arriving there says *somewhere over
    /// there*. A picture of the window itself, growing out from under the words
    /// he just read and landing pixel for pixel on the real thing, says *this,
    /// and it is now there*. It is the bind flight's own argument for carrying
    /// pixels, which the two outlined flights refuse for the opposite reason:
    /// those end on a window he is **reading**, where a copy pasted over it
    /// covers the destination it is pointing at, and this one ends on a window
    /// that did not exist a second ago and has nothing to cover.
    ///
    /// Clamped into the anchor's own screen, so a dialog low on a short display
    /// still gets a terminal that is on screen to be seen leaving.
    private static func spawnSeed(under anchor: CGRect, like window: CGRect) -> CGRect {
        let aspect = window.height > 1 ? window.width / window.height : 1.5
        let height = spawnSeedHeight
        let width = max(1, height * aspect)
        var rect = CGRect(x: anchor.midX - width / 2,
                          y: anchor.minY - spawnSeedGap - height,
                          width: width, height: height)
        let screen = NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            rect.origin.y = max(rect.minY, visible.minY + spawnSeedGap)
            rect.origin.x = min(max(rect.minX, visible.minX + spawnSeedGap),
                                max(visible.minX, visible.maxX - width - spawnSeedGap))
        }
        return rect
    }

    /// The dictation that was going to open a terminal is over — delivered,
    /// cancelled, or never transcribed. Main thread only: it draws.
    private func clearSpawn() {
        spawnPending = false
        spawnFolder = nil
        latchedMouse = nil
        // It is normally long gone — three seconds against a sentence — but a
        // dictation cancelled inside those three seconds must not leave a menu
        // on screen offering a folder to a session nobody is going to open.
        guard !answeringInBackground else { return }
        SpawnFolderMenu.hide()
        overlay.setSpawnDestination(nil)
    }

    /// The chip half of `clearSpawn`, for a sentence already sent (its flags
    /// went with its `Message`): the menu and the `✨` row go only when no newer
    /// sentence owns the chip — its flags and rows are not ours to wipe.
    private func clearSpawnChipIfIdle() {
        guard !listening, !speculative, !settling, !spawnPending, !answeringInBackground else { return }
        SpawnFolderMenu.hide()
        overlay.setSpawnDestination(nil)
    }

    /// **The default, and nothing is inferred.** Victor's call, and the
    /// three reasons line up behind it: it is where he starts every session by
    /// hand, so it is the one folder Claude Code already trusts — a spawn into a
    /// sub-repo stops on the "do you trust this folder" question instead of
    /// working — every repo he has is a folder inside it, so the agent can still
    /// be told which one, and a destination that is always the same is one he
    /// never has to check before he starts talking.
    ///
    /// The alternative was resolving it from the bound target or the terminal in
    /// front. It was written, and it is what surfaced the trust prompt: an answer
    /// that is right four times out of five is worse here than one that is fixed,
    /// because the fifth is only discovered after the sentence is spoken.
    ///
    /// **Since 2026-09-04 it can be overridden, but only by him saying so**, in
    /// the three seconds `SpawnFolderMenu` is on screen. That does not reopen the
    /// argument above: the alternative it beat was *guessing*, and a click is not
    /// a guess. Every folder on that menu is one Claude Code already trusts, so
    /// the failure this constant exists to prevent cannot happen there either.
    private static let spawnDirectory = FileManager.default
        .homeDirectoryForCurrentUser.appendingPathComponent("workspace").path

    /// What the chip calls that folder while he is talking at it.
    private static let spawnFolderName = (spawnDirectory as NSString).lastPathComponent

    /// **⌃K: the words selected in the reply pop-up, on the clipboard** (2026-11-23).
    /// The release of the selection copied them already; this is the key for it,
    /// after the clipboard has moved on. The selection stays on screen.
    private func copyReplySelection() {
        guard let text = ReplyPanel.selectedText else { return }
        Clipboard.write(text)
        Log.info("💬 ⌃K — \(text.count) chars of the reply pop-up's selection copied")
        overlay.flash("📋 Copied", duration: 1.2)
    }

    /// **⌃⌥S: the words selected in the reply pop-up, sent to the bound session**
    /// (2026-11-23) — as they are, by the terminal's own route, with its Return.
    /// Nothing bound: nothing sent, the flash says how to bind. The selection stays.
    private func sendReplySelection() {
        guard let text = ReplyPanel.selectedText else { return }
        guard let target = terminal.target else {
            Log.info("💬 ⌃⌥S — nothing bound, the pop-up's selection not sent")
            overlay.flash(BoundPromptGate.nothingBound, duration: 2.5)
            return
        }
        let to = target.handle.tty ?? target.address
        deliveriesInFlight += 1
        deliveryQueue.async { [weak self] in
            guard let self else { return }
            let outcome = self.terminal.deliver(text, to: target)
            DispatchQueue.main.async {
                self.deliveriesInFlight -= 1
                if case .delivered = outcome {
                    Log.info("💬 ⌃⌥S — \(text.count) chars of the reply pop-up's selection sent to \(to)")
                    self.overlay.flash("📤 Sent to \(target.label)", duration: 1.5)
                } else {
                    Log.info("💬 ⌃⌥S — the pop-up's selection not sent to \(to): \(outcome)")
                    self.overlay.flash("⚠️ Not sent — \(to)", duration: 2.5)
                }
            }
        }
    }

    /// Type a message into the bound terminal, if there is one.
    ///
    /// Off the main thread for the same reason binding is: this is subprocesses
    /// all the way down. **The outbox line and `lastDelivery` are written here, on
    /// `.delivered` only** (2026-09-26) — see `commit`. Everything else is said by
    /// `report`, and a terminal that turned out to be gone leaves the prompt in
    /// Prompt History and on the clipboard (`keepUndelivered`, 2026-11-22).
    ///
    /// **`to` is the recipient latched at the close** (Q2), which need not be
    /// the terminal bound now: a bind since then does not redirect the sentence,
    /// an unbind does not stop it.
    private func deliverToTerminal(_ m: Message, line: String, to target: TerminalBinding.Target) {
        guard !line.isEmpty else { return }
        let to = "terminal:\(target.handle.tty ?? target.address)"

        // Counted so a restart waits for the keystrokes to finish (`restartBlockers`).
        deliveriesInFlight += 1
        let serial = m.kind == "dictation" ? promptLeaves() : nil
        deliveryQueue.async { [weak self] in
            guard let self = self else { return }
            // 🧠 **The model first, then the words** (2026-11-21, `ModelSwitch`): Claude Code's
            // own `/model` and `/effort`, each a line of its own, by the same route — only when the
            // ring was moved for this sentence (2026-11-25: nothing remembered is ever re-sent).
            var heldOut: TerminalBinding.Outcome?
            if let pick = m.modelPick {
                // ⏳ **A busy session swallows `/model` as text** (2026-12-09, measured on a witness
                // tab: `/model sonnet` typed mid-turn was merged into the queued message and the model
                // stayed Opus). So the switch waits for the turn to end — Claude Code's own
                // `sessions/<pid>.json` status — up to `ModelSwitch.idleWait`.
                if let tty = target.handle.tty, let owner = TerminalBinding.agentProcess(onTTY: tty),
                   TerminalBinding.agentState(pid: owner.pid).busy {
                    DispatchQueue.main.async { self.overlay.flash("🧠 \(pick.label) once the turn ends…", duration: 3) }
                    Log.info("🧠 \(tty) is busy — the switch to \(pick.label) waits for its turn to end")
                    let idle = ModelSwitch.waitIdle { TerminalBinding.agentState(pid: owner.pid).busy }
                    Log.info(idle ? "🧠 \(tty) is idle — switching" : "🧠 \(tty) still busy after \(Int(ModelSwitch.idleWait)) s — switching anyway")
                }
                // **`/model` also saves the model as every new session's default** (Claude Code:
                // *"Set model to Fable 5.2 and saved as your default for new sessions"*) — put back.
                let before = ModelSwitch.defaultModel()
                var switched = true
                for command in ModelSwitch.commands(for: pick) {
                    let o = self.terminal.deliver(command, to: target)
                    if case .heldTooLong = o { heldOut = o }
                    guard case .delivered = o else { switched = false; break }
                }
                ModelSwitch.restoreDefault(before)
                Log.info("🧠 \(switched ? "switched" : "could not switch") \(target.handle.tty ?? target.address) to \(pick.label) before the prompt")
                if let tty = target.handle.tty {
                    // Kept only for this very session (its `claude`), so a restart or a reused tty
                    // knows nothing; a switch that did not land forgets the tty.
                    let session = switched ? TerminalBinding.agentProcess(onTTY: tty) : nil
                    DispatchQueue.main.async { ModelSwitch.remember(pick, tty: tty, session: session) }
                }
            }
            // 🛑 **An interrupt does not wait in the queue** (2026-11-22): ⌃X ⌃S once the
            // sentence is seen queued — a Terminal.app tab or an Orca pane running Claude
            // Code. Anything else has no such key known here: the words go as ever, and
            // the flash says so.
            var sentNow = false
            // ⏸ **Kept on record the moment it starts waiting for a question** (the Fable
            // review, H2): an `undelivered` row marked `held`, so a crash or a quit in
            // those minutes leaves it in Prompt History; the row that follows (delivered or
            // kept) supersedes it there (`MessageLog.recent`). A model switch held out by
            // the same question sends no prompt behind it.
            let onHold: () -> Void = {
                guard m.kind == "dictation" else { return }
                DispatchQueue.main.async {
                    self.writeOutbox(m, line: line, delivery: ["to": Self.undelivered, "wanted": to, "held": true,
                                                              "why": "held: a question is open", "at": Outbox.iso(Date())])
                    self.holdOnClipboard(line, why: "the prompt held for a question")
                }
            }
            let outcome = heldOut ?? self.terminal.deliver(line, to: target, interrupt: m.interrupt,
                                                           sentNow: { sentNow = true }, onHold: onHold)
            DispatchQueue.main.async {
                if m.interrupt, case .delivered = outcome,
                   let said = InterruptGate.receipt(sentNow: sentNow, readsBack: target.handle.readsBack || !m.interruptAsked) {
                    // **Logged, never flashed** (2026-12-09 evening, Victor: *"nu mai vreau să văd
                    // interrupt din tooltip … am văzut ceva cu interrupt sent now … N-are sens. Tot
                    // timpul face interrupt"*): the menu's tick says it once; the chip says nothing.
                    Log.info("🛑 interrupt — \(said)")
                }
                self.deliveriesInFlight -= 1
                var delivered = false
                if case .delivered = outcome { delivered = true }
                if let serial, !delivered {
                    self.promptWentNowhere(serial, why: "the prompt never reached \(to)")
                }
                switch outcome {
                case .delivered:
                    let delivery = m.kind == "dictation"
                        ? self.recordDelivery(via: m.via, engine: m.engine, kind: m.deliveryKind, to: to) : nil
                    self.writeOutbox(m, line: line, delivery: delivery)
                    // The right edge swells and goes: the message is in (2026-11-16).
                    if m.kind == "dictation" { self.edgeDust.sent() }
                    // 💸 Its turn's cost rises from the pointer when it ends (2026-11-19).
                    if m.kind == "dictation", let tty = target.handle.tty {
                        TurnCost.watch(tty: tty, why: "bound")
                    }
                    if let serial {
                        self.offerKamikaze(already: Self.endsInKamikaze(m.text), at: to, serial: serial) { [weak self] in
                            self?.sendKamikaze(to: target)
                        }
                    }
                case .targetGone(let what):
                    // **A dead terminal at delivery: not delivered, kept**
                    // (2026-11-22, Victor: *"să mi se spună: terminalul a murit,
                    // o poți recupera din istorie"*) — whether it closed while he
                    // spoke or before. Until this day Q4 (2026-09-26) pasted the
                    // envelope at the caret. The binding goes (`report`).
                    if m.kind == "dictation" {
                        self.keepUndelivered(m, line: line, wanted: to, lost: "Terminal closed", why: what)
                    }
                case .heldTooLong(let why):
                    // **A question that stayed open** (2026-11-25, `DialogGate`): nothing
                    // was typed into it; the prompt is kept like any that reached nobody.
                    if m.kind == "dictation" {
                        self.keepUndelivered(m, line: line, wanted: to, lost: DialogGate.gaveUp, why: why)
                    }
                default:
                    break
                }
                self.report(outcome, kept: m.kind == "dictation")
            }
        }
    }

    private let deliveryQueue = DispatchQueue(label: "ro.victorrentea.wispr-relay.deliver", qos: .userInitiated)

    /// **Silent on success.** A dictation that landed announces itself in the
    /// terminal it landed in, which is a whole window of evidence; a flash
    /// saying the same thing would be a panel thrown across Victor's work to
    /// repeat what the target already shows. Every other outcome is a message
    /// that goes nowhere unless this says so.
    private func report(_ outcome: TerminalBinding.Outcome, kept: Bool = false) {
        switch outcome {
        case .delivered:
            Log.info("⌨️ delivered to the bound terminal")
        case .noTarget:
            break
        case .targetGone(let what):
            Log.error("⌨️ \(what) — unbound" + (kept ? "; the prompt is kept (Prompt History, clipboard)" : ""))
            // Only when it was the binding: a latched A found dead leaves the B
            // bound since where it is (`TerminalBinding.deliver(_:to:)`).
            if terminal.target == nil { showBound(nil) }
            // A dictation's flash is `keepUndelivered`'s — one message, not two.
            if !kept { overlay.flash("⚠️ \(what) — unbound", duration: 6) }
        case .wouldRunAsShell(let command):
            // A shell at its prompt, or since 2026-09-26 a program that hands the
            // line to one (`TerminalBinding.shellCarriers`, Victor's Q5). Nothing
            // was typed and nothing written to the outbox; ⌘⇧P still has it.
            let where_ = TerminalBinding.isShell(command) ? "is at the prompt" : "is in front"
            Log.error("⛔️ \(command) \(where_) — refused, nothing sent")
            // The one refusal in the whole app, and it is worth six seconds of
            // panel: what was stopped is a sentence about to be run as a
            // command. The binding is deliberately *kept* — he pressed Escape
            // or the agent exited, and starting it again is all this needs.
            overlay.flash("⛔️ \(command) \(where_) — not sent", duration: 6)
        case .failed(let why):
            Log.error("⌨️ delivery failed: \(why)")
            overlay.flash("⚠️ \(why)", duration: 5)
        case .heldTooLong(let why):
            // A dictation's flash is `keepUndelivered`'s; anything else (⌃⌥S, a
            // kamikaze, the 🧠 switch) says it here. The binding stays.
            Log.error("⏸ \(why) — not sent" + (kept ? "; the prompt is kept (Prompt History, clipboard)" : ""))
            if !kept { overlay.flash("⚠️ \(DialogGate.gaveUp) — not sent", duration: 5) }
        }
    }

    /// One line, carrying everything the outbox JSON carries.
    ///
    /// **One line because the delivery ends with a Return**, so an embedded
    /// newline is not a paragraph break — it is an early submit that sends half
    /// the sentence and leaves the rest to arrive as a prompt of its own.
    ///
    /// The shots travel as **paths, not as a `📸 ×2` count**: the panel's
    /// preview is written for Victor, who took the pictures and needs only to
    /// be told they landed, while this is written for an agent, which can do
    /// nothing with a number and everything with something to `Read`. That is
    /// the same split the outbox already makes, said in one line instead of in
    /// keys — and it is what replaces the skill, which is no longer there to
    /// explain what a field called `screen` is for.
    /// **The agent is told the words were spoken, and in which two languages
    /// they might have been spoken.** This is the one clause here written to
    /// change how the text is *read* rather than to add something to read.
    ///
    /// A transcript arrives looking exactly like something Victor typed, so a
    /// mis-heard word reads as a word he chose. Measured on his own corpus, a
    /// local recogniser turned `Wispr Relay` — what this app was called then —
    /// into `risparerile ei`; an agent that knows the input came through a
    /// microphone sounds that out, one that does not has no reason to try.
    ///
    /// **`RO or EN`, fixed, rather than the language the recogniser detected.**
    /// It did carry the detected code for one commit, and the reason it no
    /// longer does is that the code is not reliable enough to assert: a sentence
    /// of Victor's plain Romanian came back labelled `en` in the very recording
    /// used to test it. A clause naming the wrong language is worse than one naming
    /// neither — it points the phonetics of a mis-heard word in a direction it
    /// was never said in. Both, always, is true on every dictation and is still
    /// the useful half: *which* two languages to sound a word out in. He asked
    /// for exactly this, twice, and the second time after being shown the
    /// mislabel: *"RO or EN"*.
    ///
    /// **Everything else went, also on his instruction** — *"skip the rest of
    /// details - are obvious"*. The clause used to spell out what to do about a
    /// word that makes no sense; a reader capable of acting on that advice does
    /// not need it spelled out, and this rides on every single dictation.
    ///
    /// Only `dictation` gets it. A screenshot or a typed message was not spoken,
    /// and a hint that invites phonetic guessing at text nobody dictated is an
    /// invitation to misread it.
    ///
    /// **Its other failure mode is not a mis-heard word, it is a fluent invention.**
    /// Measured over 442 dictations, 11 came back semantically broken — not
    /// garbled, but confident sentences that were never said ("Nu uitați să vă
    /// abonați" for a sentence about an invoice). The confidence gate catches 7
    /// of them before they are sent; the other 4, and everything the relay's own
    /// microphone path deliberately sends *below* the gate rather than
    /// swallowing, arrive looking exactly like a correct transcript. That is the
    /// one failure an agent cannot defend itself against by reading, so it is
    /// told instead — which is what Victor asked for.
    ///
    /// **It no longer names the recogniser** (2026-09-12). It said *a local
    /// Whisper* for as long as that was the only one; since Wispr Flow became
    /// the default source the same envelope carries its sentences too, and a
    /// clause naming the wrong engine is a clause the reader has to disbelieve
    /// — *"elimină bucata aceea din text pentru că acum poate să fie și Wispr
    /// Flow"*. What the reader needs is that the words were spoken and heard by
    /// a machine, and that is true of both.
    ///
    /// **It names the recogniser again, and drops the warning** (2026-09-14, a
    /// deliberate reversal of the note above). Two things changed under it.
    /// The engine is a menu row now, so *which one heard this* is a question
    /// with a different answer from one sentence to the next and the reader
    /// cannot infer it — Victor: *"you can say instead … the name of the local
    /// model or the fact that it was a Wispr Flow"*. And the hallucination
    /// sentence had become redundant: *"the fact that it can hallucinate a
    /// fluent sentence is a bit redundant, you can just strip this off"* — an
    /// agent that knows the words came out of a speech recogniser already
    /// discounts them, and the clause was spending a line of every envelope to
    /// say so twice.
    /// **`[Dictated in RO or EN]`, and nothing else** (2026-09-19). It was
    /// `[this text dictated and transcribed in RO or EN by Scribe (scribe_v2)]`.
    ///
    /// Victor: *"In textul emis sunt footere. Simplifica primul la `[Dictated in
    /// RO or EN]`. Altfel ma costa rau."* This clause rides on **every single
    /// dictation**, so its length is not a matter of taste — it is a per-sentence
    /// tax on every agent this relay talks to, paid for ever.
    ///
    /// What survives is the only part a reader acts on: *these words were spoken,
    /// in one of two languages, and may be misheard accordingly*. Everything cut
    /// was addressed to nobody in particular —
    ///
    /// - **`this text … transcribed`** said in six words what the brackets and
    ///   the verb already say in two.
    /// - **the recogniser's name** was added on 2026-09-14 for a real reason
    ///   (*"you can say instead … the name of the local model or the fact that it
    ///   was a Wispr Flow"*) and it is being taken back out for a better one: the
    ///   engine is a **menu row and a log line**, both of which Victor reads, and
    ///   no agent has ever done anything differently on being told it was Scribe
    ///   rather than Wispr. It was paying tokens on every sentence to answer a
    ///   question only its author asks, and he can already see the answer.
    ///
    /// The engine is still recorded per sentence in `outbox.jsonl` and still on
    /// the chip; it simply stopped riding into the prompt. → `Message.engine`
    /// **A dictated question asks for a short answer back** (2026-10-07, Victor:
    /// *"when I am asking directly a question, there should be a way that the
    /// agent is able to reach me back … very briefly"*). Only on a prompt with a
    /// `?` in it — every other prompt pays nothing. `walkie-reply` (`bin/`,
    /// linked into `~/bin`) posts to `POST /reply`, and `ReplyPanel` shows it
    /// beside the pointer.
    ///
    /// **An answer, or a question it is blocked on — never "done"** (2026-10-08).
    /// *"E oare posibil?"* over a request was answered by doing it and then
    /// `walkie-reply "Gata: … Dă refresh la Gmail."` — Victor: *"n-ar trebui să
    /// folosească acel feature decât dacă … o întrebare … blocant, nu că au
    /// terminat … mi s-a părut un pic abuz"*. A task phrased as a question is a
    /// task. Then, minutes later, narrower still: *"exclusiv când eu întreb
    /// ceva. Atât. … Niciodată să nu fie folosit ca să mă întrebe Claude pe mine
    /// ceva."* — his question in, its answer out; nothing else rides it.
    static let questionHint = "[If I asked you a question, also run: walkie-reply \"<the answer in ≤2 short sentences>\" [--image <path> when a small picture says it better]. Only to answer me — never to ask me something, never to report work done.]"

    /// **A word the engine got wrong goes into both dictionaries** (2026-11-09,
    /// Victor: *"când modelul este 100% sigur … că mesajul dictat conține un
    /// cuvânt greșit … Claude să poată adăuga în dicționarul folosit de Walkie
    /// Talkie cuvântul … inclusiv în Wispr Flow Dictionary"* — "Wispr Flow" had
    /// come out "Whisperflow"). `walkie-dict` (`helpers/`, linked into
    /// `~/.local/bin`) writes `vocabulary.txt` and Wispr's `Dictionary` table and
    /// keeps them in sync. On every dictation, not only on a `?`: the agent is the
    /// only reader who can tell a misheard term from his words.
    static let dictionaryHint = "[If you are 100% sure a term I said came out misheard (a name, a tool, a technical word — not a Romanian ending), also run: walkie-dict add \"<right spelling>\" --heard \"<as transcribed>\". Silently, no need to tell me.]"

    /// **`[Transcribed in RO or EN by <engine>]`** (2026-10-12, Victor: *"let's
    /// call it transcribed in RO or EN, and then you place the name of the engine
    /// that transcribed it"*). Reverses the 2026-09-19 cut above (`questionHint` sits between): the clause now
    /// rides as hidden context (the `walkie-inbox` mod's `splitTyped`), so it no
    /// longer costs him a line of every transcript, and the engine is named the
    /// way the panel's `Engine:` row names it (`engineName`). The mod matches
    /// both spellings.
    ///
    /// **` · <glyph>`** (2026-10-26): the microphone's emoji alone, off the panel's
    /// `Mic:` row — the mod shows it under the words (*"sursa reală de microfon …
    /// doar emoji-ul"*), where a stock 🎙️ had stood whatever was open. The row's
    /// name came along for a morning (`, heard through 🎙️ Elgato Wave XLR`), until
    /// Victor at 09:22: *"Nu mai menționa heard through … ci doar iconița asociată
    /// acelui device"* — the words are for him, the model reads them every turn.
    /// Unknown (empty, or a row with no glyph) → the clause is as before, and the
    /// mod keeps the 🎙️.
    ///
    /// **`[dictated 💻 · 🎤]` to an agent that holds `AgentRules`** (2026-11-12,
    /// Victor: *"se mai poate scurta ceva?"*): the engine's icon and the
    /// microphone's, nothing else — *in RO or EN* and what the row means are in
    /// the rules, and no agent ever acted on the model's name.
    private static func dictatedHint(_ m: Message, short: Bool = false) -> String {
        let engine = engineName(via: m.via, engineLabel: m.engine)
        if short {
            let icons = [engine.first, m.mic.first].compactMap { $0 }
                .filter { !$0.isLetter && !$0.isNumber && !$0.isWhitespace && !$0.isASCII }
            return icons.isEmpty ? "[dictated]" : "[dictated \(icons.map(String.init).joined(separator: " · "))]"
        }
        guard let glyph = m.mic.first, !glyph.isLetter, !glyph.isNumber, !glyph.isWhitespace else {
            return "[Transcribed in RO or EN by \(engine)]"
        }
        return "[Transcribed in RO or EN by \(engine) · \(glyph)]"
    }

    /// **What a Replace Wispr dictation actually pastes: the words, and only
    /// what he deliberately attached** (2026-09-08).
    ///
    /// The mode used to paste the transcript and nothing else, because it had
    /// nothing else — no shutter, no picker. Victor turned both on here (*"să
    /// poți să agăți și poze și elemente"*) and drew the line himself in the same
    /// breath: *"nu trebuie să facă poză originală și nu trebuie să vină cu tot
    /// sufixul standard … dar să pot să fac poză, în care caz poate să arate ca
    /// cel obișnuit"*.
    ///
    /// So this is `terminalLine` with everything **automatic** taken out and
    /// everything **deliberate** kept, in the shape it already has:
    ///
    /// | clause | terminal | caret |
    /// |---|---|---|
    /// | the words | ✓ | ✓ |
    /// | `[look at: …]`, `[pointed at: …]` | ✓ | ✓ — identical wording |
    /// | `[selected: …]` | ✓ | ✓ — identical wording, since 2026-09-09 |
    /// | the context frame, `[Focused window: …]` | ✓ | — none is taken |
    /// | `[Dictated in RO or EN]` | ✓ | — |
    ///
    /// **Why the language hint goes and the paths stay.** Both are addressed to a
    /// reader, and the difference is who is certain to be one. A frame's path and
    /// a CSS selector are inert text to anything that is not an agent — noise in
    /// a commit message, but noise he asked for by pressing a shutter. The hint
    /// is the opposite: it is unconditional ceremony on every sentence, and this
    /// mode's whole claim is that what he says is what gets typed. A stray
    /// sentence about mis-hearing pasted into a Slack message is the mode failing
    /// at its one job.
    ///
    /// **The highlights joined them on 2026-09-09**, on Victor's ask — *"even
    /// during the dictation at the caret … I still want to capture selection of
    /// text during the dictation"*. They were the one deliberate attachment this
    /// envelope refused, and the refusal was really about the *probe*: nothing
    /// automatic runs in this mode, so nothing reaches into the field he is
    /// dictating into unasked. A highlight that got here was either read by a
    /// shutter press or watched settling for two seconds, and both are gestures
    /// he made.
    ///
    /// **Nothing is appended when he attached nothing**, which is the common case
    /// and is byte-for-byte what this mode did before.
    ///
    /// **`full` is the forward click's caret *prompt*** (2026-09-23) — the whole
    /// terminal envelope, `terminalLine` itself: the context frame as picture
    /// zero with its leading `auto` token, `[Dictated in RO or EN]`, the
    /// highlights, the films. Victor: *"The forward click should be
    /// transcribing, basically prompting, at the carrot. There will be those
    /// metadata, the screenshot of the screen, the fact that is dictated, and
    /// any other feature."* The 2026-09-08 line above — *no context frame, no
    /// language hint* — now holds only for the caret sentences that are not the
    /// forward click's (the held right ⌘⌥, a hand-started Wispr sentence with
    /// nothing bound); the back click's plain one is `cleanLine`.
    private func caretLine(words: String, full: Bool = false) -> String {
        caretEnvelope(words: words, full: full).line
    }

    /// **The forward click's caret prompt in both lengths** (2026-11-13): the
    /// whole envelope, and the short one for an agent proven to hold
    /// `AgentRules` — which one goes is only known once `deliverCaretPrompt` has
    /// asked what holds the caret. Victor: *"do it for caret dictation too …
    /// compress the suffix the same way we did for bound dictation."*
    private func caretPromptLines(words: String) -> (long: String, short: String, needs: Int) {
        let e = caretEnvelope(words: words, full: true)
        return (e.line, e.short ?? e.line, e.needs)
    }

    private func caretEnvelope(words: String, full: Bool) -> (line: String, short: String?, needs: Int) {
        // Consumed whichever envelope this is — only the full one renders it.
        let affect = pendingAffect
        pendingAffect = nil
        stateLock.lock()
        let shots = pendingShots
        // Read before they are cleared — the full envelope stamps each frame
        // with its offset, context frame first at 0:00, the way `send` does.
        let screen = full ? pendingScreen : nil
        let fullOffsets = (screen != nil ? [0] : []) + pendingShotOffsets
        let offsets = pendingShotOffsets
        let markerNumbers = shotMarkerNumbers
        pendingShots = []
        pendingShotOffsets = []
        let sources = shotSources
        let mice = shotMice, areas = shotAreas, sizes = shotSizes
        shotSources = [:]
        shotMice = [:]
        shotAreas = [:]
        shotSizes = [:]
        picturesTaken = 0
        // (the numbers live in the file names now — `ScreenCapture.stem`)
        shotMarkerNumbers = [:]
        markersSpoken = [:]
        markerCues = []
        // Read before it is cleared: `deliver` has already rewritten the words
        // with whichever highlights it found markers for, and this is the list
        // of rows the clause below must therefore not repeat.
        let inlinedShots = shotMarkersInlined
        let inlined = selectionMarkersInlined
        // The frozen highlight, when it went in front of the words instead.
        let frozenInlined = frozenSelectionInlined
        shotMarkersInlined = []
        selectionMarkersInlined = []
        frozenSelectionInlined = false
        // **No context frame rides the legacy envelope, and it is cleared rather
        // than ignored** (the full one read it above). None is taken in that mode, so `pendingScreen` is nil
        // in every real path through here — but `shotsClause` is called with
        // `screen: nil` regardless, so one that *did* arrive (a `/test` route
        // that opened the dictation the terminal way) would survive to be
        // attached to the next sentence. Dropping it is one line and closes the
        // leak; leaving it would make this method depend on a fact about its
        // callers.
        pendingScreen = nil
        contextShotPending = false
        // Inline *or* listed, never both — when the frozen highlight has gone
        // in front of the words, the clause below must not repeat it.
        let selection = frozenInlined ? nil : pendingSelection
        let selectionAt = pendingSelectionAt
        let selectionIn = pendingSelectionIn
        let selectionMarker = pendingSelectionMarker
        let extraSelections = pendingExtraSelections
        pendingSelection = nil
        pendingSelectionAt = nil
        pendingSelectionIn = nil
        pendingSelectionMarker = nil
        pendingExtraSelections = []
        dictationStartedAt = nil
        dictationInFlight = false
        stateLock.unlock()

        // The orphan timer was armed when the dictation opened, and these shots
        // have just been claimed — left running it would fire mid-next-sentence
        // and drop what that one had gathered.
        DispatchQueue.main.async { [weak self] in self?.orphanFlush?.cancel() }
        publishShotCount()

        if full {
            // `send`'s `Message`, field for field, and `terminalLine` to render
            // it — so the caret prompt and the bound prompt cannot drift apart.
            let m = Message(kind: "dictation", text: words, selection: selection,
                            selectionAt: selectionAt, selectionSource: selectionIn,
                            selectionMarker: selectionMarker,
                            extraSelections: extraSelections,
                            inlinedShots: inlinedShots,
                            inlinedSelections: inlined,
                            paths: shots, screen: screen, films: takeFilms(),
                            shotOffsets: fullOffsets,
                            mice: mice, areas: areas, sizes: sizes, sources: sources,
                            shotNumbers: markerNumbers,
                            app: nil,
                            via: pendingVia ?? "test",
                            engine: pendingEngine ?? "", mic: Self.mic(inHeard: pendingHeard),
                            affect: affect)
            return (Self.terminalLine(m), Self.terminalLine(m, rulesKnown: true), Self.rulesNeeded(m))
        }

        var parts: [String] = [words]
        // **In `terminalLine`'s order and `terminalLine`'s wording**, down to the
        // stamp on the extras: he pastes this into another agent as often as into
        // a commit message, and two envelopes that carry the same fact in two
        // shapes are two things to learn instead of one.
        parts.append(contentsOf: Self.selectionsClause(selection, at: selectionAt,
                                                       source: selectionIn,
                                                       marker: selectionMarker,
                                                       extras: extraSelections,
                                                       inlined: inlined))
        // **The same footer the terminal gets, from the same function.** A caret
        // envelope differs in exactly one thing and it is not the wording: there
        // is no context frame, because this mode never takes one (Victor,
        // 2026-09-19: *"if I'm dictating at caret, we still don't do an initial
        // screenshot"*), so `screen` is nil and the numbering starts at 📸1.
        let envelope = Message(kind: "dictation", text: words, selection: nil,
                               inlinedShots: inlinedShots,
                               paths: shots, screen: nil,
                               shotOffsets: offsets, mice: mice, areas: areas, sizes: sizes,
                               sources: sources, app: nil)
        parts.append(contentsOf: Self.artifactsClause(envelope))
        guard parts.count > 1 else { return (words, nil, AgentRules.version) }
        // The words, a blank line, then one clause per line — `terminalLine`'s
        // shape, for `terminalLine`'s reason: he reads this one too, and more
        // often than he reads that one, since it lands in a field in front of him.
        return (words + "\n\n" + parts.dropFirst().joined(separator: "\n"), nil, AgentRules.version)
    }

    /// **The back click's plain dictation: the words, and nothing else**
    /// (2026-09-23). Victor: *"a plain voice transcription with no sorts of
    /// prompting tweaks around it. It should be just clean voice that I had."*
    /// Whatever the sentence gathered anyway — a shot through ⌃⌥P before the
    /// shutter refused it, a highlight the watcher saw — is drained with
    /// the caret envelope's own bookkeeping and dropped, so it cannot ride the
    /// next sentence either.
    private func cleanLine(words: String) -> String {
        let dropped = caretLine(words: words)
        if dropped != words {
            Log.info("🧼 plain dictation — \(dropped.count - words.count) chars of attachments dropped, the words go alone")
        }
        return words
    }

    /// **The forward click's prompt at the caret: pasted, or submitted where the
    /// caret is a Claude Code prompt** (2026-09-23). Victor: *"Hit Enter to
    /// trigger. For example, if I am putting my [caret] into a Claude Code
    /// terminal prompt, it should already submit the prompt as it's actually a
    /// prompt."*
    ///
    /// The detection is `TerminalBinding.frontClaudePromptTTY` — Terminal.app in
    /// front, a non-shell in front on its selected tab, and a live Claude Code
    /// session file on that tty — and the delivery is the bound terminal's own
    /// (`writeToTerminalApp`: text, bare Return, the review Return). Everything
    /// else is the ⌘V it always was, with no Enter: a browser field, a document,
    /// an IDE's editor. There is no cancel window here, as there never was at
    /// the caret.
    ///
    /// **A VS Code terminal running Claude Code is a prompt too** (2026-10-06,
    /// `frontVSCodeClaudePromptTTY`): the ⌘V it always got, then one Return
    /// `vscodeReturnDelay` later — asked again first, so a caret that moved to
    /// the editor in between gets no Enter. Pasted, not typed: xterm.js wraps a
    /// paste in bracketed-paste markers, so the Return after it is a keypress
    /// and not a newline folded into the paste — the failure the Terminal.app
    /// path needs its read-back for. VS Code's terminal cannot be read back, so
    /// there is one Return and never a blind second.
    ///
    /// Off the main thread for the `osascript` and the `ps`; a sentence whose
    /// source remembered a *different* app than the one in front (`focusPid`)
    /// is not second-guessed and is pasted to that app.
    ///
    /// **The short envelope when the agent under the caret holds the rules**
    /// (2026-11-13): `short` goes instead of `long` only once the tty holding
    /// the caret — the Claude prompt found above, else Terminal's or VS Code's
    /// focused terminal (a Codex or Copilot there) — passes `AgentRules.known`.
    /// A browser field, an editor, an unknown program keep the whole envelope.
    private func deliverCaretPrompt(_ long: String, short: String? = nil, needs: Int = AgentRules.version,
                                    to pid: pid_t?, landing: Int = 0) {
        let front = NSWorkspace.shared.frontmostApplication
        let frontIsTarget = pid == nil || pid == front?.processIdentifier
        let bundle = frontIsTarget ? front?.bundleIdentifier : nil
        let frontPid = frontIsTarget ? front?.processIdentifier : nil
        let serial = promptLeaves()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let tty = TerminalBinding.frontClaudePromptTTY(bundleID: bundle)
            let vscodeClaude = tty == nil
                ? TerminalBinding.frontVSCodeClaudePromptTTY(bundleID: bundle, pid: frontPid) : nil
            let rulesTTY = tty ?? vscodeClaude ?? (frontIsTarget ? TerminalBinding.focusedTTY() : nil)
            let rulesKnown = short != nil && short != long
                && rulesTTY.map { AgentRules.known(onTTY: $0, minimum: needs) } == true
            var line = rulesKnown ? short ?? long : long
            // The words are the first paragraph of the envelope.
            if rulesKnown, let tty = rulesTTY, AgentRules.nudgesReply(onTTY: tty) {
                line = AgentRules.nudged(line, words: line.components(separatedBy: "\n\n").first)
            }
            if rulesKnown {
                Log.info("📜 short envelope at the caret — \(rulesTTY ?? "?") holds agent rules v\(needs)+")
            }
            // The pin goes when the words are in the box, not when the Return
            // watch after them ends (2026-11-20) — that was ~1–1.5 s later.
            var questionOpen = false
            let submitted = tty.map { into in
                TerminalBinding.submitPrompt(line, toTTY: into, typed: {
                    DispatchQueue.main.async { self?.pinLanded(landing, "typed into Claude Code on \(into) — the Return follows") }
                }, onHold: {
                    // On the clipboard from the moment it waits (M5): a restart in those
                    // minutes must not lose it. A caret prompt has no outbox row.
                    DispatchQueue.main.async { self?.holdOnClipboard(line, why: "the caret prompt held for a question") }
                }, heldTooLong: { questionOpen = true })
            } ?? false
            let vscodeTTY = submitted ? nil : vscodeClaude
            DispatchQueue.main.async {
                guard let self else { return }
                // 💸 The turn this caret prompt starts in Claude Code (2026-11-19).
                if let into = submitted ? tty : vscodeTTY { TurnCost.watch(tty: into, why: "caret") }
                let already = line.contains("\n\nkamikaze")
                if let vscodeTTY, let frontPid {
                    // ⏸ **Not into a dialog** (the Fable review, H3): a paste there is dropped
                    // and its Return picks option 1. The clipboard holds it; he pastes it once
                    // he has answered — the caret it was for may have moved by then.
                    if DialogGate.flagUp(tty: vscodeTTY) {
                        Log.info("⏸ caret prompt not pasted — a dialog is open in Claude Code on \(vscodeTTY) (VS Code)")
                        self.pinLanded(landing, "held out by a question in Claude Code on \(vscodeTTY)")
                        self.holdOnClipboard(line, why: "the caret prompt a question kept out")
                        self.promptWentNowhere(serial, why: "a question is open in Claude Code on \(vscodeTTY)")
                        self.overlay.flash(DialogGate.gaveUpCaret, duration: 6)
                        return
                    }
                    self.pasteText(line, to: pid, settles: false)
                    self.pinLanded(landing, "pasted into Claude Code in VS Code")
                    self.returnAfterVSCodePaste(tty: vscodeTTY, pid: frontPid, chars: line.count)
                    // A queued flick waits out the prompt's own Return.
                    self.offerKamikaze(already: already, at: "VS Code \(vscodeTTY)", serial: serial,
                                       settle: Self.vscodeReturnDelay + 0.7) { [weak self] in
                        // A late flick (the offer lasts, 2026-10-08) pastes at the
                        // caret, so the caret must still be that same terminal.
                        let bundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
                        DispatchQueue.global(qos: .userInitiated).async {
                            let still = TerminalBinding.frontVSCodeClaudePromptTTY(bundleID: bundle, pid: frontPid) == vscodeTTY
                                && !DialogGate.flagUp(tty: vscodeTTY)
                            DispatchQueue.main.async {
                                guard let self else { return }
                                guard still else { self.kamikazeNotSent(to: "VS Code \(vscodeTTY)"); return }
                                self.pasteText("kamikaze", to: frontPid, settles: false)
                                self.returnAfterVSCodePaste(tty: vscodeTTY, pid: frontPid, chars: "kamikaze".count)
                                self.holdOnClipboard(line, why: "the prompt, again after its kamikaze")
                            }
                        }
                    }
                    return
                }
                // **A question stayed open in that Claude Code** (2026-11-25): nothing
                // was typed into it, and the caret it was meant for is minutes old —
                // never pasted anywhere; the clipboard holds it.
                if questionOpen, let tty {
                    self.pinLanded(landing, "held for a question in Claude Code on \(tty), never sent")
                    self.holdOnClipboard(line, why: "the caret prompt a question kept out")
                    self.promptWentNowhere(serial, why: "a question stayed open in Claude Code on \(tty)")
                    self.overlay.flash(DialogGate.gaveUpCaret, duration: 6)
                    return
                }
                // `deliver` ended this sentence's settle before the hop; a
                // settle standing now is the next sentence's (Q12) — not ours to end.
                guard submitted, let tty else {
                    self.pasteText(line, to: pid, settles: false)
                    self.pinLanded(landing, "pasted at the caret (no Claude Code prompt in front)")
                    self.promptWentNowhere(serial, why: "the prompt went to no Claude Code prompt")
                    return
                }
                Log.info("⏎ caret prompt typed into Claude Code on \(tty) and submitted — \(line.count) chars")
                self.pinLanded(landing, "typed into Claude Code on \(tty)")
                self.lastDictation = line
                // Q17: `do script` never touched the pasteboard — the one caret
                // destination that is not a `pasteText`.
                self.holdOnClipboard(line, why: "the caret prompt (typed into Claude Code)")
                self.offerKamikaze(already: already, at: tty, serial: serial) { [weak self] in
                    DispatchQueue.global(qos: .userInitiated).async {
                        // The session may have ended since (the offer lasts):
                        // never the word + Return at a shell.
                        guard TerminalBinding.claudePromptOn(tty: tty) else {
                            DispatchQueue.main.async { self?.kamikazeNotSent(to: tty) }
                            return
                        }
                        let ok = TerminalBinding.submitPrompt("kamikaze", toTTY: tty)
                        Log.info(ok ? "☠️ kamikaze typed into Claude Code on \(tty)" : "☠️ kamikaze could not be typed into \(tty)")
                    }
                }
            }
        }
    }

    // MARK: - Kamikaze, after the prompt landed (2026-10-07; lasting 2026-10-08)

    /// **A prompt that has just landed in a terminal can still be made a
    /// kamikaze** — for three seconds, `☠️ Kamikaze?` beside the pointer, and
    /// 🔼 ↓ in that window sends the word alone (`kamikaze`, then Return) to the
    /// session the prompt went to. Victor: *"At the moment that I've fired
    /// already a dictation and it's actually enacted in a terminal. For the
    /// following three seconds, there should be a tooltip next to the mouse
    /// saying «kamikaze» with question mark. And if I drag my mouse down holding
    /// the forward button, that should ship a kamikaze word alone … only after
    /// I have prompted, not clearly dictated."*
    ///
    /// Armed by the three prompt routes once the words are in: the bound
    /// terminal's `.delivered` (🔼 →, a held sentence released by a bind), the
    /// spawn's window bound (🔼 ↑), the caret prompt submitted to Claude Code in
    /// Terminal.app or VS Code (🔼). Never by a plain sentence, a caret prompt
    /// pasted into anything else, or a prompt that already carries the word.
    /// A sentence open or settling outranks the offer — the flick is then
    /// that sentence's (`onGestureKamikaze`).
    ///
    /// **The offer outlives its label** (2026-10-08). Victor: *"If I do the
    /// gesture for Kamikaze, the last terminal that has received a prompt would
    /// be sent a Kamikaze signal. Even if it's much later than the window
    /// allowed, the label disappears after a while, but then I can still."* So
    /// the three seconds were the `☠️ Kamikaze?` flash only (no flash at all
    /// since 2026-10-14 — he knows the drill); the offer stands
    /// until it is taken or a newer prompt lands — one carrying the word
    /// already withdraws it, since the last terminal prompted is then on its way
    /// out. Each route re-checks its terminal at the flick, because by then the
    /// session may have ended (`kamikazeNotSent`).
    private var kamikazeOffer: (send: () -> Void, destination: String, serial: Int)?

    private static func endsInKamikaze(_ text: String?) -> Bool {
        (text ?? "").hasSuffix("\n\nkamikaze")
    }

    /// `serial` is the prompt's from `promptLeaves`; a flick queued on it while
    /// it travelled takes the offer at once. `settle`: how long the route still
    /// needs after arming before the word may follow (VS Code's Return).
    private func offerKamikaze(already: Bool, at destination: String, serial: Int,
                               settle: TimeInterval = 0, send: @escaping () -> Void) {
        if leavingPrompt?.serial == serial { leavingPrompt = nil }
        let queued = kamikazeQueued.remove(serial) != nil
        guard !already else {
            if let old = kamikazeOffer { Log.info("☠️ kamikaze offer for \(old.destination) withdrawn — the newest prompt carried the word") }
            if queued {
                Log.info("☠️ the kamikaze queued on the prompt to \(destination) dropped — the prompt already carried the word")
                overlay.clearFlash(Self.kamikazePending)
            }
            kamikazeOffer = nil
            kamikazeSpent = serial
            return
        }
        kamikazeOffer = (send, destination, serial)
        if queued {
            Log.info("☠️ the prompt landed in \(destination) with a kamikaze queued on it while it travelled")
            _ = takeKamikazeOffer(after: settle)
            return
        }
        // **No `☠️ Kamikaze?` flash** (2026-10-14, Victor: *"you don't need to hint
        // me … I know the drill … Don't show it up so visible"*): the offer
        // stands silently until the next prompt.
        Log.info("☠️ kamikaze offered (silently) — the prompt landed in \(destination); the offer stands until the next prompt")
    }

    /// True when the flick was the offer's.
    private func takeKamikazeOffer(after settle: TimeInterval = 0) -> Bool {
        guard let offer = kamikazeOffer else { return false }
        kamikazeOffer = nil
        kamikazeSpent = offer.serial
        Log.info("☠️ kamikaze — sent alone, after the prompt, to \(offer.destination)")
        overlay.flash("☠️ Kamikaze sent", duration: 1.5)
        if settle > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + settle, execute: offer.send)
        } else {
            offer.send()
        }
        return true
    }

    // MARK: - Kamikaze while the prompt travels (2026-10-10)

    /// **🔼 ↓ is honoured from a sentence's start to the next one's** (2026-10-10).
    /// Victor: *"în timpul transcrierii am făcut simbolul de kamikaze, dar nu mi
    /// l-a preluat … de la începutul unei dictări, până la începutul unei alte
    /// dictări, trebuie să pot să fac semnul de kamikaze."* The flick that was
    /// lost (17:26:32, a 🔼 ↑) fell between two owners: the panel had gone and
    /// the words were done, so the sentence no longer took it, and the spawned
    /// window was not bound yet, so there was no offer — `ignored`. A bound
    /// delivery's keystrokes and a caret prompt's Return retries (up to ~6 s)
    /// were the same hole — and with an older offer
    /// standing, the flick went to *that* terminal instead.
    ///
    /// So every prompt has a serial, and the flick goes to the newest of:
    /// - **a prompt on its way** (`leavingPrompt`, from the route taking it to
    ///   the route answering) — queued on it, again = taken back; its offer
    ///   takes it the moment it lands, so the word goes alone after it;
    /// - **the offer** (`takeKamikazeOffer`).
    private var leavingPrompt: (serial: Int, since: Date)?
    private var kamikazeQueued: Set<Int> = []
    /// The chip's word while a queued kamikaze waits for its prompt to land.
    static let kamikazePending = "☠️ Kamikaze pending"
    private var promptSerial = 0
    /// The serial of the prompt whose `kamikaze` has already gone — with it or
    /// alone after it. A flick after that is not *no prompt*: it is a second
    /// kamikaze to the same session (2026-12-04, Victor: *"poți să spui
    /// Kamikaze already sent"*).
    private var kamikazeSpent: Int?
    /// A route that never answers must not hold the flick forever.
    private static let leavingCeiling: TimeInterval = 60

    /// A route has taken a prompt; its serial goes to `offerKamikaze` or to
    /// `promptWentNowhere`.
    private func promptLeaves() -> Int {
        promptSerial += 1
        leavingPrompt = (promptSerial, Date())
        return promptSerial
    }

    /// The route answered with no offer: failed, or landed where the word
    /// cannot follow (a caret that is not a Claude Code prompt).
    private func promptWentNowhere(_ serial: Int, why: String) {
        if leavingPrompt?.serial == serial { leavingPrompt = nil }
        guard kamikazeQueued.remove(serial) != nil else { return }
        Log.error("☠️ kamikaze not sent — \(why)")
        overlay.flash("☠️ Kamikaze not sent — \(why)", duration: 3)
    }

    /// The flick with no sentence of its own to mark (see the MARK above).
    private func kamikazeAfterTheWords() {
        let leaving = leavingPrompt.flatMap { Date().timeIntervalSince($0.since) < Self.leavingCeiling ? $0.serial : nil }
        let newest = [leaving, kamikazeOffer?.serial].compactMap { $0 }.max()
        switch newest {
        case nil where kamikazeSpent != nil && kamikazeSpent == promptSerial:
            Log.info("☠️ kamikaze gesture — the last prompt's kamikaze is already sent, ignored")
            overlay.flash("☠️ Kamikaze already sent", duration: 1.5)
        case nil:
            Log.info("☠️ kamikaze gesture with no sentence in flight — ignored")
            overlay.flash("☠️ No prompt to kamikaze", duration: 1.5)
        case leaving:
            let s = leaving!
            if kamikazeQueued.remove(s) != nil {
                Log.info("☠️ kamikaze taken back off the prompt on its way")
                overlay.flash("☠️ Kamikaze taken back", duration: 1.5)
            } else {
                kamikazeQueued.insert(s)
                Log.info("☠️ kamikaze — queued on the prompt on its way; sent alone once it lands")
                // **Up until it goes** (2026-12-13, Victor: *"Kamikaze pending, apoi
                // Kamikaze sent"*): the next word on the chip replaces it —
                // sent, taken back, not sent — or `offerKamikaze` takes it down.
                overlay.flash(Self.kamikazePending, duration: Self.leavingCeiling)
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.leavingCeiling) { [weak self] in
                    self?.promptWentNowhere(s, why: "the prompt never landed")
                }
            }
        default:
            _ = takeKamikazeOffer()
        }
    }

    /// A late flick whose session is no longer there to take the word.
    private func kamikazeNotSent(to destination: String) {
        Log.error("☠️ kamikaze not sent — no Claude Code prompt on \(destination) any more")
        overlay.flash("☠️ Kamikaze not sent — that session has ended", duration: 3)
    }

    /// **☠️ with no words sends the word alone** (2026-10-23). Victor: *"Dacă
    /// fac o dictare la caret sau legată de un terminal și nu vorbesc nimic,
    /// dar fac semnul de Kamikaze, trimite doar Kamikaze acelui terminal."* The
    /// sentence he flicked ended `No words heard` and took the flag down with
    /// it, so nothing went anywhere. Now the recipient latched at the close
    /// gets `kamikaze` + Return: the terminal (the bound delivery, shell guard
    /// and all), or a Claude Code prompt at the caret — never the word typed
    /// into a document. The take stays in Recover either way.
    private func kamikazeWithoutWords(atCaret: Bool, to latched: TerminalBinding.Target?) {
        guard atCaret else {
            guard let target = latched ?? terminal.target else {
                Log.info("☠️ kamikaze with no words and nothing bound — not sent")
                overlay.flash("☠️ Kamikaze not sent — nothing bound", duration: 3)
                return
            }
            Log.info("☠️ kamikaze — no words heard, the word alone to \(target.address)")
            overlay.flash("☠️ Kamikaze sent", duration: 1.5)
            sendKamikaze(to: target)
            return
        }
        let front = NSWorkspace.shared.frontmostApplication
        let bundle = front?.bundleIdentifier, pid = front?.processIdentifier
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            if let tty = TerminalBinding.frontClaudePromptTTY(bundleID: bundle) {
                let ok = TerminalBinding.submitPrompt("kamikaze", toTTY: tty)
                Log.info(ok ? "☠️ kamikaze — no words heard, typed alone into Claude Code on \(tty)"
                            : "☠️ kamikaze could not be typed into \(tty)")
                DispatchQueue.main.async {
                    self?.overlay.flash(ok ? "☠️ Kamikaze sent" : "☠️ Kamikaze not sent", duration: 1.5)
                }
                return
            }
            let vscodeTTY = pid.flatMap { TerminalBinding.frontVSCodeClaudePromptTTY(bundleID: bundle, pid: $0) }
            DispatchQueue.main.async {
                guard let self else { return }
                guard let vscodeTTY, let pid else {
                    Log.info("☠️ kamikaze with no words — the caret is in no Claude Code prompt, not sent")
                    self.overlay.flash("☠️ Kamikaze not sent — no Claude Code prompt at the caret", duration: 3)
                    return
                }
                // Never into a dialog (H3): the word would be dropped and its Return pick option 1.
                if DialogGate.flagUp(tty: vscodeTTY) {
                    Log.info("☠️ kamikaze with no words — a dialog is open in Claude Code on \(vscodeTTY), not sent")
                    self.overlay.flash("☠️ Kamikaze not sent — a question is open", duration: 3)
                    return
                }
                Log.info("☠️ kamikaze — no words heard, pasted alone into Claude Code in VS Code on \(vscodeTTY)")
                self.overlay.flash("☠️ Kamikaze sent", duration: 1.5)
                self.pasteText("kamikaze", to: pid, settles: false)
                self.returnAfterVSCodePaste(tty: vscodeTTY, pid: pid, chars: "kamikaze".count)
            }
        }
    }

    /// The word alone to a terminal — the bound one's own delivery (shell guard,
    /// Return, read-back), on the same serial queue, so it can only land after
    /// the prompt it follows.
    /// **🔽 → while a prompt records** (2026-11-21, `ModelSwitch`): the next model round the
    /// ring from the one the session has now — Opus / high → Fable / medium → Sonnet / high
    /// (2026-11-22) — and the flick that comes back to the session's own takes the mark off.
    /// The session's own is known only when Walkie switched that very session in this run
    /// (2026-11-25); otherwise the ring starts at Opus / high and only a moved ring sends anything.
    /// A bound or a new session only — a caret prompt has none to switch.
    private func toggleModelPick() {
        let wordsComing = listening || settling || fallingBack || source.phase.isWaitingForWords
        let plain = cleanSentence && !cleanRedirected
        guard wordsComing, !plain, !quickAsk else { return }
        guard spawnPending || !(pasteMode || latchedAtCaret) else {
            if modelPick != nil { modelPick = nil; return }
            Log.info("🧠 no model switch — a caret prompt has no session to switch")
            overlay.flash("🧠 Only for a bound or a new session", duration: 2)
            return
        }
        let tty = spawnPending ? nil : (latch?.target ?? terminal.target)?.handle.tty
        // 🧠 Known only if Walkie switched this very session in this run (2026-11-25); `ps` only then.
        let session = ModelSwitch.knows(tty: tty) ? tty.flatMap(TerminalBinding.agentProcess(onTTY:)) : nil
        let known = ModelSwitch.current(tty: tty, session: session)
        if !spawnPending { sessionModel = known }
        let from = modelPick ?? known ?? ModelSwitch.assumed
        let pick = ModelSwitch.flick(marked: modelPick, session: known)
        modelPick = pick
        showModelRow(from: from)
        Log.info("🧠 this prompt switches \(spawnPending ? "the new session" : tty ?? "its session") to \(pick.label)")
    }

    private func sendKamikaze(to target: TerminalBinding.Target) {
        deliveriesInFlight += 1
        deliveryQueue.async { [weak self] in
            guard let self = self else { return }
            let outcome = self.terminal.deliver("kamikaze", to: target)
            DispatchQueue.main.async {
                self.deliveriesInFlight -= 1
                self.report(outcome)
            }
        }
    }

    /// Long enough for the ⌘V to have landed and Wispr's clipboard restore not
    /// to matter; the paste is bracketed, so no fold window has to be outwaited.
    private static let vscodeReturnDelay: TimeInterval = 0.5

    private func returnAfterVSCodePaste(tty: String, pid: pid_t, chars: Int) {
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + Self.vscodeReturnDelay) {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  TerminalBinding.caretInVSCodeTerminal(pid: pid)
            else {
                Log.info("⏎ not sent — the caret left VS Code's terminal before the Return (\(tty))")
                return
            }
            // A dialog that opened since the paste gets no Return (H3): it would pick option 1.
            if DialogGate.flagUp(tty: tty) {
                Log.error("⏸ no Return — a dialog opened in Claude Code on \(tty) (VS Code) after the paste")
                return
            }
            HotkeyTap.postReturn()
            Log.info("⏎ caret prompt pasted into Claude Code in VS Code on \(tty) and Return pressed — \(chars) chars")
        }
    }

    /// The bare 🔽 ended the plain dictation: Return, after the words (2026-09-23 on
    /// 🔽 →, the back click since 2026-09-28; 🔽 → too 2026-10-05 → 10-07).
    /// A beat after the ⌘V so the paste lands first; `postReturn` waits out
    /// Options+'s flags itself and is stamped as this app's.
    private func submitAfterCleanWords() {
        Log.info("⏎ plain dictation ended by 🔽 — Return after the words")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            // **Q18 (2026-09-28): never a Return at a shell prompt.** The words
            // land where the caret is when they arrive (Victor's Q6 = C); if that
            // is a Terminal tab whose foreground job is a shell (or passes the
            // line to one), the Return would *run* them. Asked at the Return.
            let app = NSWorkspace.shared.frontmostApplication
            let front = app?.bundleIdentifier, pid = app?.processIdentifier
            DispatchQueue.global(qos: .userInitiated).async {
                if let shell = TerminalBinding.frontTerminalShell(bundleID: front, pid: pid) {
                    Log.info("⏎ not sent — the terminal in front is at a \(shell) prompt (Q18)")
                    DispatchQueue.main.async { self?.overlay.flash("⏎ not sent — a shell prompt is in front", duration: 3) }
                    return
                }
                // ⏸ Nor into a dialog (the Fable review, H3): the Return would pick option 1 —
                // except an AskUserQuestion, whose `Type something.` row the paste just
                // filled: there the Return submits his words as the answer (2026-11-27,
                // Victor: *"enter was not injected"* answering a question in VS Code).
                if let tty = TerminalBinding.focusedTTY(), DialogGate.flagUp(tty: tty) {
                    if DialogGate.pasteFillsDialog(flagText: DialogGate.flagText(tty: tty)) {
                        Log.info("⏎ into an AskUserQuestion on \(tty) — the paste filled its answer row, Return submits it")
                        HotkeyTap.postReturn()
                        return
                    }
                    Log.info("⏎ not sent — a dialog is open in Claude Code on \(tty)")
                    DispatchQueue.main.async { self?.overlay.flash("⏎ not sent — a question is open", duration: 3) }
                    return
                }
                HotkeyTap.postReturn()
            }
        }
    }

    /// The rules version this message's short envelope leans on — v3 once it
    /// carries an area or a film (`AgentRules.needed`).
    private static func rulesNeeded(_ m: Message) -> Int {
        AgentRules.needed(areasOrFilms: !m.areas.isEmpty || m.films.contains { $0.sheet != nil },
                          clicks: m.extraSelections.contains { $0.source == clickSource })
    }

    /// `rulesKnown`: the destination holds `AgentRules` at this version, so the
    /// two instruction clauses stay home (2026-11-12) — only the data rides.
    private static func terminalLine(_ m: Message, rulesKnown: Bool = false) -> String {
        var parts: [String] = []
        if let text = m.text, !text.isEmpty { parts.append(leading(m) + text) }
        if m.kind == "dictation", let text = m.text, !text.isEmpty {
            parts.append(dictatedHint(m, short: rulesKnown))
            // **🤷‍♂️ (hesitant) / 😡 (tense), beside the hint, or
            // nothing** (2026-09-27) — what the transcript lost, never a number.
            if let tag = m.affect?.verdict.tag { parts.append(tag) }
            if let tag = m.affect?.verdict.face?.tag { parts.append(tag) }
            if !rulesKnown {
                if text.contains("?") { parts.append(questionHint) }
                parts.append(dictionaryHint)
            }
            if let clause = QuickAsk.carried(m.earlier) { parts.append(clause) }
        }
        parts.append(contentsOf: selectionsClause(m.selection, at: m.selectionAt,
                                                  source: m.selectionSource,
                                                  marker: m.selectionMarker,
                                                  extras: m.extraSelections,
                                                  inlined: m.inlinedSelections))
        // **`[Focused window: …]` is gone** (2026-09-19). Victor's template has
        // no slot for it and the whole point of the template is that the footer
        // stops repeating what the sentence already carries: the app is named in
        // the one place it answers a question — the highlight's own token, which
        // says which application the text came *from*. It cost 0.02 of accuracy
        // when it was added (0.95 against 0.93) on a fixture of seven frames; if
        // that shows up again, the place to put it back is the token, not a
        // block of its own.
        // `look at` and `context` stay separate, exactly as `paths` and `screen`
        // do: one is what he deliberately photographed and wants opened, the
        // other is the frame that happened to be on screen when he started
        // talking. Collapsing them would have every dictation drag a megabyte of
        // desktop into a context window nobody asked to spend.
        parts.append(contentsOf: artifactsClause(m, short: rulesKnown))
        // The long envelope explains a click token the way the rules do (v4).
        if !rulesKnown, m.extraSelections.contains(where: { $0.source == clickSource }) {
            parts.append(clickLegend)
        }
        if !rulesKnown, let clause = filmClause(m.films) { parts.append(clause) }
        // **The words, a blank line, then one clause per line** (Victor,
        // 2026-09-07: *"vreau să-i dai două linii goale … după mesajul dictat, și
        // textele ajutătoare să fie fiecare începând pe rând nou"*).
        //
        // **This is a deliberate reversal of *One line, always*, and it is safe
        // for exactly one reason**: the Return that submits is `\r`, written
        // separately, while these separators are `\n` — and in a TUI in raw mode
        // `\n` is *insert a newline*, which is the convention Claude Code uses
        // for a multi-line prompt. That distinction is not new; it is the same
        // one measured when both IDE extensions were fixed for appending `\n`
        // where a real Return was wanted. What the old rule was right about is
        // that a newline must never be *submitted*, and nothing here submits one.
        //
        // The words themselves are still flattened (`clampForTerminal` and the
        // per-line pass in `TerminalBinding`), so a transcript that arrives with
        // its own line breaks cannot fragment the sentence; the structure below
        // is the app's, not the recogniser's.
        //
        // Why it is worth it: this envelope is read by Victor as often as by an
        // agent — `⌘⇧P` pastes exactly this, and the Prompt Log shows it — and
        // five bracketed clauses run together on one line is the shape he has to
        // parse a sentence out of. The shell guard is unaffected: it looks at
        // what is *running* on the target, not at what is being sent.
        guard let first = parts.first else { return "" }
        let clauses = parts.dropFirst()
        guard !clauses.isEmpty else { return first }
        return first + "\n\n" + clauses.joined(separator: "\n")
    }

    /// How the pictures are handed over: the folder once, then the frames by
    /// name, oldest first.
    ///
    /// **The small copies travel, not the retina frames.** `ScreenCapture.handover`
    /// picks the downscaled sibling, which the evals in `evals/` measured as
    /// costing a fraction of the tokens for the same answers. The originals are named in
    /// the clause too, because "I can't read that" has to have an answer that is
    /// not "take the picture again".
    ///
    /// **The order is stated, because nothing else states it.** Every one of
    /// these messages is a sequence — he says "ăsta … și ăsta … și ăsta" and
    /// presses the shutter between clauses — and until now the only thing
    /// carrying that was the order of paths inside `[look at:]`, which is an
    /// ordering something has to *guess* is meaningful rather than incidental.
    /// The frames are named by their offset into the sentence (`shot-00:38…`),
    /// so once the list is known to be chronological the names locate each one
    /// inside what he was saying.
    ///
    /// **The context frame is offered, not withheld, and is not called a spare.**
    /// Dropping it scored worse in the evals for a reason worth remembering: he
    /// starts talking about what is already on his screen, so it is routinely
    /// picture *one* of the enumeration rather than a fallback nobody needs.
    /// What it gets is a hint that it can be skipped — a "Test, test, test"
    /// dictation had the agent open a megabyte of desktop for nothing.
    ///
    /// Factoring the directory out saves ~90 characters a frame. That is worth
    /// having and is **not** where the tokens are: measured, the addressing is a
    /// rounding error beside the pixels, which is why this method is short and
    /// `handoverWidth` has an essay over it.
    /// `~/Library/Caches/ro.victorrentea.wispr-relay/shots/<stamp>` written as
    /// `$WALKIE_SHOTS/<stamp>`.
    ///
    /// **The variable is real**, exported from `~/.zshrc`, so the shell this
    /// lands in expands it and `cat $WALKIE_SHOTS/…` works unchanged. What it
    /// buys is not tokens — `shotsClause` already factors the directory out once
    /// — but a readable line: 53 characters of Caches boilerplate is the part of
    /// the path that is identical in every envelope ever sent, and the session
    /// stamp, the one part that differs per run, was being read at the end of it.
    ///
    /// Falls back to the literal path for anything outside the root, which is
    /// how a shot re-delivered from an older layout still addresses itself.
    private static func shotsRootAbbreviated(_ dir: String) -> String {
        let root = Outbox.cacheRoot.path
        guard dir == root || dir.hasPrefix(root + "/") else { return dir }
        return "$WALKIE_SHOTS" + dir.dropFirst(root.count)
    }

    /// **The screen recordings, named so the agent knows which file answers
    /// which question** (2026-09-18).
    ///
    /// Two paths per recording and a sentence saying what each is for, because
    /// the split is the whole design: an agent cannot watch a film, so the
    /// **sheet** is the film as far as it is concerned — one image, every cell
    /// labelled — and the **frames** are where it goes when the sheet shows it
    /// something it needs to read. Saying that here rather than leaving it to be
    /// inferred is what stops a recipient either ignoring the folder or opening
    /// fifty JPEGs.
    ///
    /// The frame rate is stated because the agent reasons about *time* from the
    /// cell labels, and the dropped count is stated for the same reason: a gap
    /// between two cells means *nothing happened* only if nothing was missed.
    ///
    /// **Numbered when there is more than one**, because a sentence may carry
    /// several — *"first I recorded the bug, then the fix"* — and `the recording`
    /// stops being a referring expression the moment there are two.
    /// **A film of a wheel-dragged area says which area** (2026-11-21): its corners
    /// in the display's pixels, the notation a `📸n✂️` token uses.
    static func filmAreaToken(_ a: CGRect) -> String {
        "only the area ✂️\(Int(a.minX)),\(Int(a.minY))→\(Int(a.maxX)),\(Int(a.maxY))"
    }

    static func filmAreaNote(_ a: CGRect) -> String {
        "The recording is \(filmAreaToken(a)) of the screen (its pixels, top-left origin), not the whole display"
    }

    /// **The keys pressed while a film ran** (2026-12-10, `FilmKeys`): data, in
    /// words an agent needs no rule for — the short row is keyed by the film's
    /// token, the long one says it whole.
    static func filmKeysRow(_ keys: [FilmKeys.Press], film n: Int) -> String {
        FilmKeys.hasClicks(keys)
            ? "[\(ShotMarker.Token.key(film: n)) keys I pressed and where I clicked (x,y = pixels of that frame), "
              + "at m:ss.t of the recording: \(FilmKeys.line(keys))]"
            : "[\(ShotMarker.Token.key(film: n)) keys I pressed, at m:ss.t of the recording: \(FilmKeys.line(keys))]"
    }

    static func filmKeysNote(_ keys: [FilmKeys.Press]) -> String {
        (FilmKeys.hasClicks(keys)
            ? "[Keys I pressed and where I clicked during the recording, at m:ss.t from its start (also under "
              + "the sheet's cells, each click ringed there; x,y = pixels of the frame-NNNN.jpg it fell on): "
            : "[Keys I pressed during the recording, at m:ss.t from its start (also under the sheet's cells): ")
            + FilmKeys.line(keys) + "]"
    }

    private static func filmClause(_ films: [ScreenFilm.Result]) -> String? {
        let usable = films.filter { $0.sheet != nil }
        guard !usable.isEmpty else { return nil }
        var lines: [String] = []
        for (i, film) in usable.enumerated() {
            let sheet = film.sheet!
            let name = (sheet.path as NSString).lastPathComponent
            let dir = shotsRootAbbreviated(film.dir.path)
            let label = usable.count > 1 ? "Screen recording \(i + 1) of \(usable.count)"
                                         : "Screen recording"
            var line = String(format: "[%@: %.1fs at %.0f fps, %d frames. "
                              + "Look at %@/%@ — every frame, thumbnailed and labelled `#n  m:ss.t`. "
                              + "The full-resolution frames are %@/frame-NNNN.jpg, numbered as on the "
                              + "sheet: open one when the sheet shows something worth reading.]",
                              label, film.duration, ScreenFilm.fps, film.frames.count, dir, name, dir)
            if let a = film.area {
                line += "\n[" + Self.filmAreaNote(a) + "]"
            }
            if let video = film.video {
                line += "\n" + videoNote(video, fps: film.videoFPS, dir: dir)
            }
            if !film.keys.isEmpty { line += "\n" + Self.filmKeysNote(film.keys) }
            if film.dropped > 0 {
                line += "\n[\(film.dropped) frame(s) were missed while recording — a gap between "
                      + "two cells is not proof that nothing happened there.]"
            }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }

    /// **The full-rate video beside a film's frames, and when not to open it**
    /// (2026-10-27). Victor: *"the agent should be instructed not to open the
    /// video in the prompt, except absolutely necessary, and prefer to rely on
    /// the screenshots or the series of photos"*. A video is the most expensive
    /// thing in the envelope to look at and an agent cannot watch it — only cut
    /// frames out of it — so the line names the one case it exists for.
    static func videoNote(_ video: URL, fps: Int, dir: String) -> String {
        "[The same span as a \(fps) fps video: \(dir)/\(video.lastPathComponent). Do NOT open it "
            + "unless the sheet and the frames cannot answer — something shorter than their 0.2 s "
            + "(a blink, a flicker, a one-frame glitch); then cut only the moment you need with ffmpeg.]"
    }

    /// **The footer: one row per artifact, keyed by the token that names it**
    /// (2026-09-19, Victor's template).
    ///
    /// ```
    /// [📁=$WALKIE_SHOTS/2026-09-19-17-32-15/17-33-02]
    /// [📸n = 📁/screenshot-n-800px.jpg, or -original.jpg at 3456x2234px]
    /// [📸3✂️ = user-selected area between corners (x,y) (900,345)→(2594,574) at
    ///  📁/screenshot-3.jpg; full screen available at -800px and -original.jpg]
    /// [chrome-selection-1 = div.wrap > h1 at https://…]
    /// ```
    ///
    /// **The plain frames share that first row since 2026-09-20** — see the fold
    /// below for the four conditions, and `evals/envelope-symbols/` for the 36
    /// runs that say an agent instantiates `n` for a frame no row mentions.
    ///
    /// What changed, and why each thing went:
    ///
    /// - **The list is keyed by the token in the sentence**, so a reader who has
    ///   met `📸3✂️` mid-sentence does not have to match a file name to it. The
    ///   key and the token are built by the same `ShotMarker.Token`.
    /// - **The folder is said once and stands in as `📁`** — and only when there
    ///   is something in it. Victor: *"the folder path: only worth adding if
    ///   there are any artifacts to convey"*.
    /// - **The pointer, the rectangle and the window title are no longer here.**
    ///   The first two are in the token where he pressed; the title went with
    ///   `[Focused window: …]`, which his template does not have — the one place
    ///   an application is still named is the highlight's own token, where it
    ///   says which app the text came *from*.
    /// - **A token that could not be placed in the words keeps its row and gains
    ///   the clock.** That is the Wispr case and it is the common one: no word
    ///   timings, so nothing can be put where he said it, and the row is where
    ///   the pointer and the corners then live (`… at 0:08`).
    ///
    /// Measured before shipping (`evals/envelope-symbols/`, 18 runs, one scene
    /// with six attachments): **Sonnet 11/11 and Opus 11/11** on what the
    /// symbols mean — which file holds the framed region, where the pointer
    /// was, how long the recording ran, which frame was automatic — against
    /// 10/11 and 11/11 for the envelope this replaces, in **half** the
    /// characters (925 against 1810).
    /// **The automatic frame's token, in front of the words** — `±` in Victor's
    /// sketch, because it is the one attachment he did not press for and the one
    /// that is simply absent at the caret.
    ///
    /// It cannot be placed by a cue like the others: there is no gesture to
    /// measure, he took it by starting to talk, so the honest position is the
    /// first. Empty when there is no context frame (every caret dictation) and
    /// when a cue somehow already put it in the words.
    ///
    /// **Not on Wispr** (2026-09-30). Victor: *"să nu înceapă prompt-ul generat
    /// cu imagine zero … Prompt-ul să înceapă direct cu ce am dictat eu și
    /// ulterior să fie pozele cu timpii"*. With no word timings nothing else can
    /// stand in the words, so 📸0 goes where the others are — the footer, `at 0:00`.
    private static func leading(_ m: Message) -> String {
        guard !m.wordsUntimed, let screen = m.screen, let n = ScreenCapture.number(of: screen),
              !m.inlinedShots.contains(n) else { return "" }
        // `auto:` is true here and nowhere else — this *is* the frame he did not
        // press for, and this is the one place that knows it. See `Token.shot`.
        // **A line of its own** (2026-09-25, Victor, correcting a sent prompt
        // by hand: the token is a caption for the frame, not the start of the
        // sentence, and on one line with it the first words read as its label).
        // **No blank line after it since 2026-09-29** (Victor's edit of a sent
        // prompt): the newline alone keeps it a caption.
        return ShotMarker.Token.shot(n, mouse: m.mice[screen] ?? nil, auto: true) + "\n"
    }

    /// `short` (2026-11-12, the destination holds `AgentRules`): a plain frame
    /// under its standard name gets no row — the rules say `📸n` is
    /// `📁/screenshot-n-800px.jpg`, `-original.jpg` beside it. A frame the words
    /// could not carry keeps its caption row; areas and films are unchanged.
    private static func artifactsClause(_ m: Message, short: Bool = false) -> [String] {
        let frames = ([m.screen].compactMap { $0 } + m.paths)
        let films = m.films.filter { $0.sheet != nil }
        guard !frames.isEmpty || !films.isEmpty else { return [] }

        let dir = ((frames.first ?? films.first?.dir.path) as NSString?)?
            .deletingLastPathComponent
        var rows: [String] = []
        if let dir = dir { rows.append("[📁=\(shotsRootAbbreviated(dir))]") }

        func name(_ path: String) -> String {
            "📁/" + ((path as NSString).lastPathComponent)
        }
        func size(_ path: String) -> String {
            guard let size = m.sizes[path] ?? nil else { return "full resolution" }
            return "\(Int(size.width))x\(Int(size.height))px"
        }
        /// `at 0:08` for a token the words could not carry, and nothing at all
        /// for one they did. **Two sets, because the numbers are two
        /// namespaces**: `📸1` and `chrome-selection-1` are different things
        /// with the same digit, and one set would have an inlined picture
        /// silencing an element's clock.
        func when(_ index: Int, _ offset: TimeInterval?, _ inlined: Set<Int>) -> String {
            guard !inlined.contains(index), let offset = offset else { return "" }
            return " at \(stamp(offset))"
        }
        /// **A frame whose token is not in the words says it here, whole: pointer
        /// and clock** (2026-09-30) — `📸1🖱️@1204:388 at 0:04`. Every frame of a
        /// Wispr sentence, 📸0 included (`at 0:00`, since `leading` stands aside),
        /// and a press whose marker was lost. Its pointer used to be dropped on
        /// this path: the token that carries it only ever went into the words.
        /// Nil when the token is in the sentence already.
        func caption(_ i: Int, _ path: String, _ n: Int) -> String? {
            if path == m.screen {
                guard m.wordsUntimed else { return nil }
                return ShotMarker.Token.caption(shot: n, mouse: m.mice[path] ?? nil, auto: true)
                    + " at \(stamp(0))"
            }
            guard !m.inlinedShots.contains(n) else { return nil }
            let offset = i < m.shotOffsets.count ? m.shotOffsets[i] : nil
            return ShotMarker.Token.caption(shot: n, mouse: m.mice[path] ?? nil,
                                            copied: ScreenCapture.isCopied(path))
                + (offset.map { " at \(stamp($0))" } ?? "")
        }

        // **The plain frames share one row when they have nothing to say apart**
        // (2026-09-20). Victor, looking at two rows that differed by one digit:
        // *"Chiar e nevoie de astea? Nu inferă agentul singur că în loc de `1`
        // trebuie să pună `2`?"* — measured, and yes: `evals/envelope-symbols/`,
        // 36 runs over a scene with three of them, Sonnet and Opus both name
        // 📸2's full-resolution file from the templated row exactly as often as
        // from a row of its own.
        //
        // **Only when there is genuinely nothing to tell them apart**, which is
        // the whole of the rule and why this is computed rather than assumed:
        //
        // - **two or more** of them — one frame templated as `📸n` is a riddle
        //   where its own digit was a fact.
        // - **the same resolution**, because `size(path)` is per frame and two
        //   displays do not agree about it.
        // - ~~no clock on any of them~~ — **since 2026-09-30 a clock folds too**:
        //   the template keeps the files and each frame the words could not carry
        //   gets a short row of its own, `[📸1🖱️@1204:388 at 0:04]`. Measured
        //   (`evals/envelope-wispr/`, 12 runs a shape): every question 6/6 on
        //   Sonnet and Opus, in 366 characters against 456 for a full row each.
        // - **a real `-800px` sibling** whose name is the template, since
        //   `handover(for:)` falls back to the original when the small copy is
        //   missing and a row promising `screenshot-n-800px.jpg` would then name
        //   a file that is not there.
        //
        // An area frame is never folded in: it carries corners.
        let plain: [(n: Int, path: String)] = frames.compactMap { path in
            guard let n = ScreenCapture.number(of: path),
                  (m.areas[path] ?? nil) == nil else { return nil }
            let handed = ScreenCapture.handover(for: path)
            guard (handed as NSString).lastPathComponent
                    == "screenshot-\(n)-\(ScreenCapture.handoverWidth)px.jpg" else { return nil }
            return (n, path)
        }
        let foldable: Set<String> = {
            guard plain.count > 1,
                  Set(plain.map { size($0.path) }).count == 1,
                  plain.count == frames.compactMap({ (m.areas[$0] ?? nil) == nil ? $0 : nil }).count
            else { return [] }
            return Set(plain.map { $0.path })
        }()

        // **An area whose token is in the words says its corners there, and only
        // there** (2026-10-07, Victor, reading `[📸1✂️61,341→585,535]` in the
        // sentence and the same four numbers again in its row: *"only the first
        // scissors should say [it]; the rest would only add what's new … the
        // whole thing is inferable from just the number"*). So an inlined area's
        // row drops the corners, and two or more of them — same screen size, the
        // cut-out under its own `screenshot-n.jpg` name, no ⇧-drag among them —
        // share one `📸n✂️` row, the plain frames' fold applied to the cuts. An
        // area the words could not carry (Wispr) keeps its full row: the corners
        // have nowhere else to be.
        let inlinedAreas: [(n: Int, path: String)] = frames.compactMap { path in
            guard let n = ScreenCapture.number(of: path), m.inlinedShots.contains(n),
                  (m.areas[path] ?? nil) != nil, ScreenCapture.moveTarget(for: path) == nil,
                  ScreenCapture.zoom(for: path) != nil else { return nil }
            return (n, path)
        }
        let areaFoldable: Set<String> = {
            guard inlinedAreas.count > 1,
                  Set(inlinedAreas.map { size($0.path) }).count == 1,
                  inlinedAreas.allSatisfy({ ($0.path as NSString).lastPathComponent
                      == "screenshot-\($0.n)-original.jpg" }) else { return [] }
            return Set(inlinedAreas.map { $0.path })
        }()
        let inlinedAreaPaths = Set(inlinedAreas.map { $0.path })

        for (i, path) in frames.enumerated() {
            guard let n = ScreenCapture.number(of: path) else { continue }
            // **v3, short: an area is its token and nothing more** (2026-11-13).
            // The rules say `📸n✂️x,y→x,y [moved to x,y→x,y]` is a dragged box in
            // `screenshot-n-original.jpg`'s pixels, cut out as `screenshot-n.jpg`
            // — so a token in the words needs no row, and one the words could not
            // carry (Wispr) gets the token alone, ~30 chars against ~170–230.
            if short, let box = m.areas[path] ?? nil, ScreenCapture.zoom(for: path) != nil,
               (path as NSString).lastPathComponent == "screenshot-\(n)-original.jpg" {
                if !m.inlinedShots.contains(n) {
                    rows.append(ShotMarker.Token.area(n, box, movedTo: ScreenCapture.moveTarget(for: path)))
                }
                continue
            }
            if areaFoldable.contains(path) {
                if path == inlinedAreas.first?.path {
                    rows.append("[📸n✂️ = user-selected area between corners (x,y) given in its token, "
                        + "cut out at 📁/screenshot-n.jpg; full screen available at -800px and "
                        + "-original.jpg at \(size(path))]")
                }
                continue
            }
            if inlinedAreaPaths.contains(path), let cut = ScreenCapture.zoom(for: path) {
                rows.append("[\(ShotMarker.Token.key(shot: n, area: true)) = "
                    + "user-selected area between corners (x,y) given in its token, "
                    + "cut out at \(name(cut)); full screen available at -800px and -original.jpg at \(size(path))]")
                continue
            }
            // `shotOffsets` is built as `[screen] + paths`, the same list being
            // walked here.
            let said = caption(i, path, n)
            let handed = name(ScreenCapture.handover(for: path))
            if foldable.contains(path) {
                // Written once, where the first of them would have stood, so the
                // footer still reads in the order the sentence does.
                if path == plain.first?.path, !short {
                    // **No `at 800px width` since 2026-09-29** (Victor's edit):
                    // 12/12 fresh agents still read 800 as the width from the
                    // name and the original's size (`evals/envelope-width/`).
                    rows.append("[📸n = 📁/screenshot-n-\(ScreenCapture.handoverWidth)px.jpg, "
                        + "or -original.jpg at \(size(path))]")
                }
                if let said = said { rows.append("[\(said)]") }
                continue
            }
            if let box = m.areas[path] ?? nil, let cut = ScreenCapture.zoom(for: path),
               let to = ScreenCapture.moveTarget(for: path) {
                // **The ⇧-drag** (2026-09-24): two boxes on one clean frame,
                // and the sentence says which way the arrow points. **No clock
                // on an area row** (2026-09-24, Victor's edit of the row): the
                // corners are the address, and `at 0:02` read as noise beside them.
                rows.append("[\(ShotMarker.Token.key(shot: n, area: true)) = "
                    + "user-drawn MOVE: the box between corners (x,y) "
                    + "(\(Int(box.minX)),\(Int(box.minY)))→(\(Int(box.maxX)),\(Int(box.maxY))) "
                    + "should move to the box (\(Int(to.minX)),\(Int(to.minY)))→(\(Int(to.maxX)),\(Int(to.maxY))); "
                    + "the first box cut out at \(name(cut)); full screen available at -800px and -original.jpg at \(size(path))]")
            } else if let box = m.areas[path] ?? nil, let cut = ScreenCapture.zoom(for: path) {
                rows.append("[\(ShotMarker.Token.key(shot: n, area: true)) = "
                    + "user-selected area between corners (x,y) "
                    + "(\(Int(box.minX)),\(Int(box.minY)))→(\(Int(box.maxX)),\(Int(box.maxY))) "
                    + "at \(name(cut)); full screen available at -800px and -original.jpg at \(size(path))]")
            } else if short, plain.contains(where: { $0.path == path }) {
                if let said = said { rows.append("[\(said)]") }
            } else {
                rows.append("[\(said ?? ShotMarker.Token.key(shot: n, area: false)) = "
                    + "\(handed), or -original.jpg at \(size(path))]")
            }
        }

        for (i, film) in films.enumerated() {
            guard let sheet = film.sheet else { continue }
            let frames = shotsRootAbbreviated(film.dir.path)
            if short {
                // v3: the rules say what a sheet, its frames and the video are.
                var row = String(format: "[%@ = %@/%@, %.0fs, %d frames",
                                 ShotMarker.Token.key(film: i + 1), frames,
                                 (sheet.path as NSString).lastPathComponent,
                                 film.duration, film.frames.count)
                if let a = film.area { row += ", " + Self.filmAreaToken(a) }
                if let video = film.video { row += ", video \(video.lastPathComponent)" }
                rows.append(row + "]")
                if !film.keys.isEmpty { rows.append(Self.filmKeysRow(film.keys, film: i + 1)) }
                continue
            }
            rows.append(String(format: "[%@ = %@, a contact sheet of the whole %.0fs at %.0f fps; "
                               + "its %d frames are %@/frame-NNNN.jpg, numbered as on the sheet]",
                               ShotMarker.Token.key(film: i + 1),
                               name(sheet.path), film.duration, ScreenFilm.fps,
                               film.frames.count, frames))
            if let a = film.area { rows.append("[" + Self.filmAreaNote(a) + "]") }
            if let video = film.video {
                rows.append(videoNote(video, fps: film.videoFPS, dir: frames))
            }
            if !film.keys.isEmpty { rows.append(Self.filmKeysNote(film.keys)) }
        }
        return rows
    }

    /// **Everything he highlighted, as a list, each line saying when** (2026-09-13).
    ///
    /// ```
    /// text selected during dictation:
    /// - 00:00 in 'Terminal — ✳ walkie-talkie': "the line he was already holding"
    /// - 00:08 in 'Google Chrome — Gmail': "the one he reached for mid-sentence"
    /// ```
    ///
    /// It was two different shapes before: `[selected: …]` for the subject, with
    /// no offset at all, and `[selected 0:31: …]` per extra, each in its own
    /// bracket. Victor asked for one shape, the shots clause's — *the agent
    /// should know when in the dictation each selection happened, relative to
    /// what he was saying*.
    ///
    /// - **The frozen selection is line one, not a separate clause.** It is
    ///   still the subject and still first, but the thing that separates it from
    ///   the extras — that it was there before he started — is now said by its
    ///   own `00:00` rather than by living in a different bracket. The one case
    ///   where it is not `00:00` (a dictation that opened with nothing
    ///   highlighted, the subject arriving late) is exactly the case the old
    ///   shape could not express.
    /// - **`mm:ss`, the shot names' clock**, not the `m:ss` the chip uses. Three
    ///   lists in one envelope now say when: the frames by their names and
    ///   these. A frame reading `shot-00:05` beside a highlight reading
    ///   `0:05` is two clocks to check against each other.
    /// - **`in '…'`**, the same reading and the same quotes `shotsClause` puts
    ///   round a window title, for the same reason: a title is arbitrary text
    ///   and the quotes are the one delimiter it cannot forge. He highlights in
    ///   one window and talks about another; which one it was is the half a
    ///   quoted string cannot carry.
    /// - **Quoted, and clamped where it always was** (`clampForTerminal`, 400).
    ///   A selection can be an entire file, and this line is read by Victor as
    ///   often as by an agent; the whole text is in the outbox either way.
    /// - Parameter inlined: the selection markers `deliver` found in the words
    ///   and replaced with the highlight itself. Those rows are dropped from
    ///   this list — the paragraph is already in the sentence, quoted where he
    ///   said it, and printing it twice is how an agent comes to think there
    ///   were two of them. What is left is exactly Victor's fallback: *"în cazul
    ///   în care markerul nu este detectat în textul transcris, pui transcripția
    ///   ca acum, la final"*. → `ShotMarker`
    private static func selectionsClause(_ selection: String?, at: TimeInterval?,
                                         source: String?, marker: Int? = nil,
                                         extras: [SelectionRecord],
                                         inlined: Set<Int> = []) -> [String] {
        // **The fallback, in the same vocabulary as the token that failed**
        // (2026-09-19). A highlight whose marker landed is already in the
        // sentence, quoted where he said it; one whose marker could not be
        // placed — no word timings, which is every Wispr dictation — keeps a
        // row, and the row is the *same bracket* with the clock added, rather
        // than a second notation to learn:
        //
        //     [selected at 0:08: "the paragraph" from app IntelliJ IDEA]
        var rows: [SelectionRecord] = []
        if let selection = selection, !selection.isEmpty {
            rows.append((at: at ?? 0, text: selection, source: source, marker: marker))
        }
        rows.append(contentsOf: extras)
        rows = rows.filter { row in row.marker.map { !inlined.contains($0) } ?? true }
        guard !rows.isEmpty else { return [] }
        return rows.map { row in
            let clock = " at \(stamp(row.at))"
            if row.source == typedSource {
                return ShotMarker.Token.typed(row.text)
                    .replacingOccurrences(of: "[typed:", with: "[typed\(clock):")
            }
            // `[📸2👆1204,388 at 0:08]` — the click's token with the clock.
            if row.source == clickSource { return "[\(row.text)\(clock)]" }
            if let window = copiedWindow(row.source) {
                return ShotMarker.Token.copied(clampForTerminal(row.text), app: appName(of: window))
                    .replacingOccurrences(of: "[copied:", with: "[copied\(clock):")
            }
            let token = ShotMarker.Token.selection(clampForTerminal(row.text),
                                                   app: appName(of: row.source))
            // `[selected: "…"` → `[selected at 0:08: "…"`, one insertion, so the
            // two shapes cannot drift apart.
            return token.replacingOccurrences(of: "[selected:", with: "[selected\(clock):")
        }
    }

    /// The full text is in the outbox either way. What rides into the terminal
    /// is a prompt somebody has to be able to read back, and a selection can be
    /// an entire file.
    /// **The application out of a window reading.** `WindowContext.describe()`
    /// answers `Google Chrome — Notes on latency budgets`; Victor's token wants
    /// only the first half (*"from app <application-name>"*), because the page
    /// he had open is already in the words he is dictating and the app is the
    /// part that says *where this text came from*.
    private static func appName(of source: String?) -> String? {
        guard let source = source, !source.isEmpty else { return nil }
        return source.components(separatedBy: " — ").first?
            .trimmingCharacters(in: .whitespaces)
    }

    private static func clampForTerminal(_ s: String, _ limit: Int = 400) -> String {
        let flat = s.components(separatedBy: .newlines).joined(separator: " ")
        return flat.count <= limit ? flat : String(flat.prefix(limit)) + "…"
    }

    /// The shutter's other half: whatever is highlighted **at this moment**,
    /// filed under where in the sentence he is.
    ///
    /// He points at things by highlighting them as much as by photographing
    /// them, and until now only the first of those survived — the selection was
    /// frozen at the start of the dictation and every later highlight was
    /// dropped. Now the same press that says "look at this" also records what
    /// "this" was selected as, which is the half a picture cannot carry: a
    /// screenshot shows a line of code, the selection *is* the line of code, in
    /// characters something can grep for.
    ///
    /// **Three things are skipped, and each of them would be noise:**
    /// nothing highlighted at all; the same text the frozen selection already
    /// holds (he never let go of it, which is the common case and says nothing
    /// new); and the same text as the previous extra, for shots taken in quick
    /// succession over one highlight.
    ///
    /// **Read the same way the opening selection is** — AX first, then the ⌘C
    /// probe. It was AX-only, to keep a synthetic keystroke out of an app he is
    /// pointing at several times a sentence, and the consequence was that the
    /// feature was missing precisely where he uses it: a highlight in a Chrome
    /// page is not a highlight AX can see, so every shot he took over one filed
    /// nothing at all, without saying so. See `SelectionCapture.read`.
    // MARK: - The selection watcher

    /// **A highlight is picked up on its own, without the shutter** (2026-09-09).
    ///
    /// Victor's ask, and his reason: *"de multe ori selectez text și apoi apas
    /// butonul de back ca să ți-l dau, doar că asta face și poza la ecran, ceea
    /// ce uneori nu-i nevoie. Ai putea să preiei automat textul selectat printr-un
    /// polling, să vezi dacă s-a selectat text nou în timpul dictării … dacă e
    /// nou; dacă l-ai mai văzut, îl ignori. Și în felul ăsta n-aș mai fi nevoit
    /// să fac poze ca să-ți dau textul selectat."*
    ///
    /// **The shutter is one gesture doing two jobs.** Mouse 4 takes a picture
    /// *and* reads the selection, so the only way to hand over a highlight was to
    /// pay for a retina JPEG he did not want — on disk (a megabyte or two a
    /// press, in a folder capped at 300 frames) and in the agent's context (~550
    /// tokens for an 800px frame, and it has to be *looked at* before anything
    /// can be read off it). A selection costs the characters it contains and is
    /// already the thing he meant. Selecting the text is a gesture he was making
    /// anyway; this makes it the whole gesture.
    ///
    /// - **Accessibility only** (`SelectionCapture.readQuiet`) — see there for
    ///   why the ⌘C fallback the shutter uses is exactly wrong in a loop. The
    ///   cost is that a highlight in a **Chrome page** is not seen: that is the
    ///   one case AX does not expose and the reason the shutter grew the ⌘C in
    ///   the first place. Mouse 4 is still the answer there.
    /// - **It has to settle before it is filed: three identical reads in a row.**
    ///   A selection made by dragging grows under the cursor — `Hel`,
    ///   `Hello wor`, `Hello world` — and a poll that filed the first thing it
    ///   saw would put a fragment in the message and the whole line beside it.
    ///   Victor's rule, and his words for what three unchanged reads mean:
    ///   *"3 selecții identice = m-am oprit"*. At a 1s tick that is two seconds
    ///   of a hand that has stopped moving, which is a much stronger statement
    ///   than one second and costs nothing that matters — the sentence is still
    ///   being spoken.
    /// - **The stamp is when it was *first* seen, not when it was confirmed.**
    ///   *"reține și timestampul selecției"*. Waiting two seconds to be sure is
    ///   the watcher's business; the offset in the message is supposed to say
    ///   where in the sentence the highlight happened, and filing it two seconds
    ///   late would put every automatic selection behind the words it belongs
    ///   to.
    /// - **One last read when the microphone closes**, whatever it has or has
    ///   not settled into: *"la finele dictării preiei selecția activă încă o
    ///   dată, să nu fi selectat exact pe final"*. The settle rule is a filter
    ///   against fragments and it has a cost — a highlight made in the last two
    ///   seconds of a sentence would never be confirmed, and that is exactly the
    ///   moment he selects the thing he has just finished describing. There is
    ///   no fragment risk at the end: the drag is over, or he would not have
    ///   stopped talking.
    /// - **Once each, per dictation.** `polledSeen` is what *"dacă l-ai mai
    ///   văzut, îl ignori"* is: a highlight left on screen is read every tick
    ///   and filed on none of them after the first. It is a set rather than a
    ///   last-value check, so going back to something he selected earlier in the
    ///   same sentence is not a second entry either.
    /// - **Silent when it finds nothing new.** The chip's `“ selecting …` row is
    ///   the receipt for a *deliberate* press; here it appears only on the tick
    ///   that actually filed something.
    /// - **Not in Replace Wispr.** `caretLine` carries no `[selected: …]` at all
    ///   — the field under the caret is the one he is dictating *into* — so a
    ///   watcher there would gather text nothing would ever send.
    /// - **The first one still fills the frozen slot.** A dictation that opened
    ///   with nothing highlighted takes the first thing he selects as its
    ///   subject, which is `fileSelection`'s existing rule and is exactly right
    ///   here: he starts talking, then selects the thing he is talking about.
    /// **One second, not the 0.6 it shipped at.** Victor: *"pune 1s în loc de
    /// 0,6, să nu fie grabă"*. Nothing downstream of this is in a hurry — the
    /// sentence is still being spoken — and three ticks at a second apart is a
    /// far better statement about a hand having stopped than three at 0.6.
    private static let selectionPollSeconds: TimeInterval = 1.0

    /// How many identical reads in a row mean the hand has stopped.
    private static let selectionSettleReads = 3

    /// Reset per dictation, and touched **only** on `selectionQueue`, which is
    /// serial — so none of them needs a lock of its own.
    ///
    /// `polledSettling` keeps **when the text was first seen** along with the
    /// text, because that is the offset the message carries: the two seconds
    /// spent making sure are the watcher's problem, not the transcript's.
    private var polledSettling: (text: String, since: Date, reads: Int)?
    private var polledSeen: Set<String> = []
    /// Which dictation `polledSeen` belongs to — see `resetPolledForDictation`.
    private var polledSeenFor: Date?
    private var selectionWatch: DispatchSourceTimer?
    private let selectionQueue = DispatchQueue(label: "ro.victorrentea.wispr-relay.selection")

    /// On for the length of a dictation, off otherwise — driven from
    /// `syncBorrowedGestures`, the one switch every edge of a dictation passes
    /// through, so the watcher cannot outlive the sentence it belongs to.
    private func syncSelectionWatch(_ on: Bool) {
        guard on != (selectionWatch != nil) else { return }
        guard on else {
            selectionWatch?.cancel()
            selectionWatch = nil
            Log.info("👁 selection watcher off")
            return
        }
        Log.info("👁 selection watcher on — reading the highlight every "
                 + String(format: "%.1fs", Self.selectionPollSeconds))
        // **Seeded with whatever is already highlighted, not an empty set**
        // (2026-09-16). Without this the watcher itself re-introduced the bug
        // the removal of the start-of-dictation probe was meant to fix: a
        // stale highlight left over from before he started talking, untouched
        // for `selectionSettleReads` polls, reads as "settled" and gets filed
        // as the subject exactly as if it had been grabbed at the gesture.
        // Seeding it into `polledSeen` up front makes it "already seen" from
        // the first tick, so only a highlight that *changes* during the
        // sentence — a genuinely new selection — is ever filed. Quiet: no
        // synthetic ⌘C at the gesture, for the same reason the poll itself
        // stays quiet. Read on `selectionQueue`, off the caller's thread —
        // this runs from `dictationBegan` on main, and every other AX read in
        // this file is kept off it.
        selectionQueue.async { [weak self] in
            guard let self = self else { return }
            self.stateLock.lock()
            let opened = self.dictationStartedAt
            self.stateLock.unlock()
            // **Insert, never assign** (2026-09-18). The gesture probe runs on
            // this same serial queue a moment earlier and may already have filed
            // the highlight he made just before he started talking; assigning
            // here would take it back out of `polledSeen` and the watcher would
            // file the same text a second time. The reset that used to be this
            // line is `resetPolledForDictation`, which is keyed to the sentence
            // so whichever of the two runs first does it.
            self.resetPolledForDictation(opened)
            if let already = SelectionCapture.readQuiet() { self.polledSeen.insert(already) }
        }
        let timer = DispatchSource.makeTimerSource(queue: selectionQueue)
        timer.schedule(deadline: .now() + Self.selectionPollSeconds,
                       repeating: Self.selectionPollSeconds)
        timer.setEventHandler { [weak self] in self?.pollSelection() }
        timer.resume()
        selectionWatch = timer
    }

    /// One tick. On `selectionQueue`, which is serial, so a read that outran its
    /// interval delays the next one rather than overlapping with it.
    private func pollSelection() {
        stateLock.lock()
        let opened = dictationStartedAt
        stateLock.unlock()
        // The dictation ended between the tick being scheduled and it running.
        guard let opened = opened else { return }

        guard let text = SelectionCapture.readQuiet(), !text.isEmpty else {
            // Nothing highlighted: whatever was settling is abandoned rather than
            // carried across a gap, so `select, deselect, select the same again`
            // has to settle again on its own.
            polledSettling = nil
            return
        }
        guard !polledSeen.contains(text) else { return }
        guard var settling = polledSettling, settling.text == text else {
            polledSettling = (text: text, since: Date(), reads: 1)
            return
        }
        settling.reads += 1
        polledSettling = settling
        guard settling.reads >= Self.selectionSettleReads else { return }

        take(text, firstSeen: settling.since, opened: opened, how: "watched")
    }

    /// **The last read of a dictation, when the microphone closes.**
    ///
    /// The settle rule needs `selectionSettleReads` seconds of a hand that has
    /// stopped, and a highlight made in the last of those would never be
    /// confirmed — which is precisely the moment he selects the thing he has
    /// just finished describing. Victor: *"la finele dictării preiei selecția
    /// activă încă o dată, să nu fi selectat exact pe final"*.
    ///
    /// **No settling here**, deliberately: the drag is over, or he would not
    /// have stopped talking. `polledSeen` still applies, so the highlight that
    /// has been on screen all sentence is not filed a second time.
    ///
    /// **Off the main thread and not waited on.** It is posted to the same
    /// serial queue the ticks run on, so it lands after any read already in
    /// flight, and the transcript it has to beat is a round trip through the
    /// helper — a second at the very least against an AX call measured in
    /// milliseconds. Blocking the main thread for up to the AX timeout at the
    /// instant the microphone closes would be the worse trade: that is the frame
    /// the recording row is being replaced in.
    private func finalSelectionRead(then: (() -> Void)? = nil) {
        selectionQueue.async { [weak self] in
            // `then` is `/test/dictation`'s only way to model the tail of a real
            // dictation: there, the transcript follows the microphone closing by
            // a decode — a second at the very least — while the route hands one
            // over on the spot, so without somewhere to hang the send it would
            // race this read and lose every time.
            defer { if let then = then { DispatchQueue.main.async(execute: then) } }
            guard let self = self, AutoAttach.isOn(.selection) else { return }
            self.stateLock.lock()
            let opened = self.dictationStartedAt
            self.stateLock.unlock()
            guard let opened = opened else { return }
            guard let text = SelectionCapture.readQuiet(), !text.isEmpty else { return }
            guard !self.polledSeen.contains(text) else { return }
            self.take(text, firstSeen: Date(), opened: opened, how: "watched at the close")
        }
    }

    /// File one watched highlight. On `selectionQueue`.
    /// **One full read at the end of a selection drag** — Accessibility, and the
    /// synthetic ⌘C behind it when Accessibility answers nothing.
    ///
    /// This is the half of the watcher that could not be on a timer. `pollSelection`
    /// uses `readQuiet` (Accessibility only) because a ⌘C every second would take
    /// that key off him for the length of a sentence — and Accessibility is
    /// exactly what IntelliJ's editor and WhatsApp do not answer, which is what
    /// he reported: *"Am selectat text în IntelliJ, nu merge. Am selectat text în
    /// WhatsApp, nimic."* Chrome and Terminal answered, which is why it looked
    /// intermittent rather than absent.
    ///
    /// A drag's release is once per selection and the selection is complete by
    /// definition, so the ⌘C is affordable here and the three settling reads are
    /// not needed — the other half of the complaint, that a highlight *"intră
    /// greu, cu întârziere"*.
    ///
    /// **In Replace Wispr too**, on the 2026-09-09 precedent that put the
    /// shutter's probe there: the objection was always to the *automatic* probe
    /// fired with no subject behind it, and a drag he made with his own hand is
    /// as deliberate as a shutter press.
    private func probeSelectionAfterDrag(how: String = "dragged") {
        stateLock.lock()
        let opened = dictationStartedAt
        stateLock.unlock()
        guard let opened = opened else { return }
        // Whichever of this and the watcher's seed reaches the queue first does
        // the per-dictation reset; the other one adds to what it found.
        resetPolledForDictation(opened)
        guard let text = SelectionCapture.read(), !text.isEmpty else { return }
        // `polledSeen` is the watcher's, and it is the right set: a highlight the
        // poll already filed must not arrive twice because he let the button go.
        guard !polledSeen.contains(text) else { return }
        take(text, firstSeen: Date(), opened: opened, how: how)
    }

    /// How long a selection gesture goes on counting as *this* sentence's
    /// subject. Victor asked for five seconds over ten: *"if it's an old
    /// selection, more than let's say ten seconds ago or five seconds ago,
    /// five, then not to pick selection when the dictation starts."*
    private static let recentSelectionSeconds: TimeInterval = 5

    /// **A highlight he made seconds ago is the subject; one left over from
    /// something else is not** (2026-09-18).
    ///
    /// This is a **narrowed** return of the start-of-gesture probe deleted on
    /// 2026-09-16, and the narrowing is the whole of it. That one took whatever
    /// happened to be highlighted, on every dictation, which is why it lasted a
    /// day: *"deseori rămâne selectat textul care nu are treabă cu ce am spus"*.
    /// This one runs only when `HotkeyTap` saw him **select something** inside
    /// the last `recentSelectionSeconds` — a drag, a double-click, a ⇧-arrow or
    /// a ⌘A — so a highlight sitting on screen from a minute ago is still
    /// invisible to the relay, exactly as he asked.
    ///
    /// **The loud read, not the quiet one.** `SelectionCapture.read()` falls to
    /// a synthetic ⌘C where Accessibility answers nothing, which is IntelliJ's
    /// editor, WhatsApp and any Chrome *page* — the 2026-09-14 complaint. The
    /// stamp has already proved he made a selection gesture with his own hand,
    /// which is the same deliberateness the shutter and the drag-release probe
    /// pay that ⌘C under. It costs up to 400 ms of pasteboard wait, on
    /// `selectionQueue` and off the main thread, and nothing waits on it: the
    /// selection is not read again until the envelope is built, seconds later.
    ///
    /// **Every destination, including the caret.** The 2026-09-09 precedent is
    /// the drag probe's: the objection was always to an *automatic* probe with
    /// no subject behind it, never to one behind a gesture he made himself.
    private func probeRecentSelection() {
        guard AutoAttach.isOn(.selection) else {
            Log.info("👁 no selection probe — Auto-attach › Selected Text is off")
            return
        }
        let ago = hotkeys.secondsSinceSelectionGesture
        guard ago <= Self.recentSelectionSeconds else {
            // Silent when it has never happened; the interesting case is a
            // highlight he can see on screen that the relay deliberately did
            // not take, and *"why was my selection not picked up"* has to be
            // answerable from the log.
            if ago.isFinite {
                Log.info("👁 the last selection gesture was "
                         + String(format: "%.0fs", ago) + " ago — too old to be the subject")
            }
            return
        }
        Log.info("👁 he selected something " + String(format: "%.1fs", ago)
                 + " ago — reading it as this sentence's subject")
        selectionQueue.async { [weak self] in
            self?.probeSelectionAfterDrag(how: "selected just before")
        }
    }

    /// Clear the watcher's per-dictation memory **when the sentence changes and
    /// never otherwise**, so it does not matter which of the gesture probe and
    /// the watcher's seed gets to `selectionQueue` first. On `selectionQueue`.
    ///
    /// Until 2026-09-18 the reset *was* `syncSelectionWatch`'s seeding
    /// assignment, and that stopped working the moment something else on this
    /// queue filed a highlight before the watcher armed: the assignment would
    /// drop what the probe had just taken back out of `polledSeen`, and the
    /// watcher would file the same text again three ticks later — with a second
    /// marker, a second line in the envelope and a second chip receipt.
    private func resetPolledForDictation(_ opened: Date?) {
        guard polledSeenFor != opened else { return }
        polledSeenFor = opened
        polledSettling = nil
        polledSeen = []
    }

    private func take(_ text: String, firstSeen: Date, opened: Date, how: String) {
        polledSeen.insert(text)
        polledSettling = nil
        // **Stamped from when it was first seen**, not from now: the settling is
        // the watcher making sure, and a stamp two seconds behind the highlight
        // would put it after the words it belongs to.
        let offset = firstSeen.timeIntervalSince(opened)
        Log.info("👁 selection \(how) at \(Self.stamp(offset)) — \(text.count) chars, taken without a shot")
        fileSelection(text, at: offset, opened: opened, announceOnRepeat: false)
    }

    /// **Accessibility only — the shutter posts nothing into the front app**
    /// (2026-10-16, reverses 2026-08-31). Victor: *"Facă poză și atât … îmi
    /// dispar dialogele, se închid tooltip-urile."* With nothing highlighted the
    /// ⌘C fallback was still a keystroke into the app under his hand, and a key
    /// event closes a tooltip, a popover or a hover menu — the very thing he
    /// was photographing. A Chrome page's highlight now rides *Everything I
    /// Copy* (his own ⌘C, 2026-10-15).
    private func stashExtraSelection(at offset: TimeInterval) {
        stateLock.lock()
        let opened = dictationStartedAt
        stateLock.unlock()
        guard let text = SelectionCapture.readQuiet(), !text.isEmpty else { return }
        fileSelection(text, at: offset, opened: opened, announceOnRepeat: true)
    }

    /// File one highlight against the dictation in flight, and say so on the
    /// chip. Shared by the shutter — which reads with a ⌘C fallback — and by the
    /// watcher, which reads through Accessibility alone.
    ///
    /// `announceOnRepeat` is the one thing the two callers disagree about. A
    /// **press** that found a highlight already carried still deserves the
    /// receipt: he aimed at something and a shutter that says nothing reads as
    /// one that missed. A **poll** that finds the same text has found nothing —
    /// saying so once a second would be a row flickering for the whole sentence
    /// about a highlight that has not changed.
    /// Whether a highlight read now is new to the prompt: anything but the text
    /// of the highlight filed last (the last highlight extra, else the frozen one).
    static func isNovelHighlight(_ text: String, frozen: String?, extras: [SelectionRecord]) -> Bool {
        let last = extras.last { row in
            row.source != typedSource && row.source != clickSource && copiedWindow(row.source) == nil
        }?.text ?? frozen
        return last != text
    }

    private func fileSelection(_ text: String, at offset: TimeInterval, opened: Date?,
                               announceOnRepeat: Bool) {
        // **Read before the lock is taken, never under it.** `WindowContext`
        // hops to the main queue and waits there, and everything that publishes
        // to the chip takes `stateLock` from the main queue — the two together
        // are a deadlock with a highlight on one side of it. The cost of asking
        // for a highlight that turns out to be a repeat is one AX call.
        // Quietly: a highlight in the field he dictates into is routine, not a reach for a prompt.
        if refusesAttachment("👁 the highlight", warn: false) { return }
        let source = WindowContext.describe()
        stateLock.lock()
        // The probe outliving its dictation — the same guard the shutter's ⌘C
        // fallback needs for its own 400ms — a highlight filed against a sentence that is over
        // would be attached to the next one and shown on a chip at rest.
        guard opened != nil, dictationStartedAt == opened else {
            stateLock.unlock()
            Log.info("↪ selection at \(Self.stamp(offset)) — the dictation ended first, dropped")
            return
        }
        // **A repeat is the same text as the highlight filed last — not any
        // highlight already carried** (2026-12-18, Victor: *"if I select A, some
        // text, and then B, and then again A, A should come again into the
        // prompt"*). It compared against the frozen slot too, so A → B → A
        // dropped the second A whenever A was the prompt's first highlight.
        // Typed notes, copies and clicks are not highlights and do not count.
        let novel = Self.isNovelHighlight(text, frozen: pendingSelection, extras: pendingExtraSelections)
        // A dictation that opened with nothing highlighted has an empty frozen
        // slot, and the first thing he highlights mid-sentence belongs *there* —
        // it is the subject, arriving late. Only once that slot is taken does a
        // highlight become an extra.
        let fillsTheBlank = novel && pendingSelection == nil
        // **The marker is reserved here, under the lock that decided the
        // highlight is new** (2026-09-14). Same rule as the shutter's: the
        // number is taken at the gesture rather than read off a list position
        // later, because two highlights a second apart can finish filing in the
        // other order and a number that names the wrong paragraph is worse than
        // no number at all. Nil whenever the marker cannot be said — no source
        // that hears one, past the ceiling — and the highlight then keeps the
        // line under the words it has always had.
        // The gesture's own moment, rebuilt from the offset the caller sampled
        // at it: `opened` is this dictation's zero and `offset` is how far into
        // it he was. A `Date()` here would be the moment the AX read *finished*.
        let at = (opened ?? Date()).addingTimeInterval(offset)
        let marker = novel ? reserveMarkerLocked(.selection, at: at) : nil
        if fillsTheBlank {
            pendingSelection = text
            pendingSelectionAt = offset
            pendingSelectionIn = source
            pendingSelectionMarker = marker
        } else if novel {
            pendingExtraSelections.append((at: offset, text: text, source: source, marker: marker))
        }
        let total = (pendingSelection != nil ? 1 : 0) + pendingExtraSelections.count
        let quotes = quoteCountsLocked()
        stateLock.unlock()

        // **Said into the recogniser's ear, never under the lock.** `mark` waits
        // for a gap in his speech on its own queue; holding `stateLock` across
        // that would put the chip behind a silence that is his to break.
        if let marker = marker { speakMarker(.selection, marker) }

        // **The receipt is not behind `novel`, the filing is.** Three reads are
        // skipped as noise — nothing highlighted, the text the frozen slot
        // already holds, the same text as the last extra — and for two of those
        // the press still *caught* something: he had a highlight on screen and
        // pressed the shutter over it. A shutter that says nothing in that case
        // reads as one that missed, which is exactly the failure the row was
        // added to rule out. So the chip confirms every press that read a
        // selection, and the message still carries each highlight once.
        if novel {
            Log.info("↪ selection at \(Self.stamp(offset)) — \(text.count) chars (\(total) in this dictation)")
        } else if announceOnRepeat {
            Log.info("↪ selection at \(Self.stamp(offset)) — already carried, not filed again")
        }
        guard novel || announceOnRepeat else { return }
        // **Said back, in his own words, for a beat.** The row carries this
        // highlight for the rest of the dictation either way, which answers "is
        // it still there" but not the question he has at the instant he presses:
        // *did this catch the thing I meant?* A picture is taken silently and a
        // selection is read silently, so without the verb the only confirmation
        // that the shutter grabbed the right paragraph arrived in the terminal,
        // a sentence too late to reselect.
        DispatchQueue.main.async { [weak self] in
            self?.overlay.setQuotes(quotes, pulse: .highlight)
        }
        flySelectionIntoChip(.highlight)
    }

    /// **The tally's three quote badges, counted off the envelope** (2026-12-16):
    /// the frozen highlight and every extra by its source — copied, typed, or
    /// a highlight. Under `stateLock`.
    private func quoteCountsLocked() -> RelayWindow.Quotes {
        var q = RelayWindow.Quotes()
        if pendingSelection != nil { q.highlights += 1 }
        for extra in pendingExtraSelections {
            if extra.source == Self.typedSource { q.typed += 1 }
            else if extra.source == Self.clickSource { continue }
            else if Self.copiedWindow(extra.source) != nil { q.copies += 1 }
            else { q.highlights += 1 }
        }
        return q
    }

    /// **The highlight's piece of the screen shrinks into the `“`** (2026-12-16,
    /// `SelectionFlight`). Read where it is now, off main (one AX call, 0.3 s
    /// ceiling); measure it on main, behind the `setSelection` just queued, so
    /// the row is laid out; take its pixels off main; fly on main. No chip, no
    /// flight; none while a film runs (*no other effect is drawn*).
    private func flySelectionIntoChip(_ kind: RelayWindow.QuoteKind) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let ax = SelectionCapture.selectionBounds()
            let drag = self.hotkeys.recentSelectionArea(within: SelectionFlight.dragWindow)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.film == nil, self.overlay.selectionLanding(kind) != nil else { return }
                let screens = NSScreen.screens.map(\.frame)
                let primary = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height
                    ?? NSScreen.screens.first?.frame.height ?? 0
                guard let box = SelectionFlight.source(ax: ax, drag: drag, pointer: NSEvent.mouseLocation,
                                                       screens: screens, primaryHeight: primary),
                      let (display, local) = SelectionFlight.display(for: box) else { return }
                let from = ax != nil ? "its own bounds" : drag != nil ? "the drag" : "the pointer"
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    let picture = SelectionFlight.grab(display, local)
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.film == nil, let target = self.overlay.selectionLanding(kind) else { return }
                        Log.info("“ the highlight flies into the chip from \(from) — \(Int(box.width))×\(Int(box.height)) pt")
                        CaptureFlash.flyIntoChip(picture, from: box, to: target)
                    }
                }
            }
        }
    }

    /// **One clock, two renderings** — and the arithmetic is done once, which is
    /// the half that must never drift.
    ///
    /// `m:ss` on the overlay: the chip and the panel are a few characters wide
    /// beside his cursor and a leading zero there is a column spent on nothing.
    /// `mm:ss` in the envelope, because the envelope already has a clock in it —
    /// `shot-00:05(…)` is the name of every frame it hands over — and a
    /// highlight reading `0:05` beside a frame reading `00:05` is two readings
    /// an agent has to satisfy itself are the same reading.
    ///
    /// The sign is the pick's business: a `−` offset means he pointed at
    /// something just before he started talking, which is the ordinary order.
    private static func clock(_ seconds: Int, pad: Bool) -> String {
        let sign = seconds < 0 ? "−" : ""
        let abs = Swift.abs(seconds)
        return String(format: pad ? "%@%02d:%02d" : "%@%d:%02d", sign, abs / 60, abs % 60)
    }

    /// `m:ss` for the overlay. Negative offsets are clamped here rather than
    /// signed: nothing on the chip is ever about a moment before the dictation.
    private static func stamp(_ offset: TimeInterval) -> String {
        clock(max(0, Int(offset.rounded())), pad: false)
    }

    /// `mm:ss` for the envelope, signed.
    private static func envelopeStamp(_ offset: TimeInterval) -> String {
        clock(Int(offset.rounded()), pad: true)
    }

    /// Mouse 4 while dictating — one more shot for the dictation in
    /// progress, with the cursor recorded so the agent can see what he was
    /// pointing at when he pressed.
    /// **Reserve this picture's marker number and say it into the recogniser's
    /// ear** — see `ShotMarker`.
    ///
    /// Called at the **gesture**, before `screencapture` has run: the marker's
    /// entire value is landing between the word before and the word after, and
    /// a subprocess is a whole clause long. Returns nil — and says nothing —
    /// when there is no dictation to mark, when the source cannot hear an
    /// injected sound (`acceptsAudioMarkers`), or past `maximumIndex`; in every
    /// one of those the picture is still taken, attached and listed by its
    /// offset exactly as before.
    /// **The picture's number, and a cue for it when one can be placed**
    /// (2026-09-19). Two things that used to be one: the number is what the file
    /// is called (`screenshot-3.jpg`) and what the token in the sentence says
    /// (`📸3`), so it is handed out on every press whether or not the recogniser
    /// can tell us where that press fell; the **cue** is the optional half, and
    /// its absence only means the token is listed in the footer instead of
    /// standing where he said it.
    private func reservePicture(at moment: Date,
                                coverage: ScreenCapture.Coverage? = nil) -> Int? {
        stateLock.lock()
        guard dictationInFlight else { stateLock.unlock(); return nil }
        picturesTaken += 1
        let number = picturesTaken
        if let coverage { noteCoverageLocked(number, coverage) }
        let cued = cueLocked(.shot, index: number, at: moment)
        stateLock.unlock()
        if cued { speakMarker(.shot, number) }
        return number
    }

    /// The half of `reserveMarker` that has to run **inside** a decision already
    /// being made under `stateLock` — `fileSelection` works out whether a
    /// highlight is new while holding it, and a marker taken a lock-release
    /// later could be taken by the shutter in between.
    ///
    /// The counter is advanced whether or not the number is usable, so the
    /// eleventh thing of a sentence is silent rather than a second `ten`.
    /// - Precondition: `stateLock` is held.
    // MARK: - Typed into the prompt (🔽 ↓, 2026-10-07)

    /// The `source` a typed row carries in `pendingExtraSelections` — what makes
    /// it render `[typed: "…"]` instead of `[selected: "…"]`.
    static let typedSource = "⌨️ typed"

    /// 🔽 ↓ while a prompt records: the box at the pointer, and what he submits
    /// filed **at the moment of the gesture**, not of the Return.
    private func openTypeIn(at cursor: CGPoint) {
        stateLock.lock()
        let opened = dictationStartedAt
        stateLock.unlock()
        guard listening, let opened else {
            Log.info("⌨️ 🔽 ↓ — no prompt recording, no typing box")
            return
        }
        if refusesAttachment("⌨️ the typing box") { return }
        let moment = Date()
        TypeInBox.show(at: cursor) { [weak self] text in
            self?.fileTyped(text, at: moment, opened: opened)
        }
    }

    /// One typed note against the prompt in flight — a selection's slot and
    /// marker (`fileSelection`'s path minus the Accessibility read), so it lands
    /// inline where the gesture fell, or under the words when it cannot.
    private func fileTyped(_ text: String, at moment: Date, opened: Date) {
        stateLock.lock()
        guard dictationStartedAt == opened else {
            stateLock.unlock()
            Log.info("⌨️ typed \(text.count) chars — that prompt was already sent; dropped")
            overlay.flash("⌨️ Too late — that prompt was already sent", duration: 3)
            return
        }
        let offset = moment.timeIntervalSince(opened)
        let marker = reserveMarkerLocked(.selection, at: moment)
        pendingExtraSelections.append((at: offset, text: text, source: Self.typedSource, marker: marker))
        let quotes = quoteCountsLocked()
        stateLock.unlock()
        if let marker = marker { speakMarker(.selection, marker) }
        Log.info("⌨️ typed at \(Self.stamp(offset)) — \(text.count) chars"
                 + (marker.map { ", marker \($0)" } ?? ", no marker — it goes under the words"))
        // **On the quote row, and it stays** (2026-10-23, Victor: *"vreau să
        // rămână acea tastare ce am tastat cu afișare în rând"*) — a copy's
        // treatment (`📋 …`): the 1.5 s flash took the chip over and then left
        // nothing behind to say the note was attached.
        overlay.setQuotes(quotes, pulse: .typed)
    }

    // MARK: - A wheel click points at the last picture (2026-12-18)

    /// The `source` a click row carries in `pendingExtraSelections`; its `text`
    /// is the token's inside, `📸2👆1204,388`. A selection's slot and marker, so
    /// it lands in the words where the click fell — the typed note's path.
    static let clickSource = "👆 click"

    /// The long envelope's row for `📸n👆x,y` — `AgentRules.text`'s bullet,
    /// for an agent without the rules. Measured: `evals/click-proof/`.
    static let clickLegend = "[📸n👆x,y = a wheel click I made there while speaking — I am pointing at "
        + "what is under that spot; x,y are pixels of 📁/screenshot-n-original.jpg, top-left origin, "
        + "not of the 800px copy: crop the original around it to see it]"

    /// Under `stateLock`. Keeps the newest few prompts' coverage only.
    private func noteCoverageLocked(_ number: Int, _ coverage: ScreenCapture.Coverage) {
        guard let opened = dictationStartedAt else { return }
        frameCoverage[opened, default: [:]][number] = coverage
        if frameCoverage.count > 4, let oldest = frameCoverage.keys.min() {
            frameCoverage[oldest] = nil
        }
    }

    /// **The frame a click points into: the newest picture of this prompt that
    /// shows that spot** (Victor: *"îi spui pe ultima poză făcută, s-a făcut
    /// click acolo"*). Pure, for the tests: `coverage` by picture number.
    static func pointedFrame(_ point: NSPoint,
                             in coverage: [Int: ScreenCapture.Coverage]) -> (number: Int, pixel: CGPoint)? {
        for number in coverage.keys.sorted(by: >) {
            if let px = coverage[number]?.pixel(of: point) { return (number, px) }
        }
        return nil
    }

    /// `HotkeyTap.onPointClick`: a wheel click while a prompt records (Logi mode).
    /// `cgPoint` is the event's (global, top-left of the main display). The click
    /// itself is replayed to the app under it too (2026-12-18 noon).
    private func filePointClick(at cgPoint: CGPoint, moment: Date,
                                done: ((String?) -> Void)? = nil) {
        DispatchQueue.main.async { [weak self] in
            var filed: String?
            defer { done?(filed) }
            guard let self, self.listening, self.film == nil,
                  !self.hotkeys.cleanSentenceOpen else { return }
            let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
            let point = NSPoint(x: cgPoint.x, y: primaryHeight - cgPoint.y)
            // A click on this app's own windows (the chip, a pop-up, the typing
            // box) is using them, not pointing at the screen.
            let hit = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
            if NSApp.windows.contains(where: { $0.windowNumber == hit && $0.isVisible }) { return }

            self.stateLock.lock()
            guard let opened = self.dictationStartedAt, self.dictationInFlight else {
                self.stateLock.unlock(); return
            }
            guard let (number, px) = Self.pointedFrame(point, in: self.frameCoverage[opened] ?? [:]) else {
                self.stateLock.unlock()
                Log.info("👆 click at \(Int(cgPoint.x)),\(Int(cgPoint.y)) — no picture of that screen in this prompt; not attached")
                return
            }
            if let last = self.lastPointClick, last.opened == opened,
               moment.timeIntervalSince(last.when) < Self.pointClickFold,
               hypot(last.at.x - point.x, last.at.y - point.y) < 6 {
                self.stateLock.unlock()
                return
            }
            self.lastPointClick = (opened, point, moment)
            let offset = moment.timeIntervalSince(opened)
            let text = "📸\(number)👆\(Int(px.x)),\(Int(px.y))"
            let marker = self.reserveMarkerLocked(.selection, at: moment)
            self.pendingExtraSelections.append((at: offset, text: text, source: Self.clickSource, marker: marker))
            self.stateLock.unlock()
            filed = text
            if let marker { self.speakMarker(.selection, marker) }
            CaptureFlash.markClick(at: point)
            Log.info("👆 click at \(Self.stamp(offset)) → [\(text)]"
                     + (marker.map { ", marker \($0)" } ?? ", no marker — it goes under the words"))
        }
    }

    // MARK: - Copied while a prompt records (2026-10-15, `AutoAttach.clipboard`)

    /// The `source` a copied row carries — `📋 copied — <window>` — what makes
    /// it render `[copied: "…"]`. The window it was copied in rides after the
    /// dash, so `appName(of:)` still finds the application.
    static let copiedPrefix = "📋 copied"

    static func copiedSource(_ window: String?) -> String {
        window.map { "\(copiedPrefix) — \($0)" } ?? copiedPrefix
    }

    /// The window a copied row was copied in (`""` when unknown); nil for any
    /// row that was not copied.
    static func copiedWindow(_ source: String?) -> String? {
        guard let source, source.hasPrefix(copiedPrefix) else { return nil }
        let rest = source.dropFirst(copiedPrefix.count)
        return rest.hasPrefix(" — ") ? String(rest.dropFirst(3)) : String(rest)
    }

    private var clipboardWatch: DispatchSourceTimer?
    /// The change count already accounted for. On `clipboardQueue` only.
    private var clipboardSeen = -1
    private let clipboardQueue = DispatchQueue(label: "ro.victorrentea.wispr-relay.clipboard")
    private static let clipboardPollSeconds: TimeInterval = 0.25

    /// **Whatever lands on the pasteboard while a prompt records goes with it.**
    /// Victor: *"ori de câte ori apăs ⌘C … să preia din clipboard ceea ce am pus
    /// acolo … am vrut să pun în clipboard un PNG … Dacă copiez în clipboard
    /// ceva, de unde aș copia, să ajungă automat la agent."*
    ///
    /// **The change count, not the ⌘C key**: Chrome's *Copy Image*, a context
    /// menu's *Copy*, a screenshot tool's copy are all copies with no ⌘C behind
    /// them. One integer every 250 ms, only while a prompt's microphone is open
    /// (`syncBorrowedGestures`' `attachable`) — so Wispr's clipboard dance and
    /// the relay's own sentence on the clipboard, both after the close, are
    /// never seen. The relay's own writes (`PasteboardTimeline.lastOwnCount`)
    /// and its selection probe's ⌘C (`SelectionCapture.probedRecently`) are skipped.
    private func syncClipboardWatch(_ on: Bool) {
        guard on != (clipboardWatch != nil) else { return }
        guard on else {
            clipboardWatch?.cancel()
            clipboardWatch = nil
            Log.info("📋 clipboard watcher off")
            return
        }
        Log.info("📋 clipboard watcher on — anything copied goes with the prompt")
        // The baseline first, on the queue the ticks run on: what was on the
        // clipboard before he started talking is not something he copied for it.
        clipboardQueue.async { [weak self] in self?.clipboardSeen = Clipboard.changeCount }
        let timer = DispatchSource.makeTimerSource(queue: clipboardQueue)
        timer.schedule(deadline: .now() + Self.clipboardPollSeconds,
                       repeating: Self.clipboardPollSeconds)
        timer.setEventHandler { [weak self] in self?.pollClipboard() }
        timer.resume()
        clipboardWatch = timer
    }

    /// One tick, on `clipboardQueue`.
    private func pollClipboard() {
        let count = Clipboard.changeCount
        guard count != clipboardSeen else { return }
        clipboardSeen = count
        if count == PasteboardTimeline.lastOwnCount || SelectionCapture.probedRecently {
            Log.info("📋 clipboard moved (\(count)) — the relay's own write or selection probe, not a copy of his")
            return
        }
        stateLock.lock()
        let opened = dictationStartedAt
        stateLock.unlock()
        guard let opened else { return }
        let moment = Date()
        // Never under `stateLock` — it hops to the main queue (`fileSelection`).
        let window = WindowContext.describe()
        guard let item = CopiedItem.read(expecting: count) else {
            Log.info("📋 clipboard moved (\(count)) — nothing readable in it, or it moved again")
            return
        }
        fileCopied(item, at: moment, opened: opened, window: window)
    }

    /// **A plain dictation gathers what he copies too** (2026-10-22, Victor: *"când
    /// fac o dictare curată, să preiei totuși orice clipboard adun"*) — the one
    /// attachment it takes. Plain words still go out alone (`cleanLine`); the
    /// copies ride the sentence the moment it becomes a prompt (⌃P, 🔼 →, 🔼 ↑),
    /// which is what he copies them for. Counted on the chip like a prompt's.
    private func fileCopied(_ item: CopiedItem, at moment: Date, opened: Date, window: String?) {
        switch item {
        case .image(let image, let gif, let fetchGIF):
            fileCopiedImage(image, gif: gif, fetchGIF: fetchGIF, at: moment, opened: opened, window: window)
        case .files(let paths):
            fileCopiedText(paths.joined(separator: "\n"), at: moment, opened: opened, window: window,
                           receipt: paths.count == 1 ? (paths[0] as NSString).lastPathComponent
                                                     : "\(paths.count) files")
        case .text(let text):
            fileCopiedText(text, at: moment, opened: opened, window: window, receipt: nil)
        }
    }

    /// A selection's slot and marker (`fileTyped`'s path), so it lands inline
    /// where he copied it or under the words when it cannot. Text already
    /// carried as a highlight is not filed twice, and the watcher is told it has
    /// seen it, so the highlight he copied is not filed again when it settles.
    private func fileCopiedText(_ text: String, at moment: Date, opened: Date, window: String?,
                                receipt: String?) {
        stateLock.lock()
        guard dictationStartedAt == opened else {
            stateLock.unlock()
            Log.info("📋 copied \(text.count) chars — that prompt was already sent; dropped")
            return
        }
        let offset = moment.timeIntervalSince(opened)
        let carried = pendingSelection == text || pendingExtraSelections.contains { $0.text == text }
        let marker = carried ? nil : reserveMarkerLocked(.selection, at: moment)
        if !carried {
            pendingExtraSelections.append((at: offset, text: text, source: Self.copiedSource(window),
                                           marker: marker))
        }
        stateLock.unlock()
        selectionQueue.async { [weak self] in
            self?.resetPolledForDictation(opened)
            self?.polledSeen.insert(text)
        }
        if carried {
            Log.info("📋 copied at \(Self.stamp(offset)) — \(text.count) chars, already carried as a highlight")
            return
        }
        if let marker { speakMarker(.selection, marker) }
        Log.info("📋 copied at \(Self.stamp(offset)) — \(text.count) chars"
                 + (marker.map { ", marker \($0)" } ?? ", no marker — it goes under the words"))
        // **On the quote row, not a flash** (2026-10-22): a flash takes the chip
        // over and hides the very rows that count what he is gathering; the row
        // keeps the copy, and its yellow pulse is the *something changed*.
        stateLock.lock()
        let quotes = quoteCountsLocked()
        stateLock.unlock()
        DispatchQueue.main.async { [weak self] in
            self?.overlay.setQuotes(quotes, pulse: .copy)
        }
        flySelectionIntoChip(.copy)
    }

    /// The tail of `fileArea`, for an image off the pasteboard: a numbered
    /// picture in the same list (`screenshot-N`, `📸N 📋 copied`), counted on
    /// the chip, flying into it from the pointer.
    /// `fetchGIF`: a GIF to download for the preview, **after** the still is
    /// filed (`CopiedItem.gifPlan`) — it upgrades this same picture when it lands.
    private func fileCopiedImage(_ image: CGImage, gif: Data?, fetchGIF: String?,
                                 at moment: Date, opened: Date, window: String?) {
        guard let number = reservePicture(at: moment) else { return }
        let offset = moment.timeIntervalSince(opened)
        guard let frame = ScreenCapture.fileImage(image, offset: offset, index: number,
                                                  into: Outbox.dictationDir(opened)) else {
            DispatchQueue.main.async { [weak self] in
                self?.overlay.flash("⚠️ The copied image could not be saved")
            }
            return
        }
        let path = frame.path
        // Kept beside the JPEG, so the panel plays it (`AnimatedCopy`).
        if let gif, AnimatedCopy.keep(gif, beside: path) {
            Log.info("📋 copied image \(number) is an animated GIF (\(gif.count / 1024) KB) — the panel plays it")
        }
        stateLock.lock()
        let attaching = dictationInFlight && dictationStartedAt == opened
        shotSizes[path] = frame.size
        shotSources[path] = Self.copiedSource(window)
        if attaching {
            shotMarkerNumbers[path] = number
            pendingShots.append(path)
            pendingShotOffsets.append(offset)
        }
        let count = pendingShots.count
        stateLock.unlock()
        guard attaching else {
            Log.info("📋 copied image \(image.width)x\(image.height) — the prompt ended first; kept on disk only")
            return
        }
        armOrphanFlush()
        Log.info("📋 copied image \(image.width)x\(image.height) attached as 📸\(number) (\(count) picture(s) so far)")
        publishShotCount()
        // The picture is in the prompt already; the GIF, when one comes within
        // `AnimatedCopy.fetch`'s 6 s, only makes the same preview move — off
        // `clipboardQueue`, so the 250 ms poll goes on meanwhile.
        if let fetchGIF {
            DispatchQueue.global(qos: .utility).async { [weak self] in
                guard let data = AnimatedCopy.fetch(fetchGIF) else { return }
                guard AnimatedCopy.upgrade(data, beside: path) else {
                    Log.info("📋 copied image \(number)'s GIF came after its picture was gone — not kept")
                    return
                }
                Log.info("📋 copied image \(number) is an animated GIF (\(data.count / 1024) KB, fetched after filing) — the panel plays it")
                DispatchQueue.main.async { self?.overlay.gifArrived(beside: path) }
            }
        }
        // From a thumbnail-sized box at the pointer: it came from the clipboard,
        // not from a display, so a whole screen shrinking would say the wrong thing.
        let mouse = NSEvent.mouseLocation
        let w: CGFloat = 240, h = w * CGFloat(image.height) / CGFloat(max(image.width, 1))
        flyShotIntoChip(ScreenCapture.handover(for: path),
                        from: CGRect(x: mouse.x - w / 2, y: mouse.y - h / 2, width: w, height: min(h, 400)))
    }

    /// `~/.walkie-talkie/reply-token`, 0600, made once: what `walkie-reply` sends
    /// and `POST /reply` checks.
    static let replyToken: String = {
        let url = Outbox.defaultHome.appendingPathComponent("reply-token")
        if let s = try? String(contentsOf: url, encoding: .utf8),
           !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return s.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let token = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
        FileManager.default.createFile(atPath: url.path, contents: Data(token.utf8),
                                       attributes: [.posixPermissions: 0o600])
        return token
    }()

    private func reserveMarkerLocked(_ kind: ShotMarker.Kind, at moment: Date) -> Int? {
        guard dictationInFlight else { return nil }
        // **Two mechanisms, and a number is only worth reserving if one of them
        // can place it** (2026-09-19). The spoken marker needs a source that can
        // *hear* one; the timestamp needs a source that owns the recording and
        // can therefore say where this moment fell in it. Neither, and there is
        // nothing to reserve — the picture is still taken, still attached, and
        // still listed under the words by its offset, which is the addressing
        // both of these were an optimisation over.
        //
        // The offset is read **here** rather than at delivery because here is
        // where the gesture is: `markerClock` answers for a moment in the recent
        // past, but the recording it is asking about has to still be open.
        let at = ShotMarker.usesTimestamps ? (markerClock?(moment) ?? nil) : nil
        let audible = markMarker != nil
        guard audible || at != nil else { return nil }
        let number = (markersSpoken[kind] ?? 0) + 1
        markersSpoken[kind] = number
        guard number <= ShotMarker.maximumIndex else { return nil }
        if at != nil { _ = cueLocked(kind, index: number, at: moment) }
        return number
    }

    /// File a cue for a number already decided, and say whether one was filed.
    /// Split out of `reserveMarkerLocked` when the picture number stopped being
    /// the marker's to hand out (2026-09-19): the two answer different
    /// questions — *what is this picture called* and *can this press be put
    /// where it happened*.
    @discardableResult
    private func cueLocked(_ kind: ShotMarker.Kind, index: Int, at moment: Date) -> Bool {
        let at = ShotMarker.usesTimestamps ? (markerClock?(moment) ?? nil) : nil
        let audible = markMarker != nil
        guard index <= ShotMarker.maximumIndex else { return false }
        guard let at = at else { return audible }
        markerCues.append(ShotMarker.Cue(kind: kind, index: index, at: at))
        // **The second is logged because it is the number that says whether
        // this works.** Everything else about a timestamp marker is invisible
        // until the transcript comes back: if the offset is wrong the reference
        // simply lands a clause away, which reads like the recogniser's fault
        // and is not. Against the `start` of the words in the same reply, this
        // line is the whole diagnosis.
        Log.info(String(format: "⏱️ marker cue: %@ %d at %.2fs into the recording",
                        kind.rawValue, index, at))
        return true
    }

    /// Say a reserved marker. **Never under `stateLock`** — it is read here, and
    /// the source's own wait for a gap in his speech happens on `ShotMarker`'s
    /// queue behind it.
    private func speakMarker(_ kind: ShotMarker.Kind, _ number: Int) {
        // **The retired half.** A number is now reserved for the timestamp path
        // too, and that path must not put a sound anywhere near his sentence —
        // its whole claim is that the audio is untouched. → `ShotMarker.isEnabled`
        stateLock.lock()
        let mark = markMarker
        stateLock.unlock()
        mark?(kind, number)
    }

    /// **A plain dictation attaches nothing** (2026-10-08) — the one read every
    /// attachment door asks: the shutter, the crop, a highlight, a
    /// film, the typing box. Victor: *"If I am in plain dictation mode, there
    /// shouldn't be possible to take photos … Nor select text … Just plain
    /// dictation mode."* `HotkeyTap.cleanSentenceOpen` is lock-guarded, so any
    /// thread may ask, and it turns false the moment the sentence becomes a
    /// prompt (🔼 →, 🔼 ↑ — `relayPromptOpen`).
    ///
    /// **And it says how to get there** (2026-10-22, Victor: *"dacă fac vreo
    /// mișcare, un gest în timpul dictării curate, care merge doar în timpul
    /// promptării, fleșuiește un warning … cum să pot trece din dictare în
    /// promptare"*) — `warnPlain`, unless `warn` is false.
    private func refusesAttachment(_ what: String, warn: Bool = true) -> Bool {
        guard hotkeys.cleanSentenceOpen else { return false }
        Log.info("\(what) refused — a plain dictation attaches nothing")
        if warn { warnPlain(what) }
        return true
    }

    /// No way from a plain dictation to a prompt since 2026-11-22 — it named ⌃P until then.
    static let plainAttachesNothing = "⚠️ Plain dictation — words only (🔼 starts a prompt)"

    /// The warning, once per `plainWarnGap`: a drag fires a stream of refusals,
    /// and one sentence said once is the whole of it. Any thread.
    func warnPlain(_ what: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let now = CFAbsoluteTimeGetCurrent()
            guard now - self.plainWarnedAt > Self.plainWarnGap else { return }
            self.plainWarnedAt = now
            Log.info("⚠️ \(what) over a plain dictation — flashing how to make it a prompt")
            self.overlay.flash(Self.plainAttachesNothing, duration: 3)
        }
    }
    private var plainWarnedAt: CFAbsoluteTime = 0
    private static let plainWarnGap: CFAbsoluteTime = 3

    /// **⌃P over a plain dictation: it becomes the caret prompt, and the shot is
    /// taken** (2026-10-22) — `HotkeyTap.onPlainToPrompt`. The same turn
    /// `aimAtCaret` makes for a plain sentence that carries attachments: it was
    /// going to the caret, so it stays there, now with 🔼's whole envelope — and
    /// it is one-way, since the shot is an attachment. Main thread.
    private func promotePlainToPrompt(cursor: NSPoint) {
        guard listening, plainToTheHand, !quickAsk else {
            Log.info("💬 ⌃P — the plain sentence ended first; nothing to promote")
            return
        }
        // Auto-bound to a Claude Code tab: it stays headed there, as the prompt
        // 🔼 → would have made of it (2026-10-28).
        if cleanAutoBound {
            cleanAutoBound = false
            hotkeys.ownCleanSentence = false
            syncBorrowedGestures()
            let label = terminal.target?.label ?? "the terminal"
            Log.info("💬 an auto-bound plain dictation became the prompt to \(label) (⌃P) — the shutter follows")
            overlay.flash("💬 Now a prompt — to \(label)", duration: 1.5)
            DispatchQueue.global().async { [weak self] in self?.plusOneShot(cursor: cursor) }
            return
        }
        pasteMode = true
        cleanSentence = false
        // The tap's `ownClean` must go down with it, or right ⌘ ×2 asks
        // `onCleanToggle` to stop a clean sentence that is no longer one — and
        // nothing ends (2026-10-25, the hint audit: `🏁 / ⌘⌘` was a false promise).
        hotkeys.ownCleanSentence = false
        cleanRedirected = false
        submitAfterClean = false
        caretPrompt = true
        overlay.setSpawnDestination("caret", icon: RelayWindow.pinGlyph)
        syncBorrowedGestures()
        Log.info("💬 a plain dictation became the caret prompt (⌃P) — the shutter follows")
        overlay.flash("💬 Now a prompt — at the caret", duration: 1.5)
        DispatchQueue.global().async { [weak self] in self?.plusOneShot(cursor: cursor) }
    }

    /// `quiet`: no flash at the press and no echo after — the whole-display
    /// picture an area film takes beside itself (2026-12-10), while nothing but
    /// the `● REC` may be drawn (`FxHold`).
    private func plusOneShot(cursor: NSPoint, quiet: Bool = false) {
        // **A plain dictation takes no picture, at the start or at the end**
        // (2026-09-23, Victor: *"there is no screenshot in a clean dictation"*).
        // The back click is its stop, not a shutter, already; this closes the
        // other door, ⌃⌥P. Asked of the tap's arm, which is lock-guarded — this
        // runs off the main thread, where `cleanSentence` lives.
        if refusesAttachment("📸 the shutter") { return }
        // Sampled at the gesture, like the cursor and for the same reason: by the
        // time `screencapture` returns, a subprocess later, the moment he pressed
        // at is a second in the past — and a second is a whole sentence.
        let takenAt = Date()
        // Sampled here with the moment and the cursor, not in the background
        // block below: this is the window he pressed the shutter *at*.
        let source = WindowContext.describe()
        // Flash first, capture second — same reason as in `captureContext`: the
        // confirmation should land on the keypress, not on the subprocess.
        if !quiet { CaptureFlash.announce(cursor: cursor, cycleMarker: true) }
        // Beside the flash and for its reason: the confirmation — the one he
        // sees and the one Wispr hears — belongs on the keypress, not on the
        // subprocess.
        let marker = reservePicture(at: takenAt, coverage: ScreenCapture.coverage(at: cursor))

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }

            // Where in the sentence this is, read **before** the capture: the
            // name is built from it, and a dictation that ends while
            // `screencapture` runs would otherwise turn a 1:52 into a timestamp.
            self.stateLock.lock()
            let openNow = self.dictationInFlight
            let startedAt = self.dictationStartedAt
            self.stateLock.unlock()
            let offset = openNow ? takenAt.timeIntervalSince(startedAt ?? takenAt) : nil

            // **Before `screencapture`, for the same reason the cursor is.** The
            // shutter is pressed at a moment, and by the time a subprocess has
            // run and returned, the caret and the highlight it sat in have both
            // moved on. A selection read after the picture would be a selection
            // from after the picture.
            //
            // **Accessibility only since 2026-10-16** — no ⌘C into the app
            // under his hand (`stashExtraSelection`); the two paragraphs below
            // are about the ⌘C that was here until then.
            //
            // **In Replace Wispr too, since 2026-09-09.** It was skipped there,
            // because `SelectionCapture.read` falls back to a synthetic ⌘C and
            // the field under the caret is the one he is dictating *into*. That
            // objection was really about the *automatic* probe, which fires on
            // every press of the wheel with no subject behind it; this one is a
            // deliberate press with a deliberate subject, and it is the only
            // route that sees a highlight in a **Chrome page** at all — which is
            // where the watcher's Accessibility read is blind. ⌘C reads and
            // changes nothing, and the clipboard is put back.
            if let offset = offset { self.stashExtraSelection(at: offset) }

            guard let frame = ScreenCapture.grab(cursor: cursor, offset: offset,
                                                 index: marker,
                                                 into: Outbox.dictationDir(startedAt)) else {
                DispatchQueue.main.async { self.overlay.flash("⚠️ screenshot failed") }
                return
            }
            let path = frame.path

            self.stateLock.lock()
            let attaching = self.dictationInFlight
            self.shotMice[path] = frame.mouse
            self.shotSizes[path] = frame.size
            if let source = source { self.shotSources[path] = source }
            if attaching {
                if let marker = marker { self.shotMarkerNumbers[path] = marker }
                self.pendingShots.append(path)
                self.pendingShotOffsets.append(
                    takenAt.timeIntervalSince(self.dictationStartedAt ?? takenAt))
            }
            let count = self.pendingShots.count
            self.stateLock.unlock()

            // **The shot shown back, 10 pt right and down, over everything**
            // (2026-10-29) — what moves is what it caught (`CaptureFlash.echo`).
            // The original, not the 800 px copy: it lies on the screen pixel for
            // pixel. Replaces the outline that flew into the chip (2026-10-23).
            if !quiet, let source = Self.screenFrame(at: cursor), let picture = CaptureFlash.loadPicture(path) {
                DispatchQueue.main.async { CaptureFlash.echo(picture, over: source) }
            }

            if attaching {
                self.armOrphanFlush()
                Log.info("📸 attached to in-flight dictation (\(count) so far)")
                // No flash and no title override any more: both are panel states,
                // and throwing the panel into the corner is exactly what taking a
                // picture mid-dictation must not do. The `📸 ×N` in the recording
                // row goes up under his cursor instead — the receipt is the number,
                // and the picture flies into it.
                self.publishShotCount()
                return
            }
            // `send` reads main-only state (`panelsComing`, the film): hop first.
            DispatchQueue.main.async { self.send(kind: "screenshot", paths: [path]) }
        }
    }

    // MARK: - The region he dragged out

    /// The words on the selection overlay. **English**, like every other string
    /// this app renders — the chip and everything near it go on a projector in
    /// front of an international room. Victor Mac draws the same overlay in
    /// Romanian, which is exactly why the strings are a parameter of
    /// `CropSelectionStyle` rather than a constant inside the shared module.
    ///
    /// The hint itself is never shown here: it belongs to the flavour that waits
    /// for a drag to start, and this one arrives with one already under way.
    private static var cropStyle: CropSelectionStyle {
        var style = cropStyleShown
        // The filming switch, read at every crop (`AreaContext.readoutsHidden`).
        style.readoutsHidden = AreaContext.readoutsHidden()
        return style
    }

    private static let cropStyleShown = CropSelectionStyle(
        hint: "drag an area  ·  ⌘ move  ·  ⌥ from centre  ·  Esc cancels",
        // Named after the keys and always on the readout, lit only while held
        // — see `CropSelectionStyle.movingSuffix`.
        movingSuffix: "⌘ move",
        centeredSuffix: "⌥ centre",
        // **⇧ mid-drag locks the box and draws where its content should go**
        // (2026-09-24) — see `CropSelectionOverlay.Selection.movedTo`.
        allowsMove: true,
        // ⇧ or one right click (2026-10-07) — both lock the box.
        moveToSuffix: "⇧ / right-click move to",
        // From red to green, a white arrow between (2026-10-15) — the same three
        // colours `AreaContext` draws on the preview's whole-screen thumbnail.
        moveSourceColor: AreaContext.sourceColor,
        moveDestinationColor: AreaContext.destinationColor,
        moveArrowColor: AreaContext.arrowColor)

    /// **The wheel, dragged while he is talking: a region of the screen instead
    /// of the whole display.**
    ///
    /// A dictation's frames are the expensive half of the message — 800px of
    /// handover and a picture the agent has to *look through* before it can read
    /// anything — and most of what is in them is the desk around the answer. The
    /// shutter cannot help with that: it photographs a display because a press
    /// is a moment, not a shape. A drag is a shape, and it is the same hand
    /// already on the same mouse.
    ///
    /// **The dictation keeps running behind it.** Nothing here touches the
    /// microphone, the countdown or the chip: he is still mid-sentence, which is
    /// the whole point — he says *"this bit here"* and drags a box round it
    /// while saying it.
    ///
    /// **There is no red vignette and no cursor mark**, which every other
    /// capture in this app fires. Those exist to say *a picture was taken, and
    /// here is where you were pointing* about something that happened in a
    /// millisecond with nothing on screen to show for it. This one he watched
    /// himself draw, at the pixels he drew it around; a flash lit over them
    /// afterwards would be the same news, later, on top of the thing he framed.
    /// It is the same call Victor made in Victor Mac, where the crop's yellow
    /// border went the same day.
    ///
    /// **The release is the moment, not the press** (2026-11-23, Victor: *"poza
    /// să fie inserată în dictare … la momentul când dau drumul la crop. Când
    /// eliberezi … rotița"*). The token lands in the words where the box was
    /// finished — that is when the picture exists and what he says around it.
    /// `pressedAt` is kept for the log only. Until this day it was the press
    /// (*framing a box is a second or two he should not be charged for*).
    private func areaShot(from anchor: NSPoint, at pressedAt: Date) {
        if refusesAttachment("✂️ the area crop") { return }
        // Sampled with the gesture, like the shutter's: by the time the box is
        // drawn the front window may be one he switched to in order to frame it.
        let source = WindowContext.describe()

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            // **Main, and not the tap thread.** The overlay puts a panel up per
            // screen and sets window frames; the same mistake made in an
            // `ElementPicker` callback took the whole app down with a `SIGTRAP`
            // inside `NSWMWindowCoordinator`.
            // **Hold the desktop effects for the length of the drag** (2026-09-22).
            // A crop is framed over seconds while the room keeps tapping ☕, so
            // unlike every other capture here it can have reactions rain into it
            // between the press and the release. Fire-and-forget, and the far
            // side's hold expires by itself — see `DesktopEffects`.
            DesktopEffects.suspendForCrop()
            // **And the halo and the chip** (2026-09-23): both ride the pointer,
            // which is the corner of the box he is placing. Back at the release,
            // cancel or not.
            self.caretHalo.veiled = true
            self.overlay.veiled = true
            // **And the spawn's folder menu, for good** (2026-10-08, Victor: *"the
            // popup for the new session … should hide immediately rather than
            // waiting for me to hover out of it. Sometimes it gets in the way of
            // my selection"*). A drag means he is framing, not choosing; the
            // folder stays `~/workspace` unless one was already clicked.
            SpawnFolderMenu.hide()
            // **The frame is taken at the press, the overlay goes up after it**
            // (2026-12-13, Victor: *"elemente care apar la hover … dispar"*): the
            // dimming takes the pointer from the app underneath and its hover
            // controls vanish — `ScreenCapture.freeze`. Waited for at most
            // `Self.freezeWait`; a frame later than that is not used (it may
            // already be without the hover), and the release falls back to
            // `screencapture` as before.
            var frozen: CGImage?
            var begun = false
            let begin = {
                guard !begun else { return }
                begun = true
                self.beginAreaOverlay(from: anchor, pressedAt: pressedAt, source: source, frozen: { frozen })
            }
            if let pressedOn = NSScreen.screens.first(where: { NSMouseInRect(anchor, $0.frame, false) }) {
                let asked = CFAbsoluteTimeGetCurrent()
                ScreenCapture.freeze(pressedOn) { image in
                    DispatchQueue.main.async {
                        let ms = Int((CFAbsoluteTimeGetCurrent() - asked) * 1000)
                        if begun {
                            Log.info("✂️ the frame at the press came after the overlay (\(ms) ms) — not used")
                        } else if let image {
                            frozen = image
                            Log.info("✂️ frame frozen at the press in \(ms) ms (\(image.width)x\(image.height)px)")
                        }
                        begin()
                    }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.freezeWait) { begin() }
            } else {
                begin()
            }
        }
    }

    /// How long the overlay waits for the frame at the press (`areaShot`).
    /// A release before the panels is kept 0.5 s by the kit, so this stays well under.
    private static let freezeWait: TimeInterval = 0.3

    /// `areaShot`'s overlay, once the frame at the press is in (or given up on).
    /// `frozen` is read at the release: the frame, if it is the release's screen.
    private func beginAreaOverlay(from anchor: NSPoint, pressedAt: Date, source: String?,
                                  frozen: @escaping () -> CGImage?) {
            CropSelectionOverlay.begin(button: .middle, from: anchor, style: Self.cropStyle) { selection in
                // Both ways out of the drag — a rectangle or a cancel — come
                // through here, which is why the resume sits above the branch.
                DesktopEffects.resume()
                self.caretHalo.veiled = false
                self.overlay.veiled = false
                // 🔽 ↑ ended this drag (`filmTheBoxUnderTheWheel`, 2026-11-22).
                let asFilm = CFAbsoluteTimeGetCurrent() < self.cropEndsAsFilmUntil
                self.cropEndsAsFilmUntil = 0
                // The wheel came up (or the box was dropped): this is the
                // moment the picture belongs to in the words (2026-11-23).
                let takenAt = Date()
                guard let selection = selection else {
                    // Esc, a right-click, or a drag that turned out to be a
                    // twitch. Nothing was filed and nothing is said: he called it
                    // off, and an app reporting his own cancellation back to him
                    // is the tidy-up-announcement `checkAlive` already refuses.
                    Log.info("✂️ area selection cancelled")
                    // …but a film he asked for and did not get is said.
                    if asFilm { self.overlay.flash("🎬 The box was too small to film", duration: 3) }
                    return
                }
                if asFilm {
                    // The film replaces the picture: nothing is filed. One already
                    // running is stopped and kept — this box is the new one.
                    if self.film != nil { self.stopFilm() }
                    self.startFilm(area: selection.rect, on: selection.screen)
                    return
                }
                Log.info(String(format: "✂️ area released %.1f s after the press — placed at the release",
                                takenAt.timeIntervalSince(pressedAt)))
                // The frame at the press, if it is of the screen the box is on.
                let pressedOn = NSScreen.screens.first(where: { NSMouseInRect(anchor, $0.frame, false) })
                let still = pressedOn == selection.screen ? frozen() : nil
                DispatchQueue.global(qos: .userInitiated).async {
                    self.fileArea(selection.rect, on: selection.screen,
                                  takenAt: takenAt, source: source, movedTo: selection.movedTo,
                                  frozen: still)
                }
            }
    }

    /// The tail of `plusOneShot`, for a rectangle instead of a display: name it
    /// by where in the sentence it was taken, attach it to the dictation in
    /// flight, and let the chip count it.
    /// Takes the rectangle and its screen rather than the overlay's `Selection`,
    /// so `POST /test/area` can reach this tail without the crop UI — the
    /// module's struct has no public initialiser, and the two fields are the
    /// whole of what this needs.
    @discardableResult
    private func fileArea(_ rect: NSRect, on screen: NSScreen,
                          takenAt: Date, source: String?, movedTo: NSRect? = nil,
                          frozen: CGImage? = nil) -> String? {
        // A dragged rectangle is a picture in the same list and gets the same
        // marker; the gesture it belongs to is the release, which is here.
        let marker = reservePicture(at: takenAt, coverage: ScreenCapture.coverage(of: screen))
        stateLock.lock()
        let openNow = dictationInFlight
        let startedAt = dictationStartedAt
        stateLock.unlock()
        let offset = openNow ? takenAt.timeIntervalSince(startedAt ?? takenAt) : nil

        guard let frame = ScreenCapture.grabArea(rect, on: screen,
                                                 offset: offset, index: marker,
                                                 into: Outbox.dictationDir(startedAt),
                                                 movedTo: movedTo, frozen: frozen) else {
            DispatchQueue.main.async { self.overlay.flash("⚠️ area capture failed") }
            return nil
        }

        let path = frame.path
        stateLock.lock()
        let attaching = dictationInFlight
        shotAreas[path] = frame.area
        shotSizes[path] = frame.size
        if let source = source { shotSources[path] = source }
        if attaching {
            if let marker = marker { shotMarkerNumbers[path] = marker }
            pendingShots.append(path)
            pendingShotOffsets.append(takenAt.timeIntervalSince(dictationStartedAt ?? takenAt))
        }
        let count = pendingShots.count
        stateLock.unlock()

        guard attaching else {
            // The sentence ended while he was framing. The picture is still
            // worth having on its own — same rule the shutter follows.
            // Called off main; `send` reads main-only state (`panelsComing`, the film).
            DispatchQueue.main.async { self.send(kind: "screenshot", paths: [path]) }
            return path
        }
        armOrphanFlush()
        Log.info("✂️ area attached to in-flight dictation (\(count) picture(s) so far)")
        publishShotCount()
        // The box he framed flies from where he framed it — the display is not
        // what he pointed at, the box is. **With its pixels again** (2026-10-23,
        // Victor: *"nu vreau doar chenarul, ci și poza efectivă care e capturată
        // din crop-ul acela … Să văd ce s-a luat efectiv"*; outline only since
        // 2026-09-24): the cut-out, from the source box — on a move too, since
        // the cut-out is what was taken.
        flyShotIntoChip(ScreenCapture.zoom(for: path) ?? path, from: rect)
        return path
    }

    /// Enough to check the ones he is likely to still be holding in his head:
    /// past two or three the panel is a document rather than a prompt to approve,
    /// and the countdown is running.
    private static let maxExtraSelectionLines = 3

    /// **When each picture was taken**, as m:ss from the moment he started
    /// talking — one stamp per frame, in the order the frames are handed over.
    ///
    /// The count alone answers "did my shots land"; it does not answer the
    /// question he actually has a few seconds later, which is *which* moments he
    /// caught. In a three-minute dictation `📸 ×4` is four indistinguishable
    /// files, while `0:38`, `1:52`, `2:41` written across the frames themselves
    /// is a table of contents — and this panel, with Cancel still running, is the
    /// last instant at which noticing a missing one is free.
    ///
    /// Relative to the dictation, never wall-clock: the shots exist only as parts
    /// of this message, and 15:22:07 says nothing about where in it he was.
    ///
    /// **The context shot gets no stamp**, and an empty string is what says so.
    /// Its `0:00` is the one stamp that carries no information — the automatic
    /// capture is always at zero, by definition — so it stays a bare frame.
    ///
    /// These used to be a line of text above the strip (`0:38 · 1:52 · 2:41`),
    /// which left the reader counting columns to pair a stamp with a frame — and
    /// counting them across a *gap*, since the unstamped context shot is in the
    /// strip and was not in the line. Written **on** the thumbnail there is
    /// nothing to pair: the caption is inside the picture it captions.
    static func shotStamps(_ offsets: [TimeInterval]) -> [String] {
        offsets.map { offset in
            guard offset > 0 else { return "" }
            let s = Int(offset.rounded())
            return String(format: "%d:%02d", s / 60, s % 60)
        }
    }

    /// What to render in the overlay as "this is what the agent got". Returns nil
    /// for messages with no words in them (a bare screenshot), which fall back
    /// to the one-line flash.
    private static func promptPreview(text: String?, selection: String?,
                                      extraSelections: [SelectionRecord] = []) -> String? {
        var parts: [String] = []
        if let text = text, !text.isEmpty { parts.append(text) }
        // **The selection counts as something to show, but is not shown here.**
        // It goes to the panel separately and is drawn above the words, quoted —
        // so this string must not carry it, and must still refuse to return nil
        // for a message that has one. Getting only the first half of that right
        // would send a highlighted-with-no-words message straight out, past the
        // Cancel button that exists for it.
        let hasSelection = !(selection ?? "").isEmpty
        guard !parts.isEmpty || hasSelection else { return nil }
        // Stamped, and after the words rather than before them: the frozen
        // selection is what he was talking *about* and belongs at the top, while
        // these are things he reached for part-way through and read back in the
        // order he reached for them. Cancel is still running while he reads this,
        // which is the only moment noticing a wrong highlight is free.
        for extra in extraSelections.prefix(maxExtraSelectionLines) {
            parts.append("↪ \(stamp(extra.at)) " + extra.text)
        }
        if extraSelections.count > maxExtraSelectionLines {
            parts.append("↪ +\(extraSelections.count - maxExtraSelectionLines) more")
        }
        return parts.joined(separator: "\n")
    }

    /// The ✕ and the menu bar's Quit both end the session. Announce it through the
    /// outbox before quitting so the watching agent learns the overlay is gone
    /// from the queue itself — it is blocked on that file, not on the process, and
    /// would otherwise sit waiting for messages that can no longer come.
    private func endSession(reason: String) {
        // The held prompt goes now, as it always did; the goodbye (and the local
        // model's shutdown) only when the quit gate has nothing to wait for — a
        // sentence it defers for still needs the model, and its row comes before
        // `session_end`. Deferred, `applicationWillTerminate` announces it.
        overlay?.flushHeldPrompt()
        if quitBlockers.isEmpty { announceEnd(reason) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { NSApp.terminate(nil) }
    }

    /// Every deliberate way out goes through here — the ✕, ⌘Q, a Quit sent from
    /// Activity Monitor — and it fires at most once.
    ///
    /// The words travel in `text`, not just in `kind`: the agent is watching a
    /// queue, and "user closed the relay" reads as the instruction it is —
    /// stop watching — where a bare `session_end` has to be interpreted.
    private func announceEnd(_ reason: String) {
        guard !endAnnounced else { return }
        endAnnounced = true
        // Anything still counting down goes out ahead of the goodbye. Quitting is
        // not cancelling — Cancel is a button he presses on purpose — and the
        // outbox writes serially, so it lands in the right order.
        overlay?.flushHeldPrompt()
        // Let the ~2.5 GB go on the way out. It would go anyway — the helper sees
        // EOF on stdin when the relay's pipes close and exits on its own, measured
        // at nine seconds even after a SIGKILL — but nine seconds of a model
        // nobody is using is nine seconds of a laptop that is not his to spend.
        whisperSource.shutDown()
        Log.info("session ended via \(reason)")
        Outbox.send(kind: "session_end", text: "user closed the relay")
    }

    // MARK: - The Dock tile restarts the relay

    /// One restart per click, however many clicks. A double-click on the tile is
    /// two reopen events, and a restart that is already waiting for a sentence
    /// would otherwise queue a second one behind it.
    private var restartAsked = false

    /// **A click on the Dock tile is a restart** (Victor, 2026-09-14) — see
    /// `Relaunch` for why the tile had nothing else to do.
    ///
    /// This is the reopen Apple Event: the Dock sends it on every click at a
    /// running app, and so does `open "/Applications/Walkie Talkie.app"`, which
    /// makes the shape reachable from a desk without touching the mouse. `false`
    /// declines the default behaviour — unminimising windows and taking the
    /// front — because the app is on its way out and a flash of a frontmost
    /// relay is exactly the refocus he asked to be rid of.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard !restartAsked else { return false }
        restartAsked = true
        Log.info("↻ restart asked from the Dock tile")
        restartWhenTheSentenceIsDelivered(announced: false)
        return false
    }

    /// **A dictation in flight is a stop, not a thing to be got past** — the
    /// rule `relay-restart.sh` was written around, in the one place that can see
    /// the sentence rather than a file. A restart mid-sentence throws away audio
    /// he has already spoken, and it is invisible from inside the session the
    /// words were going to.
    ///
    /// So the click waits, and says so once. No ceiling: a sentence ends when
    /// Victor ends it, and the panel holding the prompt is him reading it.
    private func restartWhenTheSentenceIsDelivered(announced: Bool) {
        guard sentenceInFlight else { return restartNow() }
        if !announced {
            Log.info("↻ a dictation is in flight — the restart waits for it to be delivered")
            overlay.flash("↻ restarting after this sentence", duration: 3)
            closeMicrophoneToLeave("the Dock restart")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.restartWhenTheSentenceIsDelivered(announced: true)
        }
    }

    /// Everything between the gesture and the words landing, in one question.
    ///
    /// `listening` is the microphone, `settling` and `phase.isWaitingForWords`
    /// are the recogniser still answering — the six seconds the script sleeps
    /// blind after the marker stops saying `listening`, asked properly — and the
    /// held panel is the prompt on screen with a Send button under it.
    private var sentenceInFlight: Bool { !restartBlockers.isEmpty }

    /// **Why a restart must wait right now, in words — empty means idle**
    /// (2026-09-23). The one definition of *busy* behind the Dock tile's restart,
    /// the deferred quit (`applicationShouldTerminate`) and `GET /test/state.busy`,
    /// which `relay-restart.sh` polls. Victor: *"make sure it's idle before you
    /// restart the app … After the clean insert of the text [and submit], only
    /// then restart."* Every engine's microphone, the recogniser still answering,
    /// a Wispr sentence the firewall is holding, the prompt on screen, a sentence
    /// parked for a bind, and the words still on their way into a terminal or the
    /// caret. The ten quiet seconds after a delivery are the script's, not this.
    var restartBlockers: [String] {
        var why = quitBlockers
        // **Audio staged for Recover** (TL18, 2026-09-26 batch 6): a restart wipes
        // `cancelled/` at launch, and the file is the only copy of that sentence.
        // A restart (the gate, the Dock tile) waits out its five minutes or the
        // Recover; a quit he asks for (`applicationShouldTerminate`) does not.
        if let kept = cancelledAudio {
            let left = max(0, Self.cancelledGrace - Date().timeIntervalSince(kept.at))
            why.append(String(format: "audio staged for Recover (%.0f s left)", left))
        }
        // **Everything else that is a dictation or a transcription, on any
        // engine** (2026-09-28, the 18:39 restart — see `RestartGate`). A restart
        // waits for these; a quit he asks for (`quitBlockers`) does not, so ⌘Q is
        // never held hostage by his own Wispr sentence.
        if fallingBack { why.append("local fallback transcribing") }
        if [parkedSentence, liveSentence].contains(where: { $0.map { !$0.finished } == true }) {
            why.append("a sentence in the queue")
        }
        if overlay?.liveCaption.isOpen ?? false { why.append("live caption open") }
        let engines: [DictationSource] = [elevenSource, elevenLiveSource, whisperSource, wisprSource]
        for engine in engines where engine !== source && engine.isRecording {
            why.append("\(engine.name) microphone open")
        }
        why += RestartGate.wisprReasons(wisprReading(), now: Date().timeIntervalSince1970)
        return why
    }

    /// Wispr Flow's own microphone and its newest History row — what a Wispr
    /// sentence he says on his own leaves behind, now that the relay does not
    /// track those (Q9 step 2). One CoreAudio sample and one 6 ms read.
    private func wisprReading() -> RestartGate.WisprReading {
        let newest = WisprHistory.newest()
        return RestartGate.WisprReading(micOpen: wisprSource.wisprMicOpenNow,
                                        rowId: newest?.rowid, rowStatus: newest?.status,
                                        rowStartedAt: newest?.startedAt)
    }

    /// **The last text this app or Wispr put somewhere** — a delivery, a write
    /// to the clipboard, Wispr's newest finished row (its gesture plus its own
    /// round trip, a lower bound). `GET /test/state.lastInsertAt`.
    private func lastInsertAt() -> Date? {
        deliveryLock.lock()
        let delivered = (lastDeliveryRecord?["at"] as? String).flatMap { Outbox.parseISO($0) }
        deliveryLock.unlock()
        var wispr: Date?
        if let row = WisprHistory.newest(), !RestartGate.wisprBusyStatuses.contains(row.status), row.startedAt > 0 {
            wispr = Date(timeIntervalSince1970: row.startedAt + max(0, row.e2eLatency) / 1000)
        }
        return RestartGate.latest(delivered, PasteboardTimeline.lastOwnWriteAt, wispr)
    }

    /// `restartBlockers` without the Recover staging: what a quit waits for.
    var quitBlockers: [String] {
        var why: [String] = []
        if listening || speculative { why.append("dictating") }
        if source.isRecording { why.append("microphone open") }
        if wisprHearing || wisprSource.capturing { why.append("Wispr sentence") }
        if settling || source.phase.isWaitingForWords { why.append("transcribing") }
        // Q12: an earlier sentence still in flight behind the live one.
        if parkedSentence.map({ !$0.finished }) == true || (!settling && source.answersPending > 0) {
            why.append("an earlier sentence in flight")
        }
        if overlay?.isHoldingPrompt ?? false { why.append("prompt on screen") }
        if !pickWaiting.isEmpty { why.append("waiting for a picked terminal's bind") }
        if deliveriesInFlight > 0 || caretHalo.delivering { why.append("delivering") }
        // A plain sentence waiting for its ✍️ edit has not been pasted yet (review 2026-10-22).
        if DictationEditor.shared.inFlight > 0 { why.append("editing") }
        if spawnsInFlight > 0 { why.append("spawning") }
        if film != nil || !filmsStopping.isEmpty { why.append("filming") }
        return why
    }

    /// Terminal deliveries between the hop off the main thread and their report.
    /// Main thread only.
    private var deliveriesInFlight = 0
    /// Spawns between the launch and the adopted window's bind (TD25). Main only.
    private var spawnsInFlight = 0

    /// Set when a deferred quit is finally let through; the one way past the gate.
    private var quitApproved = false
    private var quitDeferredSince: Date?
    /// Set the moment a quit is under way — see `describeState`.
    private(set) var terminating = false

    /// **A quit mid-sentence waits for the sentence** — see `QuitGate` for why this
    /// refuses and retries rather than answering `.terminateLater`.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if quitApproved || QuitGate.disabled { QuitGate.armHardExit(); return .terminateNow }
        let why = quitBlockers
        let waited = quitDeferredSince.map { Date().timeIntervalSince($0) }
        if case .go(let reason) = QuitGate.verdict(blockers: why, waited: waited, askedAgain: true) {
            if !reason.isEmpty { Log.error("quit: \(reason) — quitting now") }
            quitApproved = true
            QuitGate.clearMarker()
            QuitGate.armHardExit()
            return .terminateNow
        }
        if quitDeferredSince == nil {
            quitDeferredSince = Date()
            Log.info("⏳ quit deferred — \(why.joined(separator: ", ")); it goes once the words have landed (a second Quit goes at once)")
            overlay.flash("↻ quitting after this sentence — Quit again to leave now", duration: 3)
            closeMicrophoneToLeave("the quit")
            quitWhenIdle()
        }
        return .terminateCancel
    }

    /// **Asking to leave mid-sentence ends the sentence** (2026-10-09). Waiting
    /// for the words to land is right for words already on their way, and
    /// wrong for a microphone still open: nothing lands until something closes
    /// it. 19:30 that day — a prompt nothing on the keyboard could stop, a Quit
    /// and a Dock restart both waiting on it (the quit's ceiling is ten
    /// minutes), and a Force Quit that lost the sentence. Closed the ordinary
    /// way, so the words are delivered where they were going, then it leaves.
    private func closeMicrophoneToLeave(_ who: String) {
        guard listening || source.isRecording else { return }
        Log.info("⏹ \(who) with the microphone open — ending the sentence so its words can land")
        endDictation()
    }

    private func quitWhenIdle() {
        QuitGate.touchMarker()
        guard !quitApproved else { return }   // a second ask already let it through
        let why = quitBlockers
        let waited = Date().timeIntervalSince(quitDeferredSince ?? Date())
        guard QuitGate.verdict(blockers: why, waited: waited, askedAgain: false) != .wait else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.quitWhenIdle() }
            return
        }
        if !why.isEmpty {
            Log.error("quit deferred \(Int(waited)) s and still \(why.joined(separator: ", ")) — quitting anyway")
        } else {
            Log.info("⏳ the sentence landed after \(Int(waited)) s — quitting now")
        }
        quitApproved = true
        QuitGate.clearMarker()
        NSApp.terminate(nil)
    }

    /// **SIGTERM is a quit, not a death** (2026-09-23): a `pkill` from any
    /// script goes through `applicationShouldTerminate` like ⌘Q, so it too waits
    /// for a sentence in flight. SIGKILL (Force Quit, `kill -9`) is untouched and
    /// is the escape hatch for a hung app. Same shape as the SIGUSR1 snapshot.
    private var terminateSignal: DispatchSourceSignal?
    private func routeSIGTERMThroughQuit() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { [weak self] in
            Log.info("SIGTERM — treated as Quit")
            if self?.quitBlockers.isEmpty ?? true { self?.terminating = true }
            NSApp.terminate(nil)
        }
        source.resume()
        terminateSignal = source
    }

    private func restartNow() {
        // Read before anything stands this instance down: `bound-tty` is cleared
        // at quit *and* at launch, so the tty has to travel out of band.
        let tty = terminal.target?.restoreRecord
        Relaunch.stashBinding(tty: tty)
        Log.info(tty.map { "↻ restarting — the binding to \($0) travels with it" }
                 ?? "↻ restarting — nothing bound to put back")
        overlay.flash("↻ restarting…", duration: 2)
        // A beat, so the flash is drawn before the replacement arrives to knock:
        // the newcomer's `SingleInstance.enforce()` is what actually ends this
        // process, and it is about a second away.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard Relaunch.start() else {
                // Nothing was launched, so nothing will replace this instance —
                // let the tile work again rather than leaving a relay that has
                // quietly stopped answering its own Dock icon.
                self?.restartAsked = false
                self?.overlay.flash("⚠️ could not restart — quit and start it by hand", duration: 5)
                return
            }
        }
    }

    /// **Put the binding back, in the instance that has just come up.**
    ///
    /// The same route the restart script takes (`POST /bind {"tty"}`) and the
    /// same discipline: no toggle, no bind flight, no flash and no `wakePointer`
    /// — this is a binding being *restored*, not a gesture pointing at the window
    /// in front, and at the end of a restart the frontmost window is whatever he
    /// was looking at meanwhile.
    ///
    /// Retried, because `bind(tty:)` is several `osascript` round trips into a
    /// Terminal that may still be answering the launch it has just been through;
    /// three attempts a second apart, and then it says so on the overlay rather
    /// than leaving him to discover it by talking into a void.
    private func restoreBinding(tty: String, attempt: Int = 1) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            // `tty` is a `Target.restoreRecord`: `ttysNNN`, `ttysNNN %N` for a
            // tmux pane (TD13), and `owner=PID@START` on a second line for a
            // Terminal.app tab (TD21) — a file from before either is just the tty.
            let parts = tty.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)
            let pane = parts.dropFirst().first { $0.hasPrefix("%") }
            let owner = parts.dropFirst().first { $0.hasPrefix("owner=") }.flatMap(TerminalBinding.TTYOwner.init(token:))
            if let bound = self.terminal.bind(tty: parts.first ?? tty, pane: pane, owner: owner) {
                Log.info("📍 re-bound to \(bound.address) after the restart")
                // Not deliberate — a restore is not a gesture (TD5, TD6).
                DispatchQueue.main.async { [weak self] in self?.showBound(bound, deliberate: false) }
                return
            }
            guard attempt < 3 else {
                Log.error("could not re-bind to \(tty) after the restart — bind it by hand (⌘⌃B)")
                DispatchQueue.main.async { [weak self] in
                    self?.overlay.flash("⚠️ no terminal on \(tty) — ⌘⌃B to bind", duration: 6)
                }
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                self?.restoreBinding(tty: tty, attempt: attempt + 1)
            }
        }
    }

    /// Catches the quit routes the ✕ does not: ⌘Q, and the Apple Event a newly
    /// launched instance sends to its predecessor.
    ///
    /// Which is exactly why it consults the replacement marker first. Restarting
    /// the relay kills the old one, and reporting *that* as "user closed the
    /// overlay" would tell the agent to stop watching at the very moment Victor
    /// asked for a fresh session — the one failure mode worth writing code to
    /// avoid, since it is silent and he would only notice by talking into a void.
    func applicationWillTerminate(_ notification: Notification) {
        terminating = true
        if !quickThread.isEmpty { saveQuickThread(shown: ReplyPanel.quickShown) }
        WakeWord.shared.stop()
        VoiceDialog.shared.stop(why: "quitting")
        DjiButton.release()
        // A marker outliving the process would put a microphone on a status line
        // with nothing behind it — see `Outbox.publishBound`.
        //
        // **Except when a restart is replacing this instance** (2026-09-26, TD12):
        // then the file is the binding *at quit*, read by `relay-restart.sh` once
        // this process is gone and cleared by the instance that comes up. It was
        // read before the SIGTERM, so a bind made while the quit was deferred
        // (a sentence finishing) was restored as the binding before it.
        Outbox.publishBound(tty: SingleInstance.beingReplaced() ? terminal.target?.restoreRecord : nil)
        guard !SingleInstance.beingReplaced() else {
            // The device stays on: the instance coming up turns it on anyway, and
            // an off/on blip would bounce Wispr to its next microphone and back.
            Log.info("terminating to make way for a new instance — no session_end")
            return
        }
        FromWalkieDevice.set(false, reason: "app terminate")
        announceEnd("app terminate")
    }

    private func send(kind: String, text: String? = nil, paths: [String] = [], app: String? = nil,
                      latched: Latch? = nil) {
        // **The outbox is not written either.** It used to be, on the grounds
        // that an agent might be watching the queue without a binding — the
        // `/relay` skill's original mode. Victor settled it on 2026-08-27: with
        // the app running from login, that meant every sentence he spoke all day
        // was being filed for a watcher that mostly is not there. Unbound now
        // means inert, and `/relay` gets its destination by binding like
        // everything else. `session_end` is unaffected: it goes to `Outbox`
        // directly, not through here.
        // Taken here and cleared here, so the flag never outlives the dictation
        // that set it: from this point the destination travels on the `Message`.
        //
        // **Only a dictation may claim it.** `flushOrphaned` comes through here
        // with a bag of screenshots when no transcript arrived — and, since its
        // timer is armed at the start of the dictation rather than at the end of
        // it, also in the middle of a sentence that has run past two minutes. A
        // spawn consumed there would open a session holding nothing but pictures
        // and leave the words that were still being spoken with nowhere to go.
        let spawn = spawnPending && kind == "dictation"
        // Taken and cleared in the same breath as the flag it belongs to — from
        // here the folder travels on the `Message`. Nil is the default it has
        // always had, so a dictation that never saw the menu is unchanged.
        let directory = spawnFolder ?? Self.spawnDirectory
        // Taken and cleared with the flags beside them, and for their reason: the
        // route the words arrived by belongs to *this* sentence, and the panel
        // holds it for seconds.
        let via = pendingVia ?? "test"
        let engine = pendingEngine ?? ""
        let heard = pendingHeard
        let deliveryKind = pendingDeliveryKind ?? .route
        let affect = kind == "dictation" ? pendingAffect : nil
        // **The recipient: the one latched at the close, else the binding now**
        // — see `Message.target`. A sentence with no close behind it (the test
        // route, a screenshot) is addressed here, before the panel's seconds.
        let target = latched.map { $0.target } ?? terminal.target
        // 🧠 Taken with the destination it is for; a caret prompt has no session to switch.
        let pick = kind == "dictation" ? modelPick : nil
        if kind == "dictation", modelPick != nil || sessionModel != nil {
            if Thread.isMainThread { modelPick = nil; sessionModel = nil }
            else { DispatchQueue.main.async { self.modelPick = nil; self.sessionModel = nil } }
        }
        // ⚡ The same: the earlier questions are this sentence's.
        let earlier = kind == "dictation" ? carriedQuestions : []
        if !carriedQuestions.isEmpty, kind == "dictation" {
            if Thread.isMainThread { carriedQuestions = [] } else { DispatchQueue.main.async { self.carriedQuestions = [] } }
        }
        // 🛑 The same: the mark is this sentence's, for a terminal only.
        let cutsIn = kind == "dictation" && interrupt
        let cutsInAsked = cutsIn && interruptTouched
        if kind == "dictation", interrupt || interruptTouched {
            if Thread.isMainThread { interrupt = false; interruptTouched = false }
            else { DispatchQueue.main.async { self.interrupt = false; self.interruptTouched = false } }
        }
        if kind == "dictation" { spawnPending = false; spawnFolder = nil
                                 pendingVia = nil; pendingEngine = nil; pendingHeard = nil
                                 pendingDeliveryKind = nil; pendingAffect = nil }
        // **A dictation is never dropped here for want of a binding**: it is
        // built, shown and read exactly as a bound one is, and `commit` gives it
        // its ending (`keepUndelivered` when nothing is bound — 2026-11-22).
        // Everything else here still is — `session_start`, `session_end` and
        // a bare screenshot are addressed to a watcher of the outbox, and an
        // outbox with nothing bound is the one thing the 2026-08-27 rule was
        // actually protecting.
        guard isBound || spawn || kind == "dictation" else {
            Log.info("unbound — dropped \(kind)")
            return
        }
        stateLock.lock()
        let selectionSubject = pendingSelection
        let selectionAt = pendingSelectionAt
        let selectionIn = pendingSelectionIn
        let selectionMarker = pendingSelectionMarker
        // Taken with the highlights it talks about, and cleared with them: which
        // markers landed in the words is a fact about **this** sentence, and the
        // words have already been rewritten by the time we get here (`deliver`).
        let inlinedShots = shotMarkersInlined
        let inlined = selectionMarkersInlined
        // The frozen highlight, when it went in front of the words instead.
        let frozenInlined = frozenSelectionInlined
        // Inline *or* listed, never both — the highlight's own rule.
        let selection = frozenInlined ? nil : selectionSubject
        shotMarkersInlined = []
        selectionMarkersInlined = []
        frozenSelectionInlined = false
        pendingSelection = nil
        pendingSelectionAt = nil
        pendingSelectionIn = nil
        pendingSelectionMarker = nil
        let extraSelections = pendingExtraSelections
        pendingExtraSelections = []
        let sources = shotSources
        let mice = shotMice, areas = shotAreas, sizes = shotSizes
        shotSources = [:]
        shotMice = [:]
        shotAreas = [:]
        shotSizes = [:]
        picturesTaken = 0
        let markerNumbers = shotMarkerNumbers
        shotMarkerNumbers = [:]
        markersSpoken = [:]
        markerCues = []
        shotMarkersInlined = []
        selectionMarkersInlined = []
        frozenSelectionInlined = false
        var attached = paths
        var screen: String?
        // The context shot is the first picture and it was taken at 0:00 — he took
        // it by starting to talk. Counting from `pendingScreen` rather than from
        // `attached` is what keeps this total agreeing with the `📸 ×N` he watched
        // go up while he was speaking, which does include it.
        var offsets: [TimeInterval] = []
        if kind == "dictation" {
            attached += pendingShots
            screen = pendingScreen
            offsets = (pendingScreen != nil ? [0] : []) + pendingShotOffsets
            pendingShots = []
            pendingShotOffsets = []
            dictationStartedAt = nil
            pendingScreen = nil
            dictationInFlight = false
            contextShotPending = false
        }
        stateLock.unlock()

        // A parked sentence's delivery (Q12) leaves the live one's chip rows alone.
        let bg = answeringInBackground
        // Taken now, not in the hop below: by then a parked sentence's fields
        // (Q12) are the live one's again.
        let warningNow = pendingPromptWarning

        if kind == "dictation", !bg {
            DispatchQueue.main.async { [weak self] in self?.orphanFlush?.cancel() }
        }

        let message = Message(kind: kind, text: text, selection: selection,
                              selectionAt: selectionAt, selectionSource: selectionIn,
                              selectionMarker: selectionMarker,
                              extraSelections: extraSelections,
                              inlinedShots: inlinedShots,
                              inlinedSelections: inlined,
                              paths: attached, screen: screen, films: takeFilms(),
                              shotOffsets: offsets,
                              mice: mice, areas: areas, sizes: sizes, sources: sources,
                              shotNumbers: markerNumbers,
                              app: app, spawn: spawn,
                              directory: directory, via: via, engine: engine,
                              mic: Self.mic(inHeard: heard),
                              deliveryKind: deliveryKind, target: spawn ? nil : target,
                              affect: affect, modelPick: pick,
                              interrupt: cutsIn && !spawn && target != nil,
                              interruptAsked: cutsInAsked,
                              earlier: earlier)

        // Show what is about to go out — selection included, since that is part
        // of the prompt the agent receives, not a separate thing.
        let shown = Self.promptPreview(text: text, selection: selection,
                                       extraSelections: extraSelections)

        // A panel is coming in the hop below: counted now, so an answer run in
        // the same turn waits for it (Q12 — one panel at a time, in order).
        if shown != nil { panelsComing += 1 }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if shown != nil { self.panelsComing -= 1 }
            if !bg { self.overlay.clearSelection() }

            // Nothing to read is nothing to cancel: a bare screenshot goes
            // straight out, and so does the goodbye.
            guard let shown = shown else {
                if !bg { self.pendingPromptWarning = nil }
                self.commit(message)
                if kind == "dictation" {
                    // `offsets`, not `attached`: same total the recording row was
                    // showing a second ago, context shot included.
                    self.overlay.flash(offsets.isEmpty ? "🎙️ sent" : "🎙️ sent + \(offsets.count) 📸")
                }
                return
            }

            let warning = warningNow
            if !bg { self.pendingPromptWarning = nil }
            let words = shown.split(whereSeparator: { $0.isWhitespace }).count
            // **Autosend is a flash, not a shorter countdown.** The hold is
            // normally scaled to how much there is to read, because the panel is
            // there to be read *before* deciding; with the decision taken in
            // advance there is nothing to scale to, and what is left is a receipt
            // — long enough to see that something went, short enough not to be a
            // window opening over his work.
            let hold = self.autosend ? Self.autosendHold
                     : min(max(Self.minHold, Double(words) / 3.0), Self.maxHold)
            // Oldest first, context frame included — it is picture one of the
            // enumeration far more often than it is a spare, and a strip that
            // skipped it would disagree with the count in the row above.
            let frames = ([screen] + attached).compactMap { $0 }
            // Aligned with `frames` by construction: `offsets` is built from the
            // same `pendingScreen` + `pendingShots` in the same order, a few lines
            // up, which is what lets the panel write each stamp on its own frame.
            let stamps = Self.shotStamps(offsets)
            // The picture each `[📸N…]` token in the words stands for, for the
            // panel to draw in place (2026-10-07): the cut-out of an area, the
            // agent's 800 px copy of anything else.
            var inlineShots: [Int: String] = [:]
            // And for a ✂️ area, the whole frame it was cut from (2026-10-15) —
            // the panel draws it greyed beside the cut-out (`AreaContext`).
            var inlineFrames: [Int: (path: String, pixels: CGSize)] = [:]
            // And where the pointer was on each whole frame, as a fraction of
            // it — the panel puts a yellow dot there instead of printing the
            // pixels (2026-10-17). Not an area: its picture is the cut-out.
            var pointers: [Int: CGPoint] = [:]
            for path in frames {
                guard let n = ScreenCapture.number(of: path) else { continue }
                inlineShots[n] = ScreenCapture.zoom(for: path) ?? ScreenCapture.handover(for: path)
                if ScreenCapture.isArea(path), let pixels = ScreenCapture.pixelSize(of: URL(fileURLWithPath: path)) {
                    inlineFrames[n] = (ScreenCapture.handover(for: path), pixels)
                }
                if areas[path] == nil, let mouse = mice[path], let size = sizes[path],
                   size.width > 0, size.height > 0 {
                    pointers[n] = CGPoint(x: mouse.x / size.width, y: mouse.y / size.height)
                }
            }
            // 📸0's dot went missing once (2026-10-23) with no trace of why.
            if let first = screen, pointers[0] == nil {
                Log.info("🖼️ 📸0 has no pointer for the panel's dot — mouse \(mice[first].map { "\($0)" } ?? "nil"), size \(sizes[first].map { "\($0)" } ?? "nil")")
            }
            if self.overlay.showSentPrompt(shown, hold: hold, shots: frames,
                                           stamps: stamps,
                                           selection: selection,
                                           // What he said, apart from what the
                                           // preview adds to it — the panel needs
                                           // the seam to know what is editable.
                                           words: text, warning: warning,
                                           heard: kind == "dictation" ? heard : nil,
                                           inlineShots: inlineShots,
                                           inlineFrames: inlineFrames,
                                           pointers: pointers,
                                           films: message.films.compactMap { f in
                                               f.poster.map { (poster: $0.path, seconds: f.duration, frames: f.frames.count) }
                                           },
                                           buttons: !self.autosend,
                                           // Consumed above, so the panel is told
                                           // rather than left to re-derive it —
                                           // the folder too, for its first line.
                                           spawnFolder: spawn ? (directory as NSString).lastPathComponent : nil) {
                self.held = message
                self.hotkeys.promptHeld = true
                // **The effect flies into the panel and stays over it,
                // see-through, until it goes** (2026-10-07) — `CaretHalo.dock`.
                if FxHold.why(battery: BatteryFx.holdsEffects, filming: self.film != nil) == nil { self.caretHalo.dock { [weak self] in self?.overlay.sentPromptFrame } }
            } else {
                self.commit(message)
            }
        }
    }

    /// The only route to the outbox — and therefore the only place the bound
    /// terminal has to be taught about. Everything else builds a `Message` and
    /// hands it here, eventually or never; Cancel is still the thing that means
    /// neither happens.
    ///
    /// **The outbox is written whether or not a terminal is bound**, and that is
    /// deliberate. It is the log of what Victor said — the record that outlives
    /// the session, the thing to read when a delivery went somewhere surprising
    /// — and a binding is a second destination, not a replacement for the first.
    /// It also means an agent watching the queue the old way keeps working while
    /// the same words are being typed at another one.
    ///
    /// `session_end` is the exception: it is addressed to a watcher, and there
    /// is nothing for a terminal to do with "the user closed the relay".
    /// What ⌘⇧P pastes: the last dictation that actually went out — **the whole
    /// line the terminal got**, not just the words.
    ///
    /// It was the words alone until 2026-09-04, on the argument that the
    /// envelope — `📸 ×2 0:38`, the quoted selection, the picked selectors, the
    /// paths of the frames — is addressed to an agent and is noise in a commit
    /// message. Victor reversed it: *"paste the whole text with all the image
    /// references and everything"*. The argument was about the wrong caret. The
    /// place this lands is overwhelmingly **another agent** — a second session, a
    /// web chat, an editor's assistant — and there the screenshots and the
    /// highlight are the half that cannot be retyped, while a stray `📸 ×2` in a
    /// commit message is a word to delete.
    ///
    /// **Replace Wispr still pastes the words**, and that is not an exception to
    /// the rule but the rule itself: that mode builds no envelope at all, so the
    /// words *are* the whole message. `pasteText` sets this for it.
    ///
    /// Set at `commit`, so a cancelled prompt does not overwrite the last thing
    /// that did go out, and after the edit has been folded in — the corrected
    /// words are the ones that were sent.
    private var lastDictation: String?

    /// **The newest sentence in the log, read once and remembered** — the answer
    /// to *what does `⌘⇧P` paste when this process has not heard one yet*.
    ///
    /// Victor, 2026-09-22: *"în prompt history apar elemente, dar «paste last
    /// prompt» e dezabilitat. Nu prea are sens asta, nu?"* — and it does not:
    /// `lastDictation` lives in memory and is born nil, so every relaunch (a
    /// Dock click, `relay-restart.sh`, a rebuild) greyed the row out while the
    /// submenu three pixels above it listed twelve sentences the key would
    /// happily have pasted. The row and the list were reading two different
    /// stores and only one of them survives a restart.
    ///
    /// **Read lazily and at most once a run.** `MessageLog.recent()` parses the
    /// whole outbox — two megabytes today, and it grows forever — and this is
    /// asked at every menu open. It is only ever consulted while `lastDictation`
    /// is still nil, which is to say until the first sentence of the run, so the
    /// parse happens on the first menu open after a launch and never again.
    ///
    /// **A caret sentence writes no outbox line** (*When the outbox is
    /// written*), so this cannot see one — which is honest rather than a gap:
    /// what it restores is the last sentence that was *sent somewhere*, the same
    /// set the history submenu lists, and the two now agree by construction.
    private var loggedDictation: String?
    private var loggedDictationRead = false

    /// What `⌘⇧P` would paste right now: this run's last sentence, else the
    /// log's. The one question both the key and the menu row's enabled state
    /// ask, asked in one place so they cannot disagree again.
    private var pastableDictation: String? {
        if let text = lastDictation, !text.isEmpty { return text }
        if !loggedDictationRead {
            loggedDictationRead = true
            loggedDictation = MessageLog.recent()
                .first { !$0.text.isEmpty }
                .map { MessageLog.envelope($0) }
        }
        return loggedDictation.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// **How the last sentence was delivered, and where it went** — the object
    /// `GET /test/state` answers under `lastDelivery`, and the same one written
    /// into the outbox line's `delivery` field.
    ///
    /// It is kept for the deliveries that write no outbox line at all, which is
    /// the half the log was worst at: a caret paste, a sentence Wispr had
    /// already inserted (`.alreadyInserted`), one it inserted somewhere else
    /// (`.insertedElsewhere`), and a prompt that reached nobody
    /// (`undelivered`). On 2026-09-13 the words went into Word and into a Terminal that
    /// was merely in front, and neither left a line anywhere.
    ///
    /// Written on the main thread, read on the listener queue, hence the lock.
    private let deliveryLock = NSLock()
    private var lastDeliveryRecord: [String: Any]?
    /// The engine that wrote the last delivered sentence, for `StatusItem.lastEngineUsed`.
    private var lastEngineUsed: String?
    /// The sentence being delivered had a sign-off cut (`DictationResult.stockCut`);
    /// its landing says so. Under `deliveryLock`.
    private var pendingStockCut: String?

    @discardableResult
    private func recordDelivery(via: String, engine: String = "", kind: DictationDelivery, to: String) -> [String: Any] {
        let obj: [String: Any] = ["via": via, "kind": Self.deliveryName(kind),
                                  "to": to, "at": Outbox.iso(Date())]
        deliveryLock.lock()
        lastDeliveryRecord = obj
        // **The menu's `Last used:` row** (2026-10-29, Victor: *"vreau să văd în
        // meniu Last used ce engine a fost folosit la ultima dictare sau
        // promptare"*) — the route the words came by, the panel's `Engine:` row,
        // so a fallback or ⌘⌃X says so where the Engine setting would not.
        lastEngineUsed = Self.engineName(via: via, engineLabel: engine)
        let stockCut = to == Self.undelivered ? nil : pendingStockCut
        if to != Self.undelivered { pendingStockCut = nil }
        deliveryLock.unlock()
        Log.info("📦 delivery: \(via) → \(to) (\(Self.deliveryName(kind)))")
        // 📨 The sentence left — a swoop, at the caret only (2026-12-02, `SentSound`).
        if to == "caret", via != "test" { SentSound.play(to: to) }
        // **A made-up sign-off was cut off the end** (2026-11-12) — said over the
        // fallback's notice: it is the one that changed the words.
        if let stockCut {
            let notice = TranscriptGuard.stockCutNotice(stockCut)
            DispatchQueue.main.async { [weak self] in self?.overlay.flash(notice, duration: 3) }
            return obj
        }
        // **The local model stood in — said once the words have landed**
        // (2026-10-16, Victor: *"the tooltip should display that thing for 2 or 3
        // seconds … If something else like Wispr was selected, fall back to local
        // mode. I want to know that."*). Here because every route records its
        // landing here — caret, bound terminal, spawn, ⚡ — and a caret sentence
        // has no panel to carry the `Engine:` row. Not for an undelivered one: its
        // own flash says where the prompt is. Hopped, so it
        // lands after the `🎙️ sent` flash of the same turn instead of under it.
        if to != Self.undelivered, let notice = Self.localNotice(via: via) {
            DispatchQueue.main.async { [weak self] in self?.overlay.flash(notice, duration: 3) }
        }
        return obj
    }

    /// The chip's flash when the local model was unsure of a plain sentence's words
    /// (2026-12-04; the 🎤 pasted after them until then), and how long it stands.
    static let misheardNotice = "🤷 Misheard? ⚠️"
    static let misheardSeconds: TimeInterval = 2

    /// The chip's flash when the local model wrote a sentence another engine
    /// was picked for — nil when the Engine itself answered. No engine's name
    /// (the 2026-10-06 rule: *"only the icon"*).
    static func localNotice(via: String) -> String? {
        switch via {
        case "local-fallback", "local-auto": return "💻 Fell back to local"
        case "local-forced": return "💻 Used local"
        case TranscriptGuard.via, TranscriptGuard.scribeVia: return TranscriptGuard.notice
        default: return nil
        }
    }

    private static func deliveryName(_ d: DictationDelivery) -> String {
        switch d {
        case .route:             return "route"
        case .alreadyInserted:   return "alreadyInserted"
        case .insertedElsewhere: return "insertedElsewhere"
        }
    }

    /// **Where a sentence is going, in the one spelling the `delivery` field
    /// uses.** Asked at the moment of delivery, never remembered — the same rule
    /// the send flight runs on.
    private func destinationLabel(atCaret: Bool, spawn: Bool = false,
                                  directory: String? = nil) -> String {
        if atCaret { return "caret" }
        if spawn || spawnPending { return "spawn:\(directory ?? spawnFolder ?? Self.spawnDirectory)" }
        if let t = terminal.target { return "terminal:\(t.handle.tty ?? t.address)" }
        return Self.undelivered
    }

    /// The route and the case the sentence being assembled arrived by, taken off
    /// the `DictationResult` in `deliver` and moved onto the `Message` in `send`.
    private var pendingVia: String?
    /// The engine behind this sentence, taken and cleared with `pendingVia`.
    private var pendingEngine: String?
    /// The prompt panel's `Mic: …` / `Engine: …` rows for this sentence
    /// (`heardLine`), taken and cleared with `pendingVia`.
    private var pendingHeard: String?
    private var pendingDeliveryKind: DictationDelivery?
    /// The sentence's `VoiceAffect` verdict, set in `deliver` (or the test
    /// route) and moved onto the `Message` in `send` / `caretLine`.
    private var pendingAffect: VoiceAffect.Report?

    /// **`VoiceAffect` on one sentence**: the report, and the words and text
    /// with a `[?]` at every marked pause. Gestures (`markerCues`) excuse the
    /// pause they fall in. When the words do not spell the text the marks are
    /// left out (the verdict stands) — a partial `words[]` must not replace a
    /// transcript.
    private func applyingAffect(text: String, words: [TimedWord]?, hops: [MeterHop]?,
                                language: String?, voiced: TimeInterval? = nil)
        -> (text: String, words: [TimedWord]?, report: VoiceAffect.Report?) {
        guard VoiceAffect.isEnabled, let words, !words.isEmpty else { return (text, words, nil) }
        stateLock.lock()
        let gestures = markerCues.map(\.at)
        stateLock.unlock()
        let report = VoiceAffect.analyse(words: words, hops: hops, voicedSeconds: voiced,
                                         language: language, gestures: gestures)
        var line = "voice affect: \(report.marked.count) [?], verdict "
            + (report.verdict.tag ?? "none")
        if !report.verdict.why.isEmpty { line += " (" + report.verdict.why.joined(separator: "; ") + ")" }
        Log.info(line + " — thresholds: \(report.thresholds.source)")
        let marked = VoiceAffect.marked(words: words, report: report)
        guard marked.count != words.count else { return (text, words, report) }
        guard let out = VoiceAffect.markedText(text: text, words: words, marked: marked) else {
            Log.error("voice affect: the words do not spell the transcript — \(report.marked.count) [?] left out")
            return (text, words, report)
        }
        return (out, marked, report)
    }

    private func commit(_ m: Message) {
        // The assembled line, and assembled from `m` — the same call
        // `deliverToTerminal` and `spawnClaude` make, so what he pastes (and
        // what the Message Log's Copy puts on the clipboard, via the outbox's
        // `line`) is byte for byte what the session received.
        // **The short envelope only where the rules are proven present**
        // (`AgentRules`, 2026-11-12): the latched or bound terminal's agent, or
        // a spawn's `claude`. Held, caret, unknown → the whole envelope.
        let needed = Self.rulesNeeded(m)
        let rulesKnown: Bool = {
            guard m.kind == "dictation" else { return false }
            if m.spawn { return AgentRules.knownForSpawn(minimum: needed) }
            guard isBound || m.target != nil, let tty = (m.target ?? terminal.target)?.handle.tty else { return false }
            return AgentRules.known(onTTY: tty, minimum: needed)
        }()
        let nudge = rulesKnown && !m.spawn && (m.target ?? terminal.target)?.handle.tty
            .map { AgentRules.nudgesReply(onTTY: $0) } == true
        let line = nudge ? AgentRules.nudged(Self.terminalLine(m, rulesKnown: true), words: m.text)
                         : Self.terminalLine(m, rulesKnown: rulesKnown)
        if rulesKnown { Log.info("📜 short envelope — the destination holds agent rules v\(needed)+") }
        // Also what decides the `⌘⇧P` hint below: a hint offered for a message
        // with no words would paste the sentence before it.
        var pastable = false
        if m.kind == "dictation", let text = m.text?.trimmingCharacters(in: .whitespacesAndNewlines),
           !text.isEmpty {
            lastDictation = line
            pastable = true
            // **Q17: the clipboard holds the finished prompt** — bound, spawned
            // or kept undelivered, the envelope the agent gets is one ⌘V away.
            holdOnClipboard(line, why: m.spawn ? "the prompt (new session)" : "the prompt")
        }
        // **Its words arrived while an *Active Terminals* pick is still binding**
        // (`spawnPickInFlight`): the terminal bound right now is the one he just
        // turned away from, so the sentence waits for the pick's answer — a
        // second or two (`redirectSpawn`). Only for a sentence with no latched
        // terminal: a queued older one (Q12) keeps the terminal of its close.
        if m.kind == "dictation", !m.spawn, m.target == nil, spawnPickInFlight != nil {
            Log.info("🖥️ the words arrived before the picked terminal's bind — waiting for it")
            pickWaiting.append(m)
            return
        }
        // **Nothing bound, and nobody latched: not delivered, kept** (2026-11-22).
        // A bound prompt cannot start unbound any more, so this is a sentence
        // whose terminal was let go while he spoke (or a fabricated one,
        // `POST /test/dictation`). A latched terminal is tried even if it has
        // been unbound since (Q2, TD29); nil with a binding landed since the
        // close goes to that binding (TG18). Until this day: held 5 min for the
        // next bind (`awaitingBind`, Q1/Q3 of 2026-09-26).
        if m.kind == "dictation", !m.spawn, m.target == nil, !isBound {
            return keepUndelivered(m, line: line, wanted: "the bound terminal",
                                   lost: "Nothing bound", why: "nothing was bound when its words arrived")
        }
        // **A bound terminal gets its outbox line after the words went in, never
        // before** (2026-09-26, the test plan's §3.11: TR21, TD15, TD16). Written
        // here, ahead of the keystrokes, a sentence the shell guard refused, one
        // typed at a closed tab and one a pager swallowed all left a `delivered`
        // receipt — three real cases on 09-23/09-25. `deliverToTerminal` writes
        // both the line and `lastDelivery` on `.delivered` only, so each keeps
        // saying what actually landed. A spawn, `session_end` and anything with
        // no terminal to type into are written here as before: for those the
        // outbox *is* the delivery (a watcher reads it).
        if m.kind != "session_end", !m.spawn, let target = m.target ?? terminal.target {
            deliverToTerminal(m, line: line, to: target)
        } else if m.kind != "session_end", m.spawn {
            // **A spawn's receipt is written when its window is bound** (2026-09-26,
            // TR22) — `spawnClaude` → `adoptSpawnedWindow`. It was written here,
            // a second or more before the window existed, and a spawn that
            // failed kept its `spawn:` row.
            spawnClaude(m, line: line)
        } else {
            let delivery = m.kind == "dictation"
                ? recordDelivery(via: m.via, engine: m.engine, kind: m.deliveryKind,
                                 to: destinationLabel(atCaret: false, spawn: m.spawn,
                                                      directory: m.directory))
                : nil
            writeOutbox(m, line: line, delivery: delivery)
        }
        // **Every sentence that leaves gets the `⌘⇧P` reminder** (2026-09-23) —
        // a bound terminal, a new session, a sentence released by the bind it
        // was held for, Wispr's own routed through here. Victor: *"indiferent
        // prin ce mecanism am închis o dictare … uneori îl plasez greșit"*. A
        // held sentence returned above and gets it when it is released, since
        // until then it has landed nowhere to be wrong about. Hopped to main
        // because this is reached from the quit path too.
        if pastable {
            DispatchQueue.main.async { [weak self] in
                self?.pasteHint.pulse(reason: m.spawn ? "a sentence went to a new session"
                                                      : "a sentence went to the bound terminal")
            }
        }
    }

    /// The outbox line for `m`, with the `delivery` record beside it — the one
    /// spelling of the JSON, called at `commit` for a spawn or an unbound message
    /// and from `deliverToTerminal` once the keystrokes went in.
    private func writeOutbox(_ m: Message, line: String, delivery: [String: Any]?) {
        Outbox.send(kind: m.kind, text: m.text, selection: m.selection,
                    selectionAt: m.selectionAt, selectionIn: m.selectionSource,
                    selections: m.extraSelections.map { extra in
                        // `at` keeps the `m:ss` it has always had — the `relay`
                        // skill documents it by name — and `seconds` is beside
                        // it for anything that wants to compare two of them
                        // without parsing a clock back.
                        var obj: [String: Any] = ["at": Self.stamp(extra.at),
                                                  "seconds": Int(extra.at.rounded()),
                                                  "text": extra.text]
                        if let source = extra.source, !source.isEmpty { obj["in"] = source }
                        // Which marker named it, and whether that marker made it
                        // into the words — the one place *why is this highlight
                        // not under the sentence* is answerable after the fact.
                        if let marker = extra.marker {
                            obj["marker"] = marker
                            obj["inlined"] = m.inlinedSelections.contains(marker)
                        }
                        return obj
                    },
                    paths: m.paths, screen: m.screen,
                    sources: m.sources.reduce(into: [String: String]()) { out, pair in
                        out[(pair.key as NSString).lastPathComponent] = pair.value
                    },
                    app: m.app,
                    line: line, delivery: delivery, affect: m.affect?.json)
    }

    // MARK: - Not delivered, kept (2026-11-22)

    /// `lastDelivery.to` (and the outbox row's `delivery.to`) for a prompt that
    /// reached no destination — `keepUndelivered`.
    static let undelivered = BoundPromptGate.undeliveredTo

    /// **A prompt that reached nobody is kept, not re-routed and not held.**
    ///
    /// Victor, 2026-11-22: *"dacă mi se închide terminalul legat în timp ce
    /// vorbesc, nu trebuie să mi se oprească dictarea, dar când o închid, să mi
    /// se spună: terminalul a murit, o poți recupera din istorie."* The
    /// dictation runs to his own stop (nothing here is reached before the words
    /// exist); then the envelope — words, pictures' paths, everything the agent
    /// would have read — is:
    ///
    /// - **written to the outbox**, so the menu's `Prompt History` page shows
    ///   it with its pictures and its Copy button, and `Paste last prompt`
    ///   finds it after a restart. `delivery.to` is `undelivered`, with
    ///   `wanted` (where it was going) and `why` beside it, so the row can
    ///   never be read as a receipt;
    /// - **put on the clipboard again** (Q17 put it there at `commit`; a
    ///   sentence finished since may have replaced it);
    /// - **said on the chip** for six seconds.
    ///
    /// Never the caret (Q4 of 2026-09-26 pasted it there — an envelope addressed
    /// to an agent landing in whatever had the focus), never a wait for the
    /// next bind (Q1, the same day — *"ideea asta de «bind to send/paste» e
    /// stupidă"*). Main thread.
    private func keepUndelivered(_ m: Message, line: String, wanted: String, lost: String, why: String) {
        var delivery = recordDelivery(via: m.via, engine: m.engine, kind: m.deliveryKind, to: Self.undelivered)
        delivery["wanted"] = wanted
        delivery["why"] = why
        writeOutbox(m, line: line, delivery: delivery)
        holdOnClipboard(line, why: "the undelivered prompt")
        let words = (m.text ?? "").split(whereSeparator: { $0.isWhitespace }).count
        Log.error("📭 not delivered — \(why); \(words) words kept: an outbox row for Prompt History (delivery.to = undelivered, wanted \(wanted)) and the clipboard")
        overlay.setSpawnDestination(nil)
        overlay.flash(BoundPromptGate.undelivered(lost), duration: 6)
    }

    /// **⌘⇧P — the last dictation, again, wherever the caret is.**
    ///
    /// Dictating is how Victor writes, and the agent is not the only place his
    /// words belong: the same sentence is often wanted in a commit message, a
    /// chat or a form a minute later. Saying it twice is worse than saying it
    /// once — the second take is never the same sentence, and it costs another
    /// model run.
    ///
    /// **Both halves are the feature.** The clipboard keeps it, so it can be
    /// pasted again anywhere; the ⌘V is so he does not have to think about the
    /// clipboard at all when the caret is already where he wants the words. The
    /// clipboard is deliberately **not** restored afterwards, unlike the blind
    /// paste in `TerminalBinding` — there the relay is borrowing it behind his
    /// back, here he asked for it.
    ///
    /// **Silent on success**, like every delivery that landed: the words appear
    /// at the caret, which is the whole of the evidence. Only the empty case has
    /// anything to say.
    ///
    /// `fromMenu` buys a beat: AppKit dismisses the menu and the app underneath
    /// gets the caret back a frame or two later, so a ⌘V posted on the click
    /// would land in whatever had focus while the menu was still up. Same
    /// hazard the menu-driven screenshot has.
    private func pasteLastDictation(fromMenu: Bool = false) {
        guard let text = pastableDictation else {
            overlay.flash("⚠️ nothing dictated yet", duration: 3)
            return
        }
        pasteText(text, after: fromMenu ? 0.25 : 0.0, settles: false)
    }

    /// **Words onto the clipboard, then ⌘V at the caret.** The one delivery this
    /// app makes that is not addressed to a terminal, and the only one it has for
    /// Replace Wispr — which is why it lives here rather than inside
    /// `pasteLastDictation`, its first caller.
    ///
    /// The clipboard is deliberately **not** restored, unlike the blind paste in
    /// `TerminalBinding`: there the relay borrows it behind Victor's back, here
    /// he asked for the words, and keeping them is what makes a paste that landed
    /// somewhere unhelpful recoverable with one ⌘V of his own.
    ///
    /// **Silent on success**, like every delivery that lands: the words appear
    /// where he was looking, which is the whole of the evidence.
    /// - Parameter to: the process the words were meant for
    ///   (`DictationResult.focusPid`), when something else may have taken the key
    ///   focus in the meantime. Nil is *whatever has the caret*, which is what
    ///   every caller but one means.
    private func pasteText(_ text: String, after delay: TimeInterval = 0, to pid: pid_t? = nil, settles: Bool = true) {
        // So the menu's *Paste last prompt* can say it again — a Replace Wispr
        // dictation is a dictation that went out, and it is exactly the kind he
        // wants twice: the same sentence into a second field.
        lastDictation = text
        holdOnClipboard(text, why: "pasteText")
        Log.info("📋 pasting \(text.count) chars at the caret"
                 + (pid.map { " (addressed to pid \($0))" } ?? ""))
        // The insertion the ring has been waiting for, said at the ⌘V rather than
        // at the transcript: the words are on screen when the key goes out, not
        // when the model handed them over.
        func press() {
            if let pid, pid > 0 { TerminalBinding.pressPaste(to: pid) }
            else { TerminalBinding.pressPaste() }
        }
        if delay == 0 {
            press()
            if settles { endSettling(reason: "pasted at the caret") }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                press()
                if settles { self?.endSettling(reason: "pasted at the caret") }
            }
        }
    }

    /// **Q17 (2026-09-28): the clipboard always holds the finished sentence** —
    /// the prompt envelope for a relay sentence, the clean words for a plain one,
    /// whatever the engine and wherever it went. Victor: *"întotdeauna la finalul
    /// dictării cu walkie-talkie să rămână în clipboard ce s-a dictat … indiferent
    /// ce și cum."* Never restored: that is the feature (⌘⇧P went with it).
    ///
    /// **Wispr's restore comes after ours** (W8): Wispr writes its text ~30 ms
    /// before `formatted` and puts the old clipboard back ~250 ms later, even when
    /// the firewall dropped its ⌘V. So on a Wispr sentence the write is checked
    /// again at 0.7 s and 1.6 s and re-made if someone put something else there.
    private var clipboardHeld: (text: String, count: Int)?
    private var lastAnswerWasWispr = false
    private func holdOnClipboard(_ text: String, why: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let write = {
            Clipboard.write(text)
            PasteboardTimeline.noteOwnWrite(why)
            self.clipboardHeld = (text, Clipboard.changeCount)
        }
        write()
        Log.info("📋 \(text.count) chars on the clipboard — \(why) (Q17)")
        guard lastAnswerWasWispr else { return }
        for delay in [0.7, 1.6] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, let held = self.clipboardHeld, held.text == text else { return }
                // The count only — never the text: reading another process's
                // fresh write is the crash `WisprFlowSource.pasteboardString`
                // guards against, and inside 1.6 s of a Wispr sentence the writer
                // is Wispr's restore, not him.
                guard Clipboard.changeCount != held.count else { return }
                Log.info(String(format: "📋 the clipboard moved %.1f s after the sentence (Wispr's restore) — the sentence put back", delay))
                write()
            }
        }
    }

    /// The countdown ran out (or he clicked the overlay away) → write it. He hit
    /// Cancel → drop it, and say so, because a message that silently disappears
    /// is indistinguishable from an overlay that has stopped working.
    ///
    /// Cancelling is cheap precisely because nothing was written: the agent polls
    /// the outbox every couple of seconds, so a line already in the file may
    /// already be a tool call in flight.
    /// `edited` is the transcript as it stands on the panel — the same words
    /// unless he clicked into them and fixed something, which is the whole reason
    /// it travels back here rather than the panel being trusted to have shown
    /// what was already in `held`.
    private func releaseHeld(send: Bool, edited: String? = nil) {
        hotkeys.promptHeld = false
        guard var m = held else { return }
        held = nil
        // **The next sentence's panel, in order** (Q12).
        defer { DispatchQueue.main.async { [weak self] in self?.drainSentences() } }
        if let edited = edited, edited != m.text {
            Log.info("✎ transcript edited before sending — \(m.text?.count ?? 0) → \(edited.count) chars")
            m.text = edited
        }
        let cancelledBy = heldCancelReason
        heldCancelReason = nil
        guard send else {
            Log.info("✕ cancelled — \(m.text?.count ?? 0) chars never left the overlay\(cancelledBy.map { " (\($0) while the panel was held — Q6)" } ?? "")")
            if m.spawn { clearSpawnChipIfIdle() }
            overlay.flash("✕ cancelled", duration: 2.0)
            // Q17: the words he just read are finished text — on the clipboard.
            if let t = m.text, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                holdOnClipboard(Self.terminalLine(m), why: "a cancelled prompt")
            }
            // Cancelled is not lost: the words are still `lastDictation`, and
            // the difference between *I meant that* and *I did not* is often
            // one second wide. The same three-second showing every delivery gets
            // since 2026-09-23.
            pasteHint.pulse(reason: "a prompt was cancelled")
            return
        }
        commit(m)
        // **The send flight** (Victor, 2026-09-04): the panel the prompt was
        // just read on flies to the terminal the words were sent to, growing
        // into that window's frame — *"once the timer expires or it sends to
        // the terminal I would love it to pan and increase the size until it
        // reaches that terminal"*. The receipt for *it went there*, said in
        // the bind flight's own language, and played whether the panel had
        // buttons (the countdown, ⏎, a click) or not (autosend). A spawn has
        // its own flight already; a cancelled prompt has nowhere to fly.
        if !m.spawn, let farewell = overlay.promptFarewell {
            overlay.promptFarewell = nil
            sendFlight(from: farewell)
        } else if !m.spawn {
            // Held with nothing to fly — a panel left on screen is worse than a
            // missing receipt.
            overlay.releaseSpawnPanel(fadeOver: Self.spawnPanelFade)
        }
    }

    /// Fly the just-sent panel to the bound terminal's window, growing until it
    /// fills it. Silent no-op when there is no honest frame to aim at — IDE and
    /// keystroke targets have no window this app can name, and a flight toward
    /// a guessed rectangle is worse than none.
    ///
    /// **An outline, never a picture** — Victor, 2026-09-07: *"când dialogul se
    /// duce spre terminal, vreau să se ducă spre un border doar … nu mai știu
    /// mental ce era în acel terminal, doar să înțeleg că se duce într-un
    /// terminal, undeva"*. It carried the panel's own drawing, which is the
    /// bind flight's argument run in the wrong direction: a bind ends at the
    /// cursor, on a shape the size of the chip, so pixels are what identify the
    /// window it came from; this ends **on** a window, at full size, over
    /// whatever he is reading — and a picture there covers the destination it is
    /// pointing at. Same call the spawn flight makes, and for the same reason.
    ///
    /// It carried the destination terminal's picture for the morning of
    /// 2026-09-23 and went back to the outline that evening — see the call.
    private func sendFlight(from frame: CGRect) {
        // **Every exit releases the panel**, because `resolvePrompt` now holds it
        // for this method on every send — see `RelayWindow.resolvePrompt`. A
        // target with no window this app can honestly name has no flight, and a
        // dialog waiting for one that will never come is a dialog that never
        // closes.
        let giveUp = { [weak self] in
            guard let self = self else { return }
            self.overlay.releaseSpawnPanel(fadeOver: Self.spawnPanelFade)
        }
        guard let target = terminal.target else { return giveUp() }
        let tty: String?
        switch target.handle {
        case .terminalApp(let t): tty = t
        case .tmux(_, let t): tty = t
        // Orca's window is the rectangle; a pane has none of its own (2026-11-19).
        case .orca: tty = nil
            DispatchQueue.global(qos: .userInitiated).async {
                let destination = OrcaBridge.windowFrame()
                DispatchQueue.main.async {
                    guard let destination else { return giveUp() }
                    BindFlight.fly(from: frame, to: { destination },
                                   seconds: Self.sendFlightSeconds,
                                   outlined: true, tail: Self.spawnFlightRest)
                    DispatchQueue.main.asyncAfter(deadline: .now() + Self.spawnPanelFadeDelay) { [weak self] in
                        self?.overlay.releaseSpawnPanel(fadeOver: Self.spawnPanelFade)
                    }
                }
            }
            return
        case .ide, .keystroke: tty = nil
        }
        guard let tty = tty else { return giveUp() }
        // AppleScript, so off the main thread — the same discipline
        // `deliverToTerminal` keeps.
        DispatchQueue.global(qos: .userInitiated).async {
            guard let destination = TerminalBinding.terminalWindowFrame(tty: tty) else {
                DispatchQueue.main.async { giveUp() }
                return
            }
            DispatchQueue.main.async {
                // **A plain outline, from the panel onto the terminal** (Victor,
                // 2026-09-23, reversing the same morning's picture: *"shouldn't
                // be an image. It should just be a plain border because taking
                // screenshots of the screen is not robust"*). The picture needed
                // the window server to hand back one window's buffer, and when it
                // did not the flight changed shape; a rectangle needs nothing.
                BindFlight.fly(from: frame, to: { destination },
                               seconds: Self.sendFlightSeconds,
                               outlined: true, tail: Self.spawnFlightRest)
                // **The outline leaves, then the dialog fades** — the same beat
                // the spawn flight keeps, and for its reason: at t=0 the outline
                // lies exactly on the panel, so a panel already dissolving under
                // it reads as both fading at once rather than as one leaving the
                // other. See `spawnPanelFadeDelay`.
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.spawnPanelFadeDelay) { [weak self] in
                    self?.overlay.releaseSpawnPanel(fadeOver: Self.spawnPanelFade)
                }
            }
        }
    }
}

// MARK: - The sentence queue (Q12, 2026-09-26 batch 6)

/// **One sentence, from its gesture to its delivery** (Q12, 2026-09-26, 19:10,
/// Victor: *"Da. Max 2 in flight. În ordine."*).
///
/// The relay's per-sentence state still lives in `AppDelegate`'s fields — every
/// path that builds, routes and delivers a sentence reads them there, and that
/// is why a start in the settle used to be refused (a late reply took the new
/// sentence's flags, pictures and destination: TL8, TL15). The queue keeps
/// those paths as they are and moves the fields instead: when a new sentence
/// starts while the last one is still in flight, the last one's fields are
/// **parked** in its `Sentence` (`AppDelegate.Envelope`) and the fields start
/// fresh; its answer, when it comes, runs with its own envelope swapped back in
/// (`runParked`) — while the microphone, the chip's live rows and the halo stay
/// the new sentence's. Deliveries go out in the order spoken: an answer for the
/// newer sentence waits (`waiting`) while the older one is in flight, and while
/// a prompt panel is held (one panel at a time, in order).
final class Sentence {
    let id: Int
    /// The source's take (`DictationSource.take`) — how its answer finds it.
    let take: Int?
    let startedAt: Date
    /// `recording` · `transcribing` · `landed` (answered, waiting its turn) · `done`.
    var state = "recording"
    var target = ""
    fileprivate var env: AppDelegate.Envelope?
    /// Answers that came before this sentence's turn, run in order when it comes.
    var waiting: [() -> Void] = []
    var finished = false
    /// Its wait on the cloud engine, for the `📊 fallback:` line (2026-09-29).
    var fallback: AutoLocal.Trace?
    init(id: Int, take: Int?) { self.id = id; self.take = take; self.startedAt = Date() }

    func describe() -> [String: Any] {
        ["id": id, "state": finished ? "done" : state, "target": target,
         "startedAt": Outbox.iso(startedAt), "take": take ?? NSNull(), "waiting": waiting.count]
    }
}

extension AppDelegate {

    /// **Everything that belongs to one sentence between its gesture and its
    /// delivery** — the fields `send`, `deliver` and the settle read. Moved out
    /// whole by `takeEnvelope()` (which leaves the fields as a fresh sentence
    /// finds them) and back by `putEnvelope(_:)`.
    fileprivate struct Envelope {
        // the settle
        var settling = false, settlingAtCaret = false
        var settlingFrom: CFAbsoluteTime = 0, settleEstimate: TimeInterval = 0
        var settleTake: [Int16] = []
        var settleAim: NSPoint?
        var fallingBack = false, fallbackToken = 0
        var fallbackAudio: (wav: URL, duration: TimeInterval)?
        var transcriptDisowned = false
        // the kind and the destination
        var localRecordingApp: String?
        var kamikaze = false, contextAtWheelRelease = false, noContextShot = false
        var modelPick: ModelPick?
        var carriedQuestions: [QuickAsk.Turn] = []
        var interrupt = false, interruptTouched = false
        var sessionModel: ModelPick?
        var spawnPending = false, spawnFolder: String?
        var pasteMode = false, caretPrompt = false, cleanSentence = false, submitAfterClean = false
        var quickAsk = false, quickFollowUp = false, quickGoogle = false, quickGoogleToo = false
        var quickRoom: RoomTranscript?
        var latchedAtCaret = false, cleanRedirected = false, cleanAutoBound = false
        var latch: Latch?
        var latchedMouse: CGPoint?
        var pendingPromptWarning: String?
        var pendingVia: String?, pendingEngine: String?, pendingHeard: String?
        var pendingDeliveryKind: DictationDelivery?
        var pendingAffect: VoiceAffect.Report?
        var pendingFilms: [ScreenFilm.Result] = []
        // under `stateLock`: what he pointed at and when
        var pendingSelection: String?, pendingSelectionAt: TimeInterval?
        var pendingSelectionIn: String?, pendingSelectionMarker: Int?
        var pendingExtraSelections: [SelectionRecord] = []
        var pendingScreen: String?
        var pendingShots: [String] = []
        var shotSources: [String: String] = [:], shotMarkerNumbers: [String: Int] = [:]
        var shotMice: [String: CGPoint] = [:], shotAreas: [String: CGRect] = [:], shotSizes: [String: CGSize] = [:]
        var picturesTaken = 0
        var markersSpoken: [ShotMarker.Kind: Int] = [:]
        var markerCues: [ShotMarker.Cue] = []
        var shotMarkersInlined: Set<Int> = [], selectionMarkersInlined: Set<Int> = []
        var frozenSelectionInlined = false
        var pendingShotOffsets: [TimeInterval] = []
        var dictationStartedAt: Date?
        var dictationInFlight = false, contextShotPending = false
    }

    /// Moves the sentence's fields out and leaves them as a new sentence finds
    /// them. Main thread; the shutter's fields under `stateLock`.
    fileprivate func takeEnvelope() -> Envelope {
        var e = Envelope()
        e.settling = settling; e.settlingAtCaret = settlingAtCaret
        e.settlingFrom = settlingFrom; e.settleEstimate = settleEstimate; e.settleTake = settleTake
        e.settleAim = settleAim
        e.fallingBack = fallingBack; e.fallbackToken = fallbackToken; e.fallbackAudio = fallbackAudio
        e.transcriptDisowned = transcriptDisowned
        e.localRecordingApp = localRecordingApp
        e.kamikaze = kamikaze
        e.modelPick = modelPick
        e.carriedQuestions = carriedQuestions
        e.interrupt = interrupt; e.interruptTouched = interruptTouched; e.sessionModel = sessionModel
        e.spawnPending = spawnPending; e.spawnFolder = spawnFolder
        e.pasteMode = pasteMode; e.caretPrompt = caretPrompt; e.cleanSentence = cleanSentence
        e.submitAfterClean = submitAfterClean; e.quickAsk = quickAsk; e.quickFollowUp = quickFollowUp
        e.quickGoogle = quickGoogle; e.quickGoogleToo = quickGoogleToo; e.quickRoom = quickRoom
        e.latchedAtCaret = latchedAtCaret; e.cleanRedirected = cleanRedirected; e.cleanAutoBound = cleanAutoBound
        e.latch = latch; e.latchedMouse = latchedMouse
        e.pendingPromptWarning = pendingPromptWarning
        e.pendingVia = pendingVia; e.pendingEngine = pendingEngine; e.pendingHeard = pendingHeard; e.pendingDeliveryKind = pendingDeliveryKind
        e.pendingAffect = pendingAffect
        e.pendingFilms = pendingFilms
        settling = false; settlingAtCaret = false; settlingFrom = 0; settleEstimate = 0; settleTake = []
        settleAim = nil
        fallingBack = false; fallbackAudio = nil   // the token carries on: see `Envelope`
        transcriptDisowned = false
        localRecordingApp = nil
        kamikaze = false
        modelPick = nil; sessionModel = nil
        interrupt = false; interruptTouched = false
        carriedQuestions = []
        spawnPending = false; spawnFolder = nil
        pasteMode = false; caretPrompt = false; cleanSentence = false; submitAfterClean = false
        quickAsk = false; quickFollowUp = false; quickGoogle = false; quickGoogleToo = false; quickRoom = nil
        latchedAtCaret = false; cleanRedirected = false; cleanAutoBound = false; latch = nil; latchedMouse = nil
        pendingPromptWarning = nil; pendingVia = nil; pendingEngine = nil; pendingHeard = nil; pendingDeliveryKind = nil
        pendingAffect = nil
        pendingFilms = []
        stateLock.lock()
        e.contextAtWheelRelease = contextAtWheelRelease
        e.noContextShot = noContextShot
        e.pendingSelection = pendingSelection; e.pendingSelectionAt = pendingSelectionAt
        e.pendingSelectionIn = pendingSelectionIn; e.pendingSelectionMarker = pendingSelectionMarker
        e.pendingExtraSelections = pendingExtraSelections
        e.pendingScreen = pendingScreen; e.pendingShots = pendingShots
        e.shotSources = shotSources; e.shotMarkerNumbers = shotMarkerNumbers
        e.shotMice = shotMice; e.shotAreas = shotAreas; e.shotSizes = shotSizes
        e.picturesTaken = picturesTaken; e.markersSpoken = markersSpoken; e.markerCues = markerCues
        e.shotMarkersInlined = shotMarkersInlined; e.selectionMarkersInlined = selectionMarkersInlined
        e.frozenSelectionInlined = frozenSelectionInlined
        e.pendingShotOffsets = pendingShotOffsets
        e.dictationStartedAt = dictationStartedAt
        e.dictationInFlight = dictationInFlight; e.contextShotPending = contextShotPending
        contextAtWheelRelease = false
        noContextShot = false
        pendingSelection = nil; pendingSelectionAt = nil; pendingSelectionIn = nil; pendingSelectionMarker = nil
        pendingExtraSelections = []
        pendingScreen = nil; pendingShots = []
        shotSources = [:]; shotMarkerNumbers = [:]; shotMice = [:]; shotAreas = [:]; shotSizes = [:]
        picturesTaken = 0; markersSpoken = [:]; markerCues = []
        shotMarkersInlined = []; selectionMarkersInlined = []; frozenSelectionInlined = false
        pendingShotOffsets = []
        dictationStartedAt = nil; dictationInFlight = false; contextShotPending = false
        stateLock.unlock()
        return e
    }

    /// Puts a sentence's fields back. Main thread.
    fileprivate func putEnvelope(_ e: Envelope) {
        settling = e.settling; settlingAtCaret = e.settlingAtCaret
        settlingFrom = e.settlingFrom; settleEstimate = e.settleEstimate; settleTake = e.settleTake
        settleAim = e.settleAim
        fallingBack = e.fallingBack; fallbackToken = e.fallbackToken; fallbackAudio = e.fallbackAudio
        transcriptDisowned = e.transcriptDisowned
        localRecordingApp = e.localRecordingApp
        kamikaze = e.kamikaze
        modelPick = e.modelPick
        carriedQuestions = e.carriedQuestions
        interrupt = e.interrupt; interruptTouched = e.interruptTouched; sessionModel = e.sessionModel
        spawnPending = e.spawnPending; spawnFolder = e.spawnFolder
        pasteMode = e.pasteMode; caretPrompt = e.caretPrompt; cleanSentence = e.cleanSentence
        submitAfterClean = e.submitAfterClean; quickAsk = e.quickAsk; quickFollowUp = e.quickFollowUp
        quickGoogle = e.quickGoogle; quickGoogleToo = e.quickGoogleToo; quickRoom = e.quickRoom
        latchedAtCaret = e.latchedAtCaret; cleanRedirected = e.cleanRedirected; cleanAutoBound = e.cleanAutoBound
        latch = e.latch; latchedMouse = e.latchedMouse
        pendingPromptWarning = e.pendingPromptWarning
        pendingVia = e.pendingVia; pendingEngine = e.pendingEngine; pendingHeard = e.pendingHeard; pendingDeliveryKind = e.pendingDeliveryKind
        pendingAffect = e.pendingAffect
        pendingFilms = e.pendingFilms
        stateLock.lock()
        contextAtWheelRelease = e.contextAtWheelRelease
        noContextShot = e.noContextShot
        pendingSelection = e.pendingSelection; pendingSelectionAt = e.pendingSelectionAt
        pendingSelectionIn = e.pendingSelectionIn; pendingSelectionMarker = e.pendingSelectionMarker
        pendingExtraSelections = e.pendingExtraSelections
        pendingScreen = e.pendingScreen; pendingShots = e.pendingShots
        shotSources = e.shotSources; shotMarkerNumbers = e.shotMarkerNumbers
        shotMice = e.shotMice; shotAreas = e.shotAreas; shotSizes = e.shotSizes
        picturesTaken = e.picturesTaken; markersSpoken = e.markersSpoken; markerCues = e.markerCues
        shotMarkersInlined = e.shotMarkersInlined; selectionMarkersInlined = e.selectionMarkersInlined
        frozenSelectionInlined = e.frozenSelectionInlined
        pendingShotOffsets = e.pendingShotOffsets
        dictationStartedAt = e.dictationStartedAt
        dictationInFlight = e.dictationInFlight; contextShotPending = e.contextShotPending
        stateLock.unlock()
    }

    // MARK: Admission

    /// Sentences not yet delivered (or ended some other way).
    var sentencesInFlight: Int {
        [parkedSentence, liveSentence].compactMap { $0 }.filter { !$0.finished }.count
    }

    /// **May a new sentence start while the last one's words are in flight?**
    /// Nil = yes (the caller parks the last one first); otherwise why not. Asked
    /// only when the old rule would refuse — the settle or a recogniser still
    /// answering — and never over an open microphone.
    func queueRefusal() -> String? {
        dropDeadParked()
        guard Self.sentenceQueueOn else { return "the sentence queue is off (WT_SENTENCE_QUEUE=0)" }
        guard source.queuesSentences else { return "\(source.name) takes one sentence at a time" }
        guard !listening, !source.isRecording, !speculative else { return "a microphone is open" }
        if sentencesInFlight >= Self.maxSentencesInFlight || parkedSentence != nil {
            return "two sentences are already in flight"
        }
        guard let live = liveSentence, !live.finished else { return nil }
        // What the park cannot carry: a spawn (its folder menu and pick are
        // the window's), a film still recording, a prompt panel of its own.
        if spawnPending || spawnPickInFlight != nil { return "the sentence in flight is opening a new session" }
        if film != nil || !filmsStopping.isEmpty { return "the sentence in flight is still filming" }
        // **A start within a beat of the stop is the same click twice**: the
        // side buttons' re-fire window, for the one gesture that has none here.
        let sinceStop = CFAbsoluteTimeGetCurrent() - settlingFrom
        if settling, sinceStop < Self.queueStartAfterStop {
            return String(format: "%.2f s after the stop — the same click, not a new sentence", sinceStop)
        }
        return nil
    }

    /// The last sentence steps aside for a new one: its fields go into it, the
    /// fields start fresh. Main thread, before the new sentence's flags are set.
    func parkLiveSentence() {
        guard let live = liveSentence, !live.finished, parkedSentence == nil else { return }
        settleGiveUp?.cancel()
        settleGiveUp = nil
        orphanFlush?.cancel()
        orphanFlush = nil
        live.env = takeEnvelope()
        if live.state == "recording" { live.state = "transcribing" }
        parkedSentence = live
        parkedAt = Date()
        liveSentence = nil
        overlay.setTranscribing(false)
        Log.info("🧾 sentence #\(live.id) (\(live.target)) goes on transcribing behind the next one — \(sentencesInFlight) in flight")
        syncBorrowedGestures()
    }

    /// The live sentence is over: the parked one, if any, becomes live again —
    /// its fields back, its settle on screen, its give-up re-armed.
    func unparkIfIdle() {
        guard liveSentence == nil || liveSentence!.finished,
              !listening, !source.isRecording, !speculative,
              let parked = parkedSentence, let env = parked.env else { return }
        parkedSentence = nil
        parked.env = nil
        putEnvelope(env)
        liveSentence = parked
        Log.info("🧾 sentence #\(parked.id) is the one in flight again (\(parked.state))")
        if settling {
            overlay.setTranscribing(true, audio: max(0, CFAbsoluteTimeGetCurrent() - settlingFrom))
            armSettleGiveUp()
        }
        armOrphanFlush()
        syncBorrowedGestures()
        drainSentences()
    }

    // MARK: Answers, in order

    /// The sentence an answer belongs to: the source's take, else the live one.
    fileprivate func sentence(forTake take: Int?) -> Sentence? {
        if let take {
            if let p = parkedSentence, p.take == take { return p }
            if let l = liveSentence, l.take == take { return l }
            return nil
        }
        return liveSentence
    }

    /// **An answer for `s`, run when it is `s`'s turn** — the heart of the
    /// order rule. `immediate` (a cancel) never waits.
    func runAnswer(for s: Sentence?, immediate: Bool = false, _ body: @escaping () -> Void) {
        guard Self.sentenceQueueOn, let s, !s.finished else { return body() }
        dropDeadParked()
        if !immediate {
            // Behind its own earlier answers, an older sentence still in flight,
            // or a prompt panel on screen (one at a time, in order).
            let older = parkedSentence.flatMap { $0 !== s && !$0.finished ? $0 : nil }
            // Q15 (2026-09-28): a Wispr sentence waits behind the panel too — it
            // used to force-send a held / paused / edited one (W10).
            let panel = (source.queuesSentences || source === wisprSource) && (held != nil || panelsComing > 0)
            if !s.waiting.isEmpty || older != nil || panel {
                if s.waiting.isEmpty {
                    Log.info(older.map { "🧾 sentence #\(s.id) landed before #\($0.id) — it waits its turn" }
                             ?? "🧾 sentence #\(s.id) waits for the prompt panel on screen")
                }
                s.state = "landed"
                s.waiting.append(body)
                if s === liveSentence { armSettleGiveUp() }
                return
            }
        }
        run(s, body)
    }

    private func run(_ s: Sentence, _ body: () -> Void) {
        if s === parkedSentence, let env = s.env {
            // **An older sentence's answer while a newer one owns the fields.**
            let liveEnv = takeEnvelope()
            putEnvelope(env)
            let outer = answeringInBackground
            answeringInBackground = true
            s.state = "delivering"
            body()
            answeringInBackground = outer
            s.env = takeEnvelope()
            putEnvelope(liveEnv)
            if s.finished {
                s.env = nil
                parkedSentence = nil
                Log.info("🧾 sentence #\(s.id) is done — \(sentencesInFlight) in flight")
            }
            syncBorrowedGestures()
        } else {
            body()
        }
        if s.finished, s === liveSentence { liveSentence = nil }
        DispatchQueue.main.async { [weak self] in
            self?.unparkIfIdle()
            self?.drainSentences()
        }
    }

    /// Runs what waited, oldest sentence first, while it is its turn.
    func drainSentences() {
        guard Self.sentenceQueueOn, held == nil else { return }
        guard panelsComing == 0 else {
            DispatchQueue.main.async { [weak self] in self?.drainSentences() }
            return
        }
        for s in [parkedSentence, liveSentence].compactMap({ $0 }) {
            if s !== parkedSentence, let p = parkedSentence, !p.finished { return }
            // D2: a finished sentence with words still queued would strand them
            // for ever — the end that finished it ran out of turn. Said, not hidden.
            if s.finished, !s.waiting.isEmpty {
                Log.error("🧾 sentence #\(s.id) ended with \(s.waiting.count) answer(s) still queued — running them (D2)")
                let late = s.waiting
                s.waiting = []
                late.forEach { $0() }
                if s === liveSentence { liveSentence = nil }
                continue
            }
            while !s.waiting.isEmpty, !s.finished {
                let next = s.waiting.removeFirst()
                Log.info("🧾 sentence #\(s.id): its turn — delivering what waited")
                run(s, next)
                if held != nil || panelsComing > 0 {
                    DispatchQueue.main.async { [weak self] in self?.drainSentences() }
                    return
                }
            }
        }
    }

    /// A parked sentence whose take the source no longer holds will never be
    /// answered (a lost callback): let it go rather than hold the newer one for
    /// ever.
    ///
    /// **Not while its own answer is the one running** (2026-10-21, found in the
    /// lab): a source's `answer(_:)` takes the take out of its pending set *before*
    /// it calls back, so inside that `didTranscribe` the take reads as not pending.
    /// `runAnswer` asks this first, and a sentence parked over `parkedGiveUp` (a
    /// chunked local take queued behind another, a slow upload) was let go at the
    /// instant its words arrived — which then ran on the live sentence's envelope.
    private func dropDeadParked() {
        guard let p = parkedSentence, !p.finished, p.waiting.isEmpty, !(p.env?.fallingBack ?? false),
              let take = p.take, !source.isPending(take: take), !wisprSource.isPending(take: take),
              take != source.answeringTake, take != wisprSource.answeringTake,
              Date().timeIntervalSince(parkedAt ?? p.startedAt) > Self.parkedGiveUp else { return }
        Log.error("🧾 sentence #\(p.id) never answered — let go so the next one is not held behind it")
        p.finished = true
        parkedSentence = nil
        DispatchQueue.main.async { [weak self] in self?.drainSentences() }
    }

    /// The sentence whose fields are in the relay right now (the parked one
    /// during `runParked`).
    var contextSentence: Sentence? {
        answeringInBackground ? parkedSentence : liveSentence
    }

    /// For `GET /test/state.sentences` — oldest first.
    func describeSentences() -> [[String: Any]] {
        [parkedSentence, liveSentence].compactMap { $0 }.map { $0.describe() }
    }
}

// MARK: - Grants at launch

extension AppDelegate {
    /// Accessibility, then Microphone, then Screen Recording — the order the
    /// dialogs appear in. `AXIsProcessTrustedWithOptions(prompt)` both shows the
    /// dialog and adds the app to the Accessibility list, so the row is there
    /// to tick even if the dialog is dismissed. `CGRequestScreenCaptureAccess`
    /// does the same for Screen Recording. Each result lands in the log with
    /// the bundle id, which is the first thing to check when a grant "does not
    /// stick" (see the `bundle=` note beside the trust check).
    func requestGrantsAtLaunch() {
        if !AXIsProcessTrusted() {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            let now = AXIsProcessTrustedWithOptions(options)
            Log.info("grants: accessibility prompted → trusted=\(now)")
        }
        MicRecorder.requestAccess { ok in
            Log.info("grants: microphone granted=\(ok)")
            // The launch summary (`watchPermissions`) says it with the others.
        }
        if !CGPreflightScreenCaptureAccess() {
            let now = CGRequestScreenCaptureAccess()
            Log.info("grants: screen recording prompted → granted=\(now)")
        }
    }
    // MARK: - Living with a missing permission (2026-11-22)

    /// **A missing permission switches its feature off, says so once, and the
    /// feature comes back when the grant does — without a restart.**
    ///
    /// - The chip names what is missing and points at the menu's ❌ row
    ///   (`Permissions.onHint`) — at launch one line for all of them, later one
    ///   per feature that ran into it (rate-limited in `Permissions.hint`).
    /// - **Accessibility is watched**: while it is missing, every 2 s (one call,
    ///   no prompt) and on macOS's own change notice; the moment it is there the
    ///   tap is created or rebuilt and the canary runs. Revoked while running,
    ///   the tap is taken out of the chain, never left for the heal to rebuild
    ///   against a refusal every 30 s.
    fileprivate func watchPermissions(tapped: Bool) {
        Permissions.onHint = { [weak self] kind in
            self?.overlay.flash(Permissions.hintText(kind), duration: 10)
            self?.status.applyPermissionsRow()
        }
        // macOS posts this when the Accessibility list changes (either way).
        DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.accessibility.api"), object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.accessibilityMayHaveChanged("notice") }
        }
        if !tapped { waitForAccessibility() }
        // One line for everything refused, after the system's own dialogs had their turn.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            let missing = Permissions.catalogue.filter { $0.required && Permissions.denied($0.kind) }.map(\.title)
            guard !missing.isEmpty else { return }
            Log.error("🔐 missing at launch: \(missing.joined(separator: ", "))")
            self?.overlay.flash(Permissions.launchHint(missing), duration: 15)
        }
    }

    private func waitForAccessibility() {
        guard accessibilityWait == nil else { return }
        Log.info("🔐 accessibility is missing — no event tap; checking every 2 s until it is granted")
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.accessibilityMayHaveChanged("poll") }
        RunLoop.main.add(t, forMode: .common)
        accessibilityWait = t
    }

    private func accessibilityMayHaveChanged(_ why: String) {
        let trusted = AXIsProcessTrusted()
        if trusted, !hotkeys.isActive {
            let armed = hotkeys.arm("accessibility granted")
            Log.info("🔐 accessibility granted (\(why)) → event tap \(armed ? "armed" : "NOT armed")")
            guard armed else { waitForAccessibility(); return }
            accessibilityWait?.invalidate()
            accessibilityWait = nil
            tapHealing = false
            tapArmed("accessibility granted")
            overlay.flash("✅ Accessibility granted — gestures and shortcuts are on", duration: 6)
        } else if !trusted, hotkeys.isActive {
            Log.error("🔐 accessibility was revoked (\(why)) — the event tap is taken down")
            hotkeys.disarm("accessibility revoked")
            Permissions.hint(.accessibility, every: 10)
            waitForAccessibility()
        } else if trusted {
            accessibilityWait?.invalidate()
            accessibilityWait = nil
        }
        status.applyPermissionsRow()
        PermissionsPage.refresh()
    }
}
