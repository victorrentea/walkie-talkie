import AppKit

/// **The whoosh of a sentence leaving** (2026-11-27, Victor: *"put a sound like a
/// push, like sending a mail … something flashing out fast when the prompt is
/// actually shipped, delivered into the terminal, bound, caret or wherever it
/// goes"*). Mail's own *Mail Sent* sound, played from `recordDelivery` — the one
/// place every route reports a landing (bound terminal, caret, new session, ⚡
/// question). Never for an `undelivered` prompt or a desk test route.
///
/// **Thinner since 2026-12-02** (Victor: *"a less intense sound, shorter, thinner,
/// quieter — it's a bit disturbing"*): Messages' own send swoop (`SentMessage.caf`,
/// 0.49 s against Mail's 1.5 s) at volume 0.3 instead of Mail Sent at 0.5.
///
/// **At the caret only** (same day, Victor: *"only when I prompt or dictate at the
/// caret … to understand when it was taken, sent"*): a terminal, a new session and
/// a ⚡ question show their own landing; the caret shows none.
///
/// **Off by default since 2026-12-02** (Victor: *"scoate cu totul sunetul pentru
/// moment"*): plays only when the `sentWhoosh` default is set to true.
enum SentSound {

    static let defaultsKey = "sentWhoosh"

    static var isOn: Bool {
        UserDefaults.standard.object(forKey: defaultsKey) as? Bool ?? false
    }

    static let path = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/SentMessage.caf"

    private static let sound: NSSound? = {
        guard let s = NSSound(contentsOfFile: path, byReference: true) else { return nil }
        s.volume = 0.3
        return s
    }()

    /// `to`: the landing's label, only for the log.
    static func play(to: String) {
        guard isOn, ProcessInfo.processInfo.environment["RELAY_SHOOT"] == nil else { return }
        guard !ClaudeVoice.silencing else { return }   // ☎️ a Claude Desktop voice call is on (2026-12-09)
        guard let sound else { Log.error("📨 sent whoosh: \(path) did not load — silent"); return }
        DispatchQueue.main.async {
            if sound.isPlaying { sound.stop() }
            let ok = sound.play()
            Log.info("📨 sent whoosh → \(to)\(ok ? "" : " — play() REFUSED")")
        }
    }
}
