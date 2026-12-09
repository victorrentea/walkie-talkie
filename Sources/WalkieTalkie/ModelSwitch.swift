import Foundation

/// **🧠 The model a prompt's session answers with, switched by a gesture** (2026-11-21).
/// Victor: *"în timpul dictării să dau cu butonul de back și să-mi facă swipe dreapta …
/// să se schimbe modelul pentru acea sesiune … voi alterna între Opus High și Fable
/// Medium … în tooltip să-mi scrie un creier în față și apoi fable/med. Dacă repet
/// gestul, să bucleze … să mă întorc înapoi la ce am avut înainte"*.
///
/// 🔽 → while a prompt records marks the sentence with the next model of the ring; a flick
/// that comes back to the session's own takes the mark off. At delivery a bound session is
/// typed `/model …` and `/effort …` before the prompt (Claude Code's own slash commands), a
/// new one is launched with `--model … --effort …`. What each session was last switched to
/// is kept per session, so the next flick starts from there (until 2026-11-25 a session never
/// switched counted as Opus / high — see below).
///
/// **Only what he picks is sent, and nothing is assumed** (2026-11-25, after the Fable review
/// found the per-tty memory outliving the session — an app restart forgot it, a reused tty
/// inherited it). Victor: *"dacă îl modific explicit, injectezi model effort; dacă nu ating,
/// nu reinjectezi"*. A sentence whose ring was not moved sends no `/model` and no `/effort`.
/// The ring starts from a known model only for the very session Walkie switched in this run
/// (its tty **and** its Claude process, pid + start time); any other session's model is
/// unknown, and its ring is its own → Opus / high → Fable / medium → Sonnet / high → its own.
/// **2026-12-09: an unknown session is Opus / high, and the ring never ends in *no mark*** —
/// `ModelSwitch.assumed`, `flick`.
///
/// **Three in the ring since 2026-11-22** — Victor: *"Mai pune încă un model în listă.
/// Normal pleacă de pe Opus, apoi Fable. Dacă nu, Sonnet High"*: Opus / high (where a
/// session starts) → Fable / medium → Sonnet / high → back to its own (no switch).
enum ModelPick: String, CaseIterable {
    /// In the ring's order.
    case opusHigh, fableMedium, sonnetHigh

    var model: String {
        switch self {
        case .opusHigh: return "opus"
        case .fableMedium: return "fable"
        case .sonnetHigh: return "sonnet"
        }
    }
    var effort: String { self == .fableMedium ? "medium" : "high" }
    /// What the chip writes after the 🧠.
    /// Capitalised (2026-11-21 evening, Victor: *"Fable cu F mare"*).
    var label: String {
        switch self {
        case .opusHigh: return "Opus/high"
        case .fableMedium: return "Fable/med"
        case .sonnetHigh: return "Sonnet/high"
        }
    }
    /// The next one round the ring.
    var next: ModelPick {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
    /// Typed into a running session, one line each, before the prompt.
    var commands: [String] { ["/model \(model)", "/effort \(effort)"] }
    /// On a new session's command line.
    var cliFlags: String { "--model \(model) --effort \(effort)" }
}

enum ModelSwitch {
    /// tty → what Walkie last switched that session to, and which session that was (its Claude
    /// process — `TerminalBinding.agentProcess(onTTY:)`). Main thread. In memory on purpose: after a
    /// restart nothing is known, and nothing is assumed.
    private static var sessions: [String: (pick: ModelPick, session: TerminalBinding.TTYOwner)] = [:]

    /// The model Walkie switched **this** session to in this run; nil — unknown — for a session it
    /// never switched, one on a tty whose earlier session it did switch, a spawn, or no tty.
    static func current(tty: String?, session: TerminalBinding.TTYOwner?) -> ModelPick? {
        guard let tty, let session, let known = sessions[tty], known.session == session else { return nil }
        return known.pick
    }

    /// Whether anything is remembered for this tty — so the caller asks `ps` for the session only then.
    static func knows(tty: String?) -> Bool { tty.map { sessions[$0] != nil } ?? false }

    /// After `/model` + `/effort` landed in a session. Without the session's identity nothing is
    /// kept: a pick that cannot be tied to its session must not be read back as another's.
    static func remember(_ pick: ModelPick, tty: String, session: TerminalBinding.TTYOwner?) {
        guard let session else { sessions[tty] = nil; return }
        sessions[tty] = (pick, session)
    }

    static func forgetAll() { sessions = [:] }

    /// **Every session starts on Opus / high** (2026-12-09, Victor: *"by default, toate conversațiile
    /// pleacă pe Opus High, toate terminalele noi"*): the model of a session Walkie never switched,
    /// and the flags a new session is launched with when the ring was not moved.
    static let assumed: ModelPick = .opusHigh

    /// **What one more 🔽 → flick marks the sentence with**: the model after the one marked, round
    /// the ring for ever — never back to *no mark* (2026-12-09, Victor: *"dacă mă întorc iarăși mai
    /// apăs o dată se duce pe Opus High, dar rămâne Opus High afișat, ca să înțeleg pe ce model
    /// sunt"*). The ring starts after the session's own — the one Walkie switched it to, else
    /// Opus / high: on Opus, Fable → Sonnet → Opus → Fable …; on Fable, Sonnet → Opus → Fable ….
    /// Superseded: 2026-11-25's *an unknown session's ring starts at Opus and ends in none*.
    static func flick(marked: ModelPick?, session: ModelPick?) -> ModelPick {
        (marked ?? session ?? assumed).next
    }

    /// **The chip's 🧠 row** (2026-12-09, Victor: *"afișezi pentru scurt timp Opus High și apoi îl
    /// treci pe Fable Medium"*): right after a flick `Opus/high → Fable/med` (`from` = what the
    /// sentence was before it), settling on the pick; with no pick, the model Walkie last switched
    /// this very session to, so it stays in sight on every later prompt; nil for a session never
    /// switched (Opus / high, nothing to say).
    static func row(pick: ModelPick?, session: ModelPick?, from: ModelPick? = nil) -> String? {
        if let pick {
            if let from, from != pick { return "\(from.label) → \(pick.label)" }
            return pick.label
        }
        return session?.label
    }

    /// How long a model switch waits for a busy session's turn to end (2026-12-09).
    static let idleWait: TimeInterval = 600

    /// Polls `busy` every 0.5 s until it is false (true) or `idleWait` is spent (false). Off main.
    static func waitIdle(_ busy: () -> Bool) -> Bool {
        let until = Date().addingTimeInterval(idleWait)
        while busy() {
            if Date() > until { return false }
            Thread.sleep(forTimeInterval: 0.5)
        }
        // Claude Code marks the session idle a beat before its prompt box takes keys again.
        Thread.sleep(forTimeInterval: 0.6)
        return true
    }

    /// `~/.claude/settings.json` — where Claude Code saves `/model`'s pick as the default.
    static var settingsURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
    /// The top-level `"model": "…",` line (two-space indent, as Claude Code writes it).
    private static let modelLine = try! NSRegularExpression(pattern: #"(?m)^  "model": "([^"\\]*)""#)

    /// The default model every new session starts on, nil when the file says none.
    static func defaultModel(in text: String? = nil) -> String? {
        guard let text = text ?? (try? String(contentsOf: settingsURL, encoding: .utf8)),
              let m = modelLine.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }

    /// `text` with the default model set back to `value`; nil when nothing changes.
    static func withDefault(_ value: String, in text: String) -> String? {
        guard let m = modelLine.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range(at: 1), in: text), text[r] != value else { return nil }
        return text.replacingCharacters(in: r, with: value)
    }

    /// **Every session starts on Opus / high, whatever was switched** (2026-12-09): after the
    /// `/model` line, the default it saved is set back to `before` — only that one value, the rest
    /// of the file byte for byte. Claude Code writes the file a moment after the command, so it is
    /// looked at for 3 s.
    static func restoreDefault(_ before: String?) {
        guard let before else { return }
        for _ in 0..<6 {
            Thread.sleep(forTimeInterval: 0.5)
            guard let text = try? String(contentsOf: settingsURL, encoding: .utf8),
                  let fixed = withDefault(before, in: text) else { continue }
            do {
                try fixed.write(to: settingsURL, atomically: true, encoding: .utf8)
                Log.info("🧠 the default model for new sessions set back to \(before)")
            } catch {
                Log.error("🧠 could not set the default model back to \(before): \(error)")
            }
        }
    }

    /// **What a delivered sentence types before its words**: `/model` + `/effort` only when the ring
    /// was moved for it — never a remembered or assumed model.
    static func commands(for pick: ModelPick?) -> [String] { pick?.commands ?? [] }
}
