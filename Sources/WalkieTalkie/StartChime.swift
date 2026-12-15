import AppKit

/// **The sound of the microphone opening.** It was a falling "womp" for one
/// morning (2026-10-01); Victor then asked for it out — *"înlocuiește-l cu un
/// hârâit ca de transmisie (white noise scurt), debifat by default în meniu"* —
/// and it plays only while the `Start/Stop Sounds` row is ticked. Synthesised white
/// noise until 2026-10-05, when he picked a real one from youtu.be/nt71N59hydQ
/// and cut it himself (*"Am pus clipul pe care îl doresc în Downloads tăiat
/// frumos. Pune-l pe ăla la volum mic"*): `assets/start-squelch.wav` is his
/// 0.26 s mp3, mono 44.1 kHz, −15 dB (peak −19 dBFS), led by 150 ms of silence —
/// `play()` was starting and he heard nothing, because the built-in speakers
/// wake late and swallowed the whole short clip, where the old 0.32 s hiss
/// outlasted the wake.
/// The silence goes on **both** channels before the mono mix (`adelay=150:all=1`):
/// on the left alone it summed two copies 150 ms apart — *"să hârâie o singură
/// dată, nu de 2 ori"*.
///
/// **A sentence bound for the terminal opens with the other radio** (2026-11-26,
/// Victor: *"use the second type of radio squelch when I start a conversation
/// bound to a terminal. Use that other sound to distinguish"*): ChatGPT voice's
/// `chat-voice-on.wav` — the squelch 22 % higher plus a rising roger beep — so
/// the ear tells a prompt to the bound agent from every other sentence (caret,
/// plain, ⚡ question, new session), which keep `start-squelch.wav`. Same
/// `Start/Stop Sounds` tick for both.
///
/// **And when the microphone closes, the same radio fading out** (2026-12-04, Victor:
/// *"vreau să pui un sunet de radio squelch și când închid dictarea, cu sau fără … acel
/// bip adițional, dacă e bound"*, then *"când închide microfonul să fie cumva faded out,
/// să se diferențeze de cel care deschide. Tot acel squelch, dar cumva diferit"*):
/// `stop-squelch.wav` / `stop-squelch-bound.wav` are the two files above with the burst
/// of static faded linearly to silence — from 10 ms after its onset, over 150 ms (plain)
/// and 130 ms (bound, whose roger beep stays, its last 80 ms faded). The opening swells
/// (RMS −33 → −30 dBFS across the burst), the closing falls (−35 → −42).
/// `tools/build-stop-squelch.py` cuts them. Picked by where the sentence is going at the
/// close — stop or cancel. A wake candidate the decode rejected is silent at both ends.
///
/// **The close is a sparkle since 2026-12-04, evening** (Victor, pointing at myinstants'
/// *sparkle_hitsound*: *"pune acest sunet la finalul dictării … în locul radio squelch-ului
/// … la orice dictare, când o închid"*): `stop-sparkle.wav` closes every sentence — caret,
/// bound terminal, new session, ⚡ question, plain — with no bound variant. His 1.68 s mp3
/// cut to its 0.85 s of sound (70 ms fade), mono, −12 dB (peak −18 dBFS), led by the same
/// 150 ms of silence. The two `stop-squelch*.wav` stay in `assets/`, unplayed.
///
/// **A cancel tears paper** (same evening, Victor, on myinstants' *tear paper*: *"la volum
/// un pic mai mic și să-l pui pe Cancel … când promptarea este anulată sau dictarea sau
/// orice"*): `cancel-tear.wav` in place of the sparkle — 0.49 s of the 1.18 s mp3 (its
/// sound, from 60 ms; 60 ms fade), mono, −17 dB (peak −21 dBFS, 3 dB under the sparkle),
/// the same 150 ms lead silence.
///
/// **A cancel is an error beep since 2026-12-06** (Victor, on myinstants' *error-100*: *"sunetul
/// de cancel să fie asta, trimuind liniștea din laterale"*): `cancel-error.wav` — the 0.33 s of
/// sound in his 1.95 s mp3 (0.64 → 0.97 s), mono, −10 dB (peak −31 dBFS, RMS −40 dB like the
/// tear: beeps are dense, so a matching peak would have been 11 dB louder), the same 150 ms lead
/// silence. `cancel-tear.wav` stays in `assets/`, unplayed. **One buzz, not two, since 2026-12-08**
/// (Victor: *"lasă un singur buzz dacă dau cancel"*): its first 80 ms buzz and the 20 ms gap after it
/// are cut out (samples 7056–11466), the 200 ms one stays — 0.39 s, the lead silence kept.
///
/// **One radio for every sentence since 2026-12-05** (Victor: *"tonul de final pentru absolut
/// toate dictările să fie cele două sunete de sfârșit, dar inversate, iar tonul de început pentru
/// toate dictările să fie cel de la începutul cu terminal bound … cancel rămâne foaia ruptă"*):
/// every opening is `chat-voice-on.wav` (squelch + the rising roger beep, ~1250 → 1700 Hz),
/// every close is `chat-voice-off.wav` — its mirror: the same two tones falling (1700 → 1250 Hz),
/// then the squelch — and a cancel still tears paper. `bound` no longer picks a file; the
/// callers keep passing it, unused. `start-squelch.wav` and the sparkle stay in `assets/`,
/// unplayed. The phone plays the same three (Victor Net → `/chime?k=bound|close|cancel`).
///
/// **A sentence to the bound terminal opens on the beeps alone** (2026-12-05, Victor: *"dacă
/// dictez bound la un terminal deja conectat, atunci să nu mai facă hârâitul de început … pentru
/// că metafora e că deja sunt conectat și atunci direct vorbesc cu el"*): `roger-beep.wav` is
/// `chat-voice-on.wav` from 0.35 s (the two tones, low → high, no squelch), led by the same
/// 150 ms of silence. Every other sentence keeps squelch + beeps; every close is unchanged.
///
/// **Every close is the two beeps alone, falling, since 2026-12-07** (Victor: *"sunetul de final,
/// la finalul dictării, trebuie să fie fără radio scroll și doar două bipuri inversate decât cele
/// de la început"*): `roger-beep-off.wav` is `chat-voice-off.wav` cut at 0.31 s — the 150 ms lead
/// silence, then 1700 → 1250 Hz, ending in its own silence, so no fade — the mirror of
/// `roger-beep.wav`. `chat-voice-off.wav` stays in the bundle for `VoiceDialog`. **Then the very tones of the opening**
/// (*"durata tonurilor trebuie să fie aceeași și la început și la final"*): `roger-beep.wav` cut at
/// its quiet point between the tones and the halves swapped, led by 400 ms of silence so a
/// waking Bluetooth speaker does not swallow the first tone.
enum StartChime {

    /// `UserDefaults` beside `autosend`: a preference, not data. Absent = off.
    static let defaultsKey = "startSquelch"

    static var isOn: Bool {
        get { UserDefaults.standard.bool(forKey: defaultsKey) }
        set { UserDefaults.standard.set(newValue, forKey: defaultsKey) }
    }

    /// The menu row's title.
    /// `Start/Stop Sounds` since 2026-12-04 (Victor: *"Start/Stop Sounds (în loc de Radio
    /// squelch)"*): the row is both ends now, and the close is a sparkle, not radio.
    /// 2026-12-09, Victor: *"play start stop sounds … și pune un emoji de sunet după el"*.
    static let menuTitle = "Play Start/Stop Sounds 🔊"

    static let openFile = "chat-voice-on.wav"
    static let boundFile = "roger-beep.wav"
    /// Read by Victor Net, which hands the squelch to the phone.
    static let phoneNote = Notification.Name("ro.victorrentea.walkie.squelch")

    static let closeFile = "roger-beep-off.wav"
    static let cancelFile = "cancel-error.wav"

    private static let sounds: [String: NSSound] = {
        var out: [String: NSSound] = [:]
        for name in [openFile, boundFile, closeFile, cancelFile] { out[name] = load(name) }
        return out
    }()

    /// The file a start plays (the beeps alone for the bound terminal), a close, a cancel.
    static func file(bound: Bool, closing: Bool = false, cancelled: Bool = false) -> String {
        cancelled ? cancelFile : closing ? closeFile : (bound ? boundFile : openFile)
    }

    /// `closing`: the microphone closing — the two beeps falling, no squelch, for every sentence.
    /// `cancelled`: the sentence was cancelled — the error beep, whatever it was.
    static func play(bound: Bool = false, closing: Bool = false, cancelled: Bool = false) {
        guard isOn else { return }
        // ☎️ A Claude Desktop voice call is on (2026-12-09): its microphone hears this too.
        guard !ClaudeVoice.silencing else { Log.info("📻 squelch silent — a Claude Desktop voice call is on"); return }
        let name = file(bound: bound, closing: closing, cancelled: cancelled)
        // **And in the phone's headphones** (2026-11-27): Victor Net forwards this to the
        // phone, which plays the same radio only while its music plays — the sign he is
        // wearing them (`PhoneMediaPause.watchSquelch` there).
        DistributedNotificationCenter.default().postNotificationName(
            phoneNote, object: nil, userInfo: ["file": name], deliverImmediately: true)
        guard let sound = sounds[name] else { Log.error("📻 radio squelch: no \(name) loaded — silent"); return }
        // One radio at a time: a close right after an open (or the reverse) cuts it.
        for other in sounds.values where other.isPlaying { other.stop() }
        let ok = sound.play()
        Log.info(String(format: "📻 radio squelch (%@): play() %@ %@, %.2f s, volume %.2f", cancelled ? "cancelled" : closing ? "mic closed" : "mic open", name, ok ? "started" : "REFUSED", sound.duration, sound.volume))
    }

    /// **☎️ Claude Desktop's microphone opened** (2026-12-10, Victor: *"play a sound when
    /// Claude desktop starts listening … the radio squelch in the two tones"* — he had started
    /// talking before it listened): every sentence's opening, `chat-voice-on.wav`, played
    /// through the call's silencing, under the same `Start/Stop Sounds` tick.
    static func playCallOpen() {
        guard isOn else { Log.info("📻 Claude Desktop listens — silent, Start/Stop Sounds is off"); return }
        guard let sound = sounds[openFile] else { Log.error("📻 no \(openFile) loaded — silent"); return }
        for other in sounds.values where other.isPlaying { other.stop() }
        let ok = sound.play()
        Log.info("📻 radio squelch (Claude Desktop listens): play() \(openFile) \(ok ? "started" : "REFUSED")")
    }

    /// **☎️ Static until Claude Desktop listens** (2026-12-11, Victor: *"un radio squelch până când
    /// el efectiv … deschide microfonul … de foarte multe ori încep și vorbesc direct"*): from the
    /// confirmed wake to `.micOpened` (or the flow's failure) `claude-connecting.wav` loops; then the
    /// two-tone opening above says *talk now*. Same `Start/Stop Sounds` tick. Any thread.
    /// **A soft pip, not static** (same day, Victor: *"the radio squelch is really, really annoying
    /// … put some gentle beeps that suggest that I need to wait, but still are not disturbing"*):
    /// one 140 ms sine at 784 Hz (G5), half-sine fades, peak -33 dB, every 1.1 s.
    /// **Fast ticks** (2026-12-15, Victor: *"bipuri tică-tică-tică rapide … la volum mai mic"*, no
    /// phone-ring pauses): 35 ms tick/tock at 1320 / 990 Hz, 8 a second, peak -32 dB —
    /// `helpers/make-connecting-ticks.py` writes the file.
    static let connectingFile = "claude-connecting.wav"
    private static let connecting: NSSound? = {
        let s = load(connectingFile)
        s?.loops = true
        return s
    }()

    static func startConnecting() {
        guard isOn else { return }
        DispatchQueue.main.async {
            guard let s = connecting else { Log.error("📻 no \(connectingFile) loaded — no static"); return }
            if !s.isPlaying { s.play() }
            Log.info("📻 static on — Claude Desktop is not listening yet")
        }
    }

    static func stopConnecting() {
        DispatchQueue.main.async {
            guard let s = connecting, s.isPlaying else { return }
            s.stop()
            Log.info("📻 static off")
        }
    }

    /// `Resources/<name>` installed, `assets/<name>` from a `.build` binary;
    /// nil (silence) when neither is there.
    private static func load(_ name: String) -> NSSound? {
        var candidates: [URL] = []
        if let res = Bundle.main.resourcePath { candidates.append(URL(fileURLWithPath: res).appendingPathComponent(name)) }
        var dir = URL(fileURLWithPath: CommandLine.arguments[0], relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
            .standardizedFileURL.resolvingSymlinksInPath().deletingLastPathComponent()
        for _ in 0..<4 { candidates.append(dir.appendingPathComponent("assets/\(name)")); dir = dir.deletingLastPathComponent() }
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
            .flatMap { NSSound(contentsOf: $0, byReference: false) }
    }
}
