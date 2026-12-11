import Foundation

/// **⚡ A quick question: answered by a fast model, beside the pointer**
/// (2026-10-09). Victor: *"a dumb mode or a quick fast mode to this walkie-talkie
/// that will answer as fast as it can"*, on his subscription, not an API key.
///
/// **One `claude -p` kept started, used for one question, then replaced.** A
/// cold `claude -p` costs ~2 s to start and ~2 s to exit around a 1.5 s answer
/// (measured 2026-10-09, `evals/quick-ask/`); one already running answers its
/// first words in ~0.5 s. Each process takes exactly one question — Victor:
/// *"a conversation history over the day … will make it slower after a
/// while"* — and the next one is started the moment it has answered, so the
/// start-up is paid while he is not waiting.
///
/// **Lean on purpose**: its own short system prompt instead of Claude Code's,
/// no tools, no MCP servers, no settings files (no hooks, no CLAUDE.md), run
/// from `~/.walkie-talkie/quick/` — ~700 input tokens instead of ~104 000, and
/// the first word ~0.1 s sooner. Opus at low effort unless `WT_QUICK_MODEL` /
/// `WT_QUICK_EFFORT` (env or `elevenlabs.env`) say otherwise.
///
/// **Then the answer is checked, twice** (2026-10-10, Victor: *"după ce termină
/// de scris, trebuie să înceapă să caute pe net dovezi … ridici un subagent
/// adversarial care să critice. Asta e rețeta"*): 🔎 a second process with
/// WebSearch/WebFetch confirms or corrects the answer and cites its sources,
/// then 🧐 a third, told to break it, reviews answer + sources. Each one is
/// started while the stage before it runs, so its start-up is not waited for.
/// The ✕ on the pop-up, or 🔼 ←, stops whatever stage is running.
///
/// **A question is a prompt whose outcome is an answer** (2026-10-15, Victor:
/// *"all the features available for prompting should be available as well for
/// questioning … It's kind of like an ask mode"*): the envelope comes with it —
/// the screen, the shots and crops as pictures (content blocks, labelled 📸n,
/// so the lean process needs no Read tool), the highlights and picks as text.
/// **And it can be followed up** (same day: *"I should be able to fire a
/// follow-up question … I don't expect to have more than two or three such
/// turns"*): the turns before it ride as a transcript at the top of the same
/// message, their pictures with them — each process still takes one message.
final class QuickAsk {
    static let shared = QuickAsk()

    static let systemPrompt = """
        You answer Victor's spoken questions, dictated by voice, so the words may \
        contain recognition mistakes: answer what he most likely meant. Be brief: \
        what was asked in one short sentence, plus at most one closely related fact \
        worth knowing; plain text, no markdown, no lists unless asked. \
        Answer in the language of the question (Romanian or English). \
        The question may carry what was on his screen: pictures labelled 📸n, \
        selected text and picked elements in brackets, and file paths you cannot \
        open — use them to understand what he is asking about. When earlier turns \
        of the conversation are given, answer the last question in their light. \
        \(lookItUp)
        """
    /// **What memory cannot know is not answered from memory** (2026-11-24, Victor:
    /// *"if my question flagrantly, obviously … requires recent data or forces an
    /// internet research, do not answer from your training data. Rather than saying
    /// you cannot research internet, because the second stage is deliberately spinning
    /// off agents to research internet … You could just say let me Google that"*).
    /// The first stage has no tools and said *I cannot browse* while 🌐 was already
    /// searching under it; now it says only that it is being looked up.
    static let lookItUp = """
        A web search of the same question starts right after you and its answer \
        replaces yours. So when the question plainly needs what you cannot know from \
        memory — today's or recent news, events, prices, scores, weather, schedules, \
        versions, anything that may have changed since your training — do not answer \
        from memory, do not guess, and never say that you cannot search, browse or \
        know: reply with only a few words saying it is being looked up, like \
        "Let me Google that…", in the question's language.
        """
    /// **Each check writes the whole answer again** (2026-10-10, Victor: *"un
    /// răspuns imediat, apoi unul căutat, apoi unul criticat … în funcție de cât
    /// timp îl las"*): the pop-up always holds the best answer so far, so closing
    /// it at any moment leaves him with a complete one.
    /// **Only the proven facts, in his language, no quotes** (2026-10-10,
    /// Victor: *"Islanda are aproximativ 396.500 de locuitori … aproape două
    /// treimi din ei locuiesc în regiunea capitalei. Atât"*; *"nu vreau citat
    /// verbatim din site"*): the quote is written only inside the marker, for
    /// the link to select it on the page.
    static let citeFormat = cite(length: """
        As short as possible: what was asked, in one short sentence, plus at most \
        one closely related fact worth knowing.
        """)
    /// **🪏 dig more is longer**: the new things it found are the point of it.
    static let digCiteFormat = cite(length: """
        What was asked, in one short sentence, then what the new sources add, in \
        a few short sentences (at most six in all), the most useful first.
        """)
    private static func cite(length: String) -> String { """
        Reply in the language of the question, plain text, no markdown. \(length) \
        Never quote or translate the sources in the \
        answer, and never mention the checking, the sources or what changed. Right \
        after each claim put a marker [n: "<quote>"], where the quote is a short \
        passage (under 15 words) copied character for character, in the page's own \
        language, from page n that proves the claim — it is never shown, it selects \
        that passage when the page opens. After the answer, one line per source, \
        nothing else on it: [n] <url>. Last, only if the substance of your answer \
        differs from the one you were given, a line with just: CHANGED
        """ }
    static var webPrompt: String { """
        You were given a spoken question by Victor and a quick answer to it, written \
        from memory without any checking — it may only say that it is being looked \
        up, then the answer is yours to find. Search the web for evidence, writing \
        nothing before your searches are done, and write the answer again: \
        corrected where the sources say otherwise, completed where they add \
        something that matters.
        """ + videoHint + " " + citeFormat }
    static var reviewPrompt: String { reviewTask + " " + citeFormat }
    /// The review after a 🪏 dig more keeps what it found, at its length.
    static var digReviewPrompt: String { reviewTask + " Keep the new information that holds up. " + digCiteFormat }
    private static var reviewTask: String { """
        You are an adversarial reviewer. You get a spoken question by Victor and an \
        answer to it with quotes and sources. Assume it is wrong somewhere and try \
        to prove it: open the cited pages and check that each quote is really \
        there and really means what the answer says (out of context, outdated, \
        about something else, a weak source); look for what is missing and \
        changes the answer.
        """ + (youTube == nil ? "" : " A video's quote is checked in its transcript.") + videoHint + """
         Write nothing before your checks are done, then write the answer again, fixed.
        """ }

    /// **▶️ What people said on camera is a source too** (2026-11-19, Victor:
    /// *"when you do the research on question mode … include in your research
    /// YouTube transcripts of videos … When someone comes out and speaks in front
    /// of a camera, they really mean what they're saying"*). The 🔎 check, 🪏 more
    /// and the 🧐 review may run one command besides WebSearch/WebFetch:
    /// `helpers/yt-transcript` (`search "<query>"` lists videos through yt-dlp,
    /// `<url>` prints the transcript in ~20 s lines stamped `[m:ss = Ns]`), copied
    /// to `~/.walkie-talkie/tools/`, read-only and outside the workers' own folder
    /// (a path with no space, for the permission rule), and allowed as `Bash(<that path>:*)` — any other command is refused,
    /// `-p` having no one to ask. A video is cited at its moment (`&t=Ns`).
    /// Measured on *"who said delete half of your markdowns once you switch to
    /// Opus 5.5"*: the web alone found a blog's paraphrase; the review, reading
    /// the transcript, found Boris Cherny in the YC interview at 6:58.
    /// No yt-dlp → the tools and prompts are the web's alone, as before.
    static let youTube: String? = {
        let fm = FileManager.default
        guard ["/opt/homebrew/bin/yt-dlp", "/usr/local/bin/yt-dlp"].contains(where: fm.isExecutableFile(atPath:)) else {
            Log.info("⚡ ▶️ no yt-dlp — the checks search the web without YouTube")
            return nil
        }
        var sources: [URL] = []
        if let res = Bundle.main.resourcePath { sources.append(URL(fileURLWithPath: res).appendingPathComponent("yt-transcript")) }
        var dir = URL(fileURLWithPath: CommandLine.arguments[0],
                      relativeTo: URL(fileURLWithPath: fm.currentDirectoryPath)).standardizedFileURL.resolvingSymlinksInPath()
        for _ in 0..<5 {
            dir = dir.deletingLastPathComponent()
            sources.append(dir.appendingPathComponent("helpers/yt-transcript"))
        }
        let bin = Outbox.home.appendingPathComponent("tools")
        let dest = bin.appendingPathComponent("yt-transcript")
        guard let source = sources.first(where: { fm.fileExists(atPath: $0.path) }),
              !dest.path.contains(" ") else {
            Log.error("⚡ ▶️ yt-transcript not found beside the binary (or a home with a space) — no YouTube in the checks")
            return nil
        }
        do {
            try fm.createDirectory(at: bin, withIntermediateDirectories: true)
            try? fm.removeItem(at: dest)
            try fm.copyItem(at: source, to: dest)
            try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dest.path)
        } catch {
            Log.error("⚡ ▶️ could not install yt-transcript: \(error)")
            return nil
        }
        return dest.path
    }()
    private static var videoHint: String {
        guard let yt = youTube else { return "" }
        return " " + """
            Videos are sources too: what people say on camera (talks, interviews, \
            podcasts, launch streams) is often written nowhere else, so whenever the \
            answer may lie in what someone said, look on YouTube as well, with this \
            command only: `\(yt) search "<query>"` lists videos, `\(yt) <video url>` \
            prints its transcript with timestamps a page at a time (`… from <seconds>` \
            for the next page), and `\(yt) <video url> find "<words>"` only the moments \
            that say them. Cite a video by its watch URL with \
            &t=<seconds>s at the moment the words are said; the quote is words from \
            the transcript.
            """
    }
    /// A YouTube page: no text fragment on its link (the moment is in `&t=`).
    static func isVideo(_ url: URL) -> Bool {
        let host = (url.host ?? "").lowercased()
        return host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com")
    }
    /// **🌐 More: one more round on the web** (2026-10-22, Victor: *"un buton mic …
    /// more, prin care să mai solicit mai mult research pe internet … mai multe
    /// dovezi și alte surse"*). Given the answer already checked and the sources it
    /// used, so the round goes looking somewhere else.
    /// **To learn more, not only to confirm** (2026-10-23, Victor: *"când îți spun
    /// să dig deeper … nu doar să îmi susții sau să-mi infirmi … ci să cauți cumva
    /// mai profund, mai multe surse, nu doar cu scopul de a valida informația, ci
    /// de a mai aduna alte informații noi"*) — at `digCiteFormat`'s length.
    ///
    /// **A team of Sonnets, then one merge** (2026-11-19, Victor: *"when i click dig
    /// more, dispatch 4 sonnets agents to research this topic thoroughly then merge
    /// their results. If I click dig more again, dispatch 8. 3rd time is not
    /// possible"*): each researcher digs in one direction (`digAngles`, the first
    /// `diggers(round:)` of them), all at once; the quick model merges what came
    /// back (`mergePrompt`) and 😠 reviews the merge as before.
    static func diggerPrompt(_ angle: String) -> String { """
        You are one of several researchers digging, at the same time, into a spoken \
        question by Victor that already has an answer checked on the web, with the \
        sources it used. Each researcher has its own direction; yours is \(angle). \
        Stay in it — the others cover the rest. Research it thoroughly: several \
        searches, open the pages, prefer primary, specialised and recent sources \
        other than the ones already used. The point is not to confirm the answer \
        again but to find what it does not say yet — details, numbers, causes, \
        context, exceptions, what changed lately — and what contradicts it. Write \
        nothing before your research is done.
        """ + videoHint + " " + cite(length: """
        Report up to eight short findings, one per line, the most useful first; \
        say plainly when your direction turned up nothing new.
        """) }
    /// One direction per researcher; a 🪏 round of 4 takes the first four.
    static let digAngles = [
        "primary and official sources: the makers, the authorities, original documents, specifications, announcements",
        "what changed lately: news, releases and developments of the last months",
        "the other side: criticism, limitations, exceptions, controversies, what goes wrong",
        "what the people involved said in their own words: talks, interviews, podcasts, posts",
        "numbers: data, statistics, measurements, benchmarks, studies",
        "practice: forums, Q&A sites, issue trackers, reviews — how it works out for the people who use it",
        "background: history, causes, how it came to be, how it compares with the alternatives",
        "depth: academic papers, specialised publications, in-depth documentation, sources in other languages",
    ]
    /// How many researchers the n-th round dispatches (round 1 is the first web
    /// check): 4, then 8, then none — the link is gone after `lastRound`.
    static func diggers(round: Int) -> Int? {
        switch round { case 2: return 4; case 3: return 8; default: return nil }
    }
    static let lastRound = 3
    static var mergePrompt: String { """
        You get a spoken question by Victor, the answer he already has, and the \
        reports of several researchers who dug in different directions for what it \
        does not say yet, each citing its own numbered sources. Merge them into one \
        answer: keep the new findings that matter most, drop repeats and what \
        nothing in a report supports, and where reports disagree prefer the better \
        sourced claim. Use only what the reports cite: carry each claim's quote over \
        exactly as its report gives it, with that report's URL, and number the \
        sources again from 1.
        """ + " " + digCiteFormat }
    /// A question with no answer by then is given up.
    static let timeout: TimeInterval = 45
    /// **The answer as shown** (2026-10-10, Victor: *"nu mă interesează să văd
    /// URL-urile complete … pune în paranteze rotunde numele site-ului, iar la
    /// hover … URL-ul complet. La click … să mă ducă la acel site, preferabil
    /// selectând textele"*): every `[n: "quote"]` becomes a blue ↗, a
    /// link (`ReplyPanel.link`) to its page with the quote selected there by a
    /// text fragment (`#:~:text=`) — the quote itself is never shown; the
    /// `[n] url` lines and `CHANGED` go. `changed` says the answer is not the one before it in substance.
    static func cited(_ raw: String) -> (text: String, changed: Bool) {
        var urls: [String: URL] = [:]
        var lines: [String] = []
        var changed = false
        let sourceLine = try! NSRegularExpression(pattern: #"^\s*\[(\d+)\]\s*(?:\S.*?\s)?(https?://\S+?)[).,]?\s*$"#)
        for line in raw.components(separatedBy: "\n") {
            let ns = line as NSString
            if let m = sourceLine.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
               let url = URL(string: ns.substring(with: m.range(at: 2))) {
                urls[ns.substring(with: m.range(at: 1))] = url
                continue
            }
            if line.trimmingCharacters(in: .whitespaces) == "CHANGED" { changed = true; continue }
            lines.append(line)
        }
        var text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        // [n: "quote"] (any of „" “” quotes), or a bare [n].
        let marked = try! NSRegularExpression(pattern: #"\s*\[(\d+)(?::\s*[„"“](.*?)[”"“]\s*)?\]"#)
        let ns = text as NSString
        var out = "", at = 0
        for m in marked.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: at, length: m.range.location - at))
            at = m.range.location + m.range.length
            guard let url = urls[ns.substring(with: m.range(at: 1))] else { continue }
            let quote = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : ""
            // **Just a blue ↗** (same day, Victor: *"doar o iconiță care să arate
            // o săgeată … pe un albastru, fără subliniere"*): the site's name is
            // the hover's, with the rest of the URL.
            out += " " + ReplyPanel.link("↗", quote.isEmpty || isVideo(url) ? url : fragment(url, quote: quote))
        }
        out += ns.substring(from: at)
        text = out.replacingOccurrences(of: " +([.,;:])", with: "$1", options: .regularExpression)
        return (text, changed)
    }

    /// `url` with `quote` selected when the page opens: Chrome's text fragment.
    /// A long quote is matched by its first and last words, which survive the
    /// small differences a model makes in the middle.
    static func fragment(_ url: URL, quote: String) -> URL {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "._~!$'()*+;=:@/?")
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s }
        let words = quote.split(whereSeparator: \.isWhitespace).map(String.init)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "…")) }.filter { !$0.isEmpty }
        guard !words.isEmpty else { return url }
        let directive = words.count > 8
            ? "text=" + enc(words.prefix(4).joined(separator: " ")) + "," + enc(words.suffix(4).joined(separator: " "))
            : "text=" + enc(words.joined(separator: " "))
        var s = url.absoluteString
        s += s.contains("#") ? ":~:" + directive : "#:~:" + directive
        return URL(string: s) ?? url
    }

    /// The web check.
    static let checkTimeout: TimeInterval = 120
    /// A 🪏 researcher: told to be thorough, so longer than the check; the ones
    /// not back by then are merged without.
    static let digTimeout: TimeInterval = 180
    static let mergeTimeout: TimeInterval = 90
    /// **The review is Fable's, and it takes longer** (2026-11-19, Victor:
    /// *"Adversarial review this with the Fable is super important for me"*):
    /// `WT_QUICK_REVIEW_MODEL` (`fable`) at `WT_QUICK_REVIEW_EFFORT` (`medium`) —
    /// a better model at a higher effort than the Opus-low it checks. Measured on
    /// one question with a transcript to read: 106 s, so 120 s would cut it.
    static let reviewTimeout: TimeInterval = 240
    /// The tools a check has, and the ones it may use without asking.
    static var webTools: String { youTube == nil ? "WebSearch,WebFetch" : "WebSearch,WebFetch,Bash" }
    static var webAllowed: String { youTube.map { "WebSearch,WebFetch,Bash(\($0):*)" } ?? "WebSearch,WebFetch" }

    /// **One turn of a conversation** (2026-10-15): what was asked — the whole
    /// envelope — the pictures that came with it, and the best answer it got
    /// (the reviewed one, else the searched one, else the quick one).
    struct Turn: Codable {
        var question: String
        var images: [String]
        var answer: String
        /// The pop-up's header for it (`⚡ ↳ …`) — to show it again after a restart.
        var label: String? = nil
    }
    /// The turns a follow-up carries — Victor expects *"two or three"*.
    static let turnsKept = 4
    /// Pictures in one message, newest kept.
    static let imagesKept = 8

    /// **The message a stage gets**: the turns before it as a transcript, then
    /// this question — and every picture of the conversation, each behind its
    /// `📸n` label (`📸n of question k` for an earlier turn's).
    static func framed(_ question: String, history: [Turn]) -> String {
        guard !history.isEmpty else { return question }
        var lines = ["Earlier in this conversation:", ""]
        for (i, t) in history.enumerated() {
            lines.append("Question \(i + 1): \(t.question)")
            lines.append("Answer \(i + 1): \(t.answer.isEmpty ? "(no answer yet)" : t.answer)")
            lines.append("")
        }
        lines.append("Now the follow-up question:")
        lines.append(question)
        return lines.joined(separator: "\n")
    }

    /// **The ⚡ conversation, handed to an agent** (2026-11-24, Victor: *"transmite
    /// … ce am discutat deja ca întrebări"*): a follow-up question turned into a
    /// new session's prompt (🔼 ↑) carries the turns before it, each question as
    /// it was asked (its envelope, pictures named there) and the best answer it
    /// got. One clause under the words; nil with nothing before it.
    static func carried(_ turns: [Turn]) -> String? {
        guard !turns.isEmpty else { return nil }
        var lines = ["[Before this, I asked these as ⚡ quick questions — continue from them:"]
        for (i, t) in turns.enumerated() {
            lines.append("Q\(i + 1): " + t.question.trimmingCharacters(in: .whitespacesAndNewlines))
            for p in t.images { lines.append("  📸 " + p) }
            let a = ReplyPanel.plain(t.answer).trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append("A\(i + 1): " + (a.isEmpty ? "(no answer yet)" : a))
        }
        return lines.joined(separator: "\n") + "]"
    }

    static func pictures(_ images: [String], history: [Turn]) -> [(label: String, path: String)] {
        var all: [(String, String)] = []
        for (i, t) in history.enumerated() {
            for p in t.images { all.append((label(p) + " of question \(i + 1)", p)) }
        }
        for p in images { all.append((label(p), p)) }
        return Array(all.suffix(imagesKept))
    }

    private static func label(_ path: String) -> String {
        ScreenCapture.number(of: path).map { "📸\($0)" } ?? "📸"
    }

    /// The text alone, or the text after its pictures as content blocks. A
    /// picture that cannot be read is left out, never the question.
    static func content(_ text: String, pictures: [(label: String, path: String)]) -> Any {
        var blocks: [[String: Any]] = []
        for (label, path) in pictures {
            guard let data = FileManager.default.contents(atPath: path) else { continue }
            let ext = (path as NSString).pathExtension.lowercased()
            let type = ext == "png" ? "image/png" : ext == "gif" ? "image/gif" : ext == "webp" ? "image/webp" : "image/jpeg"
            blocks.append(["type": "text", "text": label + ":"])
            blocks.append(["type": "image", "source": ["type": "base64", "media_type": type,
                                                       "data": data.base64EncodedString()]])
        }
        guard !blocks.isEmpty else { return text }
        blocks.append(["type": "text", "text": text])
        return blocks
    }

    /// The follow-ups of one question, after its answer. Each gets its text so
    /// far, and `done: true` once, with the last of it — or why it failed.
    struct Checks {
        var web: (_ text: String, _ done: Bool) -> Void
        var review: (_ text: String, _ done: Bool) -> Void
        /// Everything is over: answered and checked, failed, or cancelled.
        var end: () -> Void
        /// Each search and page a check took, as it takes them (`WebStep`).
        var step: (_ stage: Stage, _ step: WebStep) -> Void = { _, _ in }
        /// 🪏 researchers back so far, of how many; `done == of` — the merge runs.
        var dug: (_ done: Int, _ of: Int) -> Void = { _, _ in }
    }

    enum Stage { case web, review }

    /// **What a check did on the web** (2026-11-09, Victor: *"după ce termini un
    /// search de internet … să-mi arăți … domeniile și căutările pe net, termenii pe
    /// care i-ai folosit într-o listă cu font mic … cu scrollbar"*): read off the
    /// stream-json — a `WebSearch` call's query, its result links when it returns
    /// (`tool_use_result.results`), a `WebFetch` call's URL.
    enum WebStep {
        case search(String)
        case results(query: String, urls: [URL])
        case fetch(URL)
    }

    /// **The sites the web check went through, by domain** (2026-11-09, second
    /// pass, Victor: *"doar numele domeniului … cu un glob în fața lor … review-urile
    /// nu mă interesează … doar la hover … ce URL-uri ai deschis … cu bule dacă sunt
    /// mai multe"*): every page it fetched and every link a search brought back, its
    /// domain listed once, first seen first, its pages behind it. No queries.
    struct Trail {
        private var sites: [(domain: String, urls: [URL])] = []
        var isEmpty: Bool { sites.isEmpty }

        mutating func add(_ step: WebStep) {
            switch step {
            case .search: break
            case .results(_, let urls): urls.forEach { add($0) }
            case .fetch(let url): add(url)
            }
        }

        private mutating func add(_ url: URL) {
            let d = Trail.domain(url)
            guard !d.isEmpty else { return }
            if let i = sites.firstIndex(where: { $0.domain == d }) {
                if !sites[i].urls.contains(url) { sites[i].urls.append(url) }
            } else {
                sites.append((d, [url]))
            }
        }

        /// One line a site: `<domain>\t<url>\t<url>…` — `ReplyPanel.trailSites` reads it back.
        var text: String {
            sites.map { ([$0.domain] + $0.urls.map(\.absoluteString)).joined(separator: "\t") }.joined(separator: "\n")
        }

        /// `srv1.worldometers.info` → `worldometers.info`; `bbc.co.uk` stays whole.
        static func domain(_ url: URL) -> String {
            var labels = (url.host ?? "").lowercased().split(separator: ".").map(String.init)
            if labels.first == "www" { labels.removeFirst() }
            let keep = labels.count >= 3 && labels[labels.count - 1].count == 2 && labels[labels.count - 2].count <= 3 ? 3 : 2
            return labels.suffix(keep).joined(separator: ".")
        }
    }

    private let queue = DispatchQueue(label: "ro.victorrentea.wispr-relay.quick-ask")
    private var ready: Worker?
    /// The process 🔼 ↓'s Google query will use, started at the flick (`warmSearch`).
    private var spareSearch: Worker?
    /// The question being answered or checked — 🔼 ← or the ✕ take it down.
    private var current: Run?
    private var failedStarts = 0

    /// One question's processes, so a cancel stops whichever is running.
    private final class Run {
        var workers: [Worker] = []
        var cancelled = false
        var checks: Checks?
    }

    var model: String { Self.setting("WT_QUICK_MODEL") ?? "opus" }
    var effort: String { Self.setting("WT_QUICK_EFFORT") ?? "low" }
    var reviewModel: String { Self.setting("WT_QUICK_REVIEW_MODEL") ?? "fable" }
    var reviewEffort: String { Self.setting("WT_QUICK_REVIEW_EFFORT") ?? "medium" }
    var digModel: String { Self.setting("WT_DIG_MODEL") ?? "sonnet" }
    var digEffort: String { Self.setting("WT_DIG_EFFORT") ?? "medium" }
    /// `Sonnet`, for the footer's `4 × Sonnet`.
    var digName: String { Self.displayName(digModel) }

    private static func setting(_ key: String) -> String? {
        let v = ProcessInfo.processInfo.environment[key] ?? ElevenLabsSource.fileValue(key)
        return v?.isEmpty == false ? v : nil
    }

    static var claudePath: String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["\(home)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// True while a question is being answered.
    var isAnswering: Bool { queue.sync { current != nil } }

    /// **Who will answer the next question** (2026-10-14, Victor: *"I don't know
    /// who's answering me"*): the pop-up is signed with it before the first word,
    /// under `Replying from training data…`. The model the last process said it
    /// ran (`Opus 5.5`), kept across launches per setting; else the setting's
    /// own name (`Opus`). `onDone` still signs with the one that answered.
    var answererName: String {
        UserDefaults.standard.string(forKey: servedKey).map(Self.displayName) ?? Self.displayName(model)
    }
    private var servedKey: String { "WTQuickServed.\(model)" }

    /// `claude-opus-5-5` → `Opus 5.5`, for the signature under the answer.
    static func displayName(_ id: String) -> String {
        var parts = id.replacingOccurrences(of: "[1m]", with: "").split(separator: "-").map(String.init)
        if parts.first == "claude" { parts.removeFirst() }
        parts.removeAll { $0.count == 8 && Int($0) != nil }   // a date suffix
        guard let name = parts.first else { return id }
        let version = parts.dropFirst().joined(separator: ".")
        return name.prefix(1).uppercased() + name.dropFirst() + (version.isEmpty ? "" : " \(version)")
    }

    /// Starts the next process if none is waiting. Cheap to call often.
    func warm() {
        queue.async { self.warmLocked() }
    }

    private func warmLocked() {
        if let r = ready, r.alive { return }
        guard failedStarts < 3 else { return }
        do {
            ready = try Worker(model: model, effort: effort, prompt: Self.systemPrompt)
            ready?.onExit = { [weak self] w in
                self?.queue.async {
                    guard let self, self.ready === w else { return }
                    // An idle process that died on its own: start another, but not in a loop.
                    self.ready = nil
                    self.failedStarts += 1
                    Log.error("⚡ the waiting quick-answer process exited by itself (\(self.failedStarts)/3) — \(w.stderrTail)")
                    if self.failedStarts < 3 {
                        self.queue.asyncAfter(deadline: .now() + 2) { self.warmLocked() }
                    }
                }
            }
        } catch {
            failedStarts += 1
            Log.error("⚡ could not start the quick-answer process: \(error)")
        }
    }

    /// Asks one question. `onText` gets the answer so far, as it streams;
    /// `onDone` the whole answer, or nil and why it failed, and the model that
    /// answered (`Opus 5.5`). Then, when `checks` is given, the 🔎 web check and
    /// the 🧐 review of it. All callbacks on main.
    func ask(_ question: String, images: [String] = [], history: [Turn] = [],
             checks: Checks? = nil, search: ((_ query: String?, _ error: String?) -> Void)? = nil,
             onText: @escaping (String) -> Void,
             onDone: @escaping (_ answer: String?, _ error: String?, _ firstWord: TimeInterval?, _ model: String) -> Void) {
        queue.async {
            // A new question ends whatever the last one was still doing.
            self.cancelLocked()
            self.failedStarts = 0
            self.warmLocked()
            let modelName = Self.displayName(self.model)
            guard let w = self.ready, w.alive else {
                DispatchQueue.main.async {
                    onDone(nil, Self.claudePath == nil ? "claude is not installed" : "the quick model did not start", nil, modelName)
                    checks?.end()
                }
                return
            }
            self.ready = nil
            let run = Run()
            run.checks = checks
            run.workers = [w]
            self.current = run
            // The web check starts now, while the answer is being written.
            let web = checks == nil ? nil : self.start(run, prompt: Self.webPrompt, tools: Self.webTools)
            let started = CFAbsoluteTimeGetCurrent()
            var first: TimeInterval?
            let asked = Self.framed(question, history: history)
            let pictures = Self.pictures(images, history: history)
            if !pictures.isEmpty || !history.isEmpty {
                Log.info("⚡ asking with \(pictures.count) picture(s) and \(history.count) earlier turn(s)")
            }
            if let search { self.searchBeside(asked, pictures: pictures, done: search) }
            self.stage(run, w, Self.content(asked, pictures: pictures), timeout: Self.timeout, onText: { text in
                if first == nil { first = CFAbsoluteTimeGetCurrent() - started }
                DispatchQueue.main.async { onText(text) }
            }, onDone: { answer, error in
                if let served = w.servedModel { UserDefaults.standard.set(served, forKey: self.servedKey) }
                let name = w.servedModel.map(Self.displayName) ?? modelName
                DispatchQueue.main.async { onDone(answer, error, first, name) }
                guard let checks, let answer, let web else { return self.endLocked(run) }
                self.check(run, question: asked, pictures: pictures, answer: answer, web: web, checks: checks)
            })
            // The next one starts now, while this one answers.
            self.warmLocked()
        }
    }

    /// **The question as a Google query** (2026-10-25, 🔽 → over a ⚡ question —
    /// `AppDelegate.googleQuestion`). The waiting process gets the envelope and
    /// its pictures with an order not to answer: one line, the few words he would
    /// type into Google, in the question's language — what a picture shows (a
    /// font, a product, an error) named in words. nil and why after
    /// `searchTimeout`, or when no process is up. On main.
    static let searchOrder = """
        Do not answer. Write only the Google search query for what I ask below — one line, \
        3 to 8 words, in the language I asked in, no quotes, no explanation. Name in words \
        whatever my pictures show that the search needs (the font, product, error message, place).
        """
    static let searchTimeout: TimeInterval = 8

    func searchQuery(_ question: String, images: [String] = [],
                     done: @escaping (_ query: String?, _ error: String?) -> Void) {
        queue.async {
            // A new question ends whatever the last one was still doing.
            self.cancelLocked()
            self.failedStarts = 0
            self.warmLocked()
            guard let w = self.ready, w.alive else {
                DispatchQueue.main.async { done(nil, "the quick model did not start") }
                return
            }
            self.ready = nil
            let run = Run()
            run.workers = [w]
            self.current = run
            let asked = Self.searchOrder + "\n\n" + question
            let pictures = Self.pictures(images, history: [])
            self.stage(run, w, Self.content(asked, pictures: pictures), timeout: Self.searchTimeout, onText: { _ in },
                       onDone: { query, error in
                let line = query?.split(separator: "\n").first
                    .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"'`*")) }
                self.endLocked(run)
                DispatchQueue.main.async {
                    if let line, !line.isEmpty { done(line, nil) } else { done(nil, error ?? "an empty query") }
                }
            })
            self.warmLocked()
        }
    }

    /// **The Google query beside the answer** (2026-11-11, 🔼 ↓ over a ⚡ question —
    /// `AppDelegate.quickGoogleToo`). The answer keeps the waiting process; the
    /// query gets `spareSearch`, started at the flick while the words were still
    /// being transcribed (a cold `claude -p` spends ~2 s starting), else a cold
    /// one now. **A run of its own, never `current`**: a ✕ on the pop-up or the
    /// next question cannot keep the browser from opening, and the query cannot
    /// end the answer. On `queue`; `done` on main.
    private func searchBeside(_ question: String, pictures: [(label: String, path: String)],
                              done: @escaping (String?, String?) -> Void) {
        let warm = spareSearch?.alive == true
        let w = warm ? spareSearch : try? Worker(model: model, effort: effort, prompt: Self.systemPrompt)
        spareSearch = nil
        guard let w else {
            DispatchQueue.main.async { done(nil, "the search process did not start") }
            return
        }
        Log.info("🔎⚡ the Google query on a \(warm ? "waiting" : "cold") process, beside the answer")
        let run = Run()
        run.workers = [w]
        stage(run, w, Self.content(Self.searchOrder + "\n\n" + question, pictures: pictures),
              timeout: Self.searchTimeout + (warm ? 0 : 4), onText: { _ in }, onDone: { query, error in
            let line = query?.split(separator: "\n").first
                .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"'`*")) }
            DispatchQueue.main.async {
                if let line, !line.isEmpty { done(line, nil) } else { done(nil, error ?? "an empty query") }
            }
        })
    }

    /// 🔼 ↓ over a ⚡ question: start the process its Google query will use, while
    /// the words are transcribed (`searchBeside`). Nothing if one is waiting.
    func warmSearch() {
        queue.async {
            if self.spareSearch?.alive == true { return }
            guard let w = try? Worker(model: self.model, effort: self.effort, prompt: Self.systemPrompt) else { return }
            self.spareSearch = w
            // A question cancelled after the flick never asks for it.
            self.queue.asyncAfter(deadline: .now() + 120) {
                guard self.spareSearch === w else { return }
                self.spareSearch = nil
                w.stop()
            }
        }
    }

    /// **🪏 More** (2026-10-22; a team since 2026-11-19): `agents` researchers
    /// (`digModel`) dig at once, each in its `digAngles` direction, from sources
    /// other than `sources`; the quick model merges their reports; then the 🧐
    /// review — the same `checks` callbacks as the first round, plus `dug` as
    /// the researchers come back. Ends whatever is still running.
    func more(_ question: String, images: [String] = [], history: [Turn] = [],
              answer: String, sources: [URL], agents: Int, checks: Checks) {
        queue.async {
            self.cancelLocked()
            let run = Run()
            run.checks = checks
            self.current = run
            let asked = Self.framed(question, history: history)
            let pictures = Self.pictures(images, history: history)
            let used = sources.map { "- \($0.absoluteString)" }.joined(separator: "\n")
            let brief = "Question: \(asked)\n\nAnswer so far, already checked on the web:\n\(answer)"
                + (used.isEmpty ? "" : "\n\nSources already used — find others:\n\(used)")
            // Merger and reviewer start now, so neither start-up is waited for.
            let reviewer = self.start(run, prompt: Self.digReviewPrompt, tools: Self.webTools,
                                      model: self.reviewModel, effort: self.reviewEffort)
            let merger = self.start(run, prompt: Self.mergePrompt, tools: "", effort: "medium")
            let angles = (0..<agents).map { Self.digAngles[$0 % Self.digAngles.count] }
            Log.info("⚡ 🪏 more: \(agents) × \(self.digModel) at \(self.digEffort) effort, \(sources.count) source(s) to look past")
            var reports = [String?](repeating: nil, count: agents)
            var back = 0
            DispatchQueue.main.async { checks.dug(0, agents) }
            func merge() {
                let found = zip(angles, reports).compactMap { a, r in r.map { (a, $0) } }
                Log.info("⚡ 🪏 \(found.count)/\(agents) researcher(s) reported — merging")
                guard !found.isEmpty, let merger else {
                    return self.review(run, reviewer: reviewer, question: asked, pictures: pictures, brief: brief,
                                       found: nil, error: found.isEmpty ? "no researcher reported" : "the merger did not start",
                                       checks: checks)
                }
                let input = brief + "\n\nThe researchers' reports:\n\n" + found.enumerated().map { i, f in
                    "=== Report \(i + 1) — direction: \(f.0) ===\n\(f.1)"
                }.joined(separator: "\n\n")
                self.stage(run, merger, Self.content(input, pictures: pictures), timeout: Self.mergeTimeout,
                           onText: { _ in }, onDone: { merged, error in
                    self.review(run, reviewer: reviewer, question: asked, pictures: pictures, brief: brief,
                                found: merged, error: error.map { "the merge failed: \($0)" }, checks: checks)
                })
            }
            for (i, angle) in angles.enumerated() {
                let finished: (String?, String?) -> Void = { report, error in
                    if let report, !report.isEmpty { reports[i] = report }
                    else { Log.error("⚡ 🪏 researcher \(i + 1) (\(angle.prefix(30))…) — \(error ?? "empty")") }
                    back += 1
                    let done = back
                    DispatchQueue.main.async { checks.dug(done, agents) }
                    if done == agents { merge() }
                }
                guard let w = self.start(run, prompt: Self.diggerPrompt(angle), tools: Self.webTools,
                                         model: self.digModel, effort: self.digEffort) else {
                    finished(nil, "did not start")
                    continue
                }
                self.stage(run, w, Self.content(brief, pictures: pictures), timeout: Self.digTimeout, onText: { _ in },
                           onStep: { step in DispatchQueue.main.async { checks.step(.web, step) } },
                           onDone: finished)
            }
        }
    }

    /// **What a ⏹ leaves in the ⚡ footer** (2026-12-04, pure — `QuickStopTests`): every step
    /// still running reads `stopped`, and the first one (🌐) offers 🪏 more — always when the
    /// stop came before this round's web answer (`resumable`: the click runs the same round
    /// again), else only while a next round exists (`nextRound`, the usual link or nothing).
    static func stopped(steps: [String], webAnswered: Bool, dots: String, more: String,
                        nextRound: String) -> (steps: [String], resumable: Bool) {
        var out = steps.map { $0.hasSuffix(dots) ? String($0.dropLast(dots.count)) + " stopped" : $0 }
        let resumable = !webAnswered
        if let first = out.first, first.hasPrefix("🌐"), !first.contains(more) {
            out[0] = first + (resumable ? " " + more : nextRound)
        }
        return (out, resumable)
    }

    /// **The 🔎 web check and the 🧐 review again, for an answer already given** (2026-12-04):
    /// a ⏹ on the pop-up stopped them before the web had answered, and 🪏 more goes on with
    /// the search (`AppDelegate.askQuick`). Cold processes — the ones the question started
    /// are gone. Ends whatever is still running.
    func recheck(_ question: String, images: [String] = [], history: [Turn] = [], answer: String, checks: Checks) {
        queue.async {
            self.cancelLocked()
            let run = Run()
            run.checks = checks
            self.current = run
            let web = self.start(run, prompt: Self.webPrompt, tools: Self.webTools)
            Log.info("⚡ 🔎 the web check again, after a stop")
            self.check(run, question: Self.framed(question, history: history),
                       pictures: Self.pictures(images, history: history), answer: answer, web: web, checks: checks)
        }
    }

    /// 🔎 then 🧐, on `queue`.
    private func check(_ run: Run, question: String, pictures: [(label: String, path: String)],
                       answer: String, web: Worker?, checks: Checks) {
        guard let web else {
            DispatchQueue.main.async { checks.web("⚠️ the web check did not start", true) }
            return endLocked(run)
        }
        // The reviewer starts while the web is searched.
        let reviewer = start(run, prompt: Self.reviewPrompt, tools: Self.webTools, model: reviewModel, effort: reviewEffort)
        let asked = "Question: \(question)\n\nQuick answer, from memory: \(answer)"
        stage(run, web, Self.content(asked, pictures: pictures), timeout: Self.checkTimeout, onText: { text in
            DispatchQueue.main.async { checks.web(text, false) }
        }, onStep: { step in
            DispatchQueue.main.async { checks.step(.web, step) }
        }, onDone: { found, error in
            self.review(run, reviewer: reviewer, question: question, pictures: pictures, brief: asked,
                        found: found, error: error, checks: checks)
        })
    }

    /// The web's answer is in (`found`, or why not): shown, then 🧐 reviewed —
    /// or, when the search failed, `brief` (what the search was given) is. On `queue`.
    private func review(_ run: Run, reviewer: Worker?, question: String, pictures: [(label: String, path: String)],
                        brief: String, found: String?, error: String?, checks: Checks) {
        DispatchQueue.main.async { checks.web(found ?? "⚠️ \(error ?? "no result")", true) }
        guard let reviewer else {
            DispatchQueue.main.async { checks.review("⚠️ the reviewer did not start", true) }
            return endLocked(run)
        }
        let all = found.map { "Question: \(question)\n\nAnswer, checked on the web:\n\($0)" }
            ?? brief + "\n\n(The web check failed: \(error ?? "?"). Search yourself.)"
        Log.info("⚡ 😠 the review goes to \(reviewer.servedModel ?? reviewModel) at \(reviewEffort) effort")
        stage(run, reviewer, Self.content(all, pictures: pictures), timeout: Self.reviewTimeout, onText: { text in
            DispatchQueue.main.async { checks.review(text, false) }
        }, onStep: { step in
            DispatchQueue.main.async { checks.step(.review, step) }
        }, onDone: { verdict, error in
            DispatchQueue.main.async { checks.review(verdict ?? "⚠️ \(error ?? "no review")", true) }
            self.endLocked(run)
        })
    }

    /// A process for a later stage of `run`, started now; nil when it could not be.
    private func start(_ run: Run, prompt: String, tools: String, model: String? = nil, effort: String? = nil) -> Worker? {
        guard let w = try? Worker(model: model ?? self.model, effort: effort ?? self.effort, prompt: prompt,
                                  tools: tools, allowed: tools == Self.webTools ? Self.webAllowed : nil) else { return nil }
        run.workers.append(w)
        return w
    }

    /// Sends `input` to `w` and calls `onDone` once — the result, its exit, or
    /// the timeout — on `queue`, unless the run was cancelled. Stops `w` after.
    private func stage(_ run: Run, _ w: Worker, _ input: Any, timeout: TimeInterval,
                       onText: @escaping (String) -> Void, onStep: ((WebStep) -> Void)? = nil,
                       onDone: @escaping (String?, String?) -> Void) {
        var finished = false
        let finish: (String?, String?) -> Void = { text, error in
            self.queue.async {
                guard !finished, !run.cancelled else { return }
                finished = true
                w.stop()
                onDone(text, error)
            }
        }
        w.onText = { text in if !run.cancelled { onText(text) } }
        w.onStep = onStep.map { f in { step in if !run.cancelled { f(step) } } }
        w.onResult = { text, error in finish(text, error) }
        w.onExit = { w in finish(nil, "the model exited — \(w.stderrTail)") }
        // Started early, staged late: a worker that already exited ran its
        // `terminationHandler` with no `onExit`, and only the timeout (240 s for
        // the reviewer) would end the stage (2026-11-25, Fable review).
        guard w.alive else { return finish(nil, "the model exited — \(w.stderrTail)") }
        w.send(input)
        queue.asyncAfter(deadline: .now() + timeout) { finish(nil, "nothing in \(Int(timeout)) s") }
    }

    private func endLocked(_ run: Run) {
        guard current === run else { return }
        current = nil
        run.workers.forEach { $0.stop() }
        if let end = run.checks?.end { DispatchQueue.main.async(execute: end) }
    }

    /// 🔼 ← or the ✕ while an answer is coming or being checked: drop all of
    /// it. True when there was one.
    @discardableResult
    func cancel() -> Bool { queue.sync { cancelLocked() } }

    private func cancelLocked() -> Bool {
        guard let run = current else { return false }
        current = nil
        run.cancelled = true
        for w in run.workers {
            w.onResult = nil
            w.onText = nil
            w.onStep = nil
            w.stop()
        }
        return true
    }

    /// One `claude -p` speaking stream-json both ways. Not private since
    /// 2026-10-22: the dictation editor (`DictationEditor`) keeps one too.
    final class Worker {
        private let process = Process()
        private let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        private var buffer = Data()
        private var text = ""
        private var errText = ""
        private let lock = NSLock()
        var onText: ((String) -> Void)?
        /// A web search or fetch the process made (`QuickAsk.WebStep`).
        var onStep: ((WebStep) -> Void)?
        var onResult: ((String?, String?) -> Void)?
        var onExit: ((Worker) -> Void)?
        /// The model id the process says it runs (`claude-opus-5-5`), from its init line.
        private(set) var servedModel: String?

        /// **Where one answer's time went** (2026-12-04, Victor: *"de ce a durat patru
        /// secunde redactorul?"* — the log had only the total). Set just before `onResult`.
        struct Timing: CustomStringConvertible {
            var totalMs: Int?, apiMs: Int?
            /// From the write to the first stream event, and to the first word of text.
            var startMs: Int?, firstTextMs: Int?
            var thinking = false
            var input = 0, cacheRead = 0, cacheWrite = 0, output = 0
            var description: String {
                func ms(_ v: Int?) -> String { v.map { "\($0) ms" } ?? "?" }
                func k(_ v: Int) -> String { v >= 1000 ? String(format: "%.1fk", Double(v) / 1000) : "\(v)" }
                return "claude \(ms(totalMs)), api \(ms(apiMs)); first event \(ms(startMs)), first text \(ms(firstTextMs))"
                    + "\(thinking ? ", thought first" : ""); tokens in \(k(input)) + cache read \(k(cacheRead))"
                    + " + cache write \(k(cacheWrite)), out \(k(output))"
            }
        }
        private(set) var lastTiming: Timing?
        /// **Whether the answer to the last `send` has begun to stream** (2026-12-11):
        /// the dictation editor asks its spare too when the session has not begun in
        /// `DictationEditor.hedgeAfter`.
        var started: Bool { lock.lock(); defer { lock.unlock() }; return startedFlag }
        private var startedFlag = false
        private var sentAt: CFAbsoluteTime?
        private var pending = Timing()

        var alive: Bool { process.isRunning }
        var stderrTail: String {
            lock.lock(); defer { lock.unlock() }
            let t = errText.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? "no stderr" : String(t.suffix(200))
        }

        /// `allowed`: what runs without asking, when narrower than `tools` (`Bash(<path>:*)`).
        init(model: String, effort: String, prompt: String, tools: String = "", allowed: String? = nil) throws {
            guard let claude = QuickAsk.claudePath else {
                throw NSError(domain: "QuickAsk", code: 1, userInfo: [NSLocalizedDescriptionKey: "claude not found"])
            }
            let dir = Outbox.home.appendingPathComponent("quick")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            process.executableURL = URL(fileURLWithPath: claude)
            // An empty effort is left to the model — Haiku takes none.
            process.arguments = ["-p", "--model", model] + (effort.isEmpty ? [] : ["--effort", effort]) + [
                                 "--input-format", "stream-json", "--output-format", "stream-json",
                                 "--verbose", "--include-partial-messages", "--no-session-persistence",
                                 "--tools", tools, "--strict-mcp-config", "--setting-sources", "",
                                 "--system-prompt", prompt]
            // -p has no one to ask: the tools it is given are allowed.
            if !tools.isEmpty { process.arguments! += ["--allowedTools", allowed ?? tools] }
            process.currentDirectoryURL = dir
            var env = ProcessInfo.processInfo.environment
            // Not a session of the terminal this app was started from.
            for k in env.keys where k.hasPrefix("CLAUDE_CODE_") || k == "CLAUDECODE" { env[k] = nil }
            process.environment = env
            process.standardInput = stdin
            process.standardOutput = stdout
            process.standardError = stderr
            stdout.fileHandleForReading.readabilityHandler = { [weak self] h in self?.read(h.availableData) }
            stderr.fileHandleForReading.readabilityHandler = { [weak self] h in
                let d = h.availableData
                guard let self, !d.isEmpty else { return }
                self.lock.lock(); self.errText += String(decoding: d, as: UTF8.self); self.lock.unlock()
            }
            process.terminationHandler = { [weak self] _ in
                guard let self else { return }
                self.stdout.fileHandleForReading.readabilityHandler = nil
                self.stderr.fileHandleForReading.readabilityHandler = nil
                self.onExit?(self)
            }
            try process.run()
        }

        /// `content` is the question's text, or its content blocks (`QuickAsk.content`).
        func send(_ content: Any) {
            let line: [String: Any] = ["type": "user", "message": ["role": "user", "content": content]]
            guard var data = try? JSONSerialization.data(withJSONObject: line) else { return }
            data.append(0x0A)
            // **Written on the worker's own queue** (2026-11-25, Fable review): a
            // question with pictures is larger than the 64 KB pipe buffer, so the
            // write returns only once the child reads it — on `QuickAsk.queue` that
            // held up every timeout, and `cancel()`'s `queue.sync` held the main thread.
            let handle = stdin.fileHandleForWriting
            lock.lock(); sentAt = CFAbsoluteTimeGetCurrent(); pending = Timing(); startedFlag = false; lock.unlock()
            writer.async { try? handle.write(contentsOf: data) }
        }

        /// Milliseconds since the last `send`.
        private func sinceSent() -> Int? {
            lock.lock(); defer { lock.unlock() }
            return sentAt.map { Int((CFAbsoluteTimeGetCurrent() - $0) * 1000) }
        }
        /// Writes and the close, in order, off whatever queue asked for them.
        private let writer = DispatchQueue(label: "ro.victorrentea.walkie-talkie.quickask.write")

        func stop() {
            onExit = nil
            // A late answer from a stopped process reaches no one (review 2026-10-22).
            onResult = nil
            onText = nil
            onStep = nil
            // After any write still queued; one stuck on a child that does not
            // read ends when `terminate` closes the pipe's far end.
            let handle = stdin.fileHandleForWriting
            writer.async { try? handle.close() }
            if process.isRunning { process.terminate() }
        }

        private func read(_ data: Data) {
            guard !data.isEmpty else { return }
            buffer.append(data)
            while let nl = buffer.firstIndex(of: 0x0A) {
                let line = buffer[buffer.startIndex..<nl]
                buffer.removeSubrange(buffer.startIndex...nl)
                guard let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
                handle(obj)
            }
        }

        private func handle(_ e: [String: Any]) {
            switch e["type"] as? String {
            case "system":
                if e["subtype"] as? String == "init" { servedModel = e["model"] as? String }
            case "stream_event":
                if let ev = e["event"] as? [String: Any] {
                    if pending.startMs == nil {
                        pending.startMs = sinceSent()
                        lock.lock(); startedFlag = true; lock.unlock()
                    }
                    if ev["type"] as? String == "content_block_start",
                       ((ev["content_block"] as? [String: Any])?["type"] as? String)?.contains("thinking") == true {
                        pending.thinking = true
                    }
                }
                guard let ev = e["event"] as? [String: Any], ev["type"] as? String == "content_block_delta",
                      let d = ev["delta"] as? [String: Any], d["type"] as? String == "text_delta",
                      let t = d["text"] as? String else { return }
                if pending.firstTextMs == nil { pending.firstTextMs = sinceSent() }
                text += t
                onText?(text)
            case "assistant":
                // The calls: a search's query, a fetch's URL.
                let blocks = (e["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
                for b in blocks where b["type"] as? String == "tool_use" {
                    let input = b["input"] as? [String: Any] ?? [:]
                    switch b["name"] as? String {
                    case "WebSearch": if let q = input["query"] as? String { onStep?(.search(q)) }
                    case "WebFetch": if let u = (input["url"] as? String).flatMap(URL.init(string:)) { onStep?(.fetch(u)) }
                    case "Bash":
                        // ▶️ a video's transcript read (by URL or bare id) is a page fetched;
                        // a YouTube search lists nothing in the trail, like a web search.
                        guard let cmd = input["command"] as? String, cmd.contains("yt-transcript"),
                              !cmd.contains("yt-transcript search"),
                              let r = cmd.range(of: #"yt-transcript['"]?\s+['"]?(?:https?://\S*?(?:v=|youtu\.be/|shorts/|live/|embed/))?[A-Za-z0-9_-]{11}"#,
                                                options: .regularExpression) else { break }
                        let id = String(cmd[r].suffix(11))
                        if let u = URL(string: "https://www.youtube.com/watch?v=\(id)") { onStep?(.fetch(u)) }
                    default: break
                    }
                }
            case "user":
                // A search's answer: the links it found.
                guard let r = e["tool_use_result"] as? [String: Any], let q = r["query"] as? String,
                      let results = r["results"] as? [Any] else { return }
                let urls = results.compactMap { ($0 as? [String: Any])?["content"] as? [[String: Any]] }
                    .flatMap { $0 }.compactMap { ($0["url"] as? String).flatMap(URL.init(string:)) }
                onStep?(.results(query: q, urls: urls))
            case "result":
                let isError = e["is_error"] as? Bool ?? false
                let result = (e["result"] as? String) ?? text
                // The next message starts its own text — a process kept for many
                // (`DictationEditor`) would otherwise stream every answer onto the last.
                let streamed = text
                text = ""
                var t = pending
                pending = Timing()
                t.totalMs = e["duration_ms"] as? Int
                t.apiMs = e["duration_api_ms"] as? Int
                if let u = e["usage"] as? [String: Any] {
                    t.input = u["input_tokens"] as? Int ?? 0
                    t.cacheRead = u["cache_read_input_tokens"] as? Int ?? 0
                    t.cacheWrite = u["cache_creation_input_tokens"] as? Int ?? 0
                    t.output = u["output_tokens"] as? Int ?? 0
                }
                lastTiming = t
                if isError { onResult?(nil, result.isEmpty ? "the quick model failed" : result) }
                else { onResult?(result.isEmpty ? streamed : result, nil) }
            default:
                return
            }
        }
    }
}
