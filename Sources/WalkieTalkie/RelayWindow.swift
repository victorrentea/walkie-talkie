import AppKit

/// The floating, translucent, always-on-top overlay.
///
/// It is a **dictation helper only** — there is no text entry and no selection
/// shortcut. Everything it reports happens by itself: the microphone opens, the
/// selection and the screen are captured, the transcript is relayed.
///
/// Interaction is therefore minimal:
///   drag           move it
///   single click   while a prompt is up, send it now; at rest, nothing
///   hover          reveal the ✕ (ends the session) — panel only, never the chip
///
/// Because it never takes keyboard focus, `canBecomeKey` stays false: the overlay
/// must never steal the caret from whatever Victor is actually working in.
final class RelayWindow: NSObject, NSWindowDelegate, NSTextFieldDelegate {

    private let panel: RelayPanel
    private let root: RelayView
    private let titleLabel = NSTextField(labelWithString: "")
    private let hintLabel = NSTextField(labelWithString: "")
    private let warningLabel = NSTextField(labelWithString: "")
    /// The frozen selection, as a row with a glyph column like every other row on
    /// the chip: the quotation mark in the column, his own words beside it.
    private let selectionRow = NSView()
    private let selectionGlyph = NSTextField(labelWithString: "")
    /// **📋 in the quote mark's place when the row is a copy** (2026-10-23, Victor:
    /// *"atunci când iei clipboard-ul nu afișa citat în tooltip … să fie iconița de
    /// clipboard … left most. Iar dacă iei selecție … lasă citat ca până acum"*).
    /// `AppDelegate` hands a copy over as `📋 <text>`; the lead moves into the
    /// icon column and the `“` steps aside.
    /// **⌨️ the same way for the typing box** (2026-10-29, Victor: *"when I type
    /// something, there shouldn't be a quote at the beginning of that line, but
    /// the keyboard emoji … Keep the quote only when I select text"*).
    private let selectionCopyGlyph = NSImageView()
    static let copiedLead = "📋 "
    static let typedLead = "⌨️ "
    /// **A copy wears the Copy icon, not 📋** (2026-10-29, Victor: *"use the copy
    /// icon, something similar to what PowerPoint has"*) — the two sheets the Edit
    /// menu draws beside Copy. A template, so it takes the row's ink like the words.
    private static let copySymbol: NSImage? = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: "Copied")?
        .withSymbolConfiguration(.init(pointSize: 15, weight: .regular))
    private static let selectionLeads = [copiedLead, typedLead]
    private let selectionLabel = NSTextField(labelWithString: "")
/// The frozen selection, quoted, at the very top of the prompt panel.
private let quoteLabel = NSTextField(labelWithString: "")
private let heardLabel = NSTextField(labelWithString: "")
    /// **📸0, above the words** (2026-10-23) — see `contextShot`.
    private let contextShotView = NSImageView()
    private let promptLabel = PromptField(wrappingLabelWithString: "")
    /// **The words scroll when they would not fit the screen** (2026-10-26, Victor:
    /// *"dacă prompt preview panel devine prea înalt, să-i apară scrollbar"*). The
    /// label is this view's document; the row is as tall as the words up to the
    /// room the screen leaves, and past that an overlay scroller appears over the
    /// words instead of the text field clipping them silently (no ellipsis — the
    /// sentence just stopped). Chrome-less: no border, no background of its own.
    private let promptScroll = NSScrollView()
    /// The scroll view's document: a **flipped** box holding the label at its
    /// top. A text field is not flipped, so as a document its y = 0 is the last
    /// line — every relayout (the countdown ticks once a second) re-tiled the clip
    /// anchored there and the panel kept opening on the end of the words, and
    /// any scrolling he did was undone a second later. Flipped, the top is the
    /// anchor: the panel opens on the first word and a scroll position survives
    /// a relayout.
    private let promptDoc = FlippedBox()
    /// Whether the words outgrow their row — the edge on which the scroller is
    /// flashed so he sees there is more.
    private var promptScrolls = false
    /// The pictures this message is carrying, drawn under the words it is
    /// carrying them with.
    ///
    /// The prompt panel listed them as `📸 ×2 0:38` — a count and two offsets,
    /// which answers *how many* and *when* and leaves the only question worth a
    /// panel unanswered: **did I photograph the right thing?** This is the last
    /// instant at which the answer is free, since the Cancel clock is still
    /// running; afterwards it costs a trip into a Caches folder.
    private let shotsRow = NSView()
    private var shotViews: [NSImageView] = []
    private let closeButton = CloseButton(frame: NSRect(x: 0, y: 0, width: 16, height: 16))
    private let cancelButton = PillButton(frame: NSRect(x: 0, y: 0, width: 116, height: 28))
    /// **The countdown moved onto Send.** The clock was on Cancel, which made the
    /// one destructive control the only one worth looking at and left "it is
    /// going out in 3s" to be inferred from "you can still stop it for 3s". Send
    /// says the same seconds as an offer — and it is a button, so the wait can be
    /// skipped whenever he already knows the text is right.
    private let sendButton = PillButton(frame: NSRect(x: 0, y: 0, width: 128, height: 28))
    /// The engine row: a slowly pulsing 🔴 and `Listening…` beside it.
    ///
    /// The pulse says *now* and the word says *what is happening*; before this
    /// they were one glyph saying only the first half, at a time when there was
    /// nothing else it could have meant. (The word was once `Listening with
    /// <model id>` — see `engineText` for why the id moved to the menu.)
    private let engineRow = NSView()
    /// What to press, while it is bound and nothing is happening. A glyph row
    /// like the ones below rather than an emoji inside a sentence: as text the
    /// 🖱️ came out a different size from the destination icon above it and
    /// started at a different x, because an emoji's advance is not the icon's
    /// box. This is the same mistake `Glyphs.emoji` was written for.
    private let idleRow = NSView()
    private let idleGlyph = NSImageView()
    private let idleInfo = NSTextField(labelWithString: "")
    /// **The second hint row.** The card names two gestures at rest, not one —
    /// how to rebind and how to dictate — and they are two rows because they are
    /// two different presses. One row per gesture is also what lets each carry
    /// its own picture of the mouse in the icon column, lined up under the
    /// destination's icon like every other row on the card.
    private let bindRow = NSView()
    private let bindGlyph = NSImageView()
    private let bindInfo = NSTextField(labelWithString: "")
    private let recordDot = NSImageView()
    private let engineInfo = NSTextField(labelWithString: "")
    /// **How far into the sentence he is, 0…1** — and the whole reason
    /// `Listening…` starts dark grey and arrives at its normal colour a few
    /// seconds later.
    ///
    /// A short dictation is not *slightly* worse than a long one, it is a
    /// different kind of wrong. The local model decodes a 30-second window
    /// whatever it is handed, and it picks the language off that window before
    /// it decodes a word (`language=None` in `whisper_helper.py`); with three
    /// seconds of speech and twenty-seven of padding in it, that pick is a
    /// guess.
    ///
    /// **And what matters is the speech, not the clock** — the correction that
    /// made this measure what it claims to. Victor: *"uneori eu pur și simplu
    /// tac; dacă tac pe microfon și nu vine semnal, nu știu cât de valoroasă e
    /// întârzierea asta"*. The corpus agrees emphatically: the median dictation
    /// is only **38% voiced** (p10 14%), so six seconds of wall clock is 2.3
    /// seconds of speech on an ordinary sentence and 0.8 on a thoughtful one —
    /// and a bar that filled while he was thinking would be telling him the one
    /// thing it exists not to. So it counts `MicRecorder.voicedSeconds`, and the
    /// 803 clips it was re-decoded on, re-bucketed by that measure, are a far
    /// sharper cliff than the wall-clock one:
    ///
    /// ```
    ///   voiced   decoded into a language Victor does not speak
    ///   0–1s      42%
    ///   1–2s      15%
    ///   2–3s       1%
    ///   3–4s       2%
    ///   4s+        0%
    /// ```
    ///
    /// against 50% / 28% / 19% / 2% / 0% at one, two, three, four and five
    /// seconds of wall clock — the same failures, sorted by the thing that
    /// actually causes them. They are not near misses: they are whole sentences
    /// of Turkish, Portuguese or Korean made out of Romanian speech
    /// (`Teşekkür ederim.`, `É bom ir o outro dia?`, `안녕하세요.`), beside the
    /// classic short-clip hallucinations — `Thank you.`,
    /// `works works works works…`.
    ///
    /// **These are the local model's own picks, measured by decoding the audio
    /// again** (`evals/short-clip-lid.md`). The first version of this note read
    /// them off `detectedLanguage` in the corpus manifest, which is **Wispr
    /// Flow's** pick rather than this model's — the corpus stores Wispr's
    /// reading beside the audio, and nothing about it describes what the local
    /// model does with the same seconds. It understated every figure here by
    /// about three times. The shape of the cliff was right; its depth was not.
    ///
    /// It is a **forecast, not a measurement**: it knows how much speech has
    /// arrived, not what is in it. The only honest thing it can say is *this is
    /// still the part where a short sentence comes back as somebody else's
    /// language*, which is why it is a bar and not a warning — it costs him no
    /// attention to ignore, and it answers the one question he has mid-press,
    /// which is whether to stop now or add another clause.
    /// The row's current text, kept because the row is drawn as an attributed
    /// string and `applyEngineText` may be called again — by `refreshChrome`,
    /// by a ramp tick — long after `layoutContent` decided what it says.
    private var engineString = ""
    private var listenWarmth: CGFloat = 0
    private var warmthTimer: Timer?
    /// Set only by `pinListenWarmth`, i.e. only by `OverlayStates`.
    private var warmthPinned: CGFloat?
    /// The same, for the wait — `pinTranscribeWarmth`.
    private var transcribePinned: CGFloat?
    /// How many characters of `Listening...` are lit right now. Kept so the tick
    /// can do nothing at all between steps — the bar changes twelve times in a
    /// sentence and the timer runs fifteen times a second.
    private var warmthLit = -1
    /// **The reward for having said enough** — see `hqBadge`. An image view of
    /// its own rather than a glyph appended to the row's attributed string,
    /// because it has to *move*: a text attachment inside an `NSTextField` has no
    /// layer to animate and re-rasterising it at a new size every frame would put
    /// a relayout in the one loop that must not have one.
    private let listenBadge = NSImageView()
    /// The ❓ of a quick question, playing — `placeQuestion`.
    private let questionView = NSImageView()
    private let questionLoop = CALayer()
    /// Whether the badge is currently up, so the pop fires on the edge and not on
    /// every repaint of a full bar.
    private var listenBadgeUp = false
    /// **How long he has been talking**, in whole minutes and in brackets after
    /// everything else on the row — `(2m)`.
    ///
    /// Victor's ask, 2026-09-09: *"să pui după toată povestea o paranteză rotundă
    /// în care treci numărul de minute"*. It is the one fact about a dictation
    /// that the rest of the row cannot carry: `Listening...` fills in the first
    /// three voiced seconds and then never changes again, so from that moment on
    /// nothing on the chip distinguishes a sentence from a monologue — and the
    /// cost of a monologue is real, since the decode is charged per second of
    /// audio and the panel he has to read at the end is as long as he made it.
    ///
    /// **A label of its own, not a run in the attributed string.** The badge sits
    /// between the word and this, and the badge is an image view because it has
    /// to pop; a run appended to `engineInfo` would therefore land *before* the
    /// badge rather than after it.
    private let elapsedLabel = NSTextField(labelWithString: "")
    /// The wall clock this dictation opened on. Wall clock and not voiced
    /// seconds, deliberately: the bar above it is a forecast about the
    /// transcript and counts only speech, while this answers *how long have I
    /// been at this*, where the pauses are part of the answer.
    private var listeningSince: Date?
    /// Set only by `pinListenElapsed`, i.e. only by `OverlayStates` — the
    /// catalogue has no minutes to let pass.
    private var elapsedPinned: Int?
    /// One tick a second, and it relayouts at most once a minute — see
    /// `startElapsed`.
    private var elapsedTimer: Timer?

    /// **The last two minutes of a dictation, drawn on the row that is about to
    /// be cut off** — Victor's ask, 2026-09-20: *"Uneori se întâmplă să rămână
    /// pornit microfonul în dictare. Vreau să implementăm un hard stop la zece
    /// minute, iar de la opt minute să înceapă progresiv pe subtextul dictate
    /// listening … un fel de background pe subtext … cărămiziu, ceva care să se
    /// întindă pe tot textul timp de un minut, încet, și apoi să înceapă să
    /// clipească pentru încă un minut."*
    ///
    /// A microphone left open is the one failure the chip could not report: the
    /// row says `Listening...` at ten minutes exactly as it does at ten seconds,
    /// and `(9m)` is a number he has to read and then compare against a ceiling
    /// he has to remember. A wash creeping across the words is neither — it is
    /// the row itself changing, which is what peripheral vision catches, and by
    /// the time it blinks there is a minute left.
    ///
    /// **Behind the text, never in it.** Every other mark on this row goes
    /// through the ink, and ink is spoken for: the letters are the ramp, the tag
    /// is `HQ`, the grey is *not yet*. A background is the one channel left that
    /// does not overwrite a meaning already there — and it cannot re-run into
    /// the halo problem, because it draws no glyph at all.
    private let overrunWash = OverrunWash()

    /// **A row whose value just changed flashes yellow behind its words**
    /// (2026-10-22, Victor: *"când se modifică vreo valoare, de exemplu o poză
    /// nouă sau un clipboard copiat sau o selecție … pune un fundal flashing …
    /// ceva ce să se vadă că se modifică ceva acolo"*). One per tally row — the
    /// shots, the quote (highlights and copies). Behind the text,
    /// like the brick wash, so the words never flicker; never `layoutContent`.
    private let shotsPulse = ChangePulse()
    private let selectionPulse = ChangePulse()
    /// `📻 Ready for more` flashes when it comes up (2026-10-22) — see `readyRow`.
    private let readyPulse = ChangePulse()
    private var changePulseTimer: Timer?
    /// The pictures of the states page hold the flash at its brightest.
    private var changePulsePinned = false
    /// When the microphone opened — the automatic first frame lands inside
    /// `changePulseQuiet` of it, and is not news.
    private var listenOpenedAt: CFTimeInterval = 0
    /// **One short blink** (2026-10-23, Victor: *"să fie o singură clipire
    /// scurtă, nu două, ca acum"*) — it was 2.5 blinks over 1.5 s. Lit at once,
    /// gone in `changePulseDuration`.
    static let changePulseDuration: CFTimeInterval = 0.45
    private static let changePulseQuiet: CFTimeInterval = 1
    /// The wall clock the wash is measured from — `listeningSince` is the same
    /// instant, kept separate because the minutes may be pinned to a number by
    /// `OverlayStates` while this still has to be nil there.
    private var overrunSince: Date?
    /// Armed at the start of every dictation and fires **once**, at eight
    /// minutes, which is where the wash begins. An ordinary sentence (the
    /// longest in the corpus is 197s) therefore costs one timer that never
    /// fires and not a single tick.
    private var overrunArm: Timer?
    /// Fifteen ticks a second, and only in the last two minutes. Written under
    /// the ramp's rule: it never reaches `layoutContent` — it moves one frame
    /// and one alpha on a view that is not in the row's layout.
    private var overrunTick: Timer?
    /// Set only by `pinListenOverrun`, i.e. only by `OverlayStates`: seconds into
    /// the sentence, so the catalogue can photograph the wash half grown and
    /// blinking without a clock running for it.
    private var overrunPinned: TimeInterval?
    /// The right-hand edge of everything on the row — the minutes if they are
    /// up, the badge if they are not, the last full stop otherwise. Recorded by
    /// `placeListenExtras` because the wash spans the whole row and the tick
    /// that draws it must not re-measure anything.
    private var listenContentRight: CGFloat = 0
    /// **Eight minutes: the wash starts.** Far enough out that no dictation
    /// Victor has ever made reaches it by talking, so the wash appearing is
    /// already the answer to *is this still a sentence?*
    private static let overrunWarnAt: TimeInterval = 8 * 60
    /// **Nine: it is full, and starts blinking.** A minute to fill is slow
    /// enough to be a state rather than an event; a blink is an event, and there
    /// is exactly one minute left to act on it.
    private static let overrunBlinkAt: TimeInterval = 9 * 60
    /// **Ten: `AppDelegate` ends the dictation where it stands** — the one
    /// constant in this file that something outside it reads, so the warning and
    /// the ceiling can never disagree about which minute they are about.
    static let overrunCeiling: TimeInterval = 10 * 60
    /// **Where the ramp is read from.** Set by `AppDelegate` to the live
    /// recorder's meter; nil in `OverlayStates`, which has no microphone and
    /// falls back to the clock so a photographed state still has a ramp to pin.
    var voicedSeconds: (() -> TimeInterval)?
    /// The bar is full at **three voiced seconds**.
    ///
    /// The catastrophic mode — a fluent sentence in a language he never spoke —
    /// is already down to 1% at two voiced seconds and 0.5% cumulatively past
    /// three, against 11% for everything below it. At his median 38%
    /// voiced fraction it is about eight seconds of ordinary talking, and at his
    /// measured 5.1 words per voiced second it is roughly fifteen words.
    ///
    /// **It also lands almost exactly where he put the boundary by feel**:
    /// *"dacă vorbesc peste 5–7 secunde, transcripția e mult mai calitativă"* —
    /// five to seven seconds of his speech is 2 to 2.7 voiced seconds, which is
    /// the cliff, read from the other side by the only instrument that was in
    /// the room.
    private static let enoughSpeech: TimeInterval = 3.0
    /// The recording row: how many shots this dictation is carrying, and how to
    /// add another.
    private let recordRow = NSView()
    private let shotGlyph = NSImageView()
    private let recordInfo = NSTextField(labelWithString: "")
    /// **The screen recording, while it runs** — directly under the shots row,
    /// because it is the same kind of fact (*what this sentence is carrying*)
    /// and the icon column is read downwards.
    private let hintBar = GestureHintBar()
    private let filmRow = NSView()
    private let filmGlyph = NSImageView()
    private let filmInfo = NSTextField(labelWithString: "")
    /// **The red dot's glow, only while the screen is being recorded**
    /// (2026-10-16, Victor: *"when it is active, make it glow larger, almost
    /// three times as large, fading out outside"*). A radial gradient three dots
    /// across, centred on the icon-column dot and under it, breathing with the
    /// 0.8 s pulse the trailing 🔴 had since 2026-09-29. A layer of its own, not
    /// the glyph's shadow: the bare chip gives every glyph a dark halo
    /// (`refreshChrome`), and that would overwrite a red one.
    private let filmGlow = NSView()
    private static let filmDotSize: CGFloat = 13
    private static let filmGlowScale: CGFloat = 3
    /// **`☠️ Kamikaze`** (2026-09-23) — the sentence in flight is marked (🔼 ↓)
    /// and the agent will close its terminal when done. A row under the others,
    /// like everything else this sentence carries. Victor: *"ca să detectez
    /// faptul că dictarea merge kamikaze"*; a face drawn in the corner went the
    /// same day as too detailed for a glyph read in passing.
    private let kamikazeRow = NSView()
    private let kamikazeGlyph = NSImageView()
    private let kamikazeInfo = NSTextField(labelWithString: "Kamikaze")
    /// **`🧠 fable/med`** (2026-11-21, `ModelSwitch`) — 🔽 → while a prompt records switched
    /// the session's model for this sentence; built like `kamikazeRow`.
    private let modelRow = NSView()
    private let modelGlyph = NSImageView()
    private let modelInfo = NSTextField(labelWithString: "")
    /// **`🛑 Interrupt`** (2026-11-22, `InterruptGate`) — 🔽 ← while a bound prompt records:
    /// the sentence will not wait in the agent's queue (⌃X ⌃S after its words). Built like
    /// `kamikazeRow`; again takes it down.
    private let interruptRow = NSView()
    private let interruptGlyph = NSImageView()
    private let interruptInfo = NSTextField(labelWithString: InterruptGate.row)
    /// **`📋 Re-paste ⌘⇧P`** (2026-09-23) — for five seconds after every
    /// delivered sentence (and a cancelled prompt), the keys that bring the
    /// last text back, whether it went out as a prompt or as a clean dictation.
    /// `PasteHint` decides when; this is only the row.
    ///
    /// **An ordinary row, built exactly like `kamikazeRow`** (`installEmojiRow`,
    /// `layoutGlyphRow`, the same halo branch). It was a window of its own that
    /// morning — a white keycap outline round `⌘⇧P` in a 15 pt medium face —
    /// and Victor read it as a foreign object: *"it has a border around it, with
    /// a different font, which is wrong. I just want you to display yet another
    /// row in the mouse tooltip … just like any text in the tooltip."*
    /// `evals/test_paste_row.py` keeps it that way.
    private let pasteRow = NSView()
    private let pasteGlyph = NSImageView()
    /// **`💻 Local now  ⌘⌃X`** (2026-09-28) — while a sentence records and while
    /// its words are on their way from the cloud, the key that has this Mac
    /// transcribe it instead (Victor: *"a key combination displayed in the
    /// tooltip"*). `(loading)` while the local weights are down: the key still
    /// works, the WAV waits for them. Gone once the words land. Built like
    /// `pasteRow`, which it deliberately reads like.
    private let localNowRow = NSView()
    private let localNowGlyph = NSImageView()
    private let localNowInfo = NSTextField(labelWithString: "")
    private let pasteInfo = NSTextField(labelWithString: "\(PasteHint.label)  \(PasteHint.keys)")
    /// **`📻 Ready` — the microphone may open again while the words are still
    /// in flight** (2026-10-21, Victor: *"even though it's transcribing, in the
    /// tooltip you should suggest ready whenever I could start talking again by
    /// displaying the walkie-talkie at the top of the list … literally saying
    /// ready even though the transcription is in progress"*). The top row, the
    /// walkie (`walkie-bound`), plain words (green until 2026-10-22). Pushed by `AppDelegate`
    /// (`setReadyForNext`): a start now would be queued, not refused (Q12). With
    /// nothing transcribing it is never up, so the chip looks as it always did.
    private let readyRow = NSView()
    private let readyGlyph = NSImageView()
    private let readyInfo = NSTextField(labelWithString: RelayWindow.readyText)
    /// The title, in a row of its own so a glyph can sit beside it.
    ///
    /// It was a bare label until the relay learned to point at a terminal. The
    /// mark for that is a **drawn** map pin (`Glyphs.mapPin`) rather than 📍,
    /// which is `ROUND PUSHPIN` and draws as a pin stuck in at an angle — and a
    /// drawn mark cannot go inline, because `attributedStringValue` on these
    /// labels renders the image and turns every other glyph transparent. So the
    /// title joins the pattern the ⌘-pick row already uses: a glyph in its own
    /// box, a label beside it, the two lining up into a column.
    private let titleRow = NSView()
    private let titleGlyph = NSImageView()
    /// **The bound project's logo, right of the walkie at rest** (2026-11-22,
    /// Victor: *"când sunt bound la un proiect, lângă iconița walkie să apară
    /// logoul proiectului"*). Only where the walkie itself is drawn — the
    /// `collapsed` chip, the yellow Wispr ring included; once a sentence is in
    /// flight the row is the terminal's icon and `folder@branch`. Pushed in by
    /// `AppDelegate` (`ProjectLogo`), in its own colours, no rim and no shadow.
    private let projectGlyph = NSImageView()
    private var projectLogo: NSImage?

    /// The bound terminal's working directory, on a row of its own.
    ///
    /// It used to ride on the title after a `·`, which put two different kinds of
    /// answer on one line — *what the agent is doing* and *where it is doing it* —
    /// and made the chip as wide as the two of them together, beside the cursor,
    /// over Victor's work. Split, each row is short and the eye picks the one it
    /// came for.

    var onEndSession: (() -> Void)?
    /// How a displayed prompt ended: `true` — release it to the agent (the hold
    /// ran out, or he clicked the overlay away), `false` — he pressed Cancel and
    /// it must never be written. Fires exactly once per prompt.
    var onPromptResolved: ((Bool, String?) -> Void)?

    private(set) var selection: String?

    /// How many highlights the dictation is carrying, frozen one included. Zero
    /// when there is no selection row at all.
    private var selectionCount = 0
    /// The row has given the highlight its seconds and collapsed to `×N`.
    ///
    /// **The words are dropped, not shortened.** A highlight is read once, at
    /// the moment it is caught — *did this catch the thing I meant?* — and from
    /// then on the only open question is whether any of them fell out, which a
    /// count answers on its own. Carrying 34 characters of somebody's code for
    /// the rest of a two-minute sentence spends the widest row on the chip
    /// restating something already checked, an inch from what he is reading.
    private var selectionSettled = false
    private var selectionAnnounceWork: DispatchWorkItem?
    private var listening = false
    private var hovering = false

    /// Drives `followCursor()` from real pointer reports instead of a fixed-rate
    /// poll — see the note on `startFollowingMouse()`. Global catches every other
    /// app, local catches events landing on this app's own (non-activating)
    /// windows.
    private var followMonitorGlobal: Any?
    private var followMonitorLocal: Any?
    private var labelTimer: Timer?
    /// Shots this dictation is carrying — the automatic context capture included,
    /// since from where Victor sits it is simply the first picture taken.
    private var shotCount = 0
    /// The prompt about to be relayed to the agent, shown whole while it is held
    /// back — the seconds during which Cancel can still stop it.
    private var sentPrompt: String?
    /// The frames riding with the held prompt, newest last — each with the m:ss
    /// it was taken at, written across it by `layoutShots`. An empty stamp is the
    /// automatic context shot, which is always 0:00 and so says nothing.
    private var promptShots: [(path: String, stamp: String)] = []
    /// **The pictures the words point at, drawn where they point** (2026-10-07):
    /// shot number → the image to draw under its `[📸N…]` token (the cut-out for
    /// a ✂️ area, the 800 px frame otherwise). A frame whose token is in the words
    /// is drawn there and leaves the strip; the rest stay in the strip.
    private var promptInlineShots: [Int: String] = [:]
    /// **A copied GIF in the words plays** (2026-10-30, `AnimatedCopy`): its
    /// picture is a new frame at every draw, and this repaints the words while
    /// one is in them — `richPrompt` sets `promptAnimates`, `syncGIFTicker` follows.
    private var promptAnimates = false
    private var gifTicker: Timer?
    /// **The whole frame behind each ✂️ cut-out** (2026-10-15): shot number →
    /// the 800 px copy and the original's size in pixels (what the token's
    /// corners are measured in). `richPrompt` draws it after the cut-out,
    /// greyed outside the box — `AreaContext`.
    private var promptInlineFrames: [Int: (path: String, pixels: CGSize)] = [:]
    /// **Where the pointer was on each whole frame** (2026-10-17): shot number →
    /// a fraction of the frame, top-left origin. Drawn as a yellow dot on the
    /// picture, in the words and in the strip — `pointerDot`.
    private var promptPointers: [Int: CGPoint] = [:]
    /// **The screen recordings riding with the held prompt** (2026-10-08, Victor:
    /// *"when I send the movie, it doesn't show up into the preview panel … show
    /// it … at the end, just like a picture, but with a red dot visible and a
    /// length displayed on top of it"*): each one's poster frame and its length,
    /// drawn after the screenshots in the strip.
    private var promptFilms: [(poster: String, seconds: TimeInterval, frames: Int)] = []
    /// Shown above the words rather than folded into them — see `layoutContent`.
    private var promptSelection: String?
    /// **Which microphone heard it and which engine wrote it** (2026-10-06,
    /// Victor: *"In the presenting window, the [panel] left top, be sure to
    /// clearly mention the engine that was used and the microphone that was
    /// used"*) — on every prompt panel. `AppDelegate` hands the line in, built
    /// from what this sentence actually went through (`via`, the device the
    /// recorder opened or Wispr's own); the panel cannot ask, see `engineMark`.
    private var promptHeard: String?
    /// A note about the transcript on screen — currently only the confidence
    /// score, and only when it came out below the floor.
    private var promptWarning: String?
    /// The model has the audio and has not answered yet. Drives the same row the
    /// invitation to dictate lives on — see `statusLine`.
    private var transcribing = false
    private var transcribeWatchdog: Timer?
    private var promptTimer: Timer?
    /// When the held prompt is due to be released. Drives the Cancel countdown,
    /// so the button says how long Victor still has rather than making him guess.
    private var promptDeadline: Date?
    private var countdownTimer: Timer?
    /// Transient status occupying the subtitle row; nil = no flash in progress.
    private var flashMessage: String?
    /// The terminal dictations are being typed into — `folder@branch` of the
    /// bound session, or nil while the relay is only writing the outbox.
    private var boundLabel: String?
    /// This app opened the bound window (`RebindHistory.isSpawned`).
    private var boundSpawned = false
    /// The bound terminal's working directory, `petclinic@main` — **the one thing
    /// the chip says** once it is bound. nil for targets with no tty to read one
    /// from, where the app's own name takes the line rather than inventing a
    /// folder.
    private var boundFolder: String?
    /// **What the bound terminal calls itself** — `✳ walkie-talkie — Fix the tax
    /// rounding`, the title Claude Code keeps rewriting as it works — and the
    /// line the chip prefers over the folder when it has one (2026-09-12).
    ///
    /// Victor: *"numele folderului e un pic vag … aș vrea să văd pe rândul doi
    /// unde apare sesiunea țintă numele terminalului către care se duce"*. Two
    /// sessions in one repo share `folder@branch` to the letter; the title is
    /// the only thing on the machine that tells them apart, and it already
    /// carries the folder in front of the summary. nil where there is no
    /// terminal to ask, and the folder row stands as before.
    private var boundTitle: String?
    /// The destination app's own icon — Terminal's, Visual Code's, IntelliJ's —
    /// drawn where the pin used to be.
    ///
    /// It replaces the pin because the pin only ever said *bound*, which the
    /// presence of a folder name already says. Which of the three apps is
    /// receiving the words is the fact that actually differs between bindings,
    /// and an icon is the one way to carry it in a chip this narrow: it costs the
    /// space the pin was already taking and is read without being read.
    private var boundIcon: NSImage?
    /// Where *this* dictation is going when the answer is a terminal that does
    /// not exist yet — ⇧ + the wheel. Set for the length of one sentence and
    /// taken down when it is delivered; while it is up it is what the chip says,
    /// bound or not.
    private var spawnLabel: String?
    /// See `spawnCollapsed` — the ✨, kept apart from the label so the row can be
    /// dropped without the mark going with it.
    private var spawnMark: String?
    /// Terminal's own icon, set only when he **picked** the folder out of the
    /// menu. Its presence is what gives the spawn a destination row — see
    /// `spawnCollapsed` — so it is the whole of the difference between the
    /// default `~/workspace`, which says nothing, and a choice, which does.
    private var spawnIcon: NSImage?
    /// The picked folder's project logo (`ProjectLogo`), drawn after the ✨ —
    /// `✨ 🐱 petclinic` says *a new session in petclinic* (2026-11-26).
    private var spawnLogo: NSImage?

    /// **The chip advertises no gesture at all, since 2026-08-30.** Every row
    /// whose job was to teach an input — `ReBind` and `dictate` at rest, `send`
    /// while editing, the shutter beside the pulse, the `⌘⇧` invitation before
    /// the first pick — is off, and the menu bar is the only place they are
    /// written down now.
    ///
    /// Victor's call, and the same argument that took the `bind` row off the
    /// unbound chip a build earlier: *"mă încurcă, mă enervează"*. The chip rides
    /// over his actual work all day, and a legend is read once and then paid for
    /// forever. He is learning the gestures one at a time from the menu, which is
    /// where they are read *while reaching for the thing they do*.
    ///
    /// **Explicitly temporary**, hence a flag rather than five deletions: the
    /// rows are still built, still measured and still laid out, so putting them
    /// back is this one word. What stays on the chip is everything that reports
    /// *state* — the pulse, `Listening…`, `transcribing…`, `preparing`, the
    /// picks he has actually made — because none of that is teaching him
    /// anything, it is telling him what is happening.
    private static let showsGestureHints = false

    /// Re-read the bound terminal's title; the branch timer's other half.
    var onRefreshBound: (() -> Void)?
    private weak var homeScreen: NSScreen?

    // MARK: Geometry
    private let pad: CGFloat = 12
    /// Was 6. Every row already carries its own vertical padding — a 17pt label
    /// centred in a 22pt box is 2–3pt of air above and below before this gap is
    /// added at all — so 6 on top of that stacked into a chip taller than its
    /// content, in every state. 2 keeps the rows from touching and lets the rest
    /// come from the boxes.
    private let rowGap: CGFloat = 2
    private let margin: CGFloat = 24
    /// Space kept clear on the title row for the hover-revealed ✕.
    private let closeReserve: CGFloat = 26
    /// Between Send and Cancel.
    private let buttonGap: CGFloat = 8

    /// **One face for the whole overlay, and one scale.**
    ///
    /// The title used to be the system face and everything under it monospaced,
    /// which made the chip read as two things stacked rather than one card. They
    /// are one face now, and it is the **system** face: unifying them on the
    /// monospaced one was tried first and Victor rejected it on sight — this
    /// panel is prose (`Listening…`, a dictated sentence, `started in
    /// petclinic`), and a terminal face makes prose look like output. The one
    /// row with a real claim to monospace is the ⌘-pick selector, and a
    /// selector reads fine in the system face at this size; four rows agreeing
    /// is worth more than one row's alignment.
    ///
    /// Sizes are the old ones ×1.3, asked for after a session across the room
    /// from the screen: 13 → 17, 12 → 16, 11 → 14. Every box the text sits in is
    /// scaled with it (`recordRowHeight`, `titleRowHeight`, the glyph sizes), or
    /// the letters grow into a row that clips them.
    ///
    /// **And one weight, since 2026-09-01: every word on the chip is
    /// `hintFont`.** Victor's rule, in his words — *"toate textele care apar în
    /// tooltipul de lângă maus trebuie să aibă aceeași mărime de font și font
    /// face"*. The three that were not: the title at semibold, the selection row
    /// at 14, and `preparing` / `transcribing…` at a semibold 20 they had been
    /// given a build earlier to make them visible.
    ///
    /// The chip is one card an inch from the pointer, read at a glance and never
    /// studied; type hierarchy is for a page with a structure to explain. Here it
    /// only made a five-row chip look like five different things. **Emphasis on
    /// the chip is carried by the glyph column instead** — which is why the two
    /// waits keep their oversized hourglass and lose their oversized words: the
    /// picture is what makes a row findable, and it costs the prose nothing.
    ///
    /// `promptFont` and the panel's own rows are outside the rule: the panel is
    /// parked in a corner and is read whole, not glanced at.
    private let titleFont = NSFont.systemFont(ofSize: 17)
    /// 25 (2026-10-08): 30 for one build (*"fifty percent larger"*), then *"too large now …
    /// half in between"*; 20 before, 16 the day before that. **JetBrains Mono** since the
    /// same morning (*"JetBrains Mono, să-l văd mai clar. Nu-mi place fontul"*) — installed
    /// in `~/Library/Fonts`; the system face if it ever is not. **12.5** later that morning
    /// (*"fifty percent smaller"*).
    private static let promptSize: CGFloat = 12.5
    private let promptFont = NSFont(name: "JetBrainsMono-Regular", size: RelayWindow.promptSize)
        ?? NSFont.systemFont(ofSize: RelayWindow.promptSize)
    private let hintFont = NSFont.systemFont(ofSize: 17)

    /// The quote mark is 30pt against the text's 16 — big enough to be the thing
    /// the eye lands on first, which is the whole job. What he is checking in this
    /// panel is *"is this the right passage"*, and that question is answered by
    /// recognising the opening words, not by reading them; an oversized `“` turns
    /// the row into something scanned rather than parsed. Dropped below the
    /// baseline so it reads as a mark hanging beside the line instead of a
    /// character sitting on it.
    /// Follows `promptFont` (2026-10-08): 22 and a 22pt row for the 12.5pt quoted text
    /// (35/35 at 25, 40/40 at 30 earlier that morning).
    private let quoteFont = NSFont.systemFont(ofSize: 22, weight: .bold)
    /// Tall enough for the 22pt mark; the 12.5pt text rides inside it.
    private let quoteRowHeight: CGFloat = 22

    private func quoted(_ text: String) -> NSAttributedString {
        let out = NSMutableAttributedString(
            string: "“",
            attributes: [.font: quoteFont,
                         .foregroundColor: NSColor.tertiaryLabelColor,
                         .baselineOffset: -4])
        out.append(NSAttributedString(
            string: " " + singleLine(text),
            attributes: [.font: promptFont, .foregroundColor: NSColor.labelColor]))
        return out
    }

    /// **The chip quotes the highlight, the way the panel does.** The row led
    /// with `↪` — an arrow, which says *this came from somewhere* and not *these
    /// are somebody else's words*. It is the same fact the panel sets as a
    /// quotation one state later, and Victor asked for the two to look like each
    /// other; a reader who has seen one then recognises the other without being
    /// told they are the same thing.
    ///
    /// Smaller than the panel's 30pt — this is a receipt riding beside the
    /// cursor, not a passage laid out to be read — and it is the row's **glyph**
    /// rather than a second size of text, which is what keeps it inside the
    /// one-face-one-size rule the rest of the chip follows.
    ///
    /// **And since 2026-09-02 it is the glyph literally**, in the icon column the
    /// pulse, the camera and Chrome's icon already share, rather than a run
    /// inside the text label with a `-6` baseline offset. Two things were wrong
    /// with the inline form and Victor named both: the offset lengthened the
    /// line box, which is why the row had to stand 28 tall where its neighbours
    /// are 22 — *"rândurile trebuie să aibă distanță egală între ele în
    /// tooltip"*, and unequal heights are what made the gap above it read as
    /// deliberate air. And the mark took the place of the icon column, so this
    /// row's words started several points left of every other row's.
    private let chipQuoteFont = NSFont.systemFont(ofSize: 26, weight: .bold)
    private var selectionHead = ""
    private var selectionBody = ""

    /// **Built rather than assigned, because an attributed title outranks
    /// `textColor`.** `refreshChrome` turns this row white with a halo on a bare
    /// chip and back to `secondaryLabelColor` on a panel — a switch that does
    /// nothing once the string carries its own colours, which is exactly how this
    /// row came to be invisible once before. So both callers come through here
    /// and the ink is read off the label at the moment of building.
    private func applySelectionText() {
        let ink = selectionLabel.textColor ?? .secondaryLabelColor
        selectionGlyph.attributedStringValue = NSAttributedString(
            string: "“",
            attributes: [.font: chipQuoteFont,
                         .foregroundColor: ink.withAlphaComponent(0.55)])
        selectionLabel.attributedStringValue = NSAttributedString(
            string: selectionHead + selectionBody,
            attributes: [.font: hintFont, .foregroundColor: ink])
        selectionCopyGlyph.contentTintColor = ink
        selectionCopyGlyph.shadow = selectionLabel.shadow
    }

    /// The `Mic:` / `Engine:` pair, one row each.
    private static let heardHeight: CGFloat = 38

    private func measure(_ s: String, font: NSFont) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: font]).width
    }

    /// Height of `s` wrapped into `width`.
    private func measureWrapped(_ s: String, font: NSFont, width: CGFloat) -> CGFloat {
        let rect = (s as NSString).boundingRect(
            with: NSSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        )
        return ceil(rect.height) + 2
    }

    /// The two ways to take one more shot. They appear in the recording row
    /// rather than in a legend of its own: while dictating they are the only
    /// inputs that do anything, and they belong next to the count they increment.
    ///
    /// **The mouse comes first because it is the one that needs saying.** The
    /// back button being borrowed mid-dictation was the change,
    /// it lasts only as long as the recording row is up, and unadvertised it
    /// would read as the Return key having broken. Naming it here means the row
    /// and the behaviour appear and disappear together.
    ///
    /// Written as tight as it goes — `🖱️/F3`. The word "back" went too: the mouse
    /// glyph is the mouse, and which of its buttons is the one the hand already
    /// knows by the second dictation. The row rides under the cursor over his
    /// actual work, so every character it does not need is width taken from the
    /// thing he is looking at underneath.
    /// **The button is drawn, not spelled.** It read `2 — mouse/F3 for more
    /// shots`, then `🖱️ mouse 4 — 2`; both spend a row saying in words what a
    /// picture says at a glance. A mouse with a small arrow tucked under it
    /// *is* "the lower side button", and it is the arrow's position that carries
    /// which of the two — set below the baseline because that is where the
    /// button is on the mouse.
    ///
    /// **And no count.** It went live as the shot's only receipt; the red
    /// vignette and the cursor mark now land at the moment of the gesture, which
    /// is a better answer to "did that take" than a number he has to look down
    /// at. Victor asked for it gone; `shotCount` still exists and still drives
    /// the outbox's `📸`.
    private static func shotHintText(font: NSFont) -> NSAttributedString {
        // **His mouse, with the side button red** — `Glyphs.mouse`. This row used
        // to be 🖱️ with a 🔽 kerned in under it, which is a rebus: it needs a
        // legend, and the legend is the thing the row was supposed to be.
        let a = NSMutableAttributedString()
        a.append(inline(Self.mouseBackGlyph, font: font))
        // **`+ selection` was already true and said nowhere.** The shutter has
        // recorded whatever is highlighted at that moment since selections
        // started riding along stamped (`stashExtraSelection`) — a picture shows
        // a line of code, the selection *is* that line, in characters something
        // can grep for. A capability nothing announces is a capability nobody
        // uses, and this row is the only place the gesture is described at all.
        a.append(NSAttributedString(string: " + selection", attributes: [.font: font]))
        return a
    }

    /// A drawn glyph set **inside a line of text**, sunk to the text's optical
    /// centre rather than left on its baseline.
    ///
    /// `NSTextField(labelWithString:)` renders an attachment perfectly well —
    /// checked with a bitmap before this was relied on, because the note on
    /// `applyTitleText` says these labels drop everything but emoji, and that is
    /// true of the *title* label's halo setup and not of an attachment here.
    ///
    /// An attachment sits with its **bottom** on the baseline, so a drawing taller
    /// than the text floats. The offset is derived rather than tuned — centre the
    /// image on the middle of the capital letters beside it — because the two
    /// sizes in use differ by 14pt and a constant that suits one wrecks the other.
    /// **The glyphs that ride inside `Listening…`, rendered once each.**
    ///
    /// `Glyphs.emoji` scans a 72pt render pixel by pixel for its alpha box, and
    /// this is read by the ramp tick — fifteen times a second, for the length of
    /// every sentence. Four microphones is the whole domain, so a dictionary is
    /// the whole cache.
    private static var wordGlyphs: [String: NSImage] = [:]
    /// How much of the 💻 shows before the bar reaches it — about where the
    /// dim grey of the unlit letters sits beside the lit white.
    private static let unlitEmojiAlpha: CGFloat = 0.35

    /// **A recogniser's logo is drawn a rung smaller than the emoji beside it**,
    /// `hqBadge`'s rung and for `hqBadge`'s reason: an emoji is trimmed to its
    /// ink and fills its square, while these are open line drawings, and at
    /// equal height the ring would be the largest thing on the row.
    private static let engineInk: CGFloat = (iconInk * 0.8).rounded()

    /// - Parameter ink: the row's own colour, which the logos are drawn in
    ///   (*"exact culoarea fontului"*) and the emoji ignore.
    ///
    /// **Cached on the colour as it resolves, not as it is named.** The chip's
    /// ink is `secondaryLabelColor`, a catalog colour that is two different
    /// greys in the two appearances under one name — so a key built from the
    /// name would hand back a dark-mode logo after a switch to light, for the
    /// life of the process. `usingColorSpace` resolves it against the
    /// appearance in force at the moment it is asked, which is also the
    /// appearance the drawing is about to happen in.
    /// - Parameter lit: whether the bar has reached this character. The logos
    ///   follow `ink`; the 💻, a colour emoji that ignores ink, is drawn faded
    ///   until lit (2026-10-07, Victor: *"the laptop icon is bright, not faded
    ///   like Wispr Flow … it should have a faded form and then it turns bright
    ///   when it's time by the progress bar"*).
    private static func wordGlyph(_ ch: Character, ink: NSColor, lit: Bool = true) -> NSImage {
        if !lit, Glyphs.Engine(rawValue: ch) == .mac {
            let key = "\(ch)|unlit"
            if let cached = wordGlyphs[key] { return cached }
            let bright = wordGlyph(ch, ink: ink)
            let image = NSImage(size: bright.size, flipped: false) { rect in
                bright.draw(in: rect, from: .zero, operation: .sourceOver, fraction: unlitEmojiAlpha)
                return true
            }
            wordGlyphs[key] = image
            return image
        }
        guard Glyphs.Engine(rawValue: ch) != nil else {
            let key = String(ch)
            if let cached = wordGlyphs[key] { return cached }
            let image = Glyphs.emoji(key, ink: iconInk)
            wordGlyphs[key] = image
            return image
        }
        let ink = ink.usingColorSpace(.deviceRGB) ?? ink
        let key = "\(ch)|\(ink.redComponent),\(ink.greenComponent),"
                + "\(ink.blueComponent),\(ink.alphaComponent)"
        if let cached = wordGlyphs[key] { return cached }
        let image = Glyphs.engine(ch, ink: engineInk, colour: ink) ?? NSImage()
        wordGlyphs[key] = image
        return image
    }

    private static func inline(_ image: NSImage, font: NSFont) -> NSAttributedString {
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = NSRect(x: 0, y: (font.capHeight - image.size.height) / 2,
                                   width: image.size.width, height: image.size.height)
        return NSAttributedString(attachment: attachment)
    }

    private func plain(_ words: String) -> NSAttributedString {
        NSAttributedString(string: words, attributes: [.font: hintFont])
    }

    /// The subtitle row is now flashes only. The shortcut legend used to live here
    /// and has moved into the recording row, where it sits beside the number it
    /// changes instead of being a separate line of instructions.
    ///
    /// Flashes must survive the idle case: the Accessibility warning fires at
    /// launch, long before any dictation, and would be invisible if this row only
    /// ever appeared while listening.

    /// A flash still outranks the paused note: anything the relay has to say
    /// takes the row, and the note comes back when the flash is done.
    private var hintText: String? { flashMessage ?? (showsHoverPause ? Self.hoverPauseHint : nil) }

    /// The hint rows, in the order they are laid out. `statusLines` fills as many
    /// of them as it has something to say for and the rest stay hidden — which is
    /// what keeps a two-row state and a one-row state from needing two layouts.
    private var hintRows: [(row: NSView, glyph: NSImageView, label: NSTextField)] {
        [(bindRow, bindGlyph, bindInfo), (idleRow, idleGlyph, idleInfo)]
    }

    /// **Bound, and nothing happening yet.** The chip has always said *where*
    /// the words will go and never *how to say any* — which is fine for the
    /// person who built it and useless to a room watching the overlay sit there.
    /// So the line under the folder answers the only question left at rest: what
    /// do I press. It says the button rather than naming it, because the button
    /// is what his hand is already on.
    ///
    /// It is a hint, not a notice: `flashMessage` outranks it above, so anything
    /// the relay actually has to say takes the row back, and the row disappears
    /// the moment a dictation starts — by then the recording row below is
    /// carrying the state and repeating the invitation would be noise over his
    /// work.
    /// **The row under the destination is one row with two states**, not two rows
    /// in two places. `⏳ transcribing…` used to be a flash, which lands in the
    /// hint row at the *foot* of the panel, while the invitation to dictate sat
    /// at the top — so pressing the button made a label vanish from under the
    /// icon and an unrelated one appear somewhere else. They are the same fact at
    /// two moments: what this chip is doing, or what to press when it is doing
    /// nothing. So they take turns in the same place.
    ///
    /// Nothing here while it is listening: the recording row below is already
    /// saying it, with a pulse.
    /// **The wheel is the row's icon, at icon size.** It rode in the text as a
    /// raised mark beside a mouse for one build, which put two pictures of the
    /// same hardware on one short row and made the glyph column say `🖱️` — the
    /// whole mouse — for a row that is only ever about one part of it. The
    /// column is where a row says what it is about, so the wheel belongs there
    /// and the words are left to say what to do with it.
    /// **Two rows at rest, not one**, since the wheel stopped meaning both
    /// things on its own. Rebinding is now the wheel *with the left button
    /// already down*, and a chord cannot be said in the words of a single row —
    /// so each gesture gets a row, and each row leads with a picture of the mouse
    /// carrying the buttons that gesture presses.
    ///
    /// The other states are still one row: they are reports, not invitations.
    private var statusLines: [(glyph: NSImage?, text: NSAttributedString, ink: CGFloat)] {
        // **Editing has no mouse gesture left to advertise.** It used to: the
        // wheel clicked while the field was open meant Send, which was worth a
        // row because editing is the one panel state with no clock running and
        // his hand is on the mouse, having just clicked the words to open the
        // field. The wheel was handed back on 2026-09-09 (*The side buttons speak
        // in function keys*), and nothing took that job — the button beside the
        // transcript still says `⏎ Send`, and now that is the whole truth.
        if editingPrompt { return [] }
        guard sentPrompt == nil else { return [] }
        // **The two waits, at the size every other icon on the chip is.** They
        // are the only states in which Victor is *waiting on this app*, and for
        // two days that bought the hourglass 30pt — nearly twice icon size —
        // because at icon size in `secondaryLabelColor`, on a bare chip over a
        // dark terminal, it was a grey smudge beside the pointer.
        //
        // **The fix that mattered was the colour, and it was made at the same
        // time**: these rows joined `refreshChrome`'s white-plus-halo list, which
        // is the one place a row becomes legible on a bare chip. Once they were
        // legible the extra 14pt was doing nothing but making one row taller than
        // the chip it is on — *"clepsidra este prea mare comparativ cu restul de
        // icoane din tooltip"* — so it went back to `iconInk` on his ask
        // (2026-09-02), which is half of what it was and exactly what the 🔴, the
        // 📸 and the destination's own icon are.
        //
        // The text was briefly enlarged with it and is back to `hintFont`: every
        // word on this chip is one size and one weight, so what emphasis there is
        // belongs to the glyph column — the half that is recognised rather than
        // read.
        if transcribing { return [(redacting ? Self.redactGlyph : Self.waitGlyph, transcribeString, Self.iconInk)] }
        guard !listening else { return [] }
        // **Nothing at all while unbound.** It carried `🛞 bind` for one build,
        // on the reading that the state should have a visible way out. It does
        // not earn the pixels: the pointer is where Victor works, an unbound
        // relay is inert, and a label riding along beside the cursor for hours to
        // advertise a gesture he already knows is exactly the noise the empty
        // pointer was won back from. He said so within the hour, in the plainest
        // terms available: *"mă încurcă, mă enervează"*.
        if boundLabel == nil { return [] }
        guard Self.showsGestureHints else { return [] }
        // **Rebind first, dictate second** — the order they are needed in. The
        // card is read at the moment the relay is pointed somewhere; the question
        // that brings his eyes to it is *is this still the right terminal*, and
        // dictating is the thing his hand already knows.
        return [(Self.mouseLeftHint, Self.rebindText(font: hintFont), Self.hintInk),
                (Self.mouseWheelHint, plain("dictate"), Self.hintInk)]
    }

    /// `🖱️(left) 🖱️(wheel)  ReBind` — the chord drawn as the two presses it is,
    /// in the order the hand makes them.
    ///
    /// **No arrow between them.** It was there to say *then*, and at 30pt the two
    /// drawings say it on their own: left-to-right already reads as an order, and
    /// the arrow was a third object competing with the two that carry the
    /// meaning. Victor's call, looking at it.
    ///
    /// The mouse is repeated for the second press rather than the wheel appearing
    /// on its own: it is a button *on the same mouse*, and a bare wheel beside a
    /// mouse reads as a different object. The first picture rides in the icon
    /// column, where every row on this card puts what it is about; only the
    /// second is inline.
    private static func rebindText(font: NSFont) -> NSAttributedString {
        let a = NSMutableAttributedString(string: " ", attributes: [.font: font])
        a.append(inline(mouseWheelHint, font: font))
        a.append(NSAttributedString(string: "  ReBind", attributes: [.font: font]))
        return a
    }

    /// **A dictation is still being assembled** — the microphone is open, or it
    /// has closed and the model is chewing. The three rows that say what this
    /// message is *carrying* are on for both halves of that, because both halves
    /// are the same message: what he attached does not stop being attached while
    /// he waits for the words.
    ///
    /// Victor's phrasing for it: *"display in the tooltip, during dictation on
    /// whatever state"*.
    private var gathering: Bool { listening || transcribing }

    /// **`📸 ×2` — how many frames this dictation is carrying.**
    ///
    /// The count was the shot's only receipt and went when the red vignette and
    /// the cursor mark took that job over at the moment of the gesture; the row
    /// then had nothing of its own to say and went with it. Victor asked for the
    /// number back on 2026-09-09, and for a different reason than the one that
    /// removed it: *"an emoji of the camera and the number representing how many
    /// pictures have been taken for this dictation … an overview of how many
    /// elements in Chrome, how many pictures and selection text blocks were
    /// captured during the current dictation. If any, of course."*
    ///
    /// **The vignette answers *did that press land*; this answers *what am I
    /// about to send*.** Those are different questions and only the first of
    /// them is answered at the instant of the gesture. Three minutes and four
    /// presses into a dictation, the only place the total exists is the panel
    /// that has not opened yet.
    ///
    /// **`×N`, and nothing when N is zero** — *"if any, of course"*. The camera
    /// in the icon column is what the number is about, so the row is two
    /// characters wide and lines up with the `×N` on the two rows under it: the
    /// overview he asked for is that column read downwards, not a fourth row
    /// restating the other three.
    ///
    /// The gesture legend keeps its own switch (`showsGestureHints`, off) and
    /// still owns the row when it is on: it is a legend, and a legend replaces
    /// the count rather than sharing the line with it.
    private var shotsText: NSAttributedString? {
        if Self.showsGestureHints, listening { return Self.shotHintText(font: hintFont) }
        guard gathering, shotCount > 0 else { return nil }
        return plain("×\(shotCount)")
    }

    /// What is happening, and what is doing it — beside the pulse that says it is
    /// happening *now*.
    ///
    /// **The verb is said, not left to the dot.** The row used to be the model's
    /// name alone, on the reading that a pulsing red dot already means recording.
    /// It does to whoever built it; to a room seeing the overlay for the first
    /// time — and to Victor at a glance, mid-sentence — a bare name beside a
    /// light is a status *badge*, not an event. `Listening with …` is the same
    /// two facts in the order they are asked in: is it listening, and who is
    /// listening.
    ///
    /// **`Listening`, not `Recording`.** Recording is what a device does to a
    /// file; listening is what the other end of a conversation does, and this
    /// row is on screen precisely while Victor is talking *to* something.
    ///
    /// **The model's name is not here — it is in the menu.** The row used to read
    /// `Listening with mlx-community/whisper-large-v3-turbo`, on the reading that
    /// the id is what a comparison between recognisers is written down against.
    /// It is; but a comparison is written down at leisure, and this row is read
    /// mid-sentence, beside the cursor, while Victor is talking. Which model is
    /// loaded does not change from one sentence to the next — it is a *setting*,
    /// and a setting that is restated in the corner of the screen all day is
    /// paying rent at every moment in order to be read twice a month. The whole
    /// id also stretched the panel to the width of its longest possible value.
    /// `StatusItem.engineTitle` says it, beside the RAM the model is
    /// holding, which is where the rest of the engine's facts already live.
    private var engineText: String? {
        guard listening else { return nil }
        return spawnCollapsed && wakePhrase == nil ? "\(spawnMark ?? "") \(listeningWord)" : listeningWord
    }

    /// **Three full stops, not `…`.** The word is a progress bar now
    /// (`applyEngineText`) and it fills a character at a time, so the tail has to
    /// *be* three characters — an ellipsis is one glyph and would light in one
    /// step, taking a quarter of the bar with it. Identical on screen, and the
    /// three dots are the last three steps, which is the part Victor reads to
    /// know it is done.
    private var listeningWord: String {
        if let wakePhrase { return "\(wakePhrase)\(Glyphs.dotsGap)..." }
        return opening ? openingWord : Self.listeningWord(asking: asking, prompting: prompting, micMark: micMark)
    }

    /// One row for the three sentences: the word differs, the `→ <mark>` is the
    /// same — a plain dictation says where it will be transcribed as a prompt does.
    static func listeningWord(asking: Bool = false, prompting: Bool, micMark: String) -> String {
        "\(asking ? "Asking" : prompting ? "Prompting" : "Dictating")\(micMark)\(Glyphs.dotsGap)..."
    }

    /// **`Opening Wispr Flow...` until Wispr's microphone is really open** (Q20,
    /// 2026-09-28, Victor's Q8 = A). A cold Wispr is deaf for 0.3–6 s after the
    /// chord while the chip used to say `Listening` (W11): the first words went
    /// nowhere and nothing said so. `AppDelegate` raises it at a Wispr
    /// sentence's begin and drops it on `WisprFlowSource.micOpened`.
    ///
    /// **`Opening microphone...` for the relay's own recorder** (2026-11-22,
    /// `MicFailure.openingRow`): an open that has not confirmed 1.5 s after the
    /// gesture says so instead of `Prompting`, until it confirms or the sentence
    /// fails at `MicFailure.openTimeout`.
    private(set) var opening = false
    static let openingWispr = "Opening Wispr Flow..."
    private var openingWord = RelayWindow.openingWispr
    func setOpening(_ on: Bool, saying word: String = RelayWindow.openingWispr) {
        guard opening != on || (on && openingWord != word) else { return }
        opening = on
        if on { openingWord = word }
        if listening { layoutContent() }
    }

    /// **`Prompting...` for a sentence to an agent, `Dictating...` for a clean
    /// one** (2026-09-25 as `Listening`; 2026-10-04, Victor: *"când nu e
    /// prompting, ar trebui să fie dictating, nu listening"*). The menu's names for
    /// the four (`HaloDestination.title`), said on the chip. Nine letters
    /// either way, so the warmth bar keeps its step count. `AppDelegate`
    /// writes it with the destination, before the row goes up.
    var prompting = true {
        didSet { if prompting != oldValue { applyEngineText(); updateHintBar() } }
    }

    /// **A ⚡ quick question is `Asking`** (2026-10-09, Victor: *"let's call it
    /// quick question … asking"*) — on this row and on the corner hints, whose
    /// 🔽 stop no longer promises a Return it does not press.
    var asking = false {
        didSet { if asking != oldValue { applyEngineText(); updateHintBar() } }
    }

    /// **Which recogniser is doing the work, as its own logo** (2026-09-18 as a
    /// letter on the `Listening` row, 2026-09-22 as a logo, and from that
    /// evening on the row it is about) — `Transcribing via ⬮...`, where the
    /// glyph is ElevenLabs' pause-in-a-ring, Wispr Flow's five bars or the
    /// Apple mark of the model that runs here.
    ///
    /// Victor asked for it once there were three engines to tell apart: the
    /// menu's `Engine` row answers *what is configured*, and it is two clicks
    /// away and behind whatever is frontmost. This answers *what is listening
    /// to me right now*, in the one place he is already looking while he talks —
    /// and it matters more than it used to, because the three engines now differ
    /// in where his voice goes, not only in how well it is heard.
    ///
    /// **It is a string handed in, never a question asked.** The chip may not
    /// know there is more than one recogniser — that is `DictationSource`'s whole
    /// rule, and the reason the Wispr path could rot unnoticed for a month. So
    /// `AppDelegate` pushes a mark and this renders it; nothing here can branch
    /// on which engine it means, because nothing here knows. The logo survives
    /// that rule because it travels **as a character** (`Glyphs.Engine`, in the
    /// private-use block): `applyEngineText`'s existing *non-ASCII is a picture*
    /// branch draws whatever glyph the character names, exactly as it drew
    /// whatever letter the string used to carry.
    ///
    /// Empty renders `Listening...` / `Transcribing...` exactly as before, which
    /// is what every state photographed before these marks existed shows.
    ///
    /// **They are two marks on two rows since 2026-09-22 evening** — Victor:
    /// *"când fac listening să scrie «listening to» și apoi emoji-ul
    /// device-ului ascultat. Respectiv, când fac transcribing, să zici
    /// «transcribing via» și să pui simbolul tool-ului care face transcrierea
    /// efectivă."* They had ridden together on the first row for three days as
    /// `Listening 🎤/⬮...`, which says both facts at the one moment only the
    /// first of them is true: while the microphone is open nothing is
    /// transcribing yet, and when something is, the microphone is shut. Each
    /// mark now sits on the row that is about it, and the preposition is what
    /// makes it a sentence rather than a code — *listening **to** this*,
    /// *transcribing **via** that*.
    ///
    /// `micMark` is the device, `engineMark` the recogniser; both arrive with
    /// their own leading words, because the words are as much this app's
    /// vocabulary as the glyph is and the chip must not assemble a sentence it
    /// cannot read.
    private(set) var micMark = ""
    private(set) var engineMark = ""

    /// The bar's step count is `listeningWord.count`, so the mark lengthens the
    /// ramp rather than sitting outside it — twelve steps become fifteen and the
    /// fill still ends on the third full stop. A relayout because the row's width
    /// changes with it; safe here because an engine switch is refused
    /// mid-sentence, so this can never fire inside the ramp's own loop.
    func setEngineMark(_ mark: String) {
        guard engineMark != mark else { return }
        engineMark = mark
        if transcribing { layoutContent() }
    }

    /// The microphone's half, on the row it is about. Same relayout rule as
    /// above, read against the row this one is on.
    func setMicMark(_ mark: String) {
        guard micMark != mark else { return }
        micMark = mark
        if listening { layoutContent() }
    }

    /// **The microphone breathes where the walkie did** (2026-10-04, Victor:
    /// *"în loc de simbolul de Walkie Talkie care clipește lent când dictez, pune
    /// simbolul microfonului folosit pentru dictare"*) — the bare emoji, no ring.
    /// The device left `micMark` for it — one place, in front of the word. An
    /// unknown device (empty) keeps the walkie.
    func setRecordDevice(_ glyph: String) {
        recordDeviceImage = (glyph.isEmpty ? nil : Self.deviceGlyph(glyph))
            ?? Self.walkieLiveGlyph ?? Self.pulseGlyph
        applyRecordGlyph()
    }
    private var recordDeviceImage: NSImage? = RelayWindow.walkieLiveGlyph ?? RelayWindow.pulseGlyph
    /// The device breathes in the glyph column — or Santa Claude, while a wake
    /// waits on its decode.
    private func applyRecordGlyph() {
        recordDot.image = wakePhrase != nil ? (Self.santaGlyph ?? recordDeviceImage) : recordDeviceImage
    }

    /// **A tag that says `HQ`, where a gold star used to sit** — Victor's ask,
    /// 2026-09-09: *"la steluța care apare după listening, desenez un tag micuț
    /// care scrie HQ, de la High Quality … un tag micuț, pe albastru"*.
    ///
    /// **A star is a reward; a tag is a claim about the thing it is stuck on.**
    /// The mark arrives when the bar fills, and what filling means is measured
    /// and specific: past three voiced seconds the wrong-language mode is at its
    /// floor and the median WER of a short clip has halved. That is a *property
    /// of this dictation*, and two letters say it where a star only said
    /// *well done* and left him to remember what for.
    ///
    /// **Blue, and drawn rather than typed.** Every other mark on this row is a
    /// signal colour spent on an event — the 🔴 for *now*, `systemRed` for *this
    /// was captured*. A label is not an event, so it takes the one colour on the
    /// chip that has never meant one. Drawn because these rows carry a halo, in
    /// which a raw glyph renders and every other character does not
    /// (`applyTitleText`), and because a word set in the row's own font would
    /// read as another word in the sentence rather than as a label on it.
    ///
    /// **Shorter than the icon column**, at `0.8 ×` it: the badge is a capsule
    /// that fills its box corner to corner, where the emoji beside it sit a
    /// bearing in from the edge — at equal height it would be the largest thing
    /// on the row. Same correction Chrome's icon was given one row down.
    private static let hqBadge = Glyphs.tag("HQ", height: (iconInk * 0.8).rounded())
    /// The gap between the last dot and the badge, and between the badge and the
    /// minutes after it.
    private static let listenBadgeGap: CGFloat = 5

    /// **Is the bar full?** The badge is a function of this and nothing else, so
    /// a state photographed at full warmth (`OverlayStates` pins one) wears it
    /// without any transition having happened — the pop is how it *arrives*, not
    /// what makes it true.
    private var listenBadgeShown: Bool {
        guard listening, engineText != nil, wakePhrase == nil else { return false }
        return (warmthPinned ?? listenWarmth) >= 1
    }

    /// `(2m)` once a whole minute has gone by, and nothing before that.
    ///
    /// **Nothing under a minute**, deliberately: `(0m)` is a readout that says
    /// only that a clock exists, on a row an inch from what he is reading, for
    /// the length of the ordinary dictation — which is exactly the rent the
    /// model id was taken off this row for paying.
    private var elapsedText: String? {
        guard listening, engineText != nil else { return nil }
        if let pinned = elapsedPinned { return pinned > 0 ? "(\(pinned)m)" : nil }
        guard let since = listeningSince else { return nil }
        let minutes = Int(Date().timeIntervalSince(since) / 60)
        return minutes > 0 ? "(\(minutes)m)" : nil
    }

    /// How much wider the row is for carrying the two of them.
    private var listenExtrasWidth: CGFloat {
        var extra: CGFloat = listenBadgeShown ? Self.listenBadgeGap + Self.hqBadge.size.width : 0
        if let elapsed = elapsedText {
            extra += Self.listenBadgeGap + ceil(measure(elapsed, font: hintFont))
        }
        return extra
    }

    /// **The mark of a destination that does not exist yet, moved onto the row
    /// that reports the dictation.**
    ///
    /// The spawn chord opens a session in `~/workspace` and the chip said so in a
    /// title row of its own — Terminal's icon, ✨, and the folder. Victor's read,
    /// 2026-09-02: the folder is *always* `~/workspace` (that is the whole point
    /// of the gesture — nothing is inferred), the icon names an app he is not
    /// looking at yet, and the row therefore spent a line beside his cursor
    /// saying one thing he already knew. *"Pune doar steluțe în fața butonului de
    /// listening și nu mai afișa primul rând."*
    ///
    /// So the ✨ rides in front of `Listening…` and the row above it goes. The
    /// pulse keeps the glyph column — a frozen recording row is indistinguishable
    /// from a hung app, which is the one thing the 🔴 is here to rule out, and it
    /// cannot be given up for a mark that never moves.
    ///
    /// **Only while the chip is reporting the dictation.** The held panel keeps
    /// its title row: it is parked in a corner, read whole, and *where these words
    /// are about to go* is exactly what a panel with a Cancel button on it has to
    /// say out loud.
    ///
    /// **And only for the spawn.** Replace Wispr's `⌨️ at the caret` is not the
    /// same kind of fact — it names a destination that genuinely varies — so it
    /// keeps its row.
    /// **The ✨ rides in front of `Listening...`** — the half of the old
    /// `spawnCollapsed` that is about the mark rather than about the row.
    private var spawnMarked: Bool {
        spawnMark != nil && sentPrompt == nil && (listening || transcribing)
    }

    /// **…and the destination row is dropped with it — unless he picked a
    /// folder.** Since 2026-09-07 the two are separate questions, and the folder
    /// menu is why. The argument that took the row away is that the folder is
    /// *always* `~/workspace` — nothing is inferred, so the row spent a line
    /// beside his cursor saying one thing he already knew. That argument holds
    /// exactly until he clicks a row in the folder menu, at which point the
    /// destination is a thing he chose from five and the only place he could
    /// check it was the ✨'s own label, three seconds after the menu had gone.
    ///
    /// Victor: *"dacă aleg în acel select folder în care se pornește sesiunea
    /// nouă, numele folderului trebuie să fie arătat cu iconul de terminal în
    /// față, ca și cum aș fi fost deja bind-uit la un alt astfel de terminal …
    /// să știu dacă am setat ce trebuie"*. So a picked folder comes back with
    /// Terminal's own icon and takes the row a binding would have taken, under
    /// `Listening...` — and the ✨ stays where it is, because *that* is still
    /// the fact this destination does not share with a binding: the session does
    /// not exist yet.
    ///
    /// **Since 2026-10-07 the ✨ *is* that row's icon** (`sparkleGlyph`, in
    /// Terminal's place) and so rides in front of `Listening...` only while the
    /// row is dropped — Victor: *"in front of the folder in which the new session
    /// is open … not before the prompting text"*.
    private var spawnCollapsed: Bool {
        spawnMarked && spawnIcon == nil
    }

    /// For a highlight: what he selected reads forwards, so
    /// the opening words are the ones that identify it. Cut at a word boundary
    /// when there is a word worth keeping — a phrase that stops between words is
    /// one the eye finishes by itself, one that stops mid-word is one it
    /// re-reads — and mid-token otherwise, since a single 40-character
    /// identifier must not come back as a bare ellipsis.
    private static func fitHead(_ s: String, _ limit: Int) -> String {
        guard s.count > limit else { return s }
        let head = String(s.prefix(limit))
        if let space = head.lastIndex(of: " "),
           head.distance(from: head.startIndex, to: space) > limit / 3 {
            return String(head[..<space]) + "…"
        }
        return head + "…"
    }

    private var screenWidth: CGFloat {
        (panel.screen ?? NSScreen.main)?.frame.width.rounded() ?? 1440
    }

    /// The app's one chip, for `PasteHint`, which `AppDelegate` builds before the
    /// overlay exists. Weak: the chip belongs to `AppDelegate`, not to this.
    static weak var current: RelayWindow?

    override init() {
        panel = RelayPanel(
            // Placeholder — `layoutContent()` sizes the panel to its content
            // before it is ever shown.
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 64),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        root = RelayView(frame: panel.contentLayoutRect)
        super.init()
        Self.current = self

        configurePanel()
        configureViews()
        layoutContent()
        positionInitially()
        startFollowingMouse()
        startWatchingTyping()
        startWatchingBranch()
        // Not `orderFrontRegardless` any more: freshly launched at login it is
        // unbound with nothing to say, and the first thing it did was park a
        // robot beside the pointer. `layoutContent` above has already asked
        // `refreshPresence`, which shows it if and only if there is a reason to.
    }

    // MARK: - Setup

    /// How opaque the whole prompt panel is, with no hand on it: not at all, the
    /// atom stands in for it (2026-11-06, `PromptAtom`). 0.30 until then.
    private static let panelRestAlpha: CGFloat = 0
    /// The panel coming up under the pointer, and going back.
    private static let panelHandFade: TimeInterval = 0.12

    private func configurePanel() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.isMovableByWindowBackground = false      // we drag manually
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        // Keeps the overlay out of every screenshot — verified: a capture taken by
        // a separate process, with no hiding at all, does not contain it.
        // …which also makes the overlay impossible to *look at* while working on
        // it: no screenshot can contain it, so nobody debugging its appearance
        // can see what Victor sees. RELAY_CAPTURABLE=1 asks for it back, and is
        // off in every normal run.
        //
        // Measured 2026-07-31 on macOS 15: it no longer works. `.readOnly` gets a
        // fully transparent image out of `screencapture`, whole-display or
        // `-l <windowid>`. Until someone finds the new lever, the way to check a
        // layout change is `CGWindowListCopyWindowInfo` — the window's bounds tell
        // you which rows are up (16 title / 17 recording / 15 selection, 6 apart,
        // 12 padding all round) and whether it is riding the cursor.
        applySharing()
        ReplyPanel.shareZoomChanged.append { [weak self] _ in self?.applySharing() }
        ReplyPanel.inShotChanged.append { [weak self] in self?.applySharing() }
        panel.delegate = self
        panel.contentView = root
        root.owner = self
    }

    /// **Filmed while Victor Mac' ⌥⇧ zoom is on** (2026-10-30, Victor: *"să pot
    /// să fac zoom sintetic și pe dialogul de prompturi … el dispare cumva, că faci
    /// zoom pe ce e sub"*). That zoom is an opaque glass at `.maximumWindow + 3` that
    /// films the display with ScreenCaptureKit and shows it magnified; this panel, at
    /// `.statusBar` and `.none`, was under the glass and out of its film — the zoom
    /// showed what lay beneath it. `.readOnly` for the zoom's length puts it in the
    /// film, magnified with the rest, the way the reply pop-up has been since
    /// 2026-10-15 — and so also in a Teams/Zoom share for that long. The shutter's
    /// own frames still never hold it (`ReplyPanel.outOfShot`).
    private func applySharing() {
        let wanted = ProcessInfo.processInfo.environment["RELAY_CAPTURABLE"] == "1" || ReplyPanel.shareZoomOn
        panel.sharingType = wanted && !ReplyPanel.inShot ? .readOnly : .none
        if heldSkip.isVisible { heldSkip.show(over: panel.frame, level: panel.level, sharing: panel.sharingType) }
        promptAtom.setSharing(panel.sharingType)
    }

    private func configureViews() {
        // The shine sweeps as a sublayer of the root layer, so the root needs to
        // be layer-backed and clip to the same rounded rect as the blur.
        root.wantsLayer = true
        root.layer?.cornerRadius = 14
        root.layer?.masksToBounds = true

        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerRadius = 14
        blur.layer?.masksToBounds = true
        root.addSubview(blur)
        root.blur = blur

        titleLabel.font = titleFont
        titleLabel.textColor = .labelColor
        titleGlyph.image = Self.pinGlyph
        titleGlyph.imageScaling = .scaleProportionallyUpOrDown
        // The box is as wide as the widest icon on the card, so without this the
        // image would sit centred in it — half a column right of the emoji above
        // and below, which is the misalignment the shared column was meant to fix.
        titleGlyph.imageAlignment = .alignCenter
        titleGlyph.isHidden = true          // only a bound relay shows a destination
        titleRow.addSubview(titleGlyph)
        projectGlyph.imageScaling = .scaleProportionallyUpOrDown
        projectGlyph.isHidden = true
        titleRow.addSubview(projectGlyph)
        titleRow.addSubview(titleLabel)
        root.addSubview(titleRow)

        // **Under the words, and quieter than them.** A low-confidence score is a
        // note *about* the transcript above it, so it is set smaller than
        // everything else on the panel — readable in the seconds the clock is
        // running, without competing with the sentence it is qualifying. It used
        // to be a flash, which put it in the hint row directly under the title,
        // i.e. above the transcript, where a warning reads as a heading over
        // words it is only commenting on.
        warningLabel.font = NSFont.systemFont(ofSize: 12)
        warningLabel.textColor = .secondaryLabelColor
        warningLabel.isHidden = true
        root.addSubview(warningLabel)

        hintLabel.font = hintFont
        hintLabel.textColor = .secondaryLabelColor
        hintLabel.isHidden = true            // summoned by layoutContent when there is something to say
        root.addSubview(hintLabel)

        // Straight under the destination icon, in the same column and the same
        // box — the two are read as one pair: where it goes, and how to send.
        for hint in hintRows {
            hint.glyph.imageScaling = .scaleProportionallyUpOrDown
            hint.label.font = hintFont
            hint.label.textColor = .secondaryLabelColor
            hint.row.addSubview(hint.glyph)
            hint.row.addSubview(hint.label)
            hint.row.isHidden = true
            root.addSubview(hint.row)
        }

        // Two labels rather than one string, because only the dot pulses: an
        // animation on the whole row would blink the engine's name too, and a
        // word that fades in and out is a word he has to wait to read.
        // An image of the emoji rather than the emoji as text — see
        // `Glyphs.emoji`. It is the only way this one ends up the same size as
        // Chrome's icon two rows down, and starting at the same x.
        // **The device in its ring, breathing — not a red dot** (2026-09-18).
        // The pulse below is an opacity animation on this view's layer, so it
        // does not care what the image is; what changes is that the thing
        // fading in and out beside his cursor is now recognisably this app.
        recordDot.image = Self.walkieLiveGlyph ?? Self.pulseGlyph
        recordDot.imageScaling = .scaleProportionallyUpOrDown
        recordDot.wantsLayer = true
        engineInfo.font = hintFont
        engineInfo.textColor = .secondaryLabelColor
        listenBadge.image = Self.hqBadge
        listenBadge.imageScaling = .scaleProportionallyUpOrDown
        listenBadge.wantsLayer = true
        listenBadge.isHidden = true
        questionView.image = Self.questionGlyph
        questionView.imageScaling = .scaleProportionallyUpOrDown
        questionView.wantsLayer = true
        questionView.isHidden = true
        elapsedLabel.font = hintFont
        elapsedLabel.textColor = .secondaryLabelColor
        elapsedLabel.isHidden = true
        // **First into the row, so it is the first thing drawn** — AppKit paints
        // subviews in the order they were added, and this one has to end up
        // underneath the words rather than over them.
        overrunWash.isHidden = true
        // Layer-backed, because the blink is `alphaValue` and that has no effect
        // on a view AppKit draws straight into its window.
        overrunWash.wantsLayer = true
        engineRow.addSubview(overrunWash)
        engineRow.addSubview(recordDot)
        engineRow.addSubview(engineInfo)
        engineRow.addSubview(listenBadge)
        engineRow.addSubview(questionView)
        engineRow.addSubview(elapsedLabel)
        engineRow.isHidden = true
        root.addSubview(engineRow)

        // Same treatment as the pulse above it — they are two glyphs in one
        // column and any difference between them reads as a mistake.
        shotGlyph.image = Self.cameraGlyph
        shotGlyph.imageScaling = .scaleProportionallyUpOrDown
        recordInfo.font = hintFont
        recordInfo.textColor = .secondaryLabelColor
        recordRow.addSubview(shotsPulse)
        recordRow.addSubview(shotGlyph)
        recordRow.addSubview(recordInfo)
        recordRow.isHidden = true
        root.addSubview(recordRow)

        filmGlyph.image = Self.filmGlyphImage
        filmGlyph.imageScaling = .scaleProportionallyUpOrDown
        let glow = CAGradientLayer()
        glow.type = .radial
        glow.colors = [NSColor.systemRed.withAlphaComponent(0.9).cgColor,
                       NSColor.systemRed.withAlphaComponent(0.45).cgColor,
                       NSColor.systemRed.withAlphaComponent(0).cgColor]
        glow.locations = [0, 0.4, 1]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        filmGlow.wantsLayer = true
        filmGlow.layer = glow
        filmGlow.isHidden = true
        // **The system face at the chip's one size, with tabular digits.** Still
        // `hintFont`'s family, size and weight — *One face, one size, one weight*
        // is intact — but the seconds are rewritten once a second without a
        // relayout, and proportional figures make the row twitch under the
        // pointer as the digits change width. The string's *length* never
        // changes (`maxSeconds` is 30, so it is `Recording m:ss` throughout),
        // which is what makes rewriting without re-measuring safe at all.
        filmInfo.font = NSFont.monospacedDigitSystemFont(ofSize: hintFont.pointSize,
                                                         weight: .regular)
        filmInfo.textColor = .secondaryLabelColor
        filmRow.addSubview(filmGlow)
        filmRow.addSubview(filmGlyph)
        filmRow.addSubview(filmInfo)
        filmRow.isHidden = true
        root.addSubview(filmRow)
        installEmojiRow(kamikazeRow, glyph: kamikazeGlyph, label: kamikazeInfo, emoji: "☠️")
        installEmojiRow(modelRow, glyph: modelGlyph, label: modelInfo, emoji: "🧠")
        installEmojiRow(interruptRow, glyph: interruptGlyph, label: interruptInfo, emoji: "🛑")
        installEmojiRow(pasteRow, glyph: pasteGlyph, label: pasteInfo, emoji: "📋")
        installEmojiRow(localNowRow, glyph: localNowGlyph, label: localNowInfo, emoji: "💻")
        installEmojiRow(readyRow, glyph: readyGlyph, label: readyInfo, emoji: "📻")
        if let walkie = Self.walkieLiveGlyph { readyGlyph.image = walkie }
        // **No green since 2026-10-22** — the ink of every other row, and the
        // yellow flash when it comes up (`setReadyForNext`, `readyPulse`).
        readyRow.addSubview(readyPulse, positioned: .below, relativeTo: nil)

        // `hintFont` like every other word on the chip — it was 14, the one row
        // set from the old ×1.3 table's bottom rung. See `titleFont`.
        selectionLabel.font = hintFont
        selectionLabel.textColor = .secondaryLabelColor
        selectionLabel.lineBreakMode = .byTruncatingTail
        selectionLabel.maximumNumberOfLines = 1
        selectionLabel.cell?.truncatesLastVisibleLine = true
        selectionGlyph.font = chipQuoteFont
        selectionGlyph.alignment = .center
        selectionRow.addSubview(selectionPulse)
        selectionRow.addSubview(selectionGlyph)
        selectionCopyGlyph.imageScaling = .scaleProportionallyUpOrDown
        selectionCopyGlyph.isHidden = true
        selectionRow.addSubview(selectionCopyGlyph)
        selectionRow.addSubview(selectionLabel)
        selectionRow.isHidden = true
        selectionLabel.isHidden = false
        root.addSubview(selectionRow)

        // Both truncate rather than wrap: they are context for the words below,
        // and a two-line answer to "where was I" pushes the thing he actually has
        // to approve further down a panel with a clock running on it.
        quoteLabel.lineBreakMode = .byTruncatingTail
        quoteLabel.maximumNumberOfLines = 1
        quoteLabel.cell?.truncatesLastVisibleLine = true
        quoteLabel.isHidden = true
        root.addSubview(quoteLabel)

        heardLabel.font = .systemFont(ofSize: 14, weight: .medium)
        heardLabel.textColor = .labelColor
        heardLabel.lineBreakMode = .byTruncatingTail
        // Two rows, Mic over Engine (2026-10-06, Victor: *"should be one below
        // the other, not on the same line"*).
        heardLabel.maximumNumberOfLines = 2
        heardLabel.cell?.truncatesLastVisibleLine = true
        heardLabel.isHidden = true
        root.addSubview(heardLabel)

        contextShotView.imageScaling = .scaleProportionallyUpOrDown
        // Its rounded corners and hairline are drawn into the picture
        // (`AreaContext.framed`), the same as every screen in the words.
        contextShotView.isHidden = true
        root.addSubview(contextShotView)

        promptLabel.font = promptFont
        promptLabel.textColor = .labelColor
        promptLabel.maximumNumberOfLines = 0        // wrap freely; the height follows
        promptLabel.focusRingType = .none           // the panel is chrome-less; a ring on it would be the only box on the card
        promptLabel.delegate = self
        promptLabel.onClickWhenIdle = { [weak self] in self?.handleClick(onWords: true) }
        promptDoc.addSubview(promptLabel)
        promptScroll.documentView = promptDoc
        promptScroll.drawsBackground = false
        promptScroll.borderType = .noBorder
        promptScroll.hasVerticalScroller = true
        promptScroll.hasHorizontalScroller = false
        promptScroll.autohidesScrollers = true
        promptScroll.scrollerStyle = .overlay
        promptScroll.verticalScrollElasticity = .none
        promptScroll.isHidden = true
        root.addSubview(promptScroll)

        shotsRow.isHidden = true
        root.addSubview(shotsRow)

        closeButton.isHidden = true          // revealed on hover, like a notification
        closeButton.onClick = { [weak self] in self?.onEndSession?() }
        root.addSubview(closeButton)

        // Not hover-revealed like the ✕: this one is on a clock, so it has to be
        // visible and clickable the instant the prompt appears.
        cancelButton.isHidden = true
        cancelButton.onClick = { [weak self] in self?.resolvePrompt(send: false) }
        root.addSubview(cancelButton)

        // Left of Cancel, and not red: it is the button that does what he already
        // meant to do. Red is kept for the one that throws the dictation away.
        sendButton.isHidden = true
        // Green for go, red for stop — the pair reads without being read, which
        // is the point of a control that has a clock running on it.
        sendButton.accent = .systemGreen
        sendButton.onClick = { [weak self] in self?.resolvePrompt(send: true) }
        root.addSubview(sendButton)

        refreshTitle()
    }

    // MARK: - Placement

    /// Where the next animated layout should put the panel's **top-left corner**,
    /// instead of keeping the one it has. Set for exactly one layout — the prompt
    /// unfolding — and consumed by it, so every other relayout still anchors the
    /// top edge where it already is.
    private var unfoldOrigin: NSPoint?
    /// The frame `layoutContent` last asked for — see `sentPromptFrame`.
    private var laidOutFrame: NSRect = .zero

    private func moveToTopLeft(of screen: NSScreen) {
        let area = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(
            x: area.minX + margin,
            y: area.maxY - panel.frame.height - margin
        ))
        homeScreen = screen
    }

    private func positionInitially() { reposition() }

    /// At rest the overlay is an **anchor**, not a panel: nothing is happening, so
    /// the only thing worth saying is *that the relay is armed* — a microphone,
    /// with the destination and its own icon kept back until a dictation asks for
    /// them (`collapsed`) — and the only place worth saying it is wherever
    /// Victor is already looking, which is wherever his cursor is. Parked in a corner it was either unseen
    /// or pointless; here it is a label on the work in front of him.
    ///
    /// A prompt or a warning still turns it into the panel, in its corner. **A
    /// dictation no longer does.** That threw the panel across his work for the
    /// whole time he talked — the longest stretch the big overlay was ever on
    /// screen, and the one where it had the least to say. The recording row (🔴,
    /// the shot count, F3) is small enough to ride along under the chip, right
    /// where he is already looking. The panel is now kept for the one thing he
    /// must actually read: the prompt about to be sent.
    ///
    /// **A flash is anchored too, since 2026-08-26.** It used to throw the panel
    /// into the top-left corner — `⏳ loading the local model`, `🎙️ ready`, every
    /// warning — which put the overlay's words in two different places depending
    /// on which kind of word it was. Victor read the corner as a *second*,
    /// unrelated thing on screen ("e confuzant"), and he is right: the eye that
    /// has learned to find this app beside the pointer has no reason to go
    /// looking in a corner for the rest of it. The prompt is the one thing left
    /// that earns the panel, because it is the one thing he has to read whole
    /// before a clock runs out.
    private var anchored: Bool { sentPrompt == nil }

    /// Where the chip rides relative to the pointer: below and to the right, out
    /// of the way of the thing being pointed at.
    private let anchorGap = NSSize(width: 10, height: 22)

    /// The chip's frame in screen coordinates — where the bind rectangle is
    /// flying, and what size it should be when it gets there. Asked for live,
    /// since the chip is following the pointer while the rectangle is in the air
    /// and it resizes under it as rows come and go.
    var chipFrame: CGRect { panel.frame }

    /// **Where a bind's rectangle lands: the chip — never the prompt panel**
    /// (2026-10-21, Victor: *"if I focus a terminal window while the panel is
    /// displayed with the prompt preview, the new window gets … sucked into the
    /// panel of the prompt … The window should bind and move towards the mouse"*).
    /// `panel` is one window in two shapes, so `chipFrame` is the prompt panel's
    /// corner while a prompt is held (`sentPrompt`) and while a spawn's dialog is
    /// kept on screen (`spawnPanelHeld` / `spawnPanelFading` — its `sentPrompt`
    /// is already nil, and `layoutContent` skips the bind's relayout). Nil then:
    /// there is no chip by the pointer, and the flight aims at the pointer itself.
    var bindLanding: CGRect? {
        sentPrompt == nil && !spawnPanelHeld && !spawnPanelFading ? panel.frame : nil
    }

    /// **Where a new frame flies into** (`CaptureFlash.flyIntoChip`, 2026-09-23):
    /// the `📸` of the shots row, in screen coordinates — the chip itself when
    /// that row is not up, nil when the chip is not on screen at all.
    var shotLanding: CGRect? {
        guard panel.isVisible, panel.alphaValue > 0.05, !veiled else { return nil }
        if !recordRow.isHidden, shotGlyph.window === panel {
            return panel.convertToScreen(shotGlyph.convert(shotGlyph.bounds, to: nil))
        }
        return panel.frame
    }

    /// **The chip is pinned to the pointer on every event, full stop.**
    ///
    /// It had a second state until 2026-09-07 — *settled*: 0.25s of stillness
    /// parked the chip, and it then stayed put until the pointer had travelled
    /// `wakeDistance` (70px) from where it stopped. That leash was bought to keep
    /// the ✕ reachable — a chip that re-engages on the first pixel of movement
    /// can never be walked over to and clicked.
    ///
    /// **There has been nothing on the chip to click for months.** The ✕ is the
    /// panel's alone (*There is never a ✕ beside the pointer*), and pause — the
    /// one thing a click on the chip ever toggled — is gone. So the leash was
    /// still being paid for at every single stop-and-start of the pointer, for a
    /// target that no longer exists.
    ///
    /// And it was paid *visibly*. Victor, 2026-09-07: *"nu e lipit de mouse, ci
    /// ceva care se trage lângă mouse … a trecut în cursor de resize și după aia
    /// are vreo jumătate de secundă lag până când reprinde mouse-ul"*. That is
    /// the leash exactly: pausing over a window edge long enough for the cursor
    /// to become a resize arrow is 0.25s of stillness, which settles the chip,
    /// and the next 70px of travel — half a second at reading speed — is spent
    /// with the chip standing where it stopped.
    private var draggingSelf = false
    /// He is typing, so macOS has hidden the pointer and the chip has nothing
    /// left to be anchored to.
    private var typing = false
    private var typingMonitor: Any?
    private var lastMouse = NSPoint.zero

    /// macOS hides the pointer the moment he starts typing — in a terminal, in an
    /// editor — and a chip anchored to an invisible pointer is a label sitting in
    /// the middle of his text with nothing to explain it. There is no supported
    /// API left to ask whether the pointer is drawn (`CGCursorIsDrawnInFramebuffer`
    /// is gone), so the chip watches the cause instead of the effect: a keystroke
    /// sends it away, the next mouse movement brings it back.
    ///
    /// A passive global monitor — it observes, never intercepts, and needs the
    /// Accessibility grant the overlay already has for its own shortcut.
    private func startWatchingTyping() {
        typingMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] _ in
            guard let self = self, !self.typing else { return }
            self.typing = true
            self.refreshOpacity()
        }
    }

    /// Bring the pointer — and with it the chip — back, because the gesture that
    /// just fired answers itself *at the pointer*.
    ///
    /// ⌘⌃B is a **keystroke**, and a keystroke is exactly what sends the chip
    /// away up there: he presses it in the middle of typing in the terminal he
    /// wants bound, so macOS has hidden the pointer and `typing` has faded the
    /// chip to zero. The receipt is then drawn into that emptiness — the window
    /// flies across the screen and shrinks onto a label that is not on screen and
    /// a cursor that is not either, which reads as the overlay zooming in on
    /// nothing. The one press guaranteed to be made with the pointer hidden is
    /// the one press whose whole answer lives beside it.
    ///
    /// **Both halves have to come back, and they are two different mechanisms.**
    /// The chip is ours: end the typing state and the opacity follows. The
    /// pointer is not — it is hidden by whatever app he is typing in, through
    /// `setHiddenUntilMouseMoves`, whose only off switch is that app receiving a
    /// mouse-moved event. So we post one, *at the position the pointer is already
    /// at*: nothing moves a pixel, it just stops being hidden. (`CGDisplayShowCursor`
    /// only balances our own hides, and a warp generates no event, so neither
    /// does anything here.)
    func wakePointer() {
        if typing {
            typing = false
            refreshOpacity()
        }
        // `CGEvent(source:)` reports the location already in the flipped display
        // coordinates the posted event needs, so nothing is converted and nothing
        // can drift by a screen height.
        guard let here = CGEvent(source: nil)?.location,
              let nudge = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                                  mouseCursorPosition: here, mouseButton: .left) else { return }
        nudge.post(tap: .cghidEventTap)
    }

    private func startFollowingMouse() {
        // Was a 60 Hz `Timer` polling `NSEvent.mouseLocation`, which trailed a
        // fast-moving pointer by up to a whole tick plus a window-move round
        // trip — the same lag `CursorGlow` (victor-mac) had chasing the
        // cursor the same way, fixed there the same day by switching to the
        // events themselves. Global catches every other app the pointer moves
        // over; local catches this app's own (non-activating) panel, which
        // never receives a global monitor's events.
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        followMonitorGlobal = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] _ in
            self?.followCursor()
        }
        followMonitorLocal = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
            self?.followCursor()
            return event
        }
    }

    private func followCursor() {
        // The corner bar leaves whichever screen the pointer is on (2026-10-01),
        // whatever the chip itself does with this move.
        hintBar.pointerMoved(NSEvent.mouseLocation)

        // **A held spawn dialog does not follow anything.** It is the panel the
        // prompt was read on, kept where it was read while its terminal opens,
        // and the outline in the air is aimed at that exact rectangle — a dialog
        // that walked off after the pointer would leave the flight starting from
        // empty screen. See `spawnPanelHeld`.
        syncPanelOpacity()
        if spawnPanelHeld || spawnPanelFading { return }

        // The first real movement of the pointer brings the chip back after
        // typing sent it away.
        if typing, hypot(NSEvent.mouseLocation.x - lastMouse.x,
                         NSEvent.mouseLocation.y - lastMouse.y) > 1 {
            typing = false
            refreshOpacity()
        }

        // Only a drag *of the overlay* suspends tracking. Testing
        // `pressedMouseButtons` instead meant any drag anywhere froze the chip —
        // he'd select a paragraph or drag a file and the label would sit where
        // the gesture started, which is the one moment it looks broken.
        guard !draggingSelf else { return }
        guard let screen = Self.screenUnderMouse() else { return }

        // In the panel states only the *screen* follows: Victor works on whichever
        // screen he points at, and a panel stranded on the other monitor is a
        // panel he cannot see. Where it sits on that screen is left alone, so a
        // overlay he dragged out of the way stays out of the way.
        guard anchored else {
            if screen !== homeScreen { moveToTopLeft(of: screen) }
            return
        }

        let mouse = NSEvent.mouseLocation
        lastMouse = mouse
        moveNextTo(mouse, on: screen)
    }


    /// Below-right of the cursor. **Always** below-right: it used to flip and
    /// clamp near the screen edges to stay fully visible, which meant the chip
    /// jumped to the other side of the pointer exactly when he ran the cursor
    /// into the right-hand edge. A label that moves relative to what it labels is
    /// worse than a label half off-screen, so it keeps its offset and lets the
    /// edge cut it.
    private func moveNextTo(_ mouse: NSPoint, on screen: NSScreen) {
        panel.setFrameOrigin(NSPoint(x: mouse.x + anchorGap.width,
                                     y: mouse.y - anchorGap.height - panel.frame.height))
        homeScreen = screen
    }

    /// Called on every entry to and exit from a panel state, so the move happens
    /// with the state change rather than waiting on the next pointer event.
    private func reposition() {
        // The held dialog stays where it was read — see `layoutContent`.
        if spawnPanelHeld || spawnPanelFading { return }
        guard let screen = Self.screenUnderMouse() ?? NSScreen.main else { return }
        // **The catalogue is shot off-screen** (2026-09-18). Victor: *"când faci
        // pozele de tooltip + dialog, trebuie neapărat să le randezi pe ecran?
        // îmi distragi atenția când o faci."*
        //
        // No, and it never did. `snapshot` is `root.cacheDisplay(in:to:)` — the
        // view drawing itself into a bitmap — which needs the view **in a
        // window**, not a window anybody can see. What put 43 states in front of
        // him, a third of a second each, was only this: the chip positions itself
        // beside the cursor, and the shoot happens on the Mac he is working on.
        //
        // So under `RELAY_SHOOT` it parks far off every display instead. The
        // window is still ordered in, still laid out, still asked to draw; the
        // pictures are byte-for-byte what they were. `moveToTopLeft` is left
        // alone deliberately — the panel states are shot from the same frame
        // maths that puts a real panel on a real screen, and that geometry is
        // part of what the page is a record of.
        if Self.shooting {
            panel.setFrameOrigin(NSPoint(x: screen.frame.minX - panel.frame.width - 4000,
                                         y: screen.frame.minY))
            homeScreen = screen
            return
        }
        if anchored {
            moveNextTo(NSEvent.mouseLocation, on: screen)
        } else {
            moveToTopLeft(of: screen)
        }
    }

    /// Whether this process is photographing the catalogue rather than serving a
    /// dictation — `docs/shoot-overlay-states.sh`. Read in `reposition`, and the
    /// one place the overlay is allowed to behave differently for the shooter.
    static let shooting = ProcessInfo.processInfo.environment["RELAY_SHOOT"] != nil

    /// The title is `folder@branch`, and he switches branches mid-session — a
    /// overlay still claiming `@master` would be quietly wrong about which branch
    /// is receiving his dictation. Ten seconds is slow enough to be free (one
    /// `git rev-parse`) and fast enough that he never reads a stale name.
    private func startWatchingBranch() {
        let timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            // The bound terminal's title rides this tick rather than one of its
            // own: both are the same question — "is the name on the chip still
            // true?" — asked of two different sources, and an agent renaming its
            // window is exactly as slow-moving as Victor switching branches.
            // It is asked unconditionally, ahead of the early return: a title
            // that changed while the branch did not is the common case.
            self.onRefreshBound?()
            SessionLabel.refresh { [weak self] in
                self?.applyTitleText()
                self?.layoutContent()     // the title drives the overlay's width
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        labelTimer = timer
    }

    static func screenUnderMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
    }

    /// **Where the prompt panel is about to come up, before it has** (2026-10-14):
    /// the top-left corner `showSentPrompt` will pick — the pointer's screen,
    /// `margin` in — with a short prompt's size, since the rows are not measured
    /// yet. A spawn's stars fly here at the close; the dock then fits them onto
    /// the real panel.
    func promptCornerEstimate() -> NSRect? {
        guard let screen = Self.screenUnderMouse() ?? NSScreen.main else { return nil }
        let area = screen.visibleFrame
        let size = NSSize(width: min(area.width / 3, 520), height: 200)
        return NSRect(x: area.minX + margin, y: area.maxY - margin - size.height,
                      width: size.width, height: size.height)
    }

    // MARK: - Layout

    /// Manual layout in one pass: build the visible rows top-down with their
    /// heights, size the window to their total, then place them.
    private func layoutContent(animated: Bool = false) {
        // Every stage change passes through here, so the corner bar follows the
        // chip without a wiring of its own (2026-09-29). Not while the states
        // page is being photographed: that app is a camera, not a dictation.
        updateHintBar()
        // A row that moved takes its yellow flash with it (`flashChange`).
        defer { if changePulsePinned || changePulseTimer != nil { placeChangePulses() } }
        // A held spawn dialog is the last frame of a state that has already been
        // cleared. Newer state wins the chip — see `releaseSpawnPanel` — but
        // **only state he would be looking for** (2026-10-04): the hold now lasts
        // until the new session shows the prompt, many seconds, and in them the
        // spawn's own bind and the 10 s title tick relayout too. Those wait for
        // the release, whose completion lays out anyway; a dictation, a wait, a
        // flash or a new prompt end the hold as they always did.
        if spawnPanelHeld || spawnPanelFading,
           !listening, !transcribing, flashMessage == nil, sentPrompt == nil { return }
        endSpawnHold()
        // Hug the content of the *current* state, not the widest state there is:
        // standing by is what the overlay does for hours, and it should take no
        // more room than "🤖 ai@master" needs. Changing state resizes it, which is
        // fine.
        // Asked of the label, not of the font — the 🤖 draws wider than the
        // semibold metrics say, so `measure` clipped the last character of the
        // session name whenever the title was the widest row. It only became
        // visible once a state existed where it *was* the widest: before the
        // ⌘-pick row, something longer was always beside it.
        titleLabel.stringValue = titleText
        titleLabel.sizeToFit()
        // The pin sits in its own box ahead of the text, so it counts too.
        // The gap belongs to the text, not to the icon: collapsed there is
        // nothing on its right, and reserving 5pt for it would leave the chip
        // visibly off-centre around its own icon.
        // A resting logo stands *in place of* the walkie (`layoutTitleRow`), so it
        // takes the icon column — wider than the column if the logo is.
        let titleWidth = ceil(titleLabel.frame.width)
            + (boundLabel != nil || spawnIcon != nil
               ? max(glyphColumn, restingLogo.map { logoWidth($0) } ?? 0)
                 + (spawnFlightLogo.map { logoWidth($0) + recordDotGap } ?? 0)
                 + (titleLabel.stringValue.isEmpty ? 0 : recordDotGap) : 0)
        // A row's width only counts while that row is actually there. It used to
        // be reserved permanently to keep the overlay from jumping sideways when
        // dictation starts, but that reservation is exactly the empty space that
        // has no business being there the rest of the time.
        let hintWidth = hintText.map { measure($0, font: hintFont) } ?? 0
        // Asked of the label, like the record row and for the same reason: these
        // lines carry a glyph at a size and baseline of its own, and `measure`
        // knows one font.
        var idleWidth: CGFloat = 0
        for (line, hint) in zip(statusLines, hintRows) {
            hint.label.attributedStringValue = line.text
            hint.label.sizeToFit()
            idleWidth = max(idleWidth, glyphColumn + recordDotGap + ceil(hint.label.frame.width))
        }
        // The star is measured in rather than allowed to hang off the end: the
        // chip hugs its current state (*Size: minimal, per state*), and a glyph
        // drawn past the row's own width would be clipped by the panel.
        // **Asked of the label, not of the font** (2026-09-19) — the same rule
        // as the ⌘-pick row three lines below, and it took the microphone glyph
        // to notice this row had never followed it. `measure` knows one font;
        // this row is an attributed string that carries pictures (the ✨ spawn
        // mark, and since today the microphone), and every one of them is a run
        // whose width the font cannot answer for. Measured on the real chip:
        // `Listening(🎙️/E)...` asked for **158** through `rowWidth` and needed
        // **161.5** drawn, so the label came up 3.5pt short — and a short label
        // does not clip 3.5 points off the end, it drops the whole tail: Victor
        // saw `Listening(🎙️/` with the engine and the dots simply gone.
        var engineWidth: CGFloat = 0
        if engineText != nil {
            applyEngineText()
            engineInfo.sizeToFit()
            engineWidth = glyphColumn + recordDotGap + ceil(engineInfo.frame.width)
                        + listenExtrasWidth
        }
        // Asked of the label rather than of the font: this row is an attributed
        // string with a smaller, lowered glyph in it, and `measure` knows only
        // one font. Same reason the ⌘-pick row has always measured this way.
        var recordWidth: CGFloat = 0
        if let shots = shotsText {
            recordInfo.attributedStringValue = shots
            recordInfo.sizeToFit()
            recordWidth = glyphColumn + recordDotGap + ceil(recordInfo.frame.width)
        }
        // The film row asks for its width too.
        if filming || !filmsCarried.isEmpty {
            recordWidth = max(recordWidth, glyphColumn + recordDotGap + ceil(filmAttributed().size().width))
        }
        // The emoji rows (`☠️ Kamikaze`, `📋 Re-paste ⌘⇧P`) ask for their
        // width like the recording row does. The paste row is often the only
        // row on the chip, and a chip measured without it is a chip 0 wide.
        var emojiRowsWidth: CGFloat = 0
        // Written before it is measured, for the selection row's reason below.
        if let text = localNowShown { localNowInfo.stringValue = text }
        if let modelSwitch { modelInfo.stringValue = modelSwitch }
        for (on, label) in [(kamikaze, kamikazeInfo), (modelSwitch != nil, modelInfo), (interrupt, interruptInfo), (localNow != nil, localNowInfo), (pasteHint, pasteInfo),
                            (readyForNext, readyInfo)] where on {
            label.sizeToFit()
            let lead = glyphColumn + recordDotGap
            emojiRowsWidth = max(emojiRowsWidth, lead + ceil(label.frame.width))
        }
        // **Written here, not with the rows below.** The row is measured into the
        // chip now, and a label measured before it is written reports the
        // previous dictation's highlight.
        //
        // **The words for `selectionHold`, then the count alone.** The two answer
        // different questions and only the first of them has an expiry date: at
        // the moment a highlight is caught he is asking *did this catch the
        // thing I meant*, and his own words back — with the verb in front when a
        // press asked for them — is the whole answer; once he has read it the
        // only open question is whether any of them fell out, which is what
        // `×N` is for. So the row holds the quote long enough to be read and
        // then collapses to a number, rather than carrying a line of somebody
        // else's code beside the cursor for the rest of the sentence.
        //
        // **Clamped by characters, then measured** — the same bargain the
        // ⌘-pick row strikes one row up. Left out of the width, this row
        // truncated to whatever the *other* rows happened to make the chip, so a
        // highlight beside a short folder name came out as `selecting public
        // O…`: three words short of saying anything. Left unclamped it would be
        // the width of a whole file. A fixed budget of characters is what "as
        // much as fits comfortably" means in a row that has to stay a receipt.
        var selectionWidth: CGFloat = 0
        if let selection = selection {
            // **The last quote stays, and the number counts what came before it**
            // (2026-09-14, Victor: *"ultimul citat selectat, textul selectat
            // trebuie întotdeauna arătat … în fața lui va apărea ori unu plus,
            // ori doi plus, în sensul de a arăta câte citate au fost în trecut,
            // plus citatul ultimul selectat, care trebuie să rămână mereu
            // vizibil"*).
            //
            // A deliberate reversal of the collapse-to-`×N` above. That was
            // written so the chip would not carry a line of somebody else's code
            // beside the cursor for the rest of the sentence — a real cost, and
            // he has weighed it against the thing it took away: with the text
            // gone there was no way to see *which* highlight the relay had, only
            // how many, and a count is no use when the question is whether it
            // caught the right one. `1+` is one earlier quote and this one.
            // **`×2 + `**, in the tally's own notation (2026-09-14, Victor:
            // *"înainte de numărul de citate deja capturate … aș mai vrea să am
            // semnul X … apoi spațiu, plus și spațiu și textul"*). The `×N` is
            // what every other row in the icon column says for a count, so the
            // quoted row saying `2+` was the one place the same idea was written
            // a different way. The space is in the head, not the join:
            // `applySelectionText` concatenates the two and an empty head must
            // not indent the quote.
            selectionHead = selectionCount > 1 ? "×\(selectionCount - 1) + " : ""
            let lead = Self.selectionLeads.first { selection.hasPrefix($0) }
            if let lead = lead {
                selectionCopyGlyph.image = lead == Self.copiedLead ? Self.copySymbol
                    : Glyphs.emoji(lead.trimmingCharacters(in: .whitespaces), ink: iconInk)
            }
            selectionCopyGlyph.isHidden = lead == nil
            selectionGlyph.isHidden = lead != nil
            selectionBody = Self.fitHead(singleLine(String(selection.dropFirst(lead?.count ?? 0))), 34)
            applySelectionText()
            // Off the label rather than the font: the mark is in the icon column
            // now, so the text is plain `hintFont` — but it is set as an
            // attributed string, and asking the label is what every other
            // attributed row here does.
            selectionLabel.sizeToFit()
            selectionWidth = glyphColumn + recordDotGap + ceil(selectionLabel.frame.width)
        }
        // No ✕ at rest means no room kept for one: the chip is exactly its text.
        let reserve = anchored ? 0 : closeReserve
        // The two buttons are a row like any other and have to be measured like
        // one. With only Cancel on it that was survivable; Send beside it is
        // 252pt of control, which a short dictation's panel is narrower than —
        // and a button laid out past the left edge is a button he cannot press.
        let buttonsWidth = (sentPrompt == nil || !promptButtons) ? 0
            : sendButton.frame.width + buttonGap + cancelButton.frame.width
        let natural = ceil(max(titleWidth + reserve,
                               max(buttonsWidth,
                                   max(hintWidth, max(idleWidth, max(engineWidth, max(recordWidth, max(emojiRowsWidth, selectionWidth)))))))) + pad * 2

        // Only a prompt earns the full half-screen. It has to be read whole, and
        // read *fast*, because the Cancel clock is running.
        //
        // A selection does not. Widening the moment dictation starts throws a
        // half-screen panel across whatever Victor is looking at for the entire
        // time he talks — to show him text he highlighted himself a second ago.
        // It rides along truncated in the narrow overlay instead, which is all the
        // receipt it needs, and the overlay grows only at the end, when there is
        // finally something he has *not* seen: what the model actually heard.
        // …and even then it takes only what the text needs. Half the screen is the
        // ceiling, not the size: a four-word dictation in a half-screen panel is
        // mostly empty space parked over his work.
        let promptWidth = sentPrompt.map { prompt in
            // +8 of slack: measuring a line and laying it out disagree by a hair,
            // and a hair is enough to wrap the last two words onto a line the
            // height was not measured for — a receipt that cuts its own last words.
            (prompt.split(whereSeparator: { $0.isNewline })
                   .map { measure(String($0), font: promptFont) }.max() ?? 0) + pad * 2 + 8
        } ?? 0
        // The quoted selection and the window title are truncated, not wrapped, so
        // without a say in the width a four-word dictation would leave them both
        // reading `“ Lor…`. They ask, and the half-screen cap still answers.
        var contextWidth: CGFloat = 0
        if sentPrompt != nil {
            if let selection = promptSelection {
                let text: CGFloat = measure(singleLine(selection), font: promptFont)
                contextWidth = max(contextWidth, text + quoteRowHeight + pad * 2)
            }
            if let warning = promptWarning {
                contextWidth = max(contextWidth, measure(warning, font: warningLabel.font ?? hintFont) + pad * 2)
            }
            // A picture in the words asks for its own width, up to the cap —
            // a cut-out squeezed into a four-word panel is a cut-out he cannot check.
            for (n, raw) in inlineShotTokens(in: sentPrompt ?? "") {
                guard let path = promptInlineShots[n], let image = NSImage(contentsOfFile: path),
                      image.size.width > 0, image.size.height > 0 else { continue }
                let unbounded = CGFloat.greatestFiniteMagnitude
                let w: CGFloat
                if raw.contains("✂️"), let frame = promptInlineFrames[n],
                   let screen = NSImage(contentsOfFile: frame.path), screen.size.height > 0 {
                    // The screen as wide as 📸0, the cut as tall as that screen.
                    let s = Self.screenPictureSize(screen.size, width: unbounded)
                    w = s.width + AreaContext.calloutGap + (s.height * image.size.width / image.size.height).rounded()
                } else if Self.isWholeScreen(raw) {
                    w = Self.screenPictureSize(image.size, width: unbounded).width
                } else {
                    w = min(image.size.width, Self.inlineShotMaxHeight * image.size.width / image.size.height)
                }
                contextWidth = max(contextWidth, w + pad * 2 + 8)
            }
            if let heard = promptHeard {
                // +12, the prompt row's slack and the emoji's: measured bare it
                // came out a few points short and cut the engine's name.
                let font = heardLabel.font ?? hintFont
                let widest = heard.split(separator: "\n").map { measure(String($0), font: font) }.max() ?? 0
                contextWidth = max(contextWidth, widest + pad * 2 + 12)
            }
            if let recipient = recipientText() {
                contextWidth = max(contextWidth, ceil(recipient.size().width) + pad * 2 + 12)
            }
        }
        let width = sentPrompt != nil
            ? min(max(natural, max(promptWidth, contextWidth)), screenWidth / 3 * 1.3)
            : min(natural, screenWidth / 3)
        let innerWidth = width - pad * 2

        var rows: [(view: NSView, height: CGFloat)] = []

        // **`📻 Ready` first, above everything** — see `readyRow`.
        if readyForNext {
            readyInfo.sizeToFit()
            layoutGlyphRow(readyRow, glyph: readyGlyph, label: readyInfo, width: innerWidth)
            readyRow.isHidden = false
            rows.append((readyRow, recordRowHeight))
        } else {
            readyRow.isHidden = true
        }

        // **The state of the dictation comes first, above the destination**
        // (Victor, 2026-09-07: *"aș vrea ca listening cu bila roșie să
        // înlocuiască microfonul — să fie primul rând, iar terminalul conectat
        // să fie al doilea"*).
        //
        // At rest the top row is a lone 🎙️ — the chip *being* a microphone is
        // the whole sentence. Starting to talk used to leave that slot to the
        // destination and push the pulse underneath, so the one row that changes
        // arrived below the one that does not. Now the pulse takes the
        // microphone's place literally: the top line goes 🎙️ → `🔴 Listening…`,
        // and `petclinic@main` slides to the second row, where a fact that holds
        // still for the whole sentence belongs.
        //
        // The waits go with it (`statusLines` → `⏳ Transcribing… 4s`), because
        // they are the same slot at the next moment — *"la fel în toate"*.
        if let engine = engineText {
            engineString = engine
            applyEngineText()
            layoutGlyphRow(engineRow, glyph: recordDot, label: engineInfo, width: innerWidth)
            engineRow.isHidden = false
            rows.append((engineRow, recordRowHeight))
        } else {
            engineRow.isHidden = true
        }
        let hints = statusLines
        for (i, hint) in hintRows.enumerated() {
            guard i < hints.count else { hint.row.isHidden = true; continue }
            hint.glyph.image = hints[i].glyph
            hint.label.attributedStringValue = hints[i].text
            hint.label.sizeToFit()
            let h = hintRowHeight(hints[i].ink)
            layoutGlyphRow(hint.row, glyph: hint.glyph, label: hint.label, width: innerWidth, height: h)
            hint.row.isHidden = false
            rows.append((hint.row, h))
        }
        // **Above the words, not inside them.** The selection used to be folded
        // into the prompt text as a `↪ …` first line, which made the passage he
        // is approving indistinguishable at a glance from the sentence he spoke
        // about it — same size, same colour, same block. It is a quotation, so it
        // is set as one: big mark, one line, ellipsis. One line on purpose — a
        // selection can be a whole file, and this panel exists to be read in the
        // few seconds the Cancel clock is running, not to display the file.
        if let selection = promptSelection {
            quoteLabel.attributedStringValue = quoted(selection)
            quoteLabel.frame.size = NSSize(width: innerWidth, height: quoteRowHeight)
            quoteLabel.isHidden = false
            rows.append((quoteLabel, quoteRowHeight))
        } else {
            quoteLabel.isHidden = true
        }


        // Then what the message is carrying: while he is talking this is the row
        // that changes, and the one he glances down at to check that the shot he
        // just took landed.
        if let shots = shotsText {
            recordInfo.attributedStringValue = shots
            recordInfo.sizeToFit()
            layoutGlyphRow(recordRow, glyph: shotGlyph, label: recordInfo, width: innerWidth)
            recordRow.isHidden = false
            rows.append((recordRow, recordRowHeight))
        } else {
            recordRow.isHidden = true
        }

        // **And the recording, under it.** Only while it runs: once it is stopped
        // the frames are part of what the sentence carries and the shots row's
        // argument applies — but there is nothing left to *watch*, and a row that
        // stayed up would be the second place the same count is written.
        if filming || !filmsCarried.isEmpty {
            filmInfo.attributedStringValue = filmAttributed()
            filmInfo.sizeToFit()
            layoutGlyphRow(filmRow, glyph: filmGlyph, label: filmInfo, width: innerWidth)
            placeFilmGlow()
            filmRow.isHidden = false
            rows.append((filmRow, recordRowHeight))
        } else {
            filmRow.isHidden = true
        }

        if modelSwitch != nil {
            modelInfo.sizeToFit()
            layoutGlyphRow(modelRow, glyph: modelGlyph, label: modelInfo, width: innerWidth)
            modelRow.isHidden = false
            rows.append((modelRow, recordRowHeight))
        } else {
            modelRow.isHidden = true
        }

        if interrupt {
            interruptInfo.sizeToFit()
            layoutGlyphRow(interruptRow, glyph: interruptGlyph, label: interruptInfo, width: innerWidth)
            interruptRow.isHidden = false
            rows.append((interruptRow, recordRowHeight))
        } else {
            interruptRow.isHidden = true
        }

        // ☠️ Kamikaze is the chip's last row (2026-11-22) — placed under the
        // destination row below; here only on the prompt panel.
        let kamikazeLast = kamikaze && sentPrompt == nil
        if kamikaze, !kamikazeLast {
            kamikazeInfo.sizeToFit()
            layoutGlyphRow(kamikazeRow, glyph: kamikazeGlyph, label: kamikazeInfo, width: innerWidth)
            kamikazeRow.isHidden = false
            rows.append((kamikazeRow, recordRowHeight))
        } else if !kamikaze {
            kamikazeRow.isHidden = true
        }

        // ⌘⌃X, the same way — see `localNowRow`. On the Transcribing line instead
        // while there is one (`localNowFolded`).
        if localNow != nil, !localNowFolded {
            localNowInfo.sizeToFit()
            layoutGlyphRow(localNowRow, glyph: localNowGlyph, label: localNowInfo, width: innerWidth)
            localNowRow.isHidden = false
            rows.append((localNowRow, recordRowHeight))
        } else {
            localNowRow.isHidden = true
        }

        // The paste row, the same way — see `pasteRow`.
        if pasteHint {
            pasteInfo.sizeToFit()
            layoutGlyphRow(pasteRow, glyph: pasteGlyph, label: pasteInfo, width: innerWidth)
            pasteRow.isHidden = false
            rows.append((pasteRow, recordRowHeight))
        } else {
            pasteRow.isHidden = true
        }

        // **The quotation.** A highlight is part of *this* message — it was read
        // at the shutter, it rides out with the words, and it goes when they do —
        // so it sits with the frames above it. (The ⌘⇧ pick row under it went
        // with the Chrome extension, 2026-11-20.)
        if selection != nil {
            // The strings were written with the widths above. **The row is the
            // same 22 as its neighbours**, and the 26pt mark simply overhangs
            // its box the way the 30pt mice overhang theirs — nothing here
            // clips. That equality is the whole point: an extra six points of
            // height read as deliberate air above the quotation, in the one
            // shape that is meant to be a flat stack of one-line facts.
            layoutGlyphRow(selectionRow, glyph: selectionCopyGlyph.isHidden ? selectionGlyph : selectionCopyGlyph,
                           label: selectionLabel, width: innerWidth)
            selectionRow.isHidden = false
            rows.append((selectionRow, selectionRowHeight))
        } else {
            selectionRow.isHidden = true
        }

        // **No title row while nothing is bound.** The line names where the words
        // go, and unbound there is nowhere — it used to read `🤖 /`, the launch
        // directory of a login item, which is what got the whole chip taken off
        // the pointer at rest. Now the chip stays, carrying the one row that says
        // how to end that state.
        //
        // **The model loading is no longer one of these states.** It used to
        // suppress this row and put a `⏳ preparing` in its place — the chip is a
        // microphone standing by, and a microphone above a line that says
        // `preparing` is the chip contradicting itself in two lines. The load now
        // happens at launch, minutes before any of this is on screen, so there is
        // no window left in which the two could disagree.
        //
        // **Nor under a flash.** Collapsed, this row is a lone 🎙️ with no words
        // beside it — the chip *being* a microphone is the whole sentence, and it
        // is a fine one at rest. Over a message it is not: `dictation cancelled`
        // came out as a microphone with a caption, and Victor read the glyph as
        // part of the message rather than as the state behind it — *"să nu se
        // arate și microfonul acela mic, ci doar dictation cancelled"*. `🎙️ sent
        // + 2 📸` was worse, two microphones stacked, one of them punctuation.
        //
        // A message beside the pointer is a message: it **replaces** the chip
        // rather than being appended to it. Only in the collapsed case, though —
        // with a folder name in the row the glyph is that line's icon, and the
        // line is still the honest answer to *where do the words go*.
        //
        // **Last on the chip since 2026-10-26** (Victor: *"mută simbolul de caret
        // care apare în tooltip mereu să vină ultimul, sub toate celelalte … cum
        // are label"*): the row with the map pin or the terminal's icon and its
        // `folder@branch` sits under the tally, Chrome included — it holds still
        // for the whole sentence, so it reads as the chip's signature line, and
        // the rows that change stay together at the top. It was the second row,
        // right under the dictation's state, from 2026-09-07 until then.
        let names = boundLabel != nil || spawnLabel != nil || sentPrompt != nil || listening
        let mutedByFlash = collapsed && flashMessage != nil
        // **Not on the prompt panel** (2026-10-23): there the recipient is the
        // last line of the footer, under `Engine:` — `recipientText`.
        if names, !mutedByFlash, !spawnCollapsed, sentPrompt == nil {
            layoutTitleRow(width: innerWidth)
            titleRow.isHidden = false
            rows.append((titleRow, titleRowHeight))
        } else {
            titleRow.isHidden = true
        }

        // **☠️ Kamikaze, always the chip's last row** (2026-11-22, Victor:
        // *"Kamikaze în tooltip vine mereu … ultimul"*) — under the destination
        // row too, so the one flag that ends the agent is where the eye lands last.
        if kamikazeLast {
            kamikazeInfo.sizeToFit()
            layoutGlyphRow(kamikazeRow, glyph: kamikazeGlyph, label: kamikazeInfo, width: innerWidth)
            kamikazeRow.isHidden = false
            rows.append((kamikazeRow, recordRowHeight))
        }



        // 📸0 right above the words — see `contextPicture`.
        let context = sentPrompt != nil ? contextPicture(width: innerWidth) : nil
        if let picture = context {
            contextShotView.image = picture
            contextShotView.frame.size = picture.size
            contextShotView.isHidden = false
            rows.append((contextShotView, picture.size.height))
        } else {
            contextShotView.isHidden = true
        }

        if let prompt = sentPrompt, !prompt.isEmpty {
            // Vertically: whatever it takes to show the prompt whole, bounded
            // only by the screen so a very long dictation can't grow an overlay
            // taller than the display.
            // The 80 that used to come off here was room kept for the rows under
            // the transcript. It is now measured rather than guessed — the rows
            // below are all fixed-height — so a long dictation gets every pixel
            // that is actually free instead of 80 fewer.
            let below = (promptWarning != nil ? 16 + rowGap : 0)
                + (stripShots.isEmpty ? 0 : Self.shotThumbHeight + rowGap)
                + (footerLines > 0 ? footerHeight + rowGap : 0)
                + (context.map { $0.size.height + rowGap } ?? 0)
                + cancelButton.frame.height + rowGap
                + (hintText != nil ? 22 + rowGap : 0)
            let maxHeight = ((panel.screen ?? NSScreen.main)?.visibleFrame.height ?? 800)
                - margin * 2 - pad * 2 - below
            // While he is in the field the field owns its text: writing
            // `sentPrompt` back over it on the next layout pass would undo his
            // last keystroke, and layout runs on every keystroke precisely so the
            // panel can grow with what he types.
            // **Rich while he reads, plain while he types** (2026-10-07): the
            // pictures and the highlighted tokens are drawn in the words, and
            // the field editor gets his words back bare (`beginPromptEdit`).
            if !editingPrompt {
                promptLabel.attributedStringValue = richPrompt(prompt, width: innerWidth)
            } else {
                promptAnimates = false
            }
            syncGIFTicker()
            let shown = promptLabel.stringValue
            promptLabel.preferredMaxLayoutWidth = innerWidth
            // **Ask the label, not a parallel calculation.** The height used to
            // come from `boundingRect` on the bare string, which is a second
            // implementation of the thing the text system is about to do — and
            // any disagreement between the two is text drawn outside the frame,
            // which an `NSTextField` clips *silently*: no ellipsis, just a
            // sentence that stops. `cellSize(forBounds:)` is the same layout the
            // cell will actually perform, so the two cannot drift.
            let measured = promptLabel.cell?.cellSize(
                forBounds: NSRect(x: 0, y: 0, width: innerWidth, height: .greatestFiniteMagnitude)).height
                ?? measureWrapped(shown, font: promptFont, width: innerWidth)
            // A hair of slack on top, for the same reason the width carries some:
            // measuring a line and laying it out disagree by a fraction, and a
            // fraction is a whole last line when it rounds the wrong way.
            let full = ceil(measured) + 2
            let h = min(full, maxHeight)
            // The label keeps its whole height inside the scroll view; the row
            // is the part of it the screen has room for. Taller than the row →
            // the scroller shows (`autohidesScrollers`), and the view starts at
            // the top of the words, not at their end, where AppKit puts a fresh
            // document.
            promptLabel.frame = NSRect(x: 0, y: 0, width: innerWidth, height: full)
            promptDoc.frame = promptLabel.frame
            // Overlay, re-asserted every pass: AppKit follows the system's
            // "show scroll bars" setting on its own and a legacy scroller takes
            // 15 pt off the clip, which is the words' right edge cut mid-word.
            promptScroll.scrollerStyle = .overlay
            promptScroll.frame.size = NSSize(width: innerWidth, height: h)
            let scrolls = full > h + 0.5
            if scrolls != promptScrolls {
                promptScrolls = scrolls
                // After this pass has tiled the clip view; once per edge, so
                // the pointer's own scrolling is left alone afterwards.
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.promptScrolls else { return }
                    self.promptScroll.contentView.scroll(to: .zero)
                    self.promptScroll.reflectScrolledClipView(self.promptScroll.contentView)
                    self.promptScroll.flashScrollers()
                }
            }
            promptScroll.isHidden = false
            rows.append((promptScroll, h))
        } else {
            promptScroll.isHidden = true
            promptScrolls = false
        }

        if let warning = promptWarning, sentPrompt != nil {
            warningLabel.stringValue = warning
            warningLabel.frame.size = NSSize(width: innerWidth, height: 16)
            warningLabel.isHidden = false
            rows.append((warningLabel, 16))
        } else {
            warningLabel.isHidden = true
        }

        // The frames, in a strip under the words — oldest first, the same order
        // the agent will read them in, each stamped with when it was taken.
        if sentPrompt != nil, !stripShots.isEmpty {
            let height = layoutShots(width: innerWidth)
            if height > 0 {
                shotsRow.isHidden = false
                rows.append((shotsRow, height))
            } else {
                shotsRow.isHidden = true
            }
        } else {
            shotsRow.isHidden = true
        }

        // **No "Active window" row** (2026-10-07, Victor: *"hide the active window
        // that was selected as irrelevant"*). It sat under the strip naming the
        // window he was in; he never needed it to decide Send or Cancel.

        // The last line of the manifest, right above the buttons: how the words
        // were heard. Full names, not the chip's logos — this is read once, at
        // leisure, and it has to say it to someone who does not know the glyphs.
        // `To:` is the third line of the same label (2026-10-23) — one label, so
        // one ink, one font and one line pitch for the three.
        if sentPrompt != nil, footerLines > 0 {
            let footer = NSMutableAttributedString()
            if let heard = promptHeard {
                footer.append(NSAttributedString(string: heard, attributes: [
                    .font: heardLabel.font ?? hintFont, .foregroundColor: NSColor.labelColor]))
            }
            if let recipient = recipientText() {
                if footer.length > 0 { footer.append(NSAttributedString(string: "\n")) }
                footer.append(recipient)
            }
            heardLabel.attributedStringValue = footer
            heardLabel.maximumNumberOfLines = footerLines
            heardLabel.frame.size = NSSize(width: innerWidth, height: footerHeight)
            heardLabel.isHidden = false
            rows.append((heardLabel, footerHeight))
        } else {
            heardLabel.isHidden = true
        }

        // Its own row rather than an overlay in a corner: the prompt can be many
        // lines long, and a button floating over the last one is a button that
        // sometimes sits on top of a word.
        if sentPrompt != nil, promptButtons {
            cancelButton.isHidden = false
            sendButton.isHidden = false
            rows.append((cancelButton, cancelButton.frame.height))
        } else {
            // **Autosend takes the row out, not just the labels.** A second of
            // panel with two buttons on it is two buttons nobody can reach in a
            // second — an invitation to press something that will be gone before
            // the hand arrives. What is left is the receipt, which is the half of
            // this panel that still means something when there is no decision to
            // make.
            cancelButton.isHidden = true
            sendButton.isHidden = true
        }

        if let hint = hintText {
            hintLabel.stringValue = hint
            // White with a halo wherever there is no blur behind it, which
            // beside the pointer is now always — see `refreshChrome`. Parked in a
            // corner the panel still has its surface, and `labelColor` is right
            // on it.
            hintLabel.textColor = flashMessage == nil ? .secondaryLabelColor
                                : anchored ? .white : .labelColor
            hintLabel.frame.size = NSSize(width: innerWidth, height: 22)
            hintLabel.isHidden = false
            rows.append((hintLabel, 22))
        } else {
            hintLabel.isHidden = true
        }

        // **The quotation gets air under it — on the panel, and only there.**
        // Every row is two pixels from the next, which is right for a stack of
        // one-line facts and wrong for the seam between what Victor
        // *highlighted* and what he *said*: glued at the same gap the two read
        // as one block, and the quotation stops looking quoted.
        //
        // It was `rowGap + 8` and that was not enough to be seen — the mark's
        // `-7` baseline offset lengthens the quote row's line box downward, so
        // most of those points were spent inside the row rather than under it,
        // and Victor read the panel as having no seam at all. 16 is measured
        // against the render, not chosen.
        //
        // **The chip has no such seam**, deliberately: its rows are a flat stack
        // and its selection row is now exactly as tall as its neighbours. The
        // air he saw beside the pointer was never this — it was the old 28pt
        // row — and he asked for it here instead.
        let gapBelow: (NSView) -> CGFloat = { [quoteLabel, rowGap] in $0 === quoteLabel ? rowGap + 16 : rowGap }
        let contentHeight = rows.reduce(0) { $0 + $1.height }
        let height = contentHeight + rows.dropLast().reduce(0) { $0 + gapBelow($1.view) } + pad * 2

        // Anchor the TOP edge: the overlay sits in the top-left corner, so it
        // grows downward into empty screen rather than up under the menu bar.
        //
        // `unfoldOrigin`, when a prompt has just set it, moves that anchor to the
        // corner the panel is heading for — so the animation below carries the
        // origin as well as the size and the panel swells out of the cursor
        // instead of appearing in the corner already grown. Consumed here: one
        // layout owns it, and every later relayout stays where it is.
        let corner = unfoldOrigin
        unfoldOrigin = nil
        let oldTop = corner?.y ?? panel.frame.maxY
        let frame = NSRect(x: corner?.x ?? panel.frame.minX, y: oldTop - height,
                           width: width, height: height)
        laidOutFrame = frame
        // **A prompt sneaks in from the left edge** (2026-10-08, Victor: *"make
        // the panel that shows the prompt sneak in from the left edge to
        // appear"*) — superseding the swell out of the cursor below: the panel
        // takes its full size just past the screen's left edge, in one frame,
        // and slides right into the corner. `RelayPanel` does not constrain the
        // frame, so the start can sit off screen.
        if animated, corner != nil {
            let edge = (homeScreen ?? panel.screen ?? NSScreen.main)?.frame.minX ?? frame.minX
            panel.setFrame(NSRect(x: edge - width, y: frame.minY, width: width, height: height), display: false)
        }
        if animated {
            // The jump from a one-line "Listening…" to a half-screen prompt is the
            // biggest thing this window ever does, and done instantly it reads as
            // a new window appearing rather than as this one unfolding.
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = corner != nil ? Self.sneakIn : 0.22
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
        root.frame = NSRect(origin: .zero, size: NSSize(width: width, height: height))
        root.blur?.frame = root.bounds

        var y = height - pad
        for row in rows {
            y -= row.height
            // 📸0 on the column the pictures in the words stand on: a text
            // field draws its first glyph 2 pt in (the line fragment padding).
            let inset: CGFloat = row.view === contextShotView ? 2 : 0
            row.view.frame.origin = NSPoint(x: pad + inset, y: y)
            y -= gapBelow(row.view)
        }
        placeBands(rows.map(\.view))

        // Bottom-right, where Victor asked for it — and where a destructive
        // button belongs, far from the drag area his cursor arrives through.
        if !cancelButton.isHidden {
            cancelButton.frame.origin.x = width - pad - cancelButton.frame.width
            // Send sits on the same line, immediately left of Cancel: the pair
            // reads left-to-right as "send / don't", and the hand that comes for
            // either arrives at the same corner.
            sendButton.frame.origin = NSPoint(
                x: cancelButton.frame.minX - buttonGap - sendButton.frame.width,
                y: cancelButton.frame.origin.y)
        }

        closeButton.frame.origin = NSPoint(x: width - closeButton.frame.width - 6,
                                           y: height - closeButton.frame.height - 6)
        refreshChrome()
        root.needsDisplay = true
        // What the chip is saying, for `GET /test/state` — read off the rows
        // that were just laid out rather than re-derived from the state that
        // produced them, so a test asserts what is on screen and not what was
        // meant to be.
        renderedRows = rows.compactMap { Self.rowText($0.view) }
        // Last, and here rather than in each setter: every state change already
        // funnels through this method, and the rows it just assembled are the
        // evidence for whether the overlay belongs on screen at all.
        refreshPresence(rowCount: rows.count)
    }

    /// **The chip's current text rows** — one string per visible row, in the
    /// order they are drawn. Main thread only; `GET /test/state` is the only
    /// reader.
    ///
    /// Glyphs are not in it: a row is an image view beside a label, and the
    /// image is `Glyphs`' own rendering rather than a character, so there is
    /// nothing to put in a string. What survives is the words, which is what an
    /// assertion is written against — `Listening…`,
    /// `walkie-talkie@main`.
    private(set) var renderedRows: [String] = []

    /// Every label and button title under one row view, joined — the rows are
    /// glyph-plus-label containers, not text fields, so the text has to be found
    /// rather than asked for.
    private static func rowText(_ view: NSView) -> String? {
        var parts: [String] = []
        func walk(_ v: NSView) {
            if let field = v as? NSTextField {
                let s = field.attributedStringValue.string.isEmpty
                    ? field.stringValue : field.attributedStringValue.string
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { parts.append(t) }
            } else if let button = v as? NSButton, !button.isHidden {
                let t = button.title.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { parts.append(t) }
            }
            for sub in v.subviews where !sub.isHidden { walk(sub) }
        }
        walk(view)
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    // MARK: The recording row

    private let recordRowHeight: CGFloat = 22
    /// **The same as every other row on the chip**, since the quotation mark
    /// moved into the glyph column and stopped lengthening the label's line box.
    /// It stood at 28 while the mark was a run of text inside the row, and those
    /// six points were the "big space" Victor read as intentional.
    private let selectionRowHeight: CGFloat = 22
    /// Between the dot and the text. Wide enough that the pulsing dot reads as its
    /// own indicator rather than as punctuation in front of the count.
    private let recordDotGap: CGFloat = 5

    /// **One square box, the same for every glyph on the card** — the pulse, the
    /// camera, Chrome's icon, the destination app's icon.
    ///
    /// It used to be the widest of the four, each measured its own way: two
    /// emoji asked of the font, two bitmaps asked of the image. That lines up
    /// the *boxes* and nothing else — an emoji's ink is narrower than its
    /// advance and starts a bearing in from the left, an app icon fills its box
    /// corner to corner, and the map pin is 0.7 as wide as it is tall. Four
    /// glyphs of four different sizes, none of them starting at the same x,
    /// which is exactly what Victor saw: "iconurile nu sunt left-aliniate si au
    /// dimensiuni diferite".
    ///
    /// So the box is fixed and every glyph is fitted *into* it — images scaled
    /// down proportionally, emoji set at a size whose ink fills about as much of
    /// it — and each is centred in the box rather than shoved against its left
    /// edge. Centring is what makes them look left-aligned: with equal boxes and
    /// unequal ink, flush-left puts the narrow glyph's ink where the wide one's
    /// bearing is.
    /// Wide enough for an **emoji advance**, not just for its ink: Apple Color
    /// Emoji lays a glyph out in about 1.3× its point size, so a 15pt 🔴 in a
    /// 17pt box came out with its right-hand side sliced off — which is what a
    /// clipped pulse looked like on the card. Measured from a `kill -USR1`
    /// snapshot rather than guessed: ink at x 17…28 against a column ending at
    /// 28, twice, for both emoji.
    private let glyphBox: CGFloat = 20

    /// How big a **bitmap** glyph is drawn inside that column — Chrome's icon,
    /// the destination app's, the map pin.
    ///
    /// Smaller than the box on purpose. An icon fills its frame corner to
    /// corner while an emoji covers about its point size inside a wider
    /// advance, so a bitmap given the whole column draws visibly larger than the
    /// emoji beside it. Matching the *ink* is what makes them look like one set;
    /// matching the frames is what made them look like three different sizes.
    private static let iconInk: CGFloat = 16
    private var iconInk: CGFloat { Self.iconInk }

    /// The two emoji on the card, rendered once and trimmed to their ink.
    private static let pulseGlyph = Glyphs.emoji("🔴", ink: iconInk)
    private static let cameraGlyph = Glyphs.emoji("📸", ink: iconInk)
    /// The waits' glyph, at the size the rest of the column is — see
    /// `statusLines`. It was drawn at `hintInk` for two days; what made it
    /// legible was the halo, not the height.
    private static let waitGlyph = Glyphs.emoji("⏳", ink: iconInk)
    /// The bound chip at rest (`collapsed`). **One glyph for every destination**,
    /// on purpose: standing by, the question is not *which* terminal — that is
    /// what starting to talk asks, and what the name answers — it is whether the
    /// relay is armed at all. A microphone is the one shape that says it, and a
    /// chip that never changes shape at rest is a chip he stops having to read.
    ///
    /// The destination's own icon comes back with the name the moment a
    /// dictation is in flight, which is when *which app* becomes a real question
    /// again.
    private static let micGlyph = Glyphs.emoji("🎙️", ink: iconInk)

    /// **The device itself, where the two emoji used to stand** (2026-09-18).
    ///
    /// Victor's ask: the chip beside the pointer carries the walkie talkie — the
    /// app's own object — rather than 🎙️ at rest and a 🔴 while he talks. The
    /// files are the ones the Dock icon and the menu bar are already built from,
    /// so the three places this app draws itself now draw the same thing.
    ///
    /// **Which of the two is the state, and the ring is the signal.**
    /// `walkie-idle` is the bare device and means *armed and quiet*;
    /// `walkie-bound` is the same device inside its orange ring, and that is the
    /// one that breathes while the microphone is open. It replaces a red dot
    /// that said *recording* about nothing in particular with the app's own
    /// silhouette lighting up — and the ring is exactly the mark he already
    /// reads as "this one is live" on the Dock tile.
    ///
    /// **Optional, with the emoji behind them.** The artwork is found on disk
    /// rather than compiled in, and a chip with no glyph at all is worse than a
    /// chip with the old one — so a failed load falls back rather than leaving a
    /// hole. That is not theoretical: the shoot script runs the **debug** binary,
    /// which has no `Resources/`, which is what `walkieURL` walks up to `assets/`
    /// for.
    /// **Monochrome since 2026-11-21** — the menu bar's own drawing, white with a black rim
    /// (`Glyphs.walkieOutlined`; Victor: *"exact iconița din meniu … un border negru mic …
    /// vreau una monocromă"*). The PNGs and their orange ring are the Dock tile's and the
    /// reply pop-up's only; the breathing still says the microphone is open.
    private static let walkieIdleGlyph: NSImage? = Glyphs.walkieOutlined(height: walkieInk)
    private static let walkieLiveGlyph: NSImage? = walkieIdleGlyph

    /// **A fifth bigger than everything else in the column** (2026-09-18,
    /// Victor: *"iconița fă-o 20% mai mare"*).
    ///
    /// It breaks `iconInk`'s rule that every bitmap in this column matches the
    /// emoji beside it, and it breaks it on purpose: the others are *subjects* —
    /// which terminal, which browser, how many frames — and this one is the
    /// **state**, the only glyph on the chip that answers *is this thing
    /// listening to me right now*. It is read in peripheral vision, which is
    /// what the extra fifth buys. Still inside `glyphBox` (20), so no row
    /// changes height.
    private static let walkieInk: CGFloat = (iconInk * 1.2).rounded()

    /// **Wispr Flow is the one listening, and this app is not running that
    /// sentence** (2026-09-18, Victor: *"dacă pornesc Wispr Flow ca dictare să
    /// se îngălbenească […] de lângă mouse"*).
    ///
    /// Since the engines became mutually exclusive there is a third thing the
    /// chip has to be able to say. Orange ring: **the relay** is recording, and
    /// the words are coming here. No ring: armed and quiet. Yellow ring: a
    /// microphone is open and **it is not ours** — he started Wispr himself, or
    /// with 🔽 →, and nothing he says is going to be routed, booked or filed.
    /// That is worth its own colour rather than its own row: it is the same
    /// question in the same place, with a different answer.
    ///
    /// **Drawn rather than tinted.** `walkie-bound.png` is a grey device, a cyan
    /// screen and a red button inside an orange disc; a colour applied over it
    /// yellows all four. So the disc is filled here and the **bare** device is
    /// laid on it at the share the orange artwork gives it — same geometry, one
    /// colour changed, and the two rings stay the same size on screen.
    private static let walkieWisprGlyph = makeWisprGlyph()

    /// How much of the orange artwork's disc the device occupies — measured off
    /// `walkie-bound.png`, and the one number that keeps the yellow ring and the
    /// orange one looking like the same object.
    private static let walkieDeviceShare: CGFloat = 0.60

    /// The device's own emoji at the column's size, one per device — there are
    /// five. **Bare, no disc** (2026-10-04, Victor, an hour after the disc:
    /// *"nu trebuie înconjurat cu cerc portocaliu, ci doar … emoji-ul normal"*);
    /// the breathing is what says the microphone is open.
    private static var deviceGlyphs: [String: NSImage] = [:]
    private static func deviceGlyph(_ glyph: String) -> NSImage {
        if let cached = deviceGlyphs[glyph] { return cached }
        let image = Glyphs.emoji(glyph, ink: iconInk)
        deviceGlyphs[glyph] = image
        return image
    }

    private static func makeWisprGlyph() -> NSImage? {
        guard let url = walkieURL("walkie-idle"), let device = NSImage(contentsOf: url),
              device.size.height > 0 else { return nil }
        let side = walkieInk
        let image = NSImage(size: NSSize(width: side, height: side))
        image.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        NSColor.systemYellow.setFill()
        NSBezierPath(ovalIn: NSRect(x: 0, y: 0, width: side, height: side)).fill()
        let h = (side * walkieDeviceShare).rounded()
        let w = (device.size.width / device.size.height * h).rounded()
        device.draw(in: NSRect(x: ((side - w) / 2).rounded(), y: ((side - h) / 2).rounded(),
                               width: w, height: h))
        image.unlockFocus()
        return image
    }

    /// `Bundle.main` when installed, `assets/` walking up from the binary when
    /// run out of `.build` — `CaretHalo.artworkFile`'s arrangement, and it is
    /// here for the same reason: the contact sheet and the states page are both
    /// shot from the debug build.
    static func walkieURL(_ name: String) -> URL? {
        var candidates: [URL] = []
        if let res = Bundle.main.resourcePath {
            candidates.append(URL(fileURLWithPath: res).appendingPathComponent("\(name).png"))
        }
        let exe = URL(fileURLWithPath: CommandLine.arguments[0],
                      relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
            .standardizedFileURL.resolvingSymlinksInPath()
        var dir = exe.deletingLastPathComponent()
        // Six levels: `.build/debug` now resolves to `.build/out/Products/Debug`.
        for _ in 0..<6 {
            candidates.append(dir.appendingPathComponent("assets/\(name).png"))
            dir = dir.deletingLastPathComponent()
        }
        return candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) })
    }

    /// **The mouse is drawn, not typed** — `Glyphs.mouse`, one image per gesture
    /// the card names, with the buttons that gesture presses filled in red.
    ///
    /// 🖱️ and 🛞 were the old vocabulary and it had run out: an emoji can say
    /// *the mouse* and, with a second emoji kerned beside it, roughly *this part
    /// of the mouse* — but it cannot say **this button while that one is held**,
    /// which is what rebinding now is. A drawing can, and it is also his own
    /// mouse rather than whichever one Apple ships this year.
    private static let mouseBackGlyph = Glyphs.mouse(height: iconInk, pressed: .back)

    /// **The two rows that teach a gesture draw the mouse nearly twice icon
    /// size.** Everywhere else a glyph is a label for a row that says its own
    /// thing in words; here the picture *is* the sentence — which button, on
    /// which mouse, in which order — and at 16pt that sentence was a smudge with
    /// a red pixel in it. Victor asked for it in the plainest terms: *2 mouseuri
    /// mari unul după altul*.
    ///
    /// Still narrower than the icon column (30 × 0.568 ≈ 17 against a box of 20),
    /// so the pictures keep the column the destination's own icon starts in and
    /// only the row gets taller.
    private static let hintInk: CGFloat = 30
    private static let mouseLeftHint = Glyphs.mouse(height: hintInk, pressed: .left)
    private static let mouseWheelHint = Glyphs.mouse(height: hintInk, pressed: .wheel)

    /// Kept as the old name so every measurement site still reads the same, and
    /// so the width of the icon column is stated in exactly one place.
    private var glyphColumn: CGFloat { glyphBox }

    /// The title row's own height, kept in step with the text in it.
    private let titleRowHeight: CGFloat = 21

    /// **Gone since 2026-09-19** — it measured a row of plain text with one font,
    /// and its last caller was the engine row, which has carried pictures inside
    /// its string since the ✨ and now the microphone glyph. Both rows that ask
    /// this question now ask the label (`sizeToFit`), which is the only thing
    /// that knows what is actually in the string.

    /// **Both halves are centred on the row, so they are centred on each other.**
    ///
    /// The glyph used to be a 15pt box parked at y=1 and the label the full
    /// height of the row, which went wrong twice over. An emoji at 14pt needs
    /// nearly 17pt of line box, so a 15pt frame cut the 🔴 off along the bottom
    /// — the pulse, of all things, drawn as a clipped arc. And a label left to
    /// fill the row draws its single line high in that frame, so the text sat
    /// above the glyph beside it: "emoji de camera foto nu e v-centered cu
    /// textul de dupa".
    ///
    /// Each is now given exactly the height it needs and placed around the row's
    /// midline. Nothing is clipped, and neither half has to know anything about
    /// the other's font.
    /// **The plain row: an emoji in the icon column and words beside it** —
    /// `☠️ Kamikaze`, `📋 Re-paste ⌘⇧P`. One constructor so the rows cannot
    /// drift apart in face, size, ink or glyph.
    private func installEmojiRow(_ row: NSView, glyph: NSImageView, label: NSTextField,
                                 emoji: String) {
        glyph.image = Glyphs.emoji(emoji, ink: iconInk)
        glyph.imageScaling = .scaleProportionallyUpOrDown
        label.font = hintFont
        label.textColor = .secondaryLabelColor
        row.addSubview(glyph)
        row.addSubview(label)
        row.isHidden = true
        root.addSubview(row)
    }

    private func layoutGlyphRow(_ row: NSView, glyph: NSView, label: NSTextField,
                                width: CGFloat, height: CGFloat? = nil) {
        let h = height ?? recordRowHeight
        row.frame.size = NSSize(width: width, height: h)
        centre(glyph, inRowOfHeight: h)
        centre(label, x: glyphColumn + recordDotGap,
               width: max(0, width - glyphColumn - recordDotGap),
               inRowOfHeight: h)
    }

    /// A row's height is whatever its glyph needs, floored at the ordinary row.
    /// The gesture rows draw a 30pt mouse and are 34 tall; everything else keeps
    /// the 22 it always had.
    private func hintRowHeight(_ ink: CGFloat) -> CGFloat { max(recordRowHeight, ink + 4) }

    /// A glyph in its box, on the row's midline. Labels get the height their own
    /// font asks for; image views get the square box, since an image has no
    /// metrics to ask and is scaled into whatever it is given.
    private func centre(_ glyph: NSView, inRowOfHeight height: CGFloat) {
        guard let label = glyph as? NSTextField else {
            // A bitmap, at its own size, centred in the column both ways. Asked of
            // the image rather than assumed square: the drawn mouse is 17 × 30,
            // and an `iconInk` box would either squash it or park it off-centre.
            let ink = (glyph as? NSImageView)?.image?.size ?? NSSize(width: iconInk, height: iconInk)
            glyph.frame = NSRect(x: ((glyphBox - ink.width) / 2).rounded(),
                                 y: ((height - ink.height) / 2).rounded(),
                                 width: ink.width, height: ink.height)
            return
        }
        let h = ceil(label.intrinsicContentSize.height)
        label.frame = NSRect(x: 0, y: ((height - h) / 2).rounded(),
                             width: glyphBox, height: h)
    }

    /// A label on the row's midline, at the far side of the icon column.
    private func centre(_ label: NSTextField, x: CGFloat, width: CGFloat, inRowOfHeight height: CGFloat) {
        let h = ceil(label.intrinsicContentSize.height)
        label.frame = NSRect(x: x, y: ((height - h) / 2).rounded(), width: width, height: h)
    }


    /// A square the height of the row's text. Fixed rather than measured: an image
    /// has no font metrics to ask, and the row is laid out around whatever this
    /// says.
    /// Both drawn once and reused: they never change, and re-rasterising a shape
    /// on every relayout would be work done sixty times a second while the chip
    /// follows the cursor.
    /// Not private: the caret destination wears it too (`AppDelegate`, Replace
    /// Wispr), and one rasterisation is the point.
    static let pinGlyph = Glyphs.mapPin(height: 18)
    /// **A picked spawn folder's icon: the ✨ itself, where Terminal's icon was**
    /// (2026-10-07, Victor: *"the new [✨] should be there instead of that console
    /// icon"*). The ✨ says *a session that does not exist yet* on the row that
    /// names its folder, and no longer rides in front of `Listening...` as well.
    static let sparkleGlyph = Glyphs.emoji("✨", ink: 18)
    /// **The ⚡ quick question wears the film's ❓, not a ⚡, in front of
    /// `Asking...`** (2026-10-12, Victor: *"în loc de fulger din fața Asking …
    /// un semnul întrebării … galben în stilul celui care apare ca efect"*). A
    /// crop of `question-mark.mov`, gold with its first crackle of bolts
    /// (`tools/build-question-icon.py`) — an emoji ❓ is red and says nothing
    /// about the halo it opens. **It plays the film's loop** (same morning:
    /// *"este și animat? Mi-ar plăcea"*): 48 cells, 12 fps, on `questionView`.
    /// Missing file: the plain ⚡, as before.
    static let questionFrames: [CGImage] = {
        guard let (url, cols, rows) = CaretHalo.sheetFile(["question-mark-icon-8x6.png"], override: "WT_QUESTION_ICON"),
              let data = try? Data(contentsOf: url),
              let sheet = NSBitmapImageRep(data: data)?.cgImage
        else { return [] }
        let w = sheet.width / cols, h = sheet.height / rows
        return (0..<cols * rows).compactMap {
            sheet.cropping(to: CGRect(x: ($0 % cols) * w, y: ($0 / cols) * h, width: w, height: h))
        }
    }()
    /// The loop's first cell — the still the states page photographs, and the
    /// mark on the `Transcribing...` row, which has no view of its own to play on.
    static let questionGlyph: NSImage = questionFrames.first.map {
        NSImage(cgImage: $0, size: NSSize(width: iconInk, height: iconInk))
    } ?? Glyphs.emoji("⚡", ink: iconInk)
    /// The ❓'s room in `Asking...`: an attachment draws one picture and never
    /// another, so the words keep a transparent square where `questionView`
    /// plays the loop on top.
    private static let questionHole = NSImage(size: NSSize(width: iconInk, height: iconInk), flipped: false) { _ in true }
    /// The picture a collapsed spawn mark is drawn as: the ❓ for a quick
    /// question (`questionMark`) — its hole when `questionView` plays over it —
    /// any other character as its emoji.
    static let questionMark = "❓"
    private static func markGlyph(_ mark: String, played: Bool = false) -> NSImage {
        guard mark == questionMark else { return Glyphs.emoji(mark, ink: iconInk) }
        return played && !questionFrames.isEmpty ? questionHole : questionGlyph
    }




    /// The pin is vertically centred on the row rather than sat on the baseline:
    /// it is a shape, not a letter, and lining its middle up with the text's is
    /// what stops it reading as having slipped.
    /// **The title's icon sits in the same column as every other icon**, and its
    /// text starts where every other row's text starts.
    ///
    /// It used to be laid out on its own measurements — the app icon is square,
    /// the pin is `0.696 × height`, the emoji below are something else again —
    /// so the folder name began at one x, the engine row at a second and the
    /// ⌘-pick row at a third. Four rows, four left edges, on a card 200px wide.
    /// One column for the icons and one for the text is what makes it a card
    /// rather than four labels that happen to be adjacent.
    private func layoutTitleRow(width: CGFloat) {
        // A picked spawn folder wears one too, and for the same reason a
        // binding does: the icon is what says *a terminal*, which is the whole
        // of "as if I were already bound to one".
        let bound = boundLabel != nil || spawnIcon != nil || panelSpawning
        // **The project's logo replaces the walkie at rest** (2026-11-24, Victor:
        // *"cât sunt legat la un proiect să apară doar logoul acelui proiect lângă
        // mouse în locul celei de walkie talkie; iconița de walkie doar dacă sunt
        // legat la workspace sau la un proiect fără logo"*). No logo ⇒ the walkie.
        titleGlyph.isHidden = !bound || restingLogo != nil
        // **Here rather than in `setBound`**, because the glyph is no longer a
        // property of the binding: it depends on whether a sentence is in flight,
        // which changes several times per dictation and never passes through
        // `setBound` at all. This method runs on every layout, which is every
        // state change there is.
        // **The bare device at rest** (2026-09-18) — no ring, because the ring is
        // what the recording row lights up with, and a chip that wore it while
        // nothing was being recorded would spend the signal before there was
        // anything to signal.
        // **Yellow when the open microphone is somebody else's** — see
        // `walkieWisprGlyph`. Only while collapsed, which is exactly when this
        // app has no sentence of its own: the moment the relay is recording, the
        // rows below take over and the orange ring is on the one that pulses.
        let restGlyph = (wisprHearing ? Self.walkieWisprGlyph : nil)
            ?? Self.walkieIdleGlyph ?? Self.micGlyph
        titleGlyph.image = collapsed ? restGlyph
            : panelSpawning ? (spawnIcon ?? Self.sparkleGlyph)
            : (spawnIcon ?? boundFlightLogo ?? boundIcon ?? Self.pinGlyph)
        titleRow.frame.size = NSSize(width: width, height: titleRowHeight)
        let column = bound ? glyphColumn : 0
        let gap = bound ? recordDotGap : 0
        // The same square box as every other row, scaled into rather than
        // measured from — an app icon and a map pin are different shapes and
        // only a fixed box makes them the same size on screen.
        if bound { centre(titleGlyph, inRowOfHeight: titleRowHeight) }
        // The logo sits where the walkie would: centred in the icon column (or
        // flush left when wider than it), at the walkie's height and midline.
        projectGlyph.image = restingLogo ?? spawnFlightLogo
        projectGlyph.isHidden = projectGlyph.image == nil
        // **As tall as the walkie, on the walkie's own midline** (2026-11-23,
        // Victor: *"v-centered și dimensionat cu aceeași înălțime ca iconul
        // walkie"*): measured off the glyph actually standing there, not off the
        // row — an 18 pt logo centred on its own in the 21 pt row rounded half a
        // point below a 19 pt walkie and read as smaller and dropped.
        var labelX = column + gap
        if let logo = restingLogo, logo.size.height > 0 {
            let walkie = titleGlyph.frame
            let h = walkie.height > 0 ? walkie.height : logo.size.height
            let w = logoWidth(logo)
            projectGlyph.frame = NSRect(x: max(0, ((glyphBox - w) / 2).rounded()),
                                        y: (walkie.midY - h / 2).rounded(), width: w, height: h)
            labelX = max(column, w) + gap
        } else if let logo = spawnFlightLogo, logo.size.height > 0 {
            // After the ✨, at the ✨'s height and midline.
            let mark = titleGlyph.frame
            let h = mark.height > 0 ? mark.height : logo.size.height
            let w = (logo.size.width * h / logo.size.height).rounded()
            projectGlyph.frame = NSRect(x: column + gap, y: (mark.midY - h / 2).rounded(), width: w, height: h)
            labelX = column + gap + w + gap
        }
        centre(titleLabel, x: labelX,
               width: max(0, width - labelX), inRowOfHeight: titleRowHeight)
    }

    /// Lay the thumbnails out in one row and answer how tall it came out.
    ///
    /// **One row, never two.** The panel is already as wide as half the screen
    /// with a clock running on it; a grid of frames would make it a gallery, and
    /// what is being asked here is "is that the right screen?", which a strip of
    /// small frames answers at a glance. More frames than fit are dropped from
    /// the *front* — the newest are the ones he has not seen — and the row keeps
    /// its height so the panel does not jump as they load.
    ///
    /// The images are the **small** copies already written beside each frame
    /// (800px), so this costs a decode of something the size of a screenshot
    /// thumbnail rather than of a retina desktop.
    ///
    /// **The m:ss is written on the frame, not above the strip.** It used to be a
    /// line of stamps over the row — `0:38 · 1:52 · 2:41` — which is a caption
    /// only if you count columns to match it up, and the count was off by one
    /// anyway, since the unstamped context shot is in the strip. On the picture
    /// there is nothing to match: it is the frame saying when it was taken.
    /// The frames left for the strip: every one whose token is not in the words.
    /// Matched by **shot number**, not path (2026-10-07, Victor: *"if you inserted
    /// an image in the text in the panel, do not show it again at the end"*): the
    /// strip holds the frame, the words draw its cut-out or its 800 px copy, so
    /// the paths never agreed and every inlined picture came back in the strip.
    /// The recordings come last, newest last, as they were made after the
    /// screenshots they ride with or at least after the context shot.
    private var stripShots: [(path: String, stamp: String, film: (seconds: TimeInterval, frames: Int)?, number: Int?)] {
        var drawn = Set(inlineShotNumbers(in: sentPrompt ?? ""))
        // 📸0 is drawn above the words (`contextPicture`), so not here too.
        if contextShotPath != nil { drawn.insert(0) }
        return promptShots.filter { ScreenCapture.number(of: $0.path).map { !drawn.contains($0) } ?? true }
            .map { (path: $0.path, stamp: $0.stamp, film: nil, number: ScreenCapture.number(of: $0.path)) }
            + promptFilms.map { (path: $0.poster, stamp: "", film: (seconds: $0.seconds, frames: $0.frames), number: nil) }
    }

    /// **The automatic frame is drawn above the words, with its yellow dot**
    /// (2026-10-23, Victor: *"în poza originală … inițială la începutul dictării,
    /// nu se vede bula galbenă unde a fost mouse-ul și totodată mută acea poză
    /// deasupra dictării efective"*). 📸0 is the screen he was looking at when
    /// he opened his mouth — what the words are about — so it leads them, as
    /// the frozen selection does, instead of trailing as the strip's first
    /// 65 pt thumbnail, where a 4 pt dot was too small to find. Nil when there
    /// is no 📸0, or when the words already draw it in place.
    private var contextShotPath: String? {
        guard !inlineShotNumbers(in: sentPrompt ?? "").contains(0),
              let shot = promptShots.first(where: { ScreenCapture.number(of: $0.path) == 0 })
        else { return nil }
        // The agent's 800 px copy when there is one: drawn at ~130 pt, the
        // retina original is 3456 px decoded for nothing.
        return promptInlineShots[0] ?? shot.path
    }

    /// Tall enough to recognise the screen and find the dot — twice the
    /// strip's 65 — and never wider than the panel.
    private static let contextShotHeight: CGFloat = 130

    /// 📸0 at its size on the panel, the pointer's dot drawn on it.
    private func contextPicture(width: CGFloat) -> NSImage? {
        guard let path = contextShotPath, let image = NSImage(contentsOfFile: path),
              image.size.width > 0, image.size.height > 0 else { return nil }
        let size = Self.screenPictureSize(image.size, width: width)
        let dotted = promptPointers[0].map { Self.pointerDot(on: image, at: $0, size: size) } ?? image
        return AreaContext.framed(dotted, size: size)
    }

    /// `Mic:`, `Engine:` and `To:` — the lines the footer label carries.
    private var footerLines: Int {
        (promptHeard?.split(separator: "\n").count ?? 0) + (recipientText() != nil ? 1 : 0)
    }
    private var footerHeight: CGFloat { CGFloat(footerLines) * Self.heardHeight / 2 }

    /// **Who the words go to, as the footer's last line** (2026-10-23, Victor:
    /// *"Terminalul destinat … în footer-ul de jos după Microfon, Engine … tot
    /// același font"*). It was the panel's first line (`panelRecipient`, since
    /// 2026-10-17), in the chip's 17 pt beside the terminal's icon; now it is
    /// `To:`, the icon and the same words, under `Engine:` in its font — the
    /// three facts about where the sentence came from and where it goes, read
    /// together, and the words he dictated start the panel. Nil off the panel.
    private func recipientText() -> NSAttributedString? {
        guard sentPrompt != nil else { return nil }
        let name = titleText
        let icon = panelSpawning ? (spawnIcon ?? Self.sparkleGlyph)
            : (boundLabel != nil || spawnIcon != nil) ? (spawnIcon ?? boundIcon ?? Self.pinGlyph) : nil
        guard !name.isEmpty || icon != nil else { return nil }
        let font = heardLabel.font ?? hintFont
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.labelColor]
        let out = NSMutableAttributedString(string: "To: ", attributes: attrs)
        if let icon, icon.size.height > 0 {
            // Fitted into a box the size of the text's emoji, the way the
            // chip's glyph column fits every icon into `glyphBox`.
            let side = font.pointSize + 2
            let scale = min(side / icon.size.width, side / icon.size.height)
            let fitted = NSImage(size: NSSize(width: (icon.size.width * scale).rounded(),
                                              height: (icon.size.height * scale).rounded()),
                                 flipped: false) { rect in icon.draw(in: rect); return true }
            out.append(Self.inline(fitted, font: font))
            if !name.isEmpty { out.append(NSAttributedString(string: " ", attributes: attrs)) }
        }
        out.append(NSAttributedString(string: name, attributes: attrs))
        return out
    }

    /// `[📸N…]`, `[selected: "…"…]`, `[copied: "…"…]`, `[chrome-selection-N: …]`,
    /// `[🎦N…]` — the tokens `ShotMarker.Token` writes into the words.
    private static let tokenPattern = try? NSRegularExpression(
        pattern: #"\[(?:📸(\d+)[^\]\n]*|(?:selected|copied): "[\s\S]*?"(?: from app [^\]\n]*)?|chrome-selection-\d+:[^\]\n]*|🎦\d+[^\]\n]*)\]"#)

    /// The shot numbers whose token is in `text` and which have a picture to draw.
    private func inlineShotNumbers(in text: String) -> [Int] {
        inlineShotTokens(in: text).map(\.n)
    }

    /// The same, with each one's token as written.
    private func inlineShotTokens(in text: String) -> [(n: Int, raw: String)] {
        guard let regex = Self.tokenPattern, !promptInlineShots.isEmpty else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { m in
            guard let r = Range(m.range(at: 1), in: text), let n = Int(text[r]),
                  promptInlineShots[n] != nil, let all = Range(m.range, in: text) else { return nil }
            return (n, String(text[all]))
        }
    }

    /// A `[📸N…]` that is a whole frame — not a ✂️ cut, not a 📋 copied image.
    private static func isWholeScreen(_ token: String) -> Bool {
        !token.contains("✂️") && !token.contains("📋")
    }

    /// **Every whole screen on the panel is 📸0's size** (2026-10-25, Victor:
    /// *"the initial screenshot … should have the same width as the screenshots
    /// of cropped areas"*): `contextShotHeight` tall, never wider than `width`.
    private static func screenPictureSize(_ image: NSSize, width: CGFloat) -> NSSize {
        let scale = min(contextShotHeight / image.height, width / image.width)
        return NSSize(width: (image.width * scale).rounded(), height: (image.height * scale).rounded())
    }

    /// Never taller than this, so a full-screen frame does not push the buttons off.
    /// A copied image, or a cut whose screen is not on disk; a whole screen is
    /// `screenPictureSize`, a cut beside its screen is that screen's height.
    private static let inlineShotMaxHeight: CGFloat = 220
    /// Never wider than this share of the panel (2026-10-07, Victor: *"make the
    /// width of any inserted picture never exceed thirty percent of that panel"*).
    private static let inlineShotMaxWidthShare: CGFloat = 0.30

    /// **The words as the agent will read them, with what they point at drawn
    /// in place** (2026-10-07, Victor: *"if a picture is inserted in text, make
    /// sure that there is a paragraph of text which then ends and the picture
    /// … interrupts the paragraph … left aligned and then more text … And the
    /// same for selections and for drags. Make them visible in the panel so that
    /// I can visually check the quality of your annotation"*).
    ///
    /// - A `[📸N…]` token with a picture ends the paragraph: the picture alone,
    ///   left-aligned, no caption (none for a ✂️ area since 2026-10-20, none for
    ///   any picture since 2026-10-24), then the words carry on in a new paragraph.
    /// - A highlight (`[selected: …]`), a copy (`[copied: …]`, 2026-10-17) and a
    ///   picked element (`[chrome-selection-N: …]`) are their own indented
    ///   paragraph, in the token colour.
    /// - Every other token is coloured where it stands.
    ///
    /// The other tokens are kept verbatim — the panel is where he checks *where*
    /// the relay put each thing; a picture says it by standing there.
    private func richPrompt(_ text: String, width: CGFloat) -> NSAttributedString {
        promptAnimates = false
        let out = NSMutableAttributedString()
        let body: [NSAttributedString.Key: Any] = [.font: promptFont, .foregroundColor: NSColor.labelColor]
        let tokenFont = NSFont.monospacedSystemFont(ofSize: promptFont.pointSize * 0.7, weight: .medium)
        let token: [NSAttributedString.Key: Any] = [.font: tokenFont, .foregroundColor: NSColor.systemTeal]
        let block = NSMutableParagraphStyle()
        // Flush with the words, like the highlight's quote (2026-10-23); 14 before.
        block.firstLineHeadIndent = 0
        block.headIndent = 0
        block.paragraphSpacing = 4
        block.paragraphSpacingBefore = 4
        let picture = NSMutableParagraphStyle()
        picture.paragraphSpacing = 6

        guard let regex = Self.tokenPattern else { return NSAttributedString(string: text, attributes: body) }
        /// Ends the paragraph in progress — no trailing blanks, one newline.
        func breakParagraph() {
            while let last = out.string.last, last == " " || last == "\t" {
                out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1))
            }
            if out.length > 0, out.string.last != "\n" { out.append(NSAttributedString(string: "\n", attributes: body)) }
        }
        var cursor = text.startIndex
        var startParagraph = false
        for m in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(m.range, in: text) else { continue }
            var words = String(text[cursor..<range.lowerBound])
            if startParagraph { words = String(words.drop(while: { $0 == " " || $0 == "\t" })) }
            out.append(NSAttributedString(string: words, attributes: body))
            startParagraph = false
            cursor = range.upperBound
            let raw = String(text[range])
            let shot = Range(m.range(at: 1), in: text).flatMap { Int(text[$0]) }
            if let n = shot, let path = promptInlineShots[n], let image = NSImage(contentsOfFile: path),
               image.size.width > 0, image.size.height > 0 {
                breakParagraph()
                // No caption over any picture (2026-10-24, Victor: *"în prompt
                // preview nu vreau să mai pun între paranteze pătrate numărul
                // pozei"* — *"am văzut ceva gen [📸1"*); a ✂️ area had none since
                // 2026-10-20. The picture is the token; the agent's words keep it.
                let whole = Self.isWholeScreen(raw)
                let scale = min(1, width * Self.inlineShotMaxWidthShare / image.size.width, Self.inlineShotMaxHeight / image.size.height)
                var size = whole ? Self.screenPictureSize(image.size, width: width)
                    : NSSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
                var drawn = image
                // The pointer is a yellow dot on the frame, not pixels in its
                // caption (2026-10-17). Only a whole frame's picture is what the
                // fraction was measured on — never a ✂️ cut (the token says no
                // `🖱️` any more since 2026-10-21; `promptPointers` skips areas too).
                if !raw.contains("✂️"), let at = promptPointers[n] {
                    drawn = Self.pointerDot(on: image, at: at, size: size)
                }
                // A ✂️ area: the whole screen it was cut from, after it on the
                // same line — greyed outside the box, the box ringed red (and a
                // move's destination green, the arrow white) — and two lines from
                // the cut's corners to the red box. One picture, so the lines can
                // cross from one to the other. `AreaContext`.
                if let context = areaContext(shot: n, token: raw, width: width) {
                    // The cut zoomed to its screen's height, never taller
                    // (2026-10-25, Victor: *"the zoomed cropped area … should
                    // never be taller than the screenshot itself … zoomed in as
                    // large as the height of the screen"*); narrower only when
                    // the line has no room left for it.
                    let room = max(1, width - context.image.size.width - AreaContext.calloutGap)
                    let zoom = min(context.image.size.height / image.size.height, room / image.size.width)
                    size = NSSize(width: (image.size.width * zoom).rounded(), height: (image.size.height * zoom).rounded())
                    drawn = AreaContext.callout(cut: image, cutSize: size, screen: context.image, box: context.box)
                } else if let gif = AnimatedCopy.gif(beside: path),
                          let film = AnimatedCopy.picture(gif: gif, size: size) {
                    // A copied GIF: the same frame and corners, the picture moving.
                    drawn = AreaContext.framed(film, size: size)
                    drawn.cacheMode = .never
                    promptAnimates = true
                } else {
                    drawn = AreaContext.framed(drawn, size: size)
                }
                let attachment = NSTextAttachment()
                attachment.image = drawn
                attachment.bounds = NSRect(origin: .zero, size: drawn === image ? size : drawn.size)
                let pic = NSMutableAttributedString(attachment: attachment)
                pic.append(NSAttributedString(string: "\n", attributes: body))
                pic.addAttribute(.paragraphStyle, value: picture, range: NSRange(location: 0, length: pic.length))
                out.append(pic)
                startParagraph = true
            } else if let quote = Self.selectionQuote(raw) {
                breakParagraph()
                out.append(quotedSelection(quote.text, app: quote.app, copied: quote.copied))
                startParagraph = true
            } else if raw.hasPrefix("[copied:") || raw.hasPrefix("[chrome-selection-") {
                breakParagraph()
                var attrs = token
                attrs[.paragraphStyle] = block
                out.append(NSAttributedString(string: raw + "\n", attributes: attrs))
                startParagraph = true
            } else {
                out.append(NSAttributedString(string: Self.withoutPointer(raw), attributes: token))
            }
        }
        var tail = String(text[cursor...])
        if startParagraph { tail = String(tail.drop(while: { $0 == " " || $0 == "\t" })) }
        out.append(NSAttributedString(string: tail, attributes: body))
        // A token as the last thing leaves a newline under it: one empty line of panel.
        while out.string.last == "\n" { out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1)) }
        return out
    }

    /// The highlighted (or copied) text and its app out of a `[selected: "…" from
    /// app X]` / `[copied: "…" from app X]` token — nil for any other token.
    static func selectionQuote(_ token: String) -> (text: String, app: String?, copied: Bool)? {
        let whole = NSRange(token.startIndex..., in: token)
        guard let m = selectionPattern?.firstMatch(in: token, range: whole),
              let kind = Range(m.range(at: 1), in: token),
              let text = Range(m.range(at: 2), in: token) else { return nil }
        return (String(token[text]), Range(m.range(at: 3), in: token).map { String(token[$0]) },
                token[kind] == "copied")
    }
    private static let selectionPattern = try? NSRegularExpression(
        pattern: #"^\[(selected|copied): "([\s\S]*)"(?: from app ([^\]\n]*))?\]$"#)

    /// **A highlight reads as a quote, not as a token** (2026-10-19, Victor: *"the
    /// selected text should be without selected in a square bracket, same font size
    /// as the rest, grayed out italic and prefixed by a double quote that reads like
    /// a quote … and a bit indented to the right"*). `“` then the words, in
    /// `promptFont`'s italic and secondary ink, flush with the words since
    /// 2026-10-23, the wrapped lines hanging under the words rather than under the mark; the app
    /// trails as the quote's attribution. Panel only: the agent's words keep the token.
    ///
    /// **A copy leads with 📋, not `“`** (2026-10-23, Victor: *"atunci când iei
    /// clipboard-ul nu afișa citat … să fie iconița de clipboard … left most. Iar
    /// dacă iei selecție … lasă citat ca până acum"*) — the same italic paragraph,
    /// the clipboard drawn where the quote mark stands; `[copied:]` was a teal
    /// token until then.
    private func quotedSelection(_ text: String, app: String?, copied: Bool = false) -> NSAttributedString {
        let italic = NSFontManager.shared.convert(promptFont, toHaveTrait: .italicFontMask)
        let attrs: [NSAttributedString.Key: Any] = [.font: italic, .foregroundColor: NSColor.secondaryLabelColor]
        let out = NSMutableAttributedString()
        if copied {
            out.append(Self.inline(Glyphs.emoji("📋", ink: ceil(promptFont.pointSize * 1.2)), font: italic))
            out.append(NSAttributedString(string: " ", attributes: attrs))
        } else {
            out.append(NSAttributedString(string: "“ ", attributes: attrs))
        }
        let style = NSMutableParagraphStyle()
        // Flush with the words (2026-10-23, Victor: *"aliniază frumos … nu lăsa
        // spațiu gol în fața lui"*) — indented 28 until then; the wrap still
        // hangs under the words, not under the mark.
        style.firstLineHeadIndent = 0
        style.headIndent = ceil(out.size().width)
        style.paragraphSpacing = 4
        style.paragraphSpacingBefore = 4
        var line = text
        if let app, !app.isEmpty { line += " — \(app)" }
        out.append(NSAttributedString(string: line + "\n", attributes: attrs))
        out.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: out.length))
        return out
    }

    /// The whole-screen thumbnail for a ✂️ token, at 📸0's size like every screen in
    /// the words, and the red box in its points — nil for a token that is not
    /// an area or a frame not on disk.
    private func areaContext(shot n: Int, token: String, width: CGFloat) -> (image: NSImage, box: CGRect)? {
        guard let frame = promptInlineFrames[n], let corners = AreaContext.corners(in: token),
              let image = NSImage(contentsOfFile: frame.path), image.size.width > 0, image.size.height > 0
        else { return nil }
        let size = Self.screenPictureSize(image.size, width: width)
        return (AreaContext.image(frame: image, pixels: frame.pixels, box: corners.box,
                                  movedTo: corners.movedTo, size: size),
                AreaContext.scaled(corners.box, pixels: frame.pixels, width: size.width))
    }

    /// A token as the panel shows it: `🖱️@1204:388` cut out (2026-10-17, Victor:
    /// *"pună o bulină galbenă pe captura ecranului acolo unde era mouse, în loc
    /// să îmi arate mouse cu pixel"*) — the dot on the picture says where, and
    /// two numbers in a frame's pixels said it to nobody. The agent's words keep
    /// them.
    static func withoutPointer(_ token: String) -> String {
        token.replacingOccurrences(of: #"🖱️?@\d+:\d+"#, with: "", options: .regularExpression)
    }

    /// `image` at `size` with a yellow dot where the pointer was — `at` is a
    /// fraction of the frame, top-left origin. Ringed dark so it still shows on
    /// a yellow or white screen. Drawn on the panel only: the JPEGs the agent
    /// reads stay clean.
    static func pointerDot(on image: NSImage, at: CGPoint, size: NSSize) -> NSImage {
        NSImage(size: size, flipped: true) { rect in
            image.draw(in: rect, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
            let r = max(4, min(rect.width, rect.height) * 0.05)
            let c = CGPoint(x: at.x * rect.width, y: at.y * rect.height)
            let dot = NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
            NSColor.systemYellow.setFill()
            dot.fill()
            dot.lineWidth = 1.25
            NSColor.black.withAlphaComponent(0.6).setStroke()
            dot.stroke()
            return true
        }
    }

    /// **A copied GIF that landed after its still was filed**
    /// (`AnimatedCopy.upgrade`): a panel already showing that picture lays out
    /// again, so the same picture starts to move. Main queue.
    func gifArrived(beside picture: String) {
        let gif = AnimatedCopy.gifPath(beside: picture)
        guard sentPrompt != nil,
              promptInlineShots.values.contains(where: { AnimatedCopy.gifPath(beside: $0) == gif })
                || promptShots.contains(where: { AnimatedCopy.gifPath(beside: $0.path) == gif }) else { return }
        layoutContent()
    }

    /// Repaints the words at `AnimatedCopy.tick` while a GIF is in them; a
    /// repaint, never a relayout.
    private func syncGIFTicker() {
        guard promptAnimates != (gifTicker != nil) else { return }
        guard promptAnimates else {
            gifTicker?.invalidate()
            gifTicker = nil
            return
        }
        let timer = Timer(timeInterval: AnimatedCopy.tick, repeats: true) { [weak self] _ in
            self?.promptLabel.needsDisplay = true
        }
        RunLoop.main.add(timer, forMode: .common)
        gifTicker = timer
    }

    private func layoutShots(width: CGFloat) -> CGFloat {
        shotViews.forEach { $0.removeFromSuperview() }
        shotViews = []

        let height = Self.shotThumbHeight
        var x: CGFloat = 0
        for shot in stripShots.reversed() {
            guard let image = NSImage(contentsOfFile: shot.path), image.size.height > 0 else { continue }
            let w = (image.size.width / image.size.height * height).rounded()
            guard x + w <= width else { break }
            let view = NSImageView(frame: NSRect(x: 0, y: 0, width: w, height: height))
            view.image = image
            if let n = shot.number, let at = promptPointers[n] {
                view.image = Self.pointerDot(on: image, at: at, size: NSSize(width: w, height: height))
            } else if shot.film == nil, let gif = AnimatedCopy.gif(beside: shot.path),
                      let film = NSImage(contentsOfFile: gif) {
                // A copied GIF plays in the strip too (`AnimatedCopy`).
                view.image = film
                view.animates = true
            }
            view.imageScaling = .scaleProportionallyUpOrDown
            view.wantsLayer = true
            view.layer?.cornerRadius = 4
            view.layer?.masksToBounds = true
            view.layer?.borderWidth = 1
            view.layer?.borderColor = NSColor.secondaryLabelColor.withAlphaComponent(0.35).cgColor
            if let film = shot.film {
                // A film reads as a film by its red rim and the ● + length on
                // it, where a screenshot carries its m:ss.
                view.layer?.borderColor = NSColor.systemRed.cgColor
                let badge = Self.filmBadge(film.seconds, frames: film.frames)
                badge.frame.origin = NSPoint(x: Self.stampInset, y: Self.stampInset)
                view.addSubview(badge)
            } else if let badge = Self.stampBadge(shot.stamp) {
                // Bottom-left, a hair in from the corner — the corner the eye
                // arrives at reading the strip left to right, and the one edge of
                // a screenshot of Victor's desktop that is reliably empty.
                badge.frame.origin = NSPoint(x: Self.stampInset,
                                             y: Self.stampInset)
                view.addSubview(badge)
            }
            shotViews.append(view)
            x += w + Self.shotThumbGap
        }
        guard !shotViews.isEmpty else { return 0 }

        // Built newest-first so the ones that fit are the newest; drawn oldest
        // first, because that is the order they were taken in and the order the
        // stamps on them climb.
        var cursor: CGFloat = 0
        for view in shotViews.reversed() {
            view.frame.origin = NSPoint(x: cursor, y: 0)
            shotsRow.addSubview(view)
            cursor += view.frame.width + Self.shotThumbGap
        }
        shotsRow.frame.size = NSSize(width: width, height: height)
        return height
    }

    /// Was 54. The strip is the receipt now that the count above it is gone, so
    /// it is worth the extra fifth of a row.
    private static let shotThumbHeight: CGFloat = 65
    private static let shotThumbGap: CGFloat = 6

    /// A dark pill with the m:ss in it, to be dropped into a thumbnail's corner.
    /// Nil for the context shot, whose stamp is empty.
    ///
    /// **A pill, not bare text over the picture.** What is behind it is a
    /// screenshot — a terminal, a white page, a Figma canvas — so there is no
    /// colour that is legible against all of them. Text over a solid ground is,
    /// and at this size the ground costs about thirty pixels of the frame.
    ///
    /// The label sits in a container rather than being the pill itself:
    /// `NSTextField` puts a single line where its cell decides, not on the box's
    /// midline, and a stamp a point high in its own pill reads as broken.
    private static func stampBadge(_ stamp: String) -> NSView? {
        guard !stamp.isEmpty else { return nil }
        let label = NSTextField(labelWithString: stamp)
        // Monospaced digits: the strip is read as a column of times, and
        // proportional digits make `1:11` and `2:07` different lengths.
        label.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold)
        label.textColor = .white
        label.sizeToFit()
        let size = NSSize(width: ceil(label.frame.width) + stampPadX * 2,
                          height: ceil(label.frame.height) + stampPadY * 2)
        let pill = NSView(frame: NSRect(origin: .zero, size: size))
        pill.wantsLayer = true
        pill.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.62).cgColor
        pill.layer?.cornerRadius = 3
        label.frame.origin = NSPoint(x: stampPadX,
                                     y: ((size.height - label.frame.height) / 2).rounded())
        pill.addSubview(label)
        return pill
    }

    /// The film's pill: a red ● and its length over its frame count
    /// (`3.2s / 16 frames`), on the same dark ground as a screenshot's m:ss so
    /// the two read as one family. The count joined the length on 2026-10-20
    /// (Victor: *"the video should display the length slash the number of
    /// frames … and then say frames"*).
    static func filmBadgeText(_ seconds: TimeInterval, frames: Int) -> String {
        String(format: "%.1fs / %d frames", seconds, frames)
    }

    private static func filmBadge(_ seconds: TimeInterval, frames: Int) -> NSView {
        let label = NSTextField(labelWithString: filmBadgeText(seconds, frames: frames))
        // 9 pt, a point under the m:ss: the longer text still fits a 65 pt-high
        // poster of the Retina display (100 pt wide) with the dot beside it.
        label.font = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .semibold)
        label.textColor = .white
        label.sizeToFit()
        let dot: CGFloat = 7
        let size = NSSize(width: stampPadX + dot + 3 + ceil(label.frame.width) + stampPadX,
                          height: ceil(label.frame.height) + stampPadY * 2)
        let pill = NSView(frame: NSRect(origin: .zero, size: size))
        pill.wantsLayer = true
        pill.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.62).cgColor
        pill.layer?.cornerRadius = 3
        let red = NSView(frame: NSRect(x: stampPadX, y: ((size.height - dot) / 2).rounded(),
                                       width: dot, height: dot))
        red.wantsLayer = true
        red.layer?.backgroundColor = NSColor.systemRed.cgColor
        red.layer?.cornerRadius = dot / 2
        pill.addSubview(red)
        label.frame.origin = NSPoint(x: stampPadX + dot + 3,
                                     y: ((size.height - label.frame.height) / 2).rounded())
        pill.addSubview(label)
        return pill
    }

    private static let stampPadX: CGFloat = 4
    private static let stampPadY: CGFloat = 1
    private static let stampInset: CGFloat = 3

    /// At rest there is no window — only the text. A blurred, rounded, shadowed
    /// panel riding along beside the cursor all day is a window following him
    /// around; the same words with nothing behind them are a label on his work.
    /// The panel comes back the moment there is something to *contain*: a
    /// dictation, a prompt, a warning.
    private func refreshChrome() {
        // **Bare is not the same question as anchored any more.** Anchored is
        // *where* the overlay is; bare is whether it draws a window around the
        // words. The chip at rest is bare — a label on his work. A flash is a
        // sentence he has to read once, often over a busy screen, so it keeps
        // the blur and the shadow while riding the pointer like everything else.
        // **A bare flash is still bare.** `dictation cancelled` is a word
        // replacing a word — it lands in the row `Listening…` just left, beside
        // the pointer — and wrapping a blurred, shadowed, rounded window around
        // it for a second and a half made the chip *become a panel* and go back,
        // which reads as something opening rather than as a state changing.
        //
        // **And since 2026-09-02 that is true of every flash**, not only the one
        // that asked for it: `anchored` is now the whole test. Victor's rule —
        // *"toate tooltip-urile din jurul mouse-ului… niciunul nu mai trebuie să
        // aibă border în jur"* — and the argument that won it for the cancel
        // notice never had anything to do with *which* message it was. Anything
        // beside the pointer is a label on his work; a blurred rounded rectangle
        // there is a window opening on top of it, and it opened and closed for
        // every `⚠️`, every `🎙️ sent + 2 📸`, every bind receipt, dozens of times
        // a day, over the thing he was reading.
        //
        // What paid for the surface was legibility, and that bill is already
        // settled below: bare means white text with a halo, which is what makes a
        // row readable over a dark terminal *and* a white page without anything
        // drawn behind it.
        //
        // `bare:` is gone from `flash(_:duration:)` with this: it was the one
        // caller's way of asking for what everything now gets, and a parameter
        // whose only value is the default is a question nobody is being asked.
        let bare = anchored
        root.blur?.isHidden = bare
        root.layer?.cornerRadius = bare ? 0 : 14
        if panel.hasShadow != !bare {
            panel.hasShadow = !bare
            panel.invalidateShadow()
        }
        // Enforced here and not only on hover: leaving a panel state while the
        // cursor happens to be over the overlay would otherwise strand a ✕ on the
        // chip, since nothing re-enters `setHovering` on the way out.
        // **Never on the chip, in any state.** It was `bare || !hovering`, so a
        // flash — which rides the pointer like everything else anchored — put a ✕
        // beside the cursor for the length of its message. There is nothing to
        // press there: the thing moves with the hand reaching for it, which is the
        // same argument that has always kept a ✕ off the idle chip. The panel is
        // parked in a corner and holds still, so it keeps its own.
        closeButton.isHidden = anchored || !hovering

        // White glyphs need something to separate them from a white page. A
        // *layer* shadow, since the string-attribute route doesn't render here.
        titleLabel.wantsLayer = true
        recordInfo.wantsLayer = true
        engineInfo.wantsLayer = true
        // The minutes are a label of their own on the engine row, so they need
        // the halo on their own account — they are not a run inside `engineInfo`.
        elapsedLabel.wantsLayer = true
        shotGlyph.wantsLayer = true
        selectionLabel.wantsLayer = true
        // The mark is its own label now, in the icon column, so it needs the
        // halo on its own account — it used to inherit it as a run inside the
        // text label.
        selectionGlyph.wantsLayer = true
        filmInfo.wantsLayer = true
        filmGlyph.wantsLayer = true
        kamikazeInfo.wantsLayer = true
        kamikazeGlyph.wantsLayer = true
        modelInfo.wantsLayer = true
        modelGlyph.wantsLayer = true
        interruptInfo.wantsLayer = true
        interruptGlyph.wantsLayer = true
        pasteInfo.wantsLayer = true
        pasteGlyph.wantsLayer = true
        localNowInfo.wantsLayer = true
        localNowGlyph.wantsLayer = true
        readyInfo.wantsLayer = true
        readyGlyph.wantsLayer = true
        // The flash row joins them whenever it is drawn bare — with no blur under
        // it, `labelColor` is the same invisible dark grey the selection row was.
        hintLabel.wantsLayer = true
        if bare {
            hintLabel.shadow = Self.halo()
            titleLabel.shadow = Self.halo()
            // Same reasoning as the title, and the recording row now spends its
            // whole life on the chip, over his editor rather than over the blur.
            recordInfo.shadow = Self.halo()
            recordInfo.textColor = .white
            // **The recording row, added the moment it existed** (2026-09-18) —
            // and it was invisible on its first photograph for exactly the reason
            // the two notes below this block describe, which is the third time
            // this list has cost a row. `Recording 0:04` was drawn in
            // `secondaryLabelColor` on a bare chip: the 🎬 showed and the words
            // did not, so the state looked like a feature that had half worked.
            filmInfo.shadow = Self.halo()
            filmInfo.textColor = .white
            filmGlyph.shadow = Self.halo()
            kamikazeInfo.shadow = Self.halo()
            kamikazeInfo.textColor = .white
            kamikazeGlyph.shadow = Self.halo()
            modelInfo.shadow = Self.halo()
            modelInfo.textColor = .white
            modelGlyph.shadow = Self.halo()
            interruptInfo.shadow = Self.halo()
            interruptInfo.textColor = .white
            interruptGlyph.shadow = Self.halo()
            pasteInfo.shadow = Self.halo()
            pasteInfo.textColor = .white
            pasteGlyph.shadow = Self.halo()
            localNowInfo.shadow = Self.halo()
            localNowInfo.textColor = .white
            localNowGlyph.shadow = Self.halo()
            readyInfo.shadow = Self.halo()
            readyInfo.textColor = .white
            readyGlyph.shadow = Self.halo()
            engineInfo.shadow = Self.halo()
            engineInfo.textColor = .white
            elapsedLabel.shadow = Self.halo()
            elapsedLabel.textColor = .white
            // **The one row that was left out, and it read as the feature not
            // working.** Every other row was turned white for the bare chip and
            // this one kept `secondaryLabelColor` — a half-transparent dark grey
            // with no halo, i.e. invisible on the dark terminals and editors the
            // chip spends its life over. So a highlight *was* being carried and
            // *was* on the row, and Victor could not see it: it looked exactly
            // like a shutter that had failed to read the selection.
            selectionLabel.shadow = Self.halo()
            selectionLabel.textColor = .white
            selectionGlyph.shadow = Self.halo()
            applySelectionText()
            // **The same row the selection was, and left out for the same
            // reason.** `preparing`, `transcribing…` and the mouse hints all
            // live here, and they kept `secondaryLabelColor` on a chip that
            // spends its life over dark terminals — half-transparent dark grey
            // with no halo, i.e. exactly the "I cannot see it" Victor reported.
            for hint in hintRows {
                hint.label.wantsLayer = true
                hint.label.shadow = Self.halo()
                hint.label.textColor = .white
            }
        } else {
            // **The halo stays on the panel since its surface went to 40 %**
            // (2026-11-05): white over a white page is what the chip's halo was
            // for, and that page now shows through. Measured: the surface comes
            // out at alpha 102/255, so over white the ground is about 204 grey.
            for hint in hintRows {
                hint.label.shadow = Self.halo()
                hint.label.textColor = .secondaryLabelColor
            }
            hintLabel.shadow = Self.halo()
            titleLabel.shadow = Self.halo()
            promptLabel.wantsLayer = true
            promptLabel.shadow = Self.halo()
            heardLabel.wantsLayer = true
            heardLabel.shadow = Self.halo()
            recordInfo.shadow = nil
            recordInfo.textColor = .secondaryLabelColor
            kamikazeInfo.shadow = nil
            kamikazeInfo.textColor = .secondaryLabelColor
            kamikazeGlyph.shadow = nil
            modelInfo.shadow = nil
            modelInfo.textColor = .secondaryLabelColor
            modelGlyph.shadow = nil
            interruptInfo.shadow = nil
            interruptInfo.textColor = .secondaryLabelColor
            interruptGlyph.shadow = nil
            pasteInfo.shadow = nil
            pasteInfo.textColor = .secondaryLabelColor
            pasteGlyph.shadow = nil
            localNowInfo.shadow = nil
            localNowInfo.textColor = .secondaryLabelColor
            localNowGlyph.shadow = nil
            readyInfo.shadow = nil
            readyInfo.textColor = .secondaryLabelColor
            readyGlyph.shadow = nil
            engineInfo.shadow = nil
            engineInfo.textColor = .secondaryLabelColor
            elapsedLabel.shadow = nil
            elapsedLabel.textColor = .secondaryLabelColor
            selectionLabel.shadow = Self.halo()
            selectionLabel.textColor = .secondaryLabelColor
            selectionGlyph.shadow = nil
            applySelectionText()
        }
        // Last, and after both branches: the ramp is a *modifier* of whichever
        // colour this row was just given, not a third case beside them. The wait
        // is the same ramp on the same terms, and it reads its lit ink off the
        // label this method has just set — so it is rebuilt here too, or the bar
        // keeps the colours of the shape the chip was a moment ago.
        applyEngineText()
        if transcribing { transcribeLabel.attributedStringValue = transcribeString }
    }

    /// **`Listening...` is the progress bar** — the word fills a character at a
    /// time, left to right, dim to lit, and it is full when the last dot lights.
    ///
    /// It was one continuous fade of the whole row for an afternoon, and Victor
    /// threw it out on the only test that matters: *"nu e suficient de vizibilă…
    /// așa fade, nu înțeleg când e aprins complet"*. He is right, and the reason
    /// is that a fade has **no landmark in it**. Brightness is judged against
    /// what is beside it, and this row spends its life over a terminal, an
    /// editor, a photograph — so "is it fully lit yet?" is a question about a
    /// grey he cannot compare to anything, asked mid-sentence, in peripheral
    /// vision. Twelve characters filling one after another turn the same number
    /// into a **count**: it is done when there are no dim letters left, which is
    /// a fact about the row itself and needs nothing to compare against.
    ///
    /// It is also why the tail is `...` and not `…` — see `listeningWord`.
    ///
    /// **Binary per character, not a per-character fade.** A smooth gradient
    /// across the letters would be the same complaint again, in twelve places.
    ///
    /// **Colour and not opacity.** Dimming the layer would take the halo with
    /// it, and the halo is the only thing that keeps a white row legible over a
    /// white page (see `refreshChrome`) — the unlit end would have been
    /// invisible on exactly the backgrounds the halo exists for. The ink
    /// changes; the outline drawn around it does not.
    ///
    /// **Built, never assigned** — the rule `applySelectionText` is written
    /// under, for its reason: an attributed string outranks `textColor`, so
    /// `refreshChrome`'s white-with-a-halo switch would do nothing to a row
    /// that had one assigned behind its back. The lit ink is read *off* the
    /// label, so this stays correct in both of the row's homes without knowing
    /// which one it is in.
    private func applyEngineText() {
        // The wake's row is a bar of its own, off the decode's clock (`wakeWarmth`).
        let warmth = wakePhrase != nil ? wakeWarmth : (warmthPinned ?? listenWarmth)
        let lit = engineInfo.textColor ?? (anchored ? .white : .secondaryLabelColor)
        // Opaque grey on the chip rather than a faded white: alpha over an
        // unknown backdrop is the halo problem again, one step further in.
        let dim = anchored ? NSColor(calibratedWhite: 0.45, alpha: 1)
                           : lit.withAlphaComponent(0.30)

        let out = NSMutableAttributedString()
        // **The ✨ goes in as a picture, not as a character** — `Glyphs.emoji`
        // through `inline`, the way every other glyph that rides *between* words
        // on this chip does. A raw emoji inside an attributed string on a label
        // that carries a halo is the failure this file has warned about since
        // `applyTitleText`: the emoji draws and every other glyph comes out
        // fully transparent. It cost the spawn row its entire word for one
        // build — `🔴 ✨` and nothing else — and it is invisible in review,
        // because the *other* spawn state (a picked folder, wider chip) drew
        // correctly. Measured, not reasoned: `docs/states/spawn.png`.
        if spawnCollapsed, wakePhrase == nil, let mark = spawnMark {
            out.append(Self.inline(Self.markGlyph(mark, played: true), font: hintFont))
            out.append(NSAttributedString(string: " ", attributes: [.font: hintFont]))
        }

        // **`Listening...` is the progress bar** — the word fills a character at
        // a time, left to right, dim to lit, and it is full when the last dot
        // lights.
        //
        // It was one continuous fade of the whole row for an afternoon, and
        // Victor threw it out on the only test that matters: *"nu e suficient
        // de vizibilă… așa fade, nu înțeleg când e aprins complet"*. He is
        // right, and the reason is that a fade has **no landmark in it**.
        // Brightness is judged against what is beside it, and this row spends
        // its life over a terminal, an editor, a photograph — so "is it fully
        // lit yet?" is a question about a grey he cannot compare to anything,
        // asked mid-sentence, in peripheral vision. Twelve characters filling
        // one after another turn the same number into a **count**: it is done
        // when there are no dim letters left, which is a fact about the row
        // itself and needs nothing to compare against.
        //
        // It is also why the tail is `...` and not `…` — see `listeningWord`.
        //
        // **Binary per character, not a per-character fade.** A smooth gradient
        // across the letters would be the same complaint again, in twelve
        // places.
        //
        // **Colour and not opacity.** Dimming the layer would take the halo with
        // it, and the halo is the only thing that keeps a white row legible over
        // a white page (see `refreshChrome`) — the unlit end would have been
        // invisible on exactly the backgrounds the halo exists for. The ink
        // changes; the outline drawn around it does not.
        //
        // **Built, never assigned** — the rule `applySelectionText` is written
        // under, for its reason: an attributed string outranks `textColor`, so
        // `refreshChrome`'s white-with-a-halo switch would do nothing to a row
        // that had one assigned behind its back. The lit ink is read *off* the
        // label, so this stays correct in both of the row's homes without
        // knowing which one it is in.
        let word = Array(listeningWord)
        let steps = Int((CGFloat(word.count) * warmth).rounded())
        for (i, ch) in word.enumerated() {
            // **A glyph in the word goes in as a picture** — the rule the ✨
            // above is written under, applied to the microphone the mark has
            // carried since 2026-09-19. A colour emoji as a *character* in this
            // string is the failure this file has been warning about since
            // `applyTitleText`, and it showed up here as a row cut off after the
            // glyph. It is also unmeasurable: `Glyphs.emoji` trims to the ink
            // and returns a square of exactly `iconInk`, so the width the layout
            // asks for and the width that draws are the same number.
            //
            // **The device is always lit, never dimmed.** The bar is a count of
            // letters that have filled; an emoji has no unlit state that reads as
            // *not yet*, and dimming it by alpha is the halo problem again (`dim`
            // is an opaque grey for exactly that reason). The device stays
            // readable through the whole ramp, which is the one thing on this row
            // that is a fact rather than a forecast.
            //
            // **The recogniser's logo fills with the bar** (2026-10-01, Victor:
            // *"iconița Wispr-ului să fie și ea gri și apoi să se aprindă"*). It
            // is a line drawing in the row's own ink (`Glyphs.engine`), so it has
            // the letters' unlit state for free — the same opaque `dim`, no alpha.
            // The 💻 is a colour emoji with no ink to take, so it does dim by
            // alpha (2026-10-07, Victor asked for it to fill like Wispr's).
            //
            // **The `→` before the recogniser is a letter, not a picture**
            // (2026-09-24): it is typography, part of the sentence, and fills
            // with the bar like the words round it.
            guard ch.isASCII || ch == "→" || ch == Glyphs.loraMark || ch == Glyphs.dotsGap else {
                out.append(Self.inline(Self.wordGlyph(ch, ink: i < steps ? lit : dim, lit: i < steps), font: hintFont))
                continue
            }
            out.append(NSAttributedString(string: String(ch),
                                          attributes: [.font: hintFont,
                                                       .foregroundColor: i < steps ? lit : dim]))
        }
        engineInfo.attributedStringValue = out
        warmthLit = steps
        placeListenExtras(after: out)
        placeQuestion(shown: spawnCollapsed && wakePhrase == nil && spawnMark == Self.questionMark && !Self.questionFrames.isEmpty)
    }

    /// **The ❓ in front of `Asking...` plays the film's loop** over the hole
    /// `markGlyph(played:)` leaves in the words. A layer animation, so the ink
    /// ticker that rewrites this row's string fifteen times a second never
    /// touches it and nothing relayouts per frame. It plays on a sublayer of
    /// its own (`questionLoop`), never on the image view's layer, whose contents
    /// AppKit owns. `RELAY_SHOOT` gets the still instead (the view's image,
    /// which `cacheDisplay` draws) — the catalogue photographs states.
    private func placeQuestion(shown: Bool) {
        questionView.isHidden = !shown
        guard shown else { questionLoop.removeAnimation(forKey: "loop"); return }
        let side = Self.iconInk
        questionView.frame = NSRect(x: engineInfo.frame.minX + Self.questionInset.x,
                                    y: ((engineRow.frame.height - side) / 2).rounded() + Self.questionInset.y,
                                    width: side, height: side)
        guard ProcessInfo.processInfo.environment["RELAY_SHOOT"] == nil, let host = questionView.layer else { return }
        if questionLoop.superlayer !== host {
            questionView.image = nil
            questionLoop.contentsGravity = .resizeAspect
            questionLoop.contents = Self.questionFrames.first
            host.addSublayer(questionLoop)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        questionLoop.frame = host.bounds
        questionLoop.contentsScale = questionView.window?.backingScaleFactor ?? 2
        CATransaction.commit()
        guard questionLoop.animation(forKey: "loop") == nil else { return }
        let loop = CAKeyframeAnimation(keyPath: "contents")
        loop.values = Self.questionFrames
        loop.calculationMode = .discrete
        loop.duration = 4
        loop.repeatCount = .infinity
        loop.isRemovedOnCompletion = false
        questionLoop.add(loop, forKey: "loop")
    }
    /// Where the hole sits in `engineInfo`: the label's text inset, measured
    /// against the still drawn in place on the states page.
    private static let questionInset = CGPoint(x: 2, y: 0)

    /// **An `HQ` tag pops out at the end of `Listening...` the moment it fills,
    /// and the minutes sit after it.**
    ///
    /// Victor's ask, 2026-09-08: *"când vorbesc suficient timp ca să ai content
    /// pentru o transcripție corectă, când se umple complet listening-ul, să
    /// apară o steluță la final, cu un mic efect de explozie mică … care
    /// compensează că am vorbit suficient de mult"* — and 2026-09-09, replacing
    /// the star with the tag: *"desenez un tag micuț care scrie HQ, de la High
    /// Quality"*.
    ///
    /// **The bar already said this and said it too quietly.** It is done when
    /// there are no dim characters left — which is a fact he has to *look* at the
    /// row to read, and the whole reason the bar exists is that he is looking
    /// somewhere else while he talks. A thing that **moves** is seen in
    /// peripheral vision when a thing that merely finished changing is not. The
    /// bar is the gauge; the tag is the notification.
    ///
    /// It also gives the row a state the last two steps could not distinguish
    /// from each other: at eleven of twelve characters the difference between
    /// *nearly* and *enough* is one full stop.
    ///
    /// **Placed after the text, measured off the string itself.** The label is
    /// laid out at the row's full remaining width and the words are flush left
    /// inside it, so the end of the text is the string's own width and not the
    /// label's frame. The minutes are placed off the badge for the same reason,
    /// and off the end of the text when there is no badge yet — a dictation is a
    /// minute old long after the bar filled, but the two are independent and
    /// nothing here may assume an order they arrive in.
    private func placeListenExtras(after text: NSAttributedString) {
        let show = listenBadgeShown
        defer { listenBadgeUp = show }
        var x = (engineInfo.frame.minX + ceil(text.size().width)).rounded()
        // The wash spans everything on the row, so it is placed last and off the
        // same edge the minutes end at.
        defer {
            listenContentRight = placeElapsed(at: x)
            placeOverrun()
        }
        guard show else {
            listenBadge.isHidden = true
            return
        }
        let ink = Self.hqBadge.size
        listenBadge.frame = NSRect(x: x + Self.listenBadgeGap,
                                  y: ((engineRow.frame.height - ink.height) / 2).rounded(),
                                  width: ink.width, height: ink.height)
        x = listenBadge.frame.maxX
        listenBadge.isHidden = false
        // **Only on the edge.** `applyEngineText` runs on every relayout and on
        // `refreshChrome`; a pop replayed each time would be a star flashing at
        // the corner of his eye for the rest of the sentence, which is the
        // opposite of a reward. `RELAY_SHOOT` is excluded for the reason the
        // oblique wipe is: the catalogue photographs states, and this is a
        // transition — the shot wants the star sitting there at rest.
        guard !listenBadgeUp, ProcessInfo.processInfo.environment["RELAY_SHOOT"] == nil,
              let layer = listenBadge.layer else { return }
        layer.removeAnimation(forKey: "pop")
        // **Nothing here touches `anchorPoint`, `position` or `frame`.** AppKit
        // owns a layer-backed view's geometry and drives it from the view's own
        // frame; the anchor is already the centre, which is what makes a scale
        // on `transform` grow out of the middle. Setting any of the three by
        // hand is how a view ends up displaced by half its size the first time
        // something else relayouts it.

        // **A pop, which is what a small explosion is at 16pt.** It arrives from
        // almost nothing, overshoots well past its size, undershoots, and
        // settles — the shape of something landing rather than something being
        // faded in. `CursorMarker`'s bloom is the app's other burst and is the
        // wrong one here: that mark's job is to get *out of the way*, so it
        // spreads and dies, while this one has to stay on the row for the rest
        // of the sentence.
        //
        // The quarter turn is `CursorMarker`'s trick and is here for its reason:
        // growing straight out is the one motion easiest to miss on a screen
        // that is already repainting, and a rotation is not. It runs *to* zero,
        // so nothing is left tilted — the star rests square.
        let pop = CAKeyframeAnimation(keyPath: "transform")
        pop.values = [0.15, 1.45, 0.85, 1.08, 1.0].enumerated().map { i, s in
            let turn = -CGFloat.pi / 2 * (1 - CGFloat(i) / 4)
            return NSValue(caTransform3D: CATransform3DRotate(
                CATransform3DMakeScale(s, s, 1), turn, 0, 0, 1))
        }
        pop.keyTimes = [0, 0.42, 0.66, 0.85, 1]
        pop.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeOut), count: 4)
        pop.duration = 0.42
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = 0.42 * 0.42
        let group = CAAnimationGroup()
        group.animations = [pop, fade]
        group.duration = pop.duration
        layer.add(group, forKey: "pop")
    }

    /// The minutes, after everything else on the row.
    ///
    /// `x` is the right edge of whatever precedes it — the badge if it is up, the
    /// last dot of `Listening...` if it is not.
    ///
    /// - Returns: the right edge of the row's content, which is this label when
    ///   it is up and `x` when it is not. The overrun wash spans to it.
    @discardableResult
    private func placeElapsed(at x: CGFloat) -> CGFloat {
        guard let text = elapsedText else {
            elapsedLabel.isHidden = true
            return x
        }
        elapsedLabel.stringValue = text
        elapsedLabel.sizeToFit()
        let h = ceil(elapsedLabel.intrinsicContentSize.height)
        elapsedLabel.frame = NSRect(x: x + Self.listenBadgeGap,
                                    y: ((engineRow.frame.height - h) / 2).rounded(),
                                    width: ceil(elapsedLabel.frame.width), height: h)
        elapsedLabel.isHidden = false
        return elapsedLabel.frame.maxX
    }

    /// **How far into the sentence the wash is**, or nil while there is nothing
    /// to warn about. Seconds rather than a fraction, because the two phases are
    /// measured from different marks and a single number would have to be
    /// rescaled at the boundary.
    private var overrunAge: TimeInterval? {
        if let pinned = overrunPinned { return pinned }
        guard listening, let since = overrunSince else { return nil }
        return Date().timeIntervalSince(since)
    }

    /// **The wash: grown for a minute, then blinking for a minute.**
    ///
    /// Growth is left to right over the whole row — the same direction
    /// `Listening...` fills in, so the two readings never fight each other — and
    /// it is width rather than colour for the reason the ramp is a count rather
    /// than a fade: a colour deepening over a terminal, an editor or a
    /// photograph is a judgement he has nothing to make against, while an edge
    /// crossing the words is a position on the row itself.
    ///
    /// The blink is opacity on a view of its own, so the words underneath never
    /// flicker: what pulses is the ground, and the sentence stays readable
    /// through the last minute — which is the minute he is most likely to still
    /// be talking into it.
    ///
    /// **Never calls `layoutContent`.** It is one frame and one alpha on a view
    /// no row's height or width is measured from, which is what lets it tick
    /// fifteen times a second under the same rule the ramp is written under.
    private func placeOverrun() {
        guard let age = overrunAge, age >= Self.overrunWarnAt,
              listening, engineText != nil, !engineRow.isHidden else {
            overrunWash.isHidden = true
            return
        }
        let grown = min(1, (age - Self.overrunWarnAt) / (Self.overrunBlinkAt - Self.overrunWarnAt))
        // A hair of bleed either side, so the wash reads as a highlight behind
        // the words and not as a box drawn around them.
        let bleed: CGFloat = 3
        let x = max(0, engineInfo.frame.minX - bleed)
        let full = max(0, listenContentRight + bleed - x)
        let h = max(0, engineRow.frame.height - 2)
        overrunWash.frame = NSRect(x: x, y: ((engineRow.frame.height - h) / 2).rounded(),
                                   width: (full * CGFloat(grown)).rounded(), height: h)
        // **Blinking is the second minute, and it is a breath rather than a
        // strobe** — a hard on/off beside the cursor is the kind of thing he
        // would turn off, and this one has to survive being looked at for sixty
        // seconds. A photographed frame takes the dim end, or the catalogue's
        // picture of the blink would be indistinguishable from the picture of
        // the full wash.
        if age >= Self.overrunBlinkAt {
            if overrunPinned != nil { overrunWash.alphaValue = 0.35 }
            else {
                let phase = (age - Self.overrunBlinkAt).truncatingRemainder(dividingBy: Self.overrunBlinkPeriod)
                let swing = (1 - cos(2 * .pi * phase / Self.overrunBlinkPeriod)) / 2
                overrunWash.alphaValue = 0.30 + 0.70 * CGFloat(swing)
            }
        } else {
            overrunWash.alphaValue = 1
        }
        overrunWash.isHidden = false
    }

    /// One breath a second, near enough — slow enough to read as a pulse rather
    /// than a fault light.
    private static let overrunBlinkPeriod: TimeInterval = 1.0

    /// **Armed at every dictation, ticking in none of them but the long ones.**
    ///
    /// A timer that fires once at eight minutes is the whole cost for an
    /// ordinary sentence; the fifteen-a-second loop starts only when there is
    /// something for it to move, and it stops with the dictation.
    private func startOverrun() {
        stopOverrun()
        guard overrunPinned == nil else { return placeOverrun() }
        overrunSince = Date()
        let arm = Timer(timeInterval: Self.overrunWarnAt, repeats: false) { [weak self] _ in
            self?.beginOverrunTicks()
        }
        // `.common`, for the ramp's reason: the chord that opens the microphone
        // is a held mouse button, i.e. a tracking loop.
        RunLoop.main.add(arm, forMode: .common)
        overrunArm = arm
    }

    private func beginOverrunTicks() {
        overrunArm = nil
        guard listening else { return }
        let tick = Timer(timeInterval: 1.0 / 15.0, repeats: true) { [weak self] tick in
            guard let self, self.listening else { return tick.invalidate() }
            self.placeOverrun()
        }
        RunLoop.main.add(tick, forMode: .common)
        overrunTick = tick
        placeOverrun()
    }

    private func stopOverrun() {
        overrunArm?.invalidate()
        overrunArm = nil
        overrunTick?.invalidate()
        overrunTick = nil
        overrunSince = nil
        overrunWash.isHidden = true
        overrunWash.alphaValue = 1
    }

    /// Freeze the overrun at a number of seconds into the sentence, for
    /// `OverlayStates` alone — the catalogue photographs a state in the
    /// millisecond it sets it up, and the two minutes this is about are the two
    /// no shot could otherwise wait for.
    func pinListenOverrun(_ seconds: Double?) {
        overrunPinned = seconds
        if seconds != nil {
            overrunArm?.invalidate()
            overrunArm = nil
            overrunTick?.invalidate()
            overrunTick = nil
        }
        layoutContent()
    }

    /// **One tick a second, and a relayout at most once a minute.**
    ///
    /// The ramp's timer cannot carry this: it stops the moment the bar fills
    /// (three voiced seconds in), which is before the first minute has passed in
    /// every dictation there has ever been. So this is a second clock, and it is
    /// written under the same rule — it must never reach `layoutContent` on an
    /// ordinary tick. The minute count is what it watches, so 59 ticks in 60 do
    /// nothing at all, and the one that does changes the row's width, which is
    /// exactly the case that has to go the long way round.
    private func startElapsed() {
        stopElapsed()
        guard elapsedPinned == nil else { return }
        listeningSince = Date()
        var shown = 0
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] tick in
            guard let self, let since = self.listeningSince else { return tick.invalidate() }
            let minutes = Int(Date().timeIntervalSince(since) / 60)
            guard minutes != shown else { return }
            shown = minutes
            self.layoutContent()
        }
        RunLoop.main.add(timer, forMode: .common)
        elapsedTimer = timer
    }

    private func stopElapsed() {
        elapsedTimer?.invalidate()
        elapsedTimer = nil
    }

    /// Freeze the minutes at a number, for `OverlayStates` alone — the catalogue
    /// shoots a state in the millisecond it sets it up, and no clock runs for it.
    func pinListenElapsed(_ minutes: Int?) {
        elapsedPinned = minutes
        if minutes != nil { stopElapsed() }
        layoutContent()
    }

    private static func halo() -> NSShadow {
        let halo = NSShadow()
        halo.shadowColor = NSColor.black.withAlphaComponent(0.9)
        halo.shadowBlurRadius = 3
        halo.shadowOffset = .zero
        return halo
    }

    private func singleLine(_ text: String) -> String {
        text.split(whereSeparator: { $0.isNewline || $0 == "\t" })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Title / opacity

    private func refreshTitle() {
        applyTitleText()
        // White on the chip — the one place a hardcoded colour is right. Every
        // other surface in this app sits on the overlay's own blur, which follows
        // the system appearance; the chip sits on his terminal, his editor, a
        // photograph. A dynamic `labelColor` resolves to black in light mode and
        // disappears on a dark terminal, which is exactly what it did.
        titleLabel.textColor = anchored ? .white
                                        : (listening ? .labelColor : .secondaryLabelColor)
        refreshOpacity()
    }

    /// Just the string — kept separate from `refreshTitle` because the dot
    /// animation ticks several times a second and must not restart the opacity
    /// fade on every frame.
    /// Plain `stringValue`, always. **Never `attributedStringValue`**: on these
    /// `NSTextField(labelWithString:)` labels it silently draws nothing but the
    /// emoji — the rest of the glyphs come out fully transparent. That is what
    /// made the chip show a robot head and no session name; measured, not
    /// guessed. Colour and halo go on the label instead (`refreshChrome`).
    private func applyTitleText() {
        titleLabel.stringValue = titleText
    }

    /// The title for the current state.
    ///
    /// Listening has no title of its own any more — no 🎙️, no running dots. The
    /// top line stays 🤖 folder@branch through the whole dictation, because that
    /// is the fact that does not change, and the row below it now carries both the
    /// sign of life (the pulsing 🔴) and everything that does change.
    private var titleText: String {
        // **At rest the destination is the icon alone.** The name is the one
        // thing the chip was built to say, and saying it for hours is what makes
        // it a label parked over his work: `petclinic@main` beside the pointer,
        // in every window, all day, answering a question nobody is asking yet.
        // It is only asked at one moment — when he opens his mouth — and that is
        // the moment it now appears.
        //
        // **An icon stays**, because the state still has to be legible: a bound
        // relay and an unbound one are different situations (unbound, the chip is
        // not on screen at all). It is a microphone rather than the destination's
        // own icon — at rest the honest reading is "armed, say something", and a
        // shape that changes with the binding invites him to read a distinction
        // he has no use for yet. Which terminal it is survives in the menu bar,
        // where it can be asked for rather than pushed.
        //
        // **Nothing is lost by finding out late.** Victor's own argument: the
        // destination can be changed *mid-sentence* — ⌘⌃B on another terminal
        // while the microphone is open re-points the words, and `showBound` even
        // takes a pending spawn back when it happens. So the name arriving with
        // the dictation is early enough to act on, and a chip that carried it the
        // rest of the time was buying nothing with the space.
        if collapsed { return "" }
        // **The model loading is not a state here any more.** It was, twice: an
        // hourglass in front of the folder name, and then a row of its own. Both
        // were answering "not yet" to a dictation started against weights that
        // were not resident — a window that only existed because the load waited
        // for a gesture. It runs at launch now, so there is nothing to say.
        // No state word at all. "Stand by" is the one thing he can infer from the
        // fact that nothing is happening; what he cannot infer, and what this chip
        // exists to tell him, is which agent is sitting there waiting.
        return identity
    }

    /// Which agent this is — and, once the relay is bound to a terminal, *where
    /// the words actually go*.
    ///
    /// **Bound replaces the robot rather than decorating it**, because 🤖 has
    /// always meant one specific thing here: this overlay is writing an outbox
    /// that some agent is watching. Bound, that is no longer what happens — the
    /// sentence is typed into a named terminal — and the label changes with it,
    /// from the directory the overlay was *launched* in to the session it is
    /// *pointed* at. Those were always meant to be the same repo and, with two
    /// sessions open in one folder, never reliably were; this is the first time
    /// the chip can say which one by knowing rather than by inheriting.
    ///
    /// **📍 is the one glyph, for every bound target.** It was 🎯 for a target
    /// the relay can interrogate before it types and ⌨️ for one it cannot (VS
    /// Code, IntelliJ), which is a real distinction — it is the difference
    /// between a dictation that gets refused at a shell prompt and one pasted
    /// blind. The pin replaced both because the chip answers *where do my words
    /// go*, and a map pin is the mark for that where two glyphs asking to be
    /// told apart are a legend. The distinction is still shown where it can be
    /// acted on: the flash at bind, `GET /target`, and the refusal itself, which
    /// happens whether or not a glyph advertised that it could.
    ///
    /// **The agent's own title follows the label, after a `·`.** `folder@branch`
    /// says which repo the words are going to, and with two sessions open on the
    /// same branch — which is the normal way Victor works — that is not an
    /// answer at all. The title an agent writes for itself is the one thing that
    /// tells them apart, and it is the half that keeps moving while it works, so
    /// a chip carrying it also says the session is alive. Truncated hard,
    /// because it rides beside the cursor over whatever he is reading and a
    /// title is the one part of this with no length anybody controls.
    /// The chip is bound, and has nothing in flight to name a destination for —
    /// so it is a microphone and nothing else (`micGlyph`).
    ///
    /// **Asked of the sentence, not of the state list.** Anything that means a
    /// dictation is on its way to that terminal makes the name matter again: the
    /// microphone open, the model chewing on what it heard, the review panel with
    /// the words in it, or a spawn that has replaced the destination for one
    /// sentence. Everything else — bound and waiting, the engine coming up — is
    /// the chip at rest.
    ///
    /// Unbound is deliberately **not** collapsed: there is no icon there to stand
    /// in for the text (`titleGlyph` is hidden), so hiding the line would leave an
    /// empty row.
    private var collapsed: Bool {
        boundLabel != nil && spawnLabel == nil
            && !listening && !transcribing && sentPrompt == nil
    }

    private var identity: String {
        if sentPrompt != nil, let recipient = panelRecipient { return recipient }
        // **A destination that does not exist yet still outranks one that does.**
        // ⇧ + the wheel sends this dictation to a session it is about to open,
        // and for the length of that sentence the bound terminal is not where the
        // words are going — so a chip still naming it would be saying the one
        // thing this line exists to get right, wrongly.
        // **The caret is the pin alone** (2026-10-22, Victor: *"nu mai vreau să
        // scrie efectiv caret, doar să apară acea iconiță. E evident că ăla
        // este … locul în care se inseră"*) — the label stays set, so the row
        // and the destination are still there, only unsaid.
        if let spawn = spawnLabel { return spawn == "caret" && spawnIcon === Self.pinGlyph ? "" : spawn }
        guard boundLabel != nil else { return "🤖 \(SessionLabel.value)" }
        // The terminal's own title first — `✳ walkie-talkie — Fix the tax
        // rounding` names the session, where `walkie-talkie@main` only names the
        // repo. Cut from the head like every title (`fitHead`): the subject is
        // at the front. Then the working directory of the session the words are
        // going to, with its branch when that directory is a repo. The icon
        // beside it (`titleGlyph`) says which app, so this line never spells
        // out an app name it can show instead; only a target with no directory
        // to read falls back to one.
        //
        // **A session this app opened is its folder, strictly** (2026-11-05,
        // Victor: *"strict folderul în care ești, nu un titlu generat din ce
        // ți-am promptat"*): its title is Claude Code's summary of the sentence
        // that started it, so it only says back what he has just said. No branch
        // either. The panel's `To:` line keeps the task (`panelRecipient`).
        if boundSpawned, let folder = boundFolder ?? boundLabel, !folder.isEmpty {
            return folder.components(separatedBy: "@").first ?? folder
        }
        if let title = boundTitle, !title.isEmpty { return Self.fitHead(title, 44) }
        return boundFolder ?? boundLabel ?? ""
    }

    /// **The prompt panel's first line says who the words go to** (2026-10-17,
    /// Victor: *"the first line should say to who it goes … similar to what I've
    /// picked in the session list if I send to a new session"*). A new session
    /// is the folder he picked, as its menu row spells it, then `new session` —
    /// the ✨ alone said nothing about where. A bound terminal is its folder, then
    /// the task its tab title carries — the reply pop-up's header wording
    /// (`ActiveTerminals.task`): the title alone (`✳ Fix the tax rounding`) did
    /// not say which folder the session started in. Nil for every other
    /// destination (caret, ⚡), which keeps its own row.
    ///
    /// **A spawn's folder comes with the prompt, not off the chip** (2026-10-20,
    /// Victor: *"it displayed a robot icon and a slash that made no sense"*): the
    /// spawn is consumed as the words leave the microphone and the chip's label
    /// goes with it, so the panel read `spawnLabel` as nil and fell through to
    /// the unbound `🤖 /`.
    private var panelRecipient: String? {
        if let folder = promptSpawnFolder { return "\(folder) — new session" }
        if let spawn = spawnLabel {
            guard spawnMark == "✨" else { return nil }
            let folder = spawn.hasPrefix("✨ ") ? String(spawn.dropFirst(2)) : spawn
            return "\(folder) — new session"
        }
        guard let folder = boundFolder ?? boundLabel, !folder.isEmpty else { return nil }
        let name = folder.components(separatedBy: "@").first ?? folder
        guard let task = ActiveTerminals.task(fromTitle: boundTitle, folder: name) else { return folder }
        return Self.fitHead("\(folder) — \(task)", 80)
    }

    /// The panel's spawn wears the ✨ as its icon, picked folder or not — on the
    /// chip an unpicked one rides as a mark in front of `Listening...` instead.
    private var panelSpawning: Bool { sentPrompt != nil && promptSpawning }

    // The title used to be borrowable for a moment (`flashTitle`, for the "+1 📸"
    // receipt). Nothing needs it now that F3 reports itself in the recording row,
    // and a title that can be temporarily untrue is worth removing while nothing
    // depends on it: this line's whole job is to say which session he is talking to.

    /// Fully opaque whenever it has something to say. The idle chip sits at 0.80:
    /// it now rides along near the cursor, over Victor's actual work, so it has
    /// to read as an overlay rather than as part of the page — but not so faint
    /// that the icon it carries is hard to make out, and not so faint that the
    /// name, on the one occasion it appears, is hard to read.
    ///
    /// **Unbound and idle, the overlay is not on screen at all.**
    ///
    /// The chip's one job at rest is to say *that there is somewhere for the
    /// words to go* — a microphone, which spells out the terminal and wears its
    /// icon the moment he starts dictating. Unbound
    /// it was `🤖 ` plus whatever folder the app happened to be launched from,
    /// and since Walkie Talkie became a login item that folder is `/`: a robot
    /// and a slash, riding beside the pointer all day, naming nothing. Victor
    /// read it as what it was — clutter on top of his work — and asked for a
    /// clean pointer whenever nothing is bound.
    ///
    /// **`orderOut`, not an alpha of zero.** An invisible panel is still a
    /// panel: it sits 10pt right and 22pt below the cursor, it takes clicks, and
    /// one following him around every waking hour would swallow them on whatever
    /// it happened to be over. Ordered out it cannot. (The `typing` state does
    /// fade to zero, and may: it lasts as long as a keystroke.)
    ///
    /// **Asked of the rows, not of a list of states.** Anything the overlay has
    /// to say — the dictation in progress, a held prompt, a flash, a picked
    /// element, a frozen selection — is a row, so a layout that produced only
    /// the title row is by construction an overlay with nothing to say. The
    /// one state that changes the *title* instead of adding a row is the one
    /// that has to be named here: bound. A row added later keeps the chip on
    /// screen without anyone remembering to come back and edit this.
    private func refreshPresence(rowCount: Int) {
        // Any row at all is something to say. It was `rowCount > 1` while the
        // title row was unconditional and therefore free — one row meant *only*
        // the title, i.e. nothing. The title is now absent when unbound, so the
        // single row left is the invitation to bind, and it is the whole reason
        // the chip is there.
        let wanted = rowCount > 0
        guard panel.isVisible != wanted else { return }
        guard wanted else { return panel.orderOut(nil) }
        // It may have been away for hours, so it lands where the pointer is now
        // rather than reappearing wherever it was last parked.
        reposition()
        panel.orderFrontRegardless()
    }

    private func refreshOpacity() {
        // The held dialog owns the panel's alpha until it is released — its own
        // fade is the only thing allowed to move it, and a keystroke arriving
        // mid-dissolve must not animate it back up. `endSpawnHold` clears the
        // flags before it calls this, so the way back is not blocked.
        guard !spawnPanelHeld, !spawnPanelFading else { return }

        // The chip belongs to the pointer: no pointer, no chip. Panels are their
        // own reason to be on screen and stay put.
        //
        // **Except while it is listening**, which is the one state where the chip
        // is not a label about the pointer but the only evidence the microphone
        // is open. Vanishing at the exact moment he presses the button — because
        // the pointer went with it — leaves him talking at a screen that shows
        // nothing, which is the one thing he cannot afford to guess about. He is
        // speaking, not pointing, so the pointer's absence says nothing about
        // whether this is still worth showing.
        // **And except while a flash is up** (2026-09-20, late; Victor: *"show
        // the label next to the mouse when changing the effect, even if the
        // mouse isn't visible"*): F9 is pressed while typing, so the pointer is
        // hidden and this rule had faded the chip to nothing exactly when the
        // effect's name was on it. A flash is something said *to* him, not a
        // label about the pointer; it shows where the pointer is, drawn or not.
        // The paste row is the same kind of thing: said *to* him, for three
        // seconds, right after a caret sentence he may already be typing past.
        let target: CGFloat = (anchored && typing && !listening && flashMessage == nil && !pasteHint) ? 0.0
                            : (anchored ? 0.80 : panelOpacity)
        panelOpacityShown = anchored ? nil : target
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            panel.animator().alphaValue = target
        }
        syncPromptAtom()
    }

    // MARK: - Animations

    /// The 🔴 breathes while the microphone is open, so the overlay visibly *lives* — a
    /// frozen recording row is indistinguishable from a hung app, and the whole
    /// point of the state is reassurance that speech is being caught.
    ///
    /// This is the job the trailing dots and the glass-shine sweep used to do.
    /// Both were built for the panel; the recording row rides on the bare chip
    /// now, where a sweep of glare has no glass to cross, and one slow pulse in
    /// peripheral vision says the same thing more quietly.
    ///
    /// Slow on purpose — 1.1s each way. Anything brisker turns a reassurance into
    /// something blinking beside the cursor while he is trying to think.
    private func startPulse() {
        stopPulse()
        guard let layer = recordDot.layer else { return }
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 1.0
        pulse.toValue = 0.25
        pulse.duration = 1.1
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(pulse, forKey: "pulse")
    }

    private func stopPulse() { recordDot.layer?.removeAnimation(forKey: "pulse") }

    /// Fills `Listening...` as speech arrives, over `enoughSpeech` **voiced**
    /// seconds — see `listenWarmth` for the measurement it is drawn from and
    /// `applyEngineText` for why it is a bar rather than a fade.
    ///
    /// **A timer, where the pulse beside it is a layer animation**, and it is a
    /// timer twice over. `textColor` is not animatable — an `NSTextField` draws
    /// its string through the view, not through a `CATextLayer`, so Core
    /// Animation has nothing to interpolate and `NSAnimationContext` silently
    /// does nothing. And there is nothing to interpolate *toward*: the bar is
    /// driven by audio that has not arrived yet, so its length is polled, never
    /// scheduled. Fifteen ticks a second, each reading one `Double` under a lock
    /// and doing nothing at all unless the count of lit characters changed — the
    /// ramp must not go anywhere near `layoutContent`, which would re-measure
    /// and re-place every row of the chip on every frame.
    ///
    /// **The clock is the fallback, not the source.** `voicedSeconds` is nil in
    /// `OverlayStates`, which has no microphone; there the bar fills over the
    /// same number of seconds so a photographed state still has one to pin.
    private func startWarmth() {
        stopWarmth()
        // A pinned frame is a photograph being taken; nothing may move it.
        // See `pinListenWarmth`.
        guard warmthPinned == nil else { return applyEngineText() }
        listenWarmth = 0
        warmthLit = -1
        applyEngineText()
        let opened = Date()
        let timer = Timer(timeInterval: 1.0 / 15.0, repeats: true) { [weak self] tick in
            guard let self else { return tick.invalidate() }
            let heard = self.voicedSeconds?() ?? Date().timeIntervalSince(opened)
            let warmth = min(1, heard / Self.enoughSpeech)
            self.listenWarmth = CGFloat(warmth)
            // The wake's bar owns the row until the decode answers (`setWakeCandidate`);
            // the speech keeps being counted, and the next tick after it shows it.
            if self.wakePhrase != nil { return }
            // Twelve steps in a sentence against fifteen ticks a second: the
            // overwhelming majority of these are a no-op, and rebuilding an
            // attributed string to redraw the same twelve characters is the one
            // cost this loop could have had.
            let steps = Int((CGFloat(self.listeningWord.count) * CGFloat(warmth)).rounded())
            // **The one tick in a sentence that is allowed a relayout.** The
            // rule this loop is written under is that it must never re-measure
            // every row on the chip — and that is about the *ramp*, which
            // changes ink and no geometry. The star changes the row's width, so
            // the frame it arrives in has to go the long way round. It happens
            // once per dictation, at the moment the chip is meant to be noticed.
            if warmth >= 1 && !self.listenBadgeUp { self.layoutContent() }
            else if steps != self.warmthLit { self.applyEngineText() }
            // Nothing left to do once it is full, and a dictation can run for
            // minutes.
            if warmth >= 1 { self.stopWarmth() }
        }
        // `.common`, or the ramp freezes the moment a modal tracking loop starts —
        // a mouse button held, a scrollbar grabbed — and the wheel chord that
        // opens the microphone is a held mouse button.
        RunLoop.main.add(timer, forMode: .common)
        warmthTimer = timer
    }

    private func stopWarmth() {
        warmthTimer?.invalidate()
        warmthTimer = nil
    }

    // MARK: - Public API (main thread)

    /// `count` is how many highlights this dictation is now carrying, the frozen
    /// one included. The row shows the **newest** for `selectionHold` seconds and
    /// then collapses to `×N` — the same reading `📸 ×N` and `🎯 ×N` already use,
    /// and for the same reason: what he can check at a glance is *that* the last
    /// gesture landed, and the running total is what says none of the earlier
    /// ones fell out. `×1` included, unlike the count on those rows: here the
    /// number is what is left when the words go, so a row that showed nothing at
    /// all for the first highlight would read as one that lost it. The row stays
    /// one line; a stack of them would push the chip over the work it is riding
    /// on.
    ///
    /// **A highlight the shutter just caught is not announced in words** — the
    /// row carrying his own words back *is* the receipt, and it appears where
    /// there was nothing a moment ago. It said `selecting` in front of them
    /// until 2026-09-09; Victor had the verb removed, and the row is the same
    /// row either way, so nothing here now distinguishes a highlight the
    /// shutter read from one the opening probe found.
    ///
    /// It is deliberately **not** a flash: a flash is a panel, and the rule that
    /// keeps the shot receipt out of one — taking a picture mid-sentence must
    /// not throw a window across his work — applies with equal force to a
    /// highlight caught by the same press.
    func setSelection(_ text: String?, count: Int = 1) {
        let changed = text?.isEmpty == false && (text != selection || count > selectionCount)
        defer { if changed { flashChange(selectionPulse) } }
        selection = (text?.isEmpty == false) ? text : nil
        selectionCount = selection == nil ? 0 : max(1, count)

        selectionAnnounceWork?.cancel()
        selectionAnnounceWork = nil
        // **Every highlight gets the same seconds, announced or not.** The
        // opening probe's is as new to him as one the shutter read — it is
        // whatever he happened to have selected when he started talking — so
        // there is no reading on which one of them deserves to be shown and the
        // other does not.
        selectionSettled = false
        if selection != nil {
            let settle = DispatchWorkItem { [weak self] in
                guard let self = self, self.selection != nil else { return }
                self.selectionSettled = true
                self.layoutContent()
            }
            selectionAnnounceWork = settle
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.selectionHold, execute: settle)
        }
        layoutContent()
    }

    /// Long enough to read a phrase beside a moving cursor — Victor's number,
    /// *"nu știu, 5-3 secunde"* — and short enough to be gone before the next
    /// highlight of the same sentence lands on top of it.
    private static let selectionHold: TimeInterval = 4

    /// `OverlayStates` sets a state up and photographs it in the same
    /// millisecond, so the four seconds above never pass there. This is the row
    /// after they have — the same reason `pinListenWarmth` exists.
    func pinSelectionSettled() {
        selectionAnnounceWork?.cancel()
        selectionAnnounceWork = nil
        selectionSettled = selection != nil
        layoutContent()
    }

    func clearSelection() { setSelection(nil, count: 0) }

    /// Start (or restart) one row's yellow flash — see `shotsPulse`.
    /// **Picture zero has landed** (2026-10-22, Victor: *"când începe dictarea
    /// și a făcut prima poză de început, să flash-ui pozele … să înțeleg că s-a
    /// făcut o poză"*). The count rising at the open is quiet (`changePulseQuiet`)
    /// because it is booked before the frame exists; the file on disk is the
    /// news, so `captureContext` flashes the `📸 ×1` row when it is there.
    func flashShots() {
        guard listening || transcribing else { return }
        flashChange(shotsPulse)
    }

    private func flashChange(_ pulse: ChangePulse) {
        if Self.shooting && !changePulsePinned { return }
        pulse.startedAt = CACurrentMediaTime()
        placeChangePulses()
        guard changePulseTimer == nil, !changePulsePinned else { return }
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.placeChangePulses() }
        RunLoop.main.add(t, forMode: .common)
        changePulseTimer = t
    }

    /// One frame of every running flash: the wash spans the icon column and the
    /// words (not the row's full width, which is the chip's), and blinks once:
    /// up in the first fifth of `changePulseDuration`, then fades out.
    private func placeChangePulses() {
        let now = CACurrentMediaTime()
        var running = false
        // **`Ready` alone is washed on its row** (2026-10-23, Victor: *"să pui
        // highlight … cuvântul ready, nu și ready for more"*) — `lead` is the
        // part of the label the wash covers; nil, the whole label.
        for (pulse, row, label, lead) in [(shotsPulse, recordRow, recordInfo, nil),
                                          (selectionPulse, selectionRow, selectionLabel, nil),
                                          (readyPulse, readyRow, readyInfo, Self.readyLead)] as [(ChangePulse, NSView, NSTextField, String?)] {
            guard let t0 = pulse.startedAt, !row.isHidden else { pulse.isHidden = true; continue }
            let age = now - t0
            guard changePulsePinned || age < Self.changePulseDuration else {
                pulse.startedAt = nil
                pulse.isHidden = true
                continue
            }
            running = true
            let words = min(label.frame.width, ceil(lead.map { measure($0, font: label.font ?? hintFont) }
                                                    ?? label.intrinsicContentSize.width))
            let h = max(0, row.frame.height - 2)
            pulse.frame = NSRect(x: 0, y: ((row.frame.height - h) / 2).rounded(),
                                 width: (label.frame.minX + words + 4).rounded(), height: h)
            let phase = changePulsePinned ? 0.2 : age / Self.changePulseDuration
            pulse.alphaValue = CGFloat(phase < 0.2 ? phase / 0.2 : (1 - phase) / 0.8)
            pulse.isHidden = false
        }
        if !running || changePulsePinned {
            changePulseTimer?.invalidate()
            changePulseTimer = nil
        }
    }

    /// **Black bands under the glyph column and under the words of every chip
    /// row while a sentence is in flight** (2026-10-26, Victor: *"când merge
    /// dictarea bound la terminal care nu are focus … pune sub textul din
    /// tooltip și sub emoji-urile niște benzi translucente negre, opacitate
    /// 30 %"*). The chip is bare — white ink with a halo — which is enough on
    /// a terminal and on a white page, but a bound dictation rides the pointer
    /// over whatever he is reading in the meantime, and over a busy window the
    /// halo alone lost the words. Two bands per row, not one: the icon column
    /// and the words are two things set apart by `recordDotGap`, and one bar
    /// across both read as a window. Black at 30 % (`RowBand`), 4 pt corners,
    /// 3 pt of air round the ink, the row's height less 2 like the yellow wash;
    /// drawn behind everything in the row, so the pulses and washes stay on top.
    /// Only on the anchored chip while `gathering` — never on the panel, never
    /// at rest, never under a flash's lone row.
    private var bands: [ObjectIdentifier: (glyph: RowBand, words: RowBand)] = [:]

    private func placeBands(_ rows: [NSView]) {
        let on = anchored && gathering && sentPrompt == nil && flashMessage == nil
        for row in rows {
            let pair = bands[ObjectIdentifier(row)] ?? {
                let pair = (glyph: RowBand(), words: RowBand())
                row.addSubview(pair.glyph, positioned: .below, relativeTo: nil)
                row.addSubview(pair.words, positioned: .below, relativeTo: nil)
                bands[ObjectIdentifier(row)] = pair
                return pair
            }()
            guard on, row !== promptScroll, row !== contextShotView else {
                pair.glyph.isHidden = true
                pair.words.isHidden = true
                continue
            }
            var glyphInk: NSRect?
            var wordInk: NSRect?
            for v in row.subviews where !v.isHidden && !(v is RowBand) && !(v is ChangePulse) {
                var f = v.frame
                if let label = v as? NSTextField {
                    // A label is laid out across the whole row; the ink is what
                    // it would ask for, clipped to what it was given.
                    f.size.width = min(f.width, ceil(label.intrinsicContentSize.width))
                }
                guard f.width > 0, f.height > 0 else { continue }
                if f.minX < glyphColumn { glyphInk = glyphInk.map { $0.union(f) } ?? f }
                else { wordInk = wordInk.map { $0.union(f) } ?? f }
            }
            let h = max(0, row.frame.height - 2)
            let y = ((row.frame.height - h) / 2).rounded()
            for (band, ink) in [(pair.glyph, glyphInk), (pair.words, wordInk)] {
                guard let ink else { band.isHidden = true; continue }
                band.frame = NSRect(x: (ink.minX - Self.bandAir).rounded(), y: y,
                                    width: (ink.width + Self.bandAir * 2).rounded(), height: h)
                band.isHidden = false
            }
        }
    }

    private static let bandAir: CGFloat = 3

    /// The states page's reset: no flash pinned, none running.
    func unpinChangePulse() {
        changePulsePinned = false
        changePulseTimer?.invalidate()
        changePulseTimer = nil
        for pulse in [shotsPulse, selectionPulse, readyPulse] { pulse.startedAt = nil; pulse.isHidden = true }
    }

    /// The states page: every tally row on screen wears its flash at full.
    func pinChangePulse() {
        changePulsePinned = true
        for pulse in [shotsPulse, selectionPulse, readyPulse] { pulse.startedAt = CACurrentMediaTime() }
        placeChangePulses()
    }

    /// The relay has been pointed at a terminal, or has lost the one it had.
    ///
    /// Relayouts because the title drives the chip's width, and a bound label is
    /// a different length from the launch-directory one it replaces.
    /// A dictation is being spoken at a session that does not exist yet — the
    /// ⇧-wheel spawn — and this is what the chip says while it does.
    ///
    /// It is not a binding and deliberately does not go through `setBound`:
    /// nothing is bound, there is no app icon to show and no target to lose, and
    /// the state lasts exactly as long as one sentence. `nil` puts the chip back
    /// to whatever it was actually saying.
    /// `mark` is the one character of the label that survives the row being
    /// dropped — see `spawnCollapsed`. Passing none keeps the old behaviour: a
    /// title row of its own, which is what Replace Wispr wants.
    func setSpawnDestination(_ label: String?, mark: String? = nil, icon: NSImage? = nil, logo: NSImage? = nil) {
        guard spawnLabel != label || spawnMark != mark || spawnIcon !== icon || spawnLogo !== logo else { return }
        spawnLabel = label
        spawnMark = label == nil ? nil : mark
        spawnIcon = label == nil ? nil : icon
        spawnLogo = label == nil ? nil : logo
        refreshTitle()
        layoutContent()
    }

    /// The logo, while the chip is at rest — drawn instead of the walkie.
    private var restingLogo: NSImage? { collapsed ? projectLogo : nil }

    /// **While a sentence is in flight to the bound terminal, the project's logo
    /// stands where the terminal app's icon did** (2026-11-26, Victor: *"just
    /// replace the terminal icon with the application icon"*); the terminal's
    /// name stays beside it. No logo ⇒ the app's icon, as before.
    private var boundFlightLogo: NSImage? {
        collapsed || panelSpawning || spawnLabel != nil ? nil : projectLogo
    }

    /// A picked new session's project logo, drawn **after** the ✨ in the icon
    /// column — the ✨ says *new*, the logo says *which project*.
    private var spawnFlightLogo: NSImage? {
        collapsed || panelSpawning || spawnIcon !== Self.sparkleGlyph ? nil : spawnLogo
    }

    /// The logo's width once scaled to the walkie's height, as it is drawn.
    private func logoWidth(_ logo: NSImage) -> CGFloat {
        guard logo.size.height > 0 else { return 0 }
        let h = Self.walkieIdleGlyph?.size.height ?? Self.walkieInk
        return (logo.size.width * h / logo.size.height).rounded()
    }

    /// The bound project's logo (`ProjectLogo`), nil for none. It is dropped with
    /// the binding (`setBound(label: nil)`), so it is set **after** `setBound`.
    func setProjectLogo(_ image: NSImage?) {
        guard projectLogo !== image else { return }
        projectLogo = image
        layoutContent()
    }

    func setBound(label: String?, folder: String? = nil, title: String? = nil, spawned: Bool = false,
                  icon: NSImage? = nil) {
        guard boundLabel != label || boundFolder != folder || boundTitle != title
                || boundSpawned != spawned || boundIcon !== icon
        else { return }
        boundLabel = label
        boundFolder = label == nil ? nil : folder
        boundTitle = label == nil ? nil : title
        boundSpawned = label != nil && spawned
        boundIcon = label == nil ? nil : icon
        if label == nil { projectLogo = nil }
        refreshTitle()
        layoutContent()
    }

    /// **How much longer — said in ink, not in digits** (2026-09-08).
    ///
    /// The row carried the estimate as a number, `Transcribing... 4s`, counting
    /// down. Victor had it out the same day the bar went in: *"să scoți timpul
    /// efectiv în secunde arătat de după, e doar stresant. Lasă să se sugereze
    /// progressbar-ul prin culoarea textului"*.
    ///
    /// **A countdown is a deadline, and a deadline is a thing to watch.** The
    /// two say the same fact — `DecodeRate`'s estimate, running out — but they
    /// ask different things of him. Digits have to be *read*, they change under
    /// the eye every second, and a number ticking toward zero invites checking
    /// whether it will get there. The filling word is the same fraction taken in
    /// at a glance, from the corner of the eye, with nothing to count: it is done
    /// when there are no dim characters left. That is `listeningWord`'s argument
    /// exactly — *brightness is judged against what is beside it*, so a count of
    /// characters beats a number — arriving one row later.
    ///
    /// **The estimate is not gone, it is what drives the bar.**
    /// `transcribeDeadline` and `transcribeSpan` are untouched and
    /// `transcribeWarmth` is still the fraction they describe; only the readout
    /// went. So the arithmetic below is still load-bearing: the model runs at
    /// **~0.1× realtime** and `DecodeRate` fits a line to the last fifty decodes
    /// on this Mac, because a constant is right until the model, the machine or
    /// the thermals move under it and none of those announce themselves.
    ///
    /// **An estimate that runs out no longer needs saying out loud.** The old
    /// number stopped being shown at zero rather than sitting at `0s` or counting
    /// up, which was the app declining to insist on a promise it had broken. The
    /// bar does that by construction: it simply arrives full and stays there,
    /// which is what *I am past my own estimate* looks like when it is not a
    /// number.
    ///
    /// **And with no digits the row's width never changes**, which is why the
    /// ticker below has no relayout branch left: the ink is written straight onto
    /// the label and nothing on the chip is ever re-measured for a decode.

    /// **Three full stops, not `…`** — `listeningWord`'s reason, applied to the
    /// row that is the same slot at the next moment: the word fills a character
    /// at a time, and an ellipsis is one glyph that would light in one step.
    private var transcribeWord: String {
        redacting ? Self.redactingWord : Self.transcribeWord(engineMark: engineMark)
    }

    static func transcribeWord(engineMark: String) -> String { "Transcribing\(engineMark)\(Glyphs.dotsGap)..." }

    /// **`✍️ Redacting...` — the same row, its second phase** (2026-11-22, Victor:
    /// *"e mult text acolo … pe durata redacting-ului, îmi scrii «redacting» și-l
    /// colorezi iarăși"*; `Transcribing and redacting` for an hour before). Up
    /// while `DictationEditor` holds a plain sentence, the bar restarted from
    /// zero over `DictationEditor.typical`. No mark after the word: the
    /// redactor is not an engine he picks, and no tool's name goes on the chip.
    static let redactingWord = "Redacting\(Glyphs.dotsGap)..."
    private static let redactGlyph = Glyphs.emoji("✍️", ink: iconInk)

    private(set) var redacting = false

    // MARK: - 🎅 The wake word, before the decode says yes

    /// **`Hey Santa...` with Santa Claude in front, filling while the decode
    /// decides** (2026-12-05, Victor: *"la wake word … să apară emoji-ul de Santa
    /// Claude în tooltip. Apoi … un fel de progress bar, exact cum au și
    /// dictating, transcribing, redacting … când se confirmă … iconița aia
    /// dispare și apare iconița efectiv interesantă"*). The sentence a detector's
    /// hit opened (`AppDelegate.wakeEvent(.candidate)`) shows, on the recording
    /// row, the phrase it heard as a bar over `WakeWord.ConfirmClock` — the
    /// decode's usual time — and Santa Claude breathing in the device's place.
    /// The bar arrives full and stays full when the decode is late. `.wake` →
    /// `confirmWake`: the last letters light, and `wakeConfirmHold` later the row
    /// is the sentence's own (`✨ Prompting → …` with the microphone) in one
    /// relayout. `.rejected` cancels the sentence; the row goes with it.
    private(set) var wakePhrase: String?
    private var wakeDeadline: Date?
    private var wakeSpan: TimeInterval = 0
    private var wakeConfirmed = false
    /// `OverlayStates` alone — `pinWakeWarmth`.
    private var wakePinned: CGFloat?
    private var wakeTicker: Timer?
    private var wakeEnd: DispatchWorkItem?
    static let wakeConfirmHold: TimeInterval = 0.4

    /// Santa Claude — the Slack bot's avatar (`claude-petclinic-slackbot`),
    /// its white keyed out, at the column's size; 🎅 when the file is missing.
    static let santaGlyph: NSImage? = {
        guard let url = walkieURL("santa-claude"), let art = NSImage(contentsOf: url),
              art.size.width > 0, art.size.height > 0 else { return Glyphs.emoji("🎅", ink: iconInk) }
        let side = iconInk
        let image = NSImage(size: NSSize(width: side, height: side))
        image.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        let scale = side / max(art.size.width, art.size.height)
        let w = art.size.width * scale, h = art.size.height * scale
        art.draw(in: NSRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        image.unlockFocus()
        return image
    }()

    /// The phrase up (`span` = the decode's usual seconds), or nil to take it down.
    func setWakeCandidate(_ phrase: String?, span: TimeInterval = 0) {
        wakeEnd?.cancel()
        wakeEnd = nil
        wakeTicker?.invalidate()
        wakeTicker = nil
        wakeConfirmed = false
        guard phrase != nil || wakePhrase != nil else { return }
        wakePhrase = phrase
        wakeSpan = phrase != nil ? max(0, span) : 0
        wakeDeadline = wakeSpan > 0 ? Date().addingTimeInterval(wakeSpan) : nil
        applyRecordGlyph()
        if phrase != nil, wakeDeadline != nil, wakePinned == nil {
            // `wait`'s ticker, for its reasons: fifteen a second, almost all of
            // them nothing, ink only, never a relayout; `.common` for a held button.
            let tick = Timer(timeInterval: 1.0 / 15.0, repeats: true) { [weak self] t in
                guard let self, self.wakePhrase != nil, !self.wakeConfirmed else { return t.invalidate() }
                let steps = Int((CGFloat(self.listeningWord.count) * self.wakeWarmth).rounded())
                if steps != self.warmthLit { self.applyEngineText() }
                if self.wakeWarmth >= 1 { t.invalidate() }   // full until the verdict
            }
            RunLoop.main.add(tick, forMode: .common)
            wakeTicker = tick
        }
        warmthLit = -1
        if listening { layoutContent() } else { applyEngineText() }
    }

    /// The decode heard it: the bar completes, then the row is the sentence's own.
    func confirmWake() {
        guard wakePhrase != nil, !wakeConfirmed else { return }
        wakeTicker?.invalidate()
        wakeTicker = nil
        wakeConfirmed = true
        applyEngineText()
        let end = DispatchWorkItem { [weak self] in self?.setWakeCandidate(nil) }
        wakeEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.wakeConfirmHold, execute: end)
    }

    /// Down with the sentence (`setListening(false)`), no relayout of its own.
    private func clearWake() {
        wakeEnd?.cancel()
        wakeEnd = nil
        wakeTicker?.invalidate()
        wakeTicker = nil
        wakeConfirmed = false
        guard wakePhrase != nil else { return }
        wakePhrase = nil
        wakeDeadline = nil
        wakeSpan = 0
        applyRecordGlyph()
    }

    /// 0…1 through the decode's usual time; full once confirmed, or late.
    private var wakeWarmth: CGFloat {
        if wakeConfirmed { return 1 }
        if let wakePinned { return wakePinned }
        guard let deadline = wakeDeadline, wakeSpan > 0 else { return 1 }
        return CGFloat(min(1, max(0, 1 - deadline.timeIntervalSinceNow / wakeSpan)))
    }

    /// Freeze the wake's bar at one frame, for `OverlayStates` alone.
    func pinWakeWarmth(_ value: Double?) {
        wakePinned = value.map { CGFloat(max(0, min(1, $0))) }
        if wakePinned != nil { wakeTicker?.invalidate(); wakeTicker = nil }
        applyEngineText()
    }

    /// One relayout at each edge; the fill between them is the transcribing
    /// row's ink ticker. `span` 0 = no estimate (the catalogue pins its own).
    func setRedacting(_ on: Bool, span: TimeInterval = 0) {
        guard redacting != on else { return }
        redacting = on
        // The transcribing row may still be up: let `wait` see an edge.
        if on { transcribing = false }
        wait(on, span: on && span > 0 ? span : nil)
    }

    /// How far through the estimate this decode is, 0…1 — the same reading
    /// `listenWarmth` is, off a different clock. **Full when there is no
    /// estimate**: with no deadline the row is a bare `Transcribing...`, and a
    /// bar that never fills would be promising a progress nobody is measuring.
    private var transcribeWarmth: CGFloat {
        if let transcribePinned { return transcribePinned }
        guard let deadline = transcribeDeadline, transcribeSpan > 0 else { return 1 }
        let left = deadline.timeIntervalSinceNow
        return CGFloat(min(1, max(0, 1 - left / transcribeSpan)))
    }

    /// **The wait is a progress bar too** — Victor's ask, 2026-09-08: *"la fel
    /// vrea să colorezi transcribing, să-l colorezi de la întunecat la mai
    /// aprins, ca pe post de progress bar"*.
    ///
    /// It is the same instrument as `Listening...` (`applyEngineText`, and read
    /// that for why a filling word beats a fade) pointed at the one wait that
    /// has a **deadline**: `DecodeRate` has already promised a number of
    /// seconds, so unlike the dictation there is a real fraction to draw, and
    /// the row was already counting it down in digits. The bar is that same
    /// countdown said in the way the eye reads without stopping — the digits
    /// answer *how much longer*, the ink answers *nearly there* from the corner
    /// of the eye.
    ///
    /// **The word is the whole row**, since the seconds went: there is nothing
    /// beside the bar that is not the bar. (They had to be excluded from it while
    /// they were there — a number's character count *shrinks* as it falls, so a
    /// filling ramp drawn over the digits would have run backwards at every
    /// boundary.)
    private var transcribeString: NSAttributedString {
        let lit = transcribeLabel.textColor ?? (anchored ? .white : .secondaryLabelColor)
        // The unlit end: opaque grey on the chip, because alpha over an unknown
        // backdrop is the halo problem one step further in. **Lighter than
        // `applyEngineText`'s 0.45 since 2026-10-30** — at the close every letter
        // is unlit, and 0.45 on the 30 % black band read as no row at all until
        // the bar had lit a few letters (Victor: *"o latență de câteva secunde
        // între momentul când închid dictarea și momentul în care văd
        // transcribing"*; the row was up in the same pass as the stop).
        let dim = anchored ? NSColor(calibratedWhite: 0.70, alpha: 1)
                           : lit.withAlphaComponent(0.55)
        let out = NSMutableAttributedString()
        // **The ✨ goes in as a picture** — the failure `applyEngineText` is
        // written under, and this row was still walking into it: a raw emoji in
        // an attributed string on a label carrying a halo draws itself and
        // leaves every other glyph transparent, so a spawn dictation's wait was
        // one mark and no word.
        if spawnCollapsed, let mark = spawnMark {
            out.append(Self.inline(Self.markGlyph(mark), font: hintFont))
            out.append(NSAttributedString(string: " ", attributes: [.font: hintFont]))
        }
        let word = Array(transcribeWord)
        let steps = Int((CGFloat(word.count) * transcribeWarmth).rounded())
        for (i, ch) in word.enumerated() {
            // **The recogniser's logo goes in as a picture**, `applyEngineText`'s
            // branch and its reason — this row had no such branch until the mark
            // moved onto it, because until then every character in it was ASCII.
            // It fills with the bar like the letters round it (2026-10-01) — a
            // logo is drawn in the row's ink, so `dim` is its unlit state too.
            guard ch.isASCII || ch == Glyphs.loraMark || ch == Glyphs.dotsGap else {
                out.append(Self.inline(Self.wordGlyph(ch, ink: i < steps ? lit : dim, lit: i < steps), font: hintFont))
                continue
            }
            out.append(NSAttributedString(string: String(ch),
                                          attributes: [.font: hintFont,
                                                       .foregroundColor: i < steps ? lit : dim]))
        }
        // (The `  🤔⏱️` note past 150 % of the estimate went on 2026-10-06 —
        // Victor: *"remove the thinking face"*; the ⌘⌃X row counts down to
        // the local fallback instead, `AutoLocal.rowText`.)
        // **And ⌘⌃X rides this line since 2026-10-22** — `localNowInline`, `— ⌘⌃X`
        // after the word, in grey (2026-10-27): a hint beside the bar, not part of it,
        // and a grey apart from the bar's unlit `dim` so it never reads as letters to
        // fill — darker than it since the unlit letters went to 0.70 (2026-10-30).
        if transcribing, !redacting, let tail = localNowInline {
            let grey = anchored ? NSColor(calibratedWhite: 0.55, alpha: 1)
                                : lit.withAlphaComponent(0.40)
            out.append(NSAttributedString(string: " " + tail, attributes: [.font: hintFont, .foregroundColor: grey]))
        }
        transcribeLit = steps
        return out
    }

    /// The row the wait is drawn in. `statusLines` answers with exactly one
    /// line while transcribing, and `layoutContent` fills `hintRows` in order,
    /// so it is always the first — which is what lets the ticker repaint the ink
    /// without going anywhere near a layout. The lit ink is read *off* it, so
    /// `refreshChrome`'s white-with-a-halo switch reaches this row through the
    /// same door every other one uses.
    private var transcribeLabel: NSTextField { hintRows[0].label }

    private var transcribeDeadline: Date?
    private var transcribeSpan: TimeInterval = 0
    /// How many characters were lit the last time the row was built, so the
    /// ticker can do nothing on the fourteen frames out of fifteen where the
    /// answer has not changed — `startWarmth`'s bargain, for its reason.
    private var transcribeLit = -1
    private var transcribeTicker: Timer?

    /// The model is chewing on the audio. Shown where the invitation to dictate
    /// was, because it is the answer to the button he just pressed.
    ///
    /// `audio` is how long the recording was; zero means no estimate, which is
    /// what every caller that has not measured one passes.
    func setTranscribing(_ value: Bool, audio: TimeInterval = 0) {
        if redacting {
            // The `Redacting` row is the redactor's to take down (the sentence's
            // own late `setTranscribing(false)` must not); the next sentence's
            // wait takes the row over.
            guard value else { return }
            redacting = false
            transcribing = false
        }
        wait(value, span: value && audio > 0 ? max(1, DecodeRate.seconds(for: audio).rounded()) : nil)
    }

    /// The wait row up or down — `Transcribing` over a decode estimate,
    /// `Redacting` over the redactor's typical time.
    private func wait(_ value: Bool, span: TimeInterval?) {
        guard transcribing != value else { return }
        transcribing = value
        transcribeWatchdog?.invalidate()
        transcribeWatchdog = nil
        transcribeTicker?.invalidate()
        transcribeTicker = nil
        transcribeDeadline = nil
        transcribeSpan = 0
        transcribeLit = -1
        if value, let span {
            transcribeSpan = span
            transcribeDeadline = Date().addingTimeInterval(span)
            // **Fifteen ticks a second, and almost all of them do nothing** —
            // the word fills a character at a time and a four-second decode has
            // fifteen characters to light, so a quarter-second beat would draw
            // the bar in visible jumps while still being too slow for the last
            // ones. What each tick costs is one `Int` comparison.
            //
            // **Nothing here ever relayouts.** It used to, once a second, because
            // the seconds beside the word changed the row's width; with the
            // digits gone the row is a fixed string whose ink changes, so the
            // attributed value goes straight onto the label — the rule
            // `startWarmth` follows, for the reason it gives: this loop must
            // never re-measure every row on the chip sixty times a decode.
            let tick = Timer(timeInterval: 1.0 / 15.0, repeats: true) { [weak self] _ in
                guard let self = self, self.transcribing else { return }
                let steps = Int((CGFloat(self.transcribeWord.count) * self.transcribeWarmth).rounded())
                guard steps != self.transcribeLit else { return }
                self.transcribeLabel.attributedStringValue = self.transcribeString
            }
            // `.common`, or the bar freezes under any modal tracking loop —
            // `startWarmth`'s reason, and the wheel that ends the sentence is a
            // held mouse button.
            RunLoop.main.add(tick, forMode: .common)
            transcribeTicker = tick
        }
        // **A row does not expire the way a flash did.** The banner this replaces
        // carried a 30s duration, so a helper that died holding the audio simply
        // took its promise off the screen with it. A row stays until something
        // says otherwise, and "transcribing…" beside the cursor forever is worse
        // than nothing. Three minutes is far past any real decode and far short
        // of forever.
        if value {
            transcribeWatchdog = Timer.scheduledTimer(withTimeInterval: 180, repeats: false) { [weak self] _ in
                self?.redacting = false
                self?.wait(false, span: nil)
            }
        }
        layoutContent()
    }

    /// Take a banner down early — for one that was a promise ("transcribing…")
    /// rather than a notice, and has now been kept. Without this the promise
    /// outlives the thing it promised by however long its timer had left.
    ///
    /// `animated:` survives as a no-op parameter with two call sites
    /// (`OverlayStates`, `showSentPrompt`) rather than a rename through them: it
    /// asked for a transition, and since 2026-09-18 there is no transition to
    /// ask for — a flash is taken down in one frame however it ends.
    func clearFlash(animated: Bool = true) {
        guard let message = flashMessage else { return }
        endFlash(message)
    }

    /// A dictation started / stopped.
    /// **Wispr Flow's microphone is open on a sentence this app is not
    /// running** (2026-09-18) — the chip's one job here is to say so in colour.
    ///
    /// Fed from `AppDelegate.wisprIsHearing`, which is the same edge the music
    /// pause rides and the only witness that works in every engine. A relayout
    /// rather than a redraw because the glyph is chosen in `layoutContent`, and
    /// this changes at most twice a sentence.
    private(set) var wisprHearing = false

    /// **Out of sight while he frames a crop** (2026-09-23) — the halo's
    /// `veiled`, for the chip. Victor: *"și tooltipul să dispară pe durata
    /// dragului"*. The content is hidden and nothing else changes, so every
    /// state that moves meanwhile is already drawn when the drag ends; a few
    /// seconds of an empty, click-through-sized window under a full-screen
    /// crop overlay is not the all-day swallow `orderOut` exists to prevent.
    var veiled = false {
        didSet { if veiled != oldValue { root.isHidden = veiled } }
    }

    /// The sentence in flight is kamikaze — see `kamikazeRow`.
    private(set) var kamikaze = false

    /// Right ⌘⌥ is held for the sentence — the corner gesture bar stays down.
    private(set) var heldPair = false

    /// A wheel crop is up, and where it is — the corner bar draws the mouse
    /// for it (2026-10-07). Nil when none is.
    private(set) var cropPhase: GestureHintBar.CropPhase?

    /// The pointer moved where no monitor of this window could see it — a
    /// crop's swallowed drag (`HotkeyTap.onAreaMoved`).
    func pointerMovedUnseen() {
        hintBar.pointerMoved(NSEvent.mouseLocation)
    }

    /// Left ⌃⌥⌘ is held for the trackpad's swipes — the corner bar shows them
    /// (2026-10-20, `HotkeyTap.onTrackpadHints`).
    private(set) var trackpadHints = false

    func setTrackpadHints(_ on: Bool) {
        guard trackpadHints != on else { return }
        trackpadHints = on
        updateHintBar()
    }

    /// No Logitech mouse attached — a sentence's corner bar is the trackpad's
    /// (2026-10-20, `MouseDevices`).
    private(set) var noMouse = false

    func setNoMouse(_ on: Bool) {
        guard noMouse != on else { return }
        noMouse = on
        updateHintBar()
    }

    func setCropPhase(_ phase: GestureHintBar.CropPhase?) {
        guard cropPhase != phase else { return }
        cropPhase = phase
        updateHintBar()
    }

    private func updateHintBar() {
        guard ProcessInfo.processInfo.environment["RELAY_SHOOT"] == nil else { return }
        hintBar.update(.init(listening: listening, prompting: prompting, filming: filming,
                             kamikaze: kamikaze, interruptible: interruptible, interrupt: interrupt,
                             spawn: spawnMarked, held: heldPair, crop: cropPhase,
                             quick: asking, fingers: trackpadHints, noMouse: noMouse))
    }

    func setHeldPair(_ on: Bool) {
        guard heldPair != on else { return }
        heldPair = on
        layoutContent()
    }

    func setKamikaze(_ on: Bool) {
        guard kamikaze != on else { return }
        kamikaze = on
        layoutContent()
    }

    /// `🧠 fable/med` — the model this sentence switches its session to, nil for none.
    private(set) var modelSwitch: String?

    func setModelSwitch(_ label: String?) {
        guard modelSwitch != label else { return }
        modelSwitch = label
        layoutContent()
    }

    /// `🛑 Interrupt` — the sentence in flight must not wait in the agent's queue.
    private(set) var interrupt = false

    func setInterrupt(_ on: Bool) {
        guard interrupt != on else { return }
        interrupt = on
        layoutContent()
        updateHintBar()
    }

    /// The open sentence goes to the bound terminal, so 🔽 ← can mark it — the corner
    /// hints draw `🛑 interrupt` only then.
    private(set) var interruptible = false

    func setInterruptible(_ on: Bool) {
        guard interruptible != on else { return }
        interruptible = on
        updateHintBar()
    }

    /// The `💻 Local now  ⌘⌃X` row — nil when down, else whether it says
    /// `(loading)`; see `localNowRow`.
    private(set) var localNow: Bool?
    /// The row's words as drawn — `Local now  ⌘⌃X`, or, with a decode ahead
    /// armed, the countdown `💻 local in 3s / ⌘⌃X ...` (2026-10-07,
    /// `AutoLocal.rowText`; 10-06's `⌘⌃X - 💻 fallback, auto in 3s...` before).
    private var localNowShown: String?
    /// **The same, folded onto the `Transcribing...` line** (2026-10-22, Victor:
    /// *"după acel text … un emoji de calculator și să spui in … countdown-ul fix
    /// acolo după transcribing și scurtătura tot acolo după. Nu un rând separat,
    /// neintuitiv, confuz"*); only `— ⌘⌃X` in grey since 2026-10-27. While a sentence records the row
    /// stays a row — there is no Transcribing line to ride.
    private var localNowInline: String?
    /// The row is drawn on the Transcribing line rather than as its own.
    private var localNowFolded: Bool { transcribing && localNowInline != nil }

    /// - Parameters:
    ///   - countdown: seconds to the budget, when the local words go in on their own.
    func setLocalNow(_ on: Bool, loading: Bool = false, countdown: TimeInterval? = nil) {
        let next: Bool? = on ? (loading && countdown == nil) : nil
        let text = on ? AutoLocal.rowText(countdown: countdown, loading: loading, keys: Self.localNowKeys) : nil
        localNowInline = on ? AutoLocal.inlineText(keys: Self.localNowKeys) : nil
        // Once a second, as the whole seconds change — the one relayout this
        // row asks for while it counts (its width moves with the digit).
        guard next != localNow || text != localNowShown else { return }
        localNow = next
        localNowShown = text
        layoutContent()
        refreshOpacity()
    }

    static let localNowKeys = "⌘⌃X"
    static func localNowText(loading: Bool) -> String {
        AutoLocal.rowText(loading: loading, keys: localNowKeys)
    }

    /// For `GET /test/state` — the row as drawn, or nil.
    var localNowRowText: String? { localNowShown }
    /// The countdown as folded onto the Transcribing line, or nil — `GET /test/state.localNow.inline`.
    var localNowInlineText: String? { localNowFolded ? localNowInline : nil }
    /// Whether the » over the held sent-prompt dialog is up — `GET /test/state.heldSkip`.
    var heldSkipVisible: Bool { heldSkip.isVisible }
    /// Both frames, Cocoa points — the » must sit in the dialog's bottom-right corner.
    var heldSkipFrames: [String: Any] {
        func r(_ f: NSRect) -> [String: Double] { ["x": f.minX, "y": f.minY, "w": f.width, "h": f.height] }
        return ["panel": r(panel.frame), "skip": heldSkip.frame.map(r) ?? NSNull(), "held": spawnPanelHeld]
    }

    /// A new sentence may start now — see `readyRow`.
    private(set) var readyForNext = false
    /// `Ready for more` since 2026-10-22 (Victor: *"în loc de ready, scrie
    /// ready for more"*).
    static let readyText = "Ready for more"
    /// The word the yellow wash covers on that row — see `placeChangePulses`.
    static let readyLead = "Ready"

    /// **Up for at least this long once shown** (2026-10-22, Victor: *"să se vadă
    /// minim 2 s"*): Wispr answers ~0.3 s after the row comes up at 0.8 s, so 194 of
    /// 294 showings on Oct 21–22 lasted ≤ 1 s — a yellow blink on a vanishing row.
    static let readyMinimum: TimeInterval = 2
    private var readyShownAt: CFAbsoluteTime = 0
    private var readyHide: DispatchWorkItem?

    /// `hold`: keep a shown row its `readyMinimum` — false when what took it away
    /// (a start, a refusal) makes it untrue now.
    func setReadyForNext(_ on: Bool, hold: Bool = true) {
        if !on, readyHide != nil, hold { return }   // already counting down; the deadline does not move
        readyHide?.cancel()
        readyHide = nil
        if !on, hold, readyForNext, !Self.shooting {
            let left = Self.readyMinimum - (CFAbsoluteTimeGetCurrent() - readyShownAt)
            if left > 0 {
                let hide = DispatchWorkItem { [weak self] in
                    guard let self, self.readyForNext else { return }
                    self.readyHide = nil
                    self.readyForNext = false
                    self.layoutContent()
                }
                readyHide = hide
                DispatchQueue.main.asyncAfter(deadline: .now() + left, execute: hide)
                return
            }
        }
        guard readyForNext != on else { return }
        readyForNext = on
        if on { readyShownAt = CFAbsoluteTimeGetCurrent() }
        layoutContent()
        // **The yellow flash, then the plain row** (2026-10-22, Victor: *"să nu
        // fie cu verde, ci același fond ca de obicei … un flash, cum faci atunci
        // când fac o poză nouă … flash-ul e galben ca de obicei și dispare,
        // rămânând pe ecran tooltipul zicând Ready for more"*).
        if on { flashChange(readyPulse) }
    }

    /// The `📋 Re-paste ⌘⇧P` row is up — see `pasteRow`; `PasteHint` times it.
    private(set) var pasteHint = false

    func setPasteHint(_ on: Bool) {
        // A fade cut short (a new pulse, or `hide`) leaves the row at full
        // opacity for whatever comes next.
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            pasteRow.animator().alphaValue = 1
        }
        guard pasteHint != on else { return }
        pasteHint = on
        layoutContent()
        refreshOpacity()
    }

    /// **The row fades when its time is up** (2026-09-25, Victor: *"when the
    /// time expires for the paste again in the tooltip … it should fade for
    /// another half a second"*). Only the row: the chip is bare, so the row
    /// fading is what he sees go, and any other row on it stays put.
    /// `done` runs at the end; `PasteHint` drops the row there unless a new
    /// pulse came in meanwhile.
    func fadeOutPasteHint(seconds: TimeInterval, done: @escaping () -> Void) {
        guard pasteHint else { return done() }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = seconds
            pasteRow.animator().alphaValue = 0
        }, completionHandler: done)
    }

    func setWisprHearing(_ on: Bool) {
        guard wisprHearing != on else { return }
        wisprHearing = on
        layoutContent()
    }

    /// **A screen recording is running** (2026-09-18).
    ///
    /// It needs a row of its own and not a badge on an existing one, for the
    /// reason the shots row has one: this is a thing the sentence is *carrying*,
    /// and the icon column read downwards is where the chip says what it is
    /// carrying. It is also the one state here that keeps costing something
    /// while he is not looking — a hundred megabytes and a timer — so it must be
    /// impossible to leave running without noticing.
    private(set) var filming = false

    func setFilming(_ on: Bool) {
        guard filming != on else { return }
        filming = on
        filmStartedAt = on ? Date() : nil
        filmGlow.isHidden = !on
        if on {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1.0
            fade.toValue = 0.35
            let swell = CABasicAnimation(keyPath: "transform.scale")
            swell.fromValue = 1.0
            swell.toValue = 0.7
            let pulse = CAAnimationGroup()
            pulse.animations = [fade, swell]
            pulse.duration = 0.8
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            filmGlow.layer?.add(pulse, forKey: "pulse")
        } else {
            filmGlow.layer?.removeAnimation(forKey: "pulse")
        }
        if on {
            // One tick a second, and the row is a fixed string plus a clock, so
            // only the seconds label is touched — this must never reach
            // `layoutContent`, which re-measures every row while the chip is
            // following the cursor.
            let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.applyFilmText() }
            RunLoop.main.add(t, forMode: .common)
            filmTick = t
        } else {
            filmTick?.invalidate()
            filmTick = nil
        }
        layoutContent()
    }

    private var filmStartedAt: Date?
    private var filmTick: Timer?

    /// **Every recording this sentence carries, on one row** (2026-09-18) —
    /// since 2026-09-29 `🎞️ ×2(∑5s/25×📸) + 1s/5×📸 🔴`, Victor's own format:
    /// the finished clips summed (how many, total seconds, total frames), then
    /// the live one. Since 2026-10-16 the 🎞️ is a red dot and the trailing 🔴
    /// is gone: the dot glows while the screen is recording (`filmGlow`).
    ///
    /// **Both numbers, because they answer different questions.** The seconds are
    /// what he *spent*; the frames are what he *got*, and the second is not
    /// derivable from the first — the encoder drops a frame when it falls behind,
    /// so six seconds is *about* thirty frames. A recording that quietly caught
    /// half of what he thinks it did is the failure this row exists to make
    /// impossible.
    ///
    /// **One row for all of them**, not a row each: they are one kind of thing,
    /// the icon column is read downwards, and a chip that grew a row per
    /// recording would push the rows he actually reads out of his attention. The
    /// live one is last, still counting.
    ///
    /// **The camera goes in as a picture, never as a character** — this label
    /// carries a halo (`refreshChrome`), and a raw emoji in an attributed string
    /// on a haloed label draws the emoji and turns *every other glyph fully
    /// transparent*. That trap has cost this app a whole row twice, which is why
    /// `inline(Glyphs.emoji(…))` exists.
    private func filmAttributed() -> NSAttributedString {
        let out = NSMutableAttributedString()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: filmFont,
            .foregroundColor: filmInfo.textColor ?? NSColor.white,
        ]
        func text(_ t: String) { out.append(NSAttributedString(string: t, attributes: attrs)) }
        func shot() { out.append(Self.inline(Self.shotMarkGlyph, font: filmFont)) }
        if !filmsCarried.isEmpty {
            let seconds = filmsCarried.reduce(0) { $0 + $1.seconds }
            let frames = filmsCarried.reduce(0) { $0 + $1.frames }
            text(String(format: "×%d(∑%.0fs/%d×", filmsCarried.count, seconds, frames))
            shot()
            text(")")
        }
        if filming {
            if !filmsCarried.isEmpty { text(" + ") }
            text(String(format: "%.0fs/%d×", Date().timeIntervalSince(filmStartedAt ?? Date()), filmFrames?() ?? 0))
            shot()
        }
        return out
    }

    private var filmFont: NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: hintFont.pointSize, weight: .regular)
    }

    /// The 📸 that rides inside the row's text, at the text's own size and not
    /// the icon column's — here it is punctuation, not a row's subject.
    private static let shotMarkGlyph = Glyphs.emoji("📸", ink: 13)

    /// **The frame count, pulled not pushed** — `MicRecorder.voicedSeconds`'
    /// arrangement, and its reason: the overlay asks when it is about to draw
    /// and never learns what a recorder is.
    var filmFrames: (() -> Int)?

    /// The finished recordings this sentence is carrying, oldest first.
    private var filmsCarried: [(seconds: TimeInterval, frames: Int)] = []

    /// **What the sentence ends up carrying, after a recording stops.**
    ///
    /// The row was hidden the moment he stopped, on the argument that there was
    /// nothing left to *watch*. That was wrong by the chip's own rule: the icon
    /// column is *what this message is carrying*, and `📸 ×3` does not disappear
    /// when the shutter stops either.
    func addFilmCarried(seconds: TimeInterval, frames: Int) {
        filmsCarried.append((seconds, frames))
        layoutContent()
    }

    func clearFilmsCarried() {
        guard !filmsCarried.isEmpty else { return }
        filmsCarried = []
        layoutContent()
    }

    /// **The once-a-second tick, and it relayouts only when the row got wider.**
    ///
    /// A per-tick timer must never re-measure every row of a chip that is
    /// following the cursor. The seconds alone would have been free — tabular
    /// digits — but the frame count crosses `9 → 10` and `99 → 100`, and a row
    /// left at its old width clips the last digit. So the width is asked of the
    /// string's length, which changes two or three times in a whole recording,
    /// and `layoutContent` is reached on exactly those ticks.
    private func applyFilmText() {
        guard filming else { return }
        let next = filmAttributed()
        let grew = next.string.count != filmInfo.attributedStringValue.string.count
        filmInfo.attributedStringValue = next
        if grew { layoutContent() }
    }

    /// Three dots across, centred on the dot. It spills out of the row on every
    /// side, which is the point — nothing above it clips.
    private func placeFilmGlow() {
        let d = Self.filmDotSize * Self.filmGlowScale
        filmGlow.frame = NSRect(x: (filmGlyph.frame.midX - d / 2).rounded(),
                                y: (filmGlyph.frame.midY - d / 2).rounded(), width: d, height: d)
    }

    /// **A red dot, drawn, not an emoji** (2026-10-16, Victor: *"change the icon
    /// … for a movie to the red dot, not the emoji of a cinema movie roll"*) —
    /// 📹 until 2026-10-04, then 🎞️. A flat circle so the glow round it reads
    /// as its own light; 🔴 has a highlight of its own baked in.
    private static let filmGlyphImage = NSImage(size: NSSize(width: filmDotSize, height: filmDotSize),
                                                flipped: false) { rect in
        NSColor.systemRed.setFill()
        NSBezierPath(ovalIn: rect).fill()
        return true
    }

    // MARK: - The live caption (2026-09-25; a subtitle band since 2026-09-26)

    /// **The words he is saying, as a film subtitle across the top of the
    /// screen** — `LiveCaptionBand`. It left the chip on 2026-09-26 (*"îl scoți
    /// așadar din tooltip"*): a line that has to be *read while it moves* needs
    /// a fixed place and a uniform glide, and a row riding the pointer had
    /// neither. The chip only keeps the two entry points so `AppDelegate`'s
    /// wiring and `POST /test/live-caption` are unchanged; `setListening(false)`
    /// closes the band like it closed the row.
    let liveCaption = LiveCaptionBand()

    /// Opens the band for the sentence (or fades it out).
    func setLiveCaptionOpen(_ open: Bool) {
        liveCaption.setOpen(open)
    }

    /// Everything heard so far, as the recogniser has it now — revisions
    /// included. A caption only: what is *delivered* still arrives through
    /// `didTranscribe`.
    func setLiveCaption(_ committed: String, partial: String = "", gentle: Bool = false) {
        liveCaption.setText(committed: committed, partial: partial, gentle: gentle)
    }


    func setListening(_ value: Bool) {
        guard listening != value else { return }
        listening = value
        // The count belongs to one dictation. Zeroing it here rather than when the
        // message is sent means the row never opens showing the last dictation's
        // total for the split second before the first shot lands.
        if value { shotCount = 0; listenOpenedAt = CACurrentMediaTime() }
        if !value { liveCaption.setOpen(false); opening = false; clearWake() }
        refreshTitle()
        layoutContent()          // the recording row lives and dies with this state
        reposition()             // …and the chip snaps back to the cursor
        if value { startPulse(); startWarmth(); startElapsed(); startOverrun() }
        else { stopPulse(); stopWarmth(); stopElapsed(); stopOverrun(); listeningSince = nil }
    }

    /// Freeze the ramp at one frame, for `OverlayStates` alone.
    ///
    /// A photograph of a moving colour has to choose which moment it is of, and
    /// the catalogue chooses three. `nil` hands the row back to the clock, which
    /// is what every other caller wants and what no other caller has to ask for.
    func pinListenWarmth(_ value: Double?) {
        warmthPinned = value.map { CGFloat(max(0, min(1, $0))) }
        if warmthPinned != nil { stopWarmth() }
        applyEngineText()
    }

    /// The same freeze for the wait, and it became necessary the day the seconds
    /// came off the row.
    ///
    /// While `Transcribing... 4s` carried a number, a photograph of this state
    /// said what it was about whatever moment it was taken at. Now the fill is
    /// the *only* thing that varies, and `setTranscribing(true)` with no audio
    /// behind it means no deadline, which `transcribeWarmth` answers with a full
    /// bar — so the catalogue's one picture of the wait would have been the one
    /// frame in which nothing is waiting.
    func pinTranscribeWarmth(_ value: Double?) {
        transcribePinned = value.map { CGFloat(max(0, min(1, $0))) }
        if transcribing { transcribeLabel.attributedStringValue = transcribeString }
    }

    /// How many pictures this dictation is carrying, the automatic context capture
    /// included — he took one picture by starting to talk and the rest with F3, and
    /// a count that omitted the first would disagree with what the agent receives.
    func setShotCount(_ count: Int) {
        guard shotCount != count else { return }
        let more = count > shotCount
        shotCount = count
        layoutContent()          // the number can widen the row
        if more, CACurrentMediaTime() - listenOpenedAt > Self.changePulseQuiet { flashChange(shotsPulse) }
    }

    /// Show the prompt on its way to the agent, whole, so Victor can see exactly
    /// what the model heard — a mis-transcription is much cheaper to catch here than
    /// three tool calls later.
    ///
    /// The prompt is **held**, not already gone: for `hold` seconds it sits here
    /// with a Cancel button, and only then does it reach the outbox. That is what
    /// makes the button mean something — a prompt already written cannot be
    /// recalled, since the agent polls the queue every couple of seconds and may
    /// have started acting on it before Victor's hand reaches the mouse.
    ///
    /// Returns false if there was nothing worth showing, in which case the caller
    /// still owns the message and must release it itself.
    @discardableResult
    func showSentPrompt(_ text: String, hold: TimeInterval, shots: [String] = [],
                        stamps: [String] = [],
                        selection: String? = nil,
                        words: String? = nil, warning: String? = nil,
                        heard: String? = nil,
                        inlineShots: [Int: String] = [:],
                        inlineFrames: [Int: (path: String, pixels: CGSize)] = [:],
                        pointers: [Int: CGPoint] = [:],
                        films: [(poster: String, seconds: TimeInterval, frames: Int)] = [],
                        buttons: Bool = true, spawnFolder: String? = nil) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let quoted = selection?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        // **A selection with no words is still worth holding.** It stopped being
        // part of `text` when it moved above the words, so a highlight sent with
        // nothing said would have gone straight out past the Cancel button that
        // exists for exactly that case.
        guard !trimmed.isEmpty || quoted != nil else { return false }
        // A prompt still on screen has not been released yet. Let it go first, so
        // two dictations in quick succession reach the agent in the order spoken.
        resolvePrompt(send: true)

        // **Nothing said before this panel existed is still true on it.** Every
        // flash raised on the way here is about getting *to* here — `⏳
        // transcribing…` most of all, which is a promise about the very transcript
        // this panel is now showing. The hint row is the panel's last row, so a
        // leftover sits under the words as a caption that contradicts them.
        //
        // Cleared here rather than at each call site, which is where it was and
        // is why it broke: the site that used to take the ⏳ down stopped
        // flashing, and nothing else knew it had inherited the job. The panel
        // opening is the one moment that is true of every path into it.
        //
        clearFlash(animated: false)

        sentPrompt = trimmed
        // Split the preview back into "what he said" and "what the app added",
        // which is the line the editor is allowed to cross. The words come in
        // separately rather than being guessed at, and the prefix test is what
        // proves the two agree; when they do not — a message with no words at
        // all, a preview built some other way — `promptWords` stays nil and the
        // text is simply not editable, which is the honest failure.
        let spoken = words?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        if let spoken = spoken, trimmed.hasPrefix(spoken) {
            promptWords = spoken
            promptExtras = String(trimmed.dropFirst(spoken.count))
        } else {
            promptWords = nil
            promptExtras = ""
        }
        promptHold = hold
        promptButtons = buttons
        promptSpawnFolder = spawnFolder
        // Zipped here rather than taken as one list, so the caller keeps handing
        // over the paths it already had. A short `stamps` — the documentation
        // shots, an older call — simply leaves the tail unstamped instead of
        // crashing on an index.
        promptShots = shots.enumerated().map {
            (path: $0.element, stamp: $0.offset < stamps.count ? stamps[$0.offset] : "")
        }
        promptInlineShots = inlineShots
        promptInlineFrames = inlineFrames
        promptPointers = pointers
        promptFilms = films
        promptSelection = quoted
        // Handed in with the prompt rather than through a setter of its own:
        // `showSentPrompt` resolves any panel still on screen first, and that
        // clears this — so a warning set before the panel opened would be wiped
        // by the panel opening.
        promptWarning = warning
        promptHeard = heard?.nilIfEmpty
        // The narrow overlay's own truncated `↪ …` receipt goes: this panel shows
        // the same selection, quoted and at the top, and two of them is one too
        // many.
        self.selection = nil
        // **It unfolds out of the cursor, not out of the corner.** Parking at the
        // top-left first and then growing there put the panel somewhere Victor was
        // not looking, with nothing linking it to the gesture that produced it —
        // the words arrived in a corner of the screen as if some other app had
        // opened a window. Leaving it where the chip already is — under his hand,
        // where he has been watching the recording row — and handing the
        // destination to the animation instead makes the corner the place it
        // *arrives*: it swells out of the pointer and settles top-left.
        // **Superseded 2026-10-08: it sneaks in from the left edge** — see
        // `layoutContent`. The corner is still where it arrives.
        //
        // Same argument as the bind flight, run backwards. There the travel says
        // *that window is now this chip*; here it says *what you just said is now
        // this panel*.
        //
        // The origin is handed over rather than applied, because the destination's
        // y depends on a height only `layoutContent` knows: what is stored is the
        // top-left **corner**, and the frame is built from it once the rows have
        // been measured.
        if let screen = Self.screenUnderMouse() ?? NSScreen.main {
            let area = screen.visibleFrame
            unfoldOrigin = NSPoint(x: area.minX + margin, y: area.maxY - margin)
            homeScreen = screen
            promptAtomHome = PromptAtom.home(in: area)
        }
        promptHoverPaused = false
        promptShownAt = Date()
        promptPointerAtShow = NSEvent.mouseLocation
        promptPointerMoved = false
        // Out in one frame, not faded: the chip it was would otherwise cross the
        // screen as a ghost on the panel's slide in.
        panelOpacityShown = Self.panelRestAlpha
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            panel.animator().alphaValue = Self.panelRestAlpha
        }
        applyTitleText()         // the first line names the recipient (`panelRecipient`)
        layoutContent(animated: true)
        refreshOpacity()

        startPromptCountdown(hold: hold)
        return true
    }

    // MARK: - Autosend: the pointer on the panel stops the clock

    /// **The pointer on the panel holds it** (Victor, 2026-09-23: *"dacă pun
    /// mouse-ul pe acel panel de stânga sus, [să] rămână [și] să se oprească din
    /// trimitere până când iau mouse-ul de pe el, în modul de auto send"*).
    ///
    /// Autosend's panel is a one-second receipt with no buttons, so until now
    /// the only way to stop a sentence he saw was wrong was to beat that second
    /// to ⎋. Reaching for the panel is the gesture he already makes when he
    /// wants to look at something — so the reach itself is what stops the
    /// clock, and ⏎, ⎋ or a click still answer it while it waits.
    ///
    /// **Autosend only.** With Send and Cancel on the panel the hand is on its
    /// way to one of them, and the clock is what the green button counts down —
    /// freezing it under the pointer would change what the button says in the
    /// moment he is aiming at it.
    ///
    /// **Leaving restarts the hold whole, it does not resume it.** Resumed, a
    /// hover that began at 0.9 s would send the instant the pointer left — the
    /// sentence going out from under the hand that just let go of it. Restarted,
    /// leaving buys the same one-second receipt the panel opened with: the
    /// clock-stops-in-the-field rule of the editor, applied to the pointer.
    ///
    /// **Read from geometry, not only from `mouseEntered`.** The panel swells out
    /// of the cursor and slides to the corner (`unfoldOrigin`), so the pointer
    /// is inside it for the first frames of every prompt and a stationary cursor
    /// never gets the `mouseExited` for a window that moved away from it. The
    /// check is `panel.frame` against `NSEvent.mouseLocation`, run on every
    /// hover edge and on the countdown's tick, and ignored until the unfold has
    /// landed. Nothing here touches key status: tracking areas report hover to a
    /// panel that cannot become key, and `.activeAlways` is what lets them.
    private var promptHoverPaused = false
    private var promptShownAt: Date?
    /// `layoutContent`'s slide is `sneakIn`; a hair past it so the first frame
    /// read is the corner, not a panel still on its way in.
    private static let hoverPauseSettle: TimeInterval = sneakIn + 0.03
    /// The prompt's slide in from the left edge (`layoutContent`).
    static let sneakIn: TimeInterval = 0.3
    /// The one sign it is waiting, in the row flashes use — and the keys that
    /// still answer it, since there are no buttons to show them on.
    private static let hoverPauseHint = "⏸ Paused — ⏎ to send, ⎋ to cancel"

    private var showsHoverPause: Bool { promptHoverPaused && sentPrompt != nil && !editingPrompt }

    /// **Only a pointer that moves onto the panel pauses it** (2026-09-26, TD20,
    /// TL25). A long prompt's panel unfolds over most of the screen, and a
    /// pointer that was simply resting where the panel landed read as a reach
    /// for it: autosend held forever, nothing delivered, the relay busy until
    /// someone pressed ⎋ by hand — twice in the test plan's runs, with the
    /// harness's pointer and a 4826-char sentence. So the pointer is taken at
    /// the panel's appearance, and until it has moved (`promptPointerSlack`
    /// points, a hand's twitch being a reach too) being inside the panel is not
    /// a hover.
    private var promptPointerAtShow: NSPoint?
    private var promptPointerMoved = false
    private static let promptPointerSlack: CGFloat = 2

    /// A hand on the panel: the pointer inside its frame, the panel landed, and
    /// the pointer moved since it appeared. Geometry for the reasons above.
    private func pointerReachedPanel() -> Bool {
        guard sentPrompt != nil, let shown = promptShownAt,
              Date().timeIntervalSince(shown) >= Self.hoverPauseSettle else { return false }
        let pointer = NSEvent.mouseLocation
        if !promptPointerMoved, let at = promptPointerAtShow,
           hypot(pointer.x - at.x, pointer.y - at.y) > Self.promptPointerSlack {
            promptPointerMoved = true
        }
        return panel.isVisible && promptZone.contains(pointer) && promptPointerMoved
    }

    /// `PromptAtom.zone`, for the state the prompt is in.
    private var promptZone: NSRect {
        PromptAtom.zone(atom: promptAtomHome, panel: panel.frame, revealed: panelRevealed)
    }
    private var panelRevealed: Bool { panelOpacityShown == 1 }

    /// **The whole panel is gone until the hand reaches the atom, then solid**
    /// (2026-11-06, `PromptAtom`; sketched at 30 % from 2026-11-05: Victor, *"dacă
    /// mut mouse-ul pe el … opaque complet"*). The window's alpha, so the words and
    /// the pictures go with the surface. While the transcript is edited the hand is
    /// on the keyboard, and the words being corrected stay solid. The held spawn
    /// dialog answers its own question: it is inactive, and its pointer rule is its own.
    private var panelOpacity: CGFloat {
        let handOn = editingPrompt || (spawnPanelHeld ? pointerReadsSpawnPanel : pointerReachedPanel())
        return handOn ? 1 : Self.panelRestAlpha
    }

    /// The last target, because this runs on every pointer move and a write would
    /// cut a running fade short. Nil on the chip.
    private var panelOpacityShown: CGFloat?

    private func syncPanelOpacity() {
        guard !spawnPanelFading, spawnPanelHeld || !anchored else { return }
        let target = panelOpacity
        guard target != panelOpacityShown else { return }
        panelOpacityShown = target
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = Self.panelHandFade
            panel.animator().alphaValue = target
        }
        syncPromptAtom()
        // The panel ignored the mouse until now, so its tracking area may never
        // report the pointer already on it: the ✕ goes by the same edge.
        if sentPrompt != nil { setHovering(target == 1) }
    }

    /// **The prompt at rest is the atom** (2026-11-06, Victor: *"pune în loc o
    /// animație … dacă dau cu mouse-ul pe el apare abia atunci … dialogul acela
    /// opac"*). Up from the moment the panel would have rested until the moment it
    /// would have gone: a held prompt and the dialog kept after the send both count.
    private let promptAtom = PromptAtom()
    private var promptAtomHome: NSRect = .zero
    /// **Reverse tunnel stands in the atom's place while it has a take to play**
    /// (2026-11-10, `CornerTunnel`); the atom only where it has none.
    var cornerTunnel: CornerTunnel?

    /// An invisible panel still takes the clicks of the whole rectangle (see
    /// `orderOut` in `refreshPresence`'s rule), so at rest it lets them through.
    private func syncPromptAtom() {
        guard !Self.shooting else { return }
        let owned = sentPrompt != nil || spawnPanelHeld
        let resting = owned && !panelRevealed
        if resting, cornerTunnel?.hold(true, atom: promptAtomHome) != true {
            promptAtom.show(at: promptAtomHome, level: panel.level, sharing: panel.sharingType)
        } else {
            promptAtom.hide()
            if !resting { cornerTunnel?.hold(false, atom: promptAtomHome) }
        }
        if !owned { cornerTunnel?.release() }
        if !spawnPanelHeld, !spawnPanelFading { panel.ignoresMouseEvents = sentPrompt != nil && resting }
    }

    private func syncHoverPause() {
        guard sentPrompt != nil, !promptButtons, !editingPrompt,
              let shown = promptShownAt,
              Date().timeIntervalSince(shown) >= Self.hoverPauseSettle
        else { return }
        let over = pointerReachedPanel()
        guard over != promptHoverPaused else { return }
        promptHoverPaused = over
        if over {
            // The deadline goes, the tick stays: it is what notices a pointer
            // that left without a `mouseExited`.
            promptTimer?.invalidate(); promptTimer = nil
            promptDeadline = nil
            Log.info("autosend held — the pointer is on the panel")
        } else {
            startPromptCountdown(hold: promptHold)
            Log.info("autosend resumed — \(promptHold)s from now")
        }
        layoutContent()
    }

    /// `OverlayStates` shoots in the millisecond it sets a state up, with no
    /// pointer anywhere near the panel — this is the paused state's way in.
    func pinHoverPause() {
        guard sentPrompt != nil, !promptButtons else { return }
        promptHoverPaused = true
        promptTimer?.invalidate(); promptTimer = nil
        promptDeadline = nil
        layoutContent()
    }

    /// **The words on their own** — what Victor actually said, without the
    /// `📸 ×2 0:38` and `↪` lines the preview adds under them. It is the half of
    /// the panel he is allowed to edit, and the half that ends up in the outbox;
    /// the rest is the app describing what it is carrying, which there is no
    /// sense in letting him rewrite.
    private var promptWords: String?
    /// Everything the preview shows after the words, kept so the two can be put
    /// back together when an edit ends.
    private var promptExtras = ""
    /// The hold this prompt was given, kept because an edit **restarts** the
    /// countdown rather than resuming it: what is on screen after an edit is not
    /// the text the clock was started for.
    private var promptHold: TimeInterval = 0
    /// Whether this prompt has a Send and a Cancel on it — false under Autosend,
    /// where the panel is a receipt rather than a decision. See the row's layout.
    private var promptButtons = true
    /// Whether this dictation opens a **new** terminal instead of going to the
    /// bound one — ⇧ + the wheel. It changes one thing on the panel, the verb on
    /// the green button, and that is the point: `Send` and `Start New` are two
    /// different decisions, and the button is the last place the difference can
    /// still be seen before it is taken.
    ///
    /// Handed in with the prompt rather than read off `spawnLabel`, which is the
    /// chip's business and is also what the paste-at-the-caret mode borrows.
    /// It is the folder's name, not a flag, for the first line's sake
    /// (`panelRecipient`): by the time the panel is up the chip has already
    /// let its spawn label go.
    private var promptSpawnFolder: String?
    private var promptSpawning: Bool { promptSpawnFolder != nil }
    private var editingPrompt = false

    /// Click on the words → they become a text field, and the countdown stops
    /// while he is in it.
    ///
    /// **Because a local Whisper transcript is sometimes fluent nonsense.** The
    /// panel already existed to let him *see* what was heard before it went out,
    /// and the only two answers it offered were send it or lose the sentence and
    /// say it again. One wrong word in forty is not worth saying again, and it is
    /// exactly what the model gets wrong — so the third answer, fix it, is the
    /// one this panel was missing.
    ///
    /// The clock stops rather than running on: he is typing, and a dictation that
    /// went out from under his hands mid-word would be the one failure worse than
    /// the mis-transcription. It restarts, whole, when he leaves the field —
    /// clicking away means "that's right now", and the new text deserves the same
    /// read-through the old one got.
    /// Internal rather than fileprivate so `OverlayStates` can photograph the
    /// editing panel; the only caller in the app is still the click below.
    func beginPromptEdit() {
        guard !editingPrompt, sentPrompt != nil, let words = promptWords else { return }
        editingPrompt = true
        syncPanelOpacity()

        promptTimer?.invalidate(); promptTimer = nil
        countdownTimer?.invalidate(); countdownTimer = nil
        promptDeadline = nil
        setSendTitle("⏎ \(sendVerb)")

        // The decorations go while he is in the field: they are not his words, so
        // they must not be in the box he is typing in, and a second read-only
        // label under it would be a row appearing at the moment the panel should
        // be getting simpler.
        promptLabel.stringValue = words
        // The rich read-only text set its own runs; the field types in the panel's.
        promptLabel.font = promptFont
        promptLabel.textColor = .labelColor
        promptLabel.isEditable = true
        promptLabel.isSelectable = true
        promptLabel.wantsLayer = true
        promptLabel.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.10).cgColor
        promptLabel.layer?.cornerRadius = 4
        layoutContent()

        // A panel that never takes the caret has to take it now — `.nonactivating`
        // is what makes that safe: it becomes key without the app activating, so
        // the terminal behind it stays the frontmost app and comes straight back
        // when the field is done.
        panel.wantsKey = true
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(promptLabel)
        promptLabel.currentEditor()?.selectedRange = NSRange(location: words.count, length: 0)

        // **Nothing takes him out of the field except Send or Cancel.** There
        // used to be a global click monitor here that ended the edit the moment
        // he clicked in another app, and a click on the panel around the field
        // did the same — both then restarted the countdown, i.e. a message he was
        // in the middle of correcting went back to being one that sends itself
        // shortly. Editing is a decision to change what goes out; it ends when he
        // says it does.
    }

    /// The panel grows with what he types: the transcript row is measured from
    /// the string, so a longer one needs a taller panel to stay whole.
    func controlTextDidChange(_ obj: Notification) {
        guard editingPrompt else { return }
        layoutContent()
    }

    /// Leave the field. `resume` restarts the countdown; the send path does not,
    /// because it is about to take the prompt away entirely.
    /// Leave the field. Reached only from `resolvePrompt` now — Send or Cancel —
    /// which is why nothing here restarts the countdown: there is no longer a way
    /// out of the field that leaves the message still waiting to go.
    fileprivate func endPromptEdit() {
        guard editingPrompt else { return }
        editingPrompt = false
        promptWords = promptLabel.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)

        promptLabel.isEditable = false
        promptLabel.isSelectable = false
        promptLabel.layer?.backgroundColor = NSColor.clear.cgColor
        // Hand the keyboard back. `orderOut` then `orderFrontRegardless` is what
        // drops key status without asking anyone to take it: there is no API for
        // "give it back to whoever had it", and the window server does exactly
        // that on its own the moment this panel stops being key.
        panel.wantsKey = false
        panel.makeFirstResponder(nil)
        panel.orderOut(nil)
        panel.orderFrontRegardless()

        sentPrompt = [promptWords, promptExtras.nilIfEmpty].compactMap { $0 }.joined()
        layoutContent()
        syncPanelOpacity()
    }

    /// **What the green button promises.** A spawn does not send a message to a
    /// session, it opens one — and a button that said `Send` for both was the
    /// panel's only lie: same words, same panel, two destinations, one of which
    /// does not exist yet.
    private var sendVerb: String { promptSpawning ? "Start New" : "Send" }

    /// Set the title and let the pill grow to hold it. The 128 was a constant
    /// while the label was, and `Start New 25s` does not fit in it; the floor
    /// keeps the ordinary case exactly the width it has always been, and the
    /// layout already positions Send off its own `frame.width`.
    private func setSendTitle(_ text: String) {
        sendButton.title = text
        let font = NSFont.systemFont(ofSize: 14, weight: .medium)
        let w = ceil((text as NSString).size(withAttributes: [.font: font]).width) + 28
        sendButton.frame.size.width = max(128, w)
    }

    private func startPromptCountdown(hold: TimeInterval) {
        promptDeadline = Date().addingTimeInterval(hold)
        updateCancelTitle()

        promptTimer?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: hold, repeats: false) { [weak self] _ in
            self?.resolvePrompt(send: true)
        }
        RunLoop.main.add(timer, forMode: .common)
        promptTimer = timer

        // Four ticks a second: the number on the button should count down
        // smoothly rather than jump, since it is the only thing telling him
        // whether he still has time to reach for it.
        countdownTimer?.invalidate()
        let tick = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.updateCancelTitle()
            self?.syncPanelOpacity()
            self?.syncHoverPause()
        }
        RunLoop.main.add(tick, forMode: .common)
        countdownTimer = tick
    }

    private func updateCancelTitle() {
        guard let deadline = promptDeadline else { return }
        let left = max(0, Int(ceil(deadline.timeIntervalSinceNow)))
        setSendTitle("⏎ \(sendVerb) \(left)s")
        // ⎋ named on the button for the same reason ⏎ is named on Send: the key
        // works whether or not it says so, and a countdown is the worst moment
        // to be looking for the mouse.
        cancelButton.title = "⎋ Cancel"
    }

    /// The single exit from the displayed-prompt state: collapse back to the
    /// small overlay and tell the delegate whether to release the message or bin
    /// it. Fires once — every later call finds `sentPrompt` already nil.
    private func resolvePrompt(send: Bool) {
        guard sentPrompt != nil else { return }
        // **The send flight's raw material, taken a breath before the state is
        // cleared.** The panel is invisible to screen capture (`sharingType`),
        // so the only picture of it is the one it draws of itself, here, at the
        // frame it was just read at. `releaseHeld` flies it to the terminal the
        // words were sent to. A cancel leaves nothing behind to fly.
        // At rest the flight leaves the atom: the dialog's rectangle is empty air.
        promptFarewell = send ? (panelRevealed ? panel.frame : promptAtomHome) : nil
        // **Held for every send that has a flight to make, not only a spawn**
        // (Victor, 2026-09-07: *"când pleacă mesajul din dialog către terminal
        // existent, la fel … abia atunci începe să facă fade dialogul"*). The
        // spawn learned this first because it *had* to — the window it flies to
        // does not exist yet — but the argument was never about spawning: an
        // outline leaving a dialog that is already gone is an outline leaving
        // nothing, and the panel vanishing a beat before it is what made the
        // ordinary send read as a dismissal rather than a delivery.
        //
        // `AppDelegate` owns the release from here on, and every path releases:
        // the flight's, and the three that have no flight to make (an IDE or
        // keystroke target, whose window this app cannot honestly name; a window
        // that could not be found; a send with no panel behind it).
        let holdForSpawn = send
        // Leave the field before anything else: it owns the text being resolved,
        // and it is holding the keyboard.
        endPromptEdit()
        let edited = promptWords
        promptTimer?.invalidate()
        promptTimer = nil
        countdownTimer?.invalidate()
        countdownTimer = nil
        promptDeadline = nil
        sentPrompt = nil
        promptWords = nil
        promptExtras = ""
        promptSpawnFolder = nil
        promptShots = []
        promptInlineShots = [:]
        promptAnimates = false
        syncGIFTicker()
        promptInlineFrames = [:]
        promptPointers = [:]
        promptFilms = []
        promptSelection = nil
        promptWarning = nil
        promptHeard = nil
        if holdForSpawn {
            spawnPanelHeld = true
            // **Inactive while held** (2026-10-04, Victor: *"să rămână dialogul
            // acela sus inactiv, adică să nu pot să dau hover pe el sau click pe
            // el"*): it is there to be read, and a hover would bring the ✕ and a
            // relayout back onto a prompt that has already gone.
            panel.ignoresMouseEvents = true
            setHovering(false)
            spawnHoldPointer = NSEvent.mouseLocation
        } else {
            applyTitleText()
            layoutContent()
            reposition()
            refreshOpacity()
        }
        // Last, and with the state already cleared: the delegate may well show
        // the next prompt from inside this call. The edited words travel with the
        // verdict rather than being fetched afterwards — by then this state is
        // gone, and it has to be gone before the next prompt can use it.
        onPromptResolved?(send, edited)
    }

    /// Release anything still being held — used when the app is going away and
    /// the choice is between sending it now and losing it.
    func flushHeldPrompt() { resolvePrompt(send: true) }

    /// Transient status in the subtitle row — which it also *summons*, since at
    /// rest that row is not on screen at all.
    ///
    /// **Every flash is bare** — see `refreshChrome`. It replaces a row on the
    /// chip rather than summoning a window around it, which is the difference
    /// between *a word changed* and *something opened and closed beside my hand*.
    /// It had a `bare:` parameter and one caller passing `true`; Victor's rule of
    /// 2026-09-02 made that the only behaviour there is.
    func flash(_ message: String, duration: TimeInterval = 2.0) {
        flashMessage = message
        // `layoutContent` takes the outgoing picture on its way past — see
        // `rememberChip` for why it has to be taken there and not here.
        layoutContent()
        reposition()             // still beside the pointer — a flash is not a reason to move
        refreshOpacity()
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            self?.endFlash(message)
        }
    }

    /// **A message is replaced in one frame** — no fade, no dissolve, no sweep.
    ///
    /// Three things have ended a flash. It was cut at the end of its timer (the
    /// row simply gone in the next frame); then a half-second alpha dissolve,
    /// which fixed the abruptness and left an asymmetry — the message *arrived*
    /// in one frame and *left* over half a second; then the oblique wipe, which
    /// made both ends the same event at the same speed and is what Victor
    /// finally rejected on 2026-09-18: *"there is a weird animation, like some
    /// sort of a cropping of the text … remove that animation and make it not
    /// flicker any kind of"*. See the journal, *The chip swaps in one frame*.
    ///
    /// So the instant swap is back, and this time it is the decision rather than
    /// the thing nobody had got round to improving: at an inch from what he is
    /// reading, dozens of times a day, the only transition that never costs him
    /// a glance is the one that is over before the next frame.
    private func endFlash(_ message: String) {
        guard flashMessage == message else { return }
        flashMessage = nil
        layoutContent()
        reposition()
        refreshOpacity()
    }

    /// Internal for the same reason `beginPromptEdit` is: the ✕ is a state, and
    /// a state that cannot be reached from `OverlayStates` cannot be documented.
    func setHovering(_ value: Bool) {
        guard hovering != value else { return }
        hovering = value
        // No ✕ while it is trailing the cursor. There it is a label, not a
        // window: an end-session button on something that moves away as you
        // reach for it is a button that means nothing. It comes back with the
        // panel — during a dictation, and on the prompt.
        closeButton.isHidden = !value || anchored
        if value {
            // A hidden view gets no mouse events, so its tracking area is stale
            // by the time it is revealed — without this the ✕ never lights up.
            closeButton.updateTrackingAreas()
            closeButton.needsDisplay = true
        }
        refreshOpacity()
        syncPanelOpacity()
        syncHoverPause()
    }

    /// The frame the panel sat at, taken in `resolvePrompt` the instant a prompt
    /// is released for sending — the send flight's raw material. Read and
    /// cleared by `AppDelegate.releaseHeld`.
    ///
    /// **A rectangle, and nothing else.** It carried the panel's own drawing
    /// (`panelImage()`, since the window is invisible to every screen capture)
    /// until 2026-09-07, when the flight became an outline — see `sendFlight`.
    var promptFarewell: CGRect?

    /// **A spawn's dialog stays on screen until its terminal exists** (Victor,
    /// 2026-09-07: *"dialogul dispare … înainte ca terminalul pornit să apară …
    /// așteaptă ca terminalul să pornească și abia apoi începe animarea"*).
    ///
    /// Every other resolved prompt collapses back to the chip in the same frame
    /// it is released, and for a delivery that is right: the words went to a
    /// session that is already open, so the panel has nothing left to say. A
    /// spawn is the one case where the destination **does not exist yet** — the
    /// terminal takes a few hundred milliseconds to appear — and collapsing on
    /// the way there left the gesture with a hole in the middle: the dialog was
    /// gone, nothing had arrived, and the outline then set off from a chip beside
    /// the pointer that had no visible connection to what had just been read.
    ///
    /// So the panel is simply **not relayouted** when a spawn is sent. The state
    /// behind it is cleared exactly as it always was — the delegate may raise the
    /// next prompt from inside that same call — and what stays is the last frame
    /// the views were laid out in, which is what he was reading. `AppDelegate`
    /// ends the hold with `releaseSpawnPanel` the moment the window is on screen,
    /// and any relayout in between (a new dictation, a flash) ends it too, since
    /// new state on the chip is by definition newer than this picture.
    private var spawnPanelHeld = false {
        didSet { if spawnPanelHeld != oldValue { syncHeldSkip() } }
    }
    /// **`»` over the held dialog** (2026-10-22, `HeldPromptSkip`): up for as
    /// long as the hold, a click fades the dialog now — the delivery goes on.
    private let heldSkip = HeldPromptSkip()

    private var heldSkipFollow: Timer?

    private func syncHeldSkip() {
        guard spawnPanelHeld, !Self.shooting else {
            heldSkipFollow?.invalidate()
            heldSkipFollow = nil
            return heldSkip.hide()
        }
        heldSkip.onClick = { [weak self] in
            guard let self, self.spawnPanelHeld else { return }
            Log.info("⏩ the sent prompt's dialog taken down by its » — the delivery carries on")
            self.releaseSpawnPanel(fadeOver: 0.15, force: true)
        }
        // After this turn of the run loop: the hold is set before the panel's
        // last layout, and the button belongs on the frame it ends up at.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.spawnPanelHeld, self.panel.isVisible, self.panelRevealed else { return }
            self.heldSkip.show(over: self.panel.frame, level: self.panel.level, sharing: self.panel.sharingType)
        }
        // **It follows the dialog** (night test 2026-10-23: the dialog still moved and
        // resized after the » went up — 44 pt in 0.3 s — and the » stayed behind, over
        // the words). 20 Hz while held; a frame that did not change costs a comparison.
        heldSkipFollow?.invalidate()
        var shownFor = NSRect.zero
        let t = Timer(timeInterval: 0.05, repeats: true) { [weak self] t in
            guard let self, self.spawnPanelHeld, self.panel.isVisible else {
                // The dialog went: the » with it, never left alone (Fable review 2026-10-23).
                t.invalidate()
                self?.heldSkip.hide()
                self?.heldSkipFollow = nil
                return
            }
            // **Only over a dialog that is on screen** (2026-11-06): at rest the
            // atom stands there, and a » alone in empty air would mean nothing.
            guard self.panelRevealed else {
                self.heldSkip.hide()
                shownFor = .zero
                return
            }
            let f = self.panel.frame
            guard f != shownFor else { return }
            shownFor = f
            self.heldSkip.show(over: f, level: self.panel.level, sharing: self.panel.sharingType)
        }
        RunLoop.main.add(t, forMode: .common)
        heldSkipFollow = t
    }
    /// The half second between the outline leaving and the panel being gone.
    private var spawnPanelFading = false

    /// Whether a spawn's dialog is currently being kept on screen.
    var isHoldingSpawnPanel: Bool { spawnPanelHeld }

    /// Dissolve the held dialog and collapse back to the chip.
    ///
    /// **The fade starts as the outline leaves, and runs while it travels**
    /// (Victor, 2026-09-07: *"imediat când chenarul din jurul dialogului pleacă
    /// către terminalul nou pornit, atunci să înceapă și fade-out-ul pe jumătate
    /// de secundă, în timp ce chenarul călătorește"*). The two are one gesture:
    /// the rectangle that leaves the dialog is what the dialog *becomes*, so the
    /// panel emptying out behind it is the other half of the same sentence —
    /// where cutting it in one frame reads as two unrelated things, and holding
    /// it to the end reads as a dialog that forgot to close.
    ///
    /// Nothing happens if the hold has already ended: the flight is fired from a
    /// background poll, and a dictation started in the meantime has taken the
    /// chip back.
    func releaseSpawnPanel(fadeOver seconds: TimeInterval = 0.5, force: Bool = false) {
        guard spawnPanelHeld else { return }
        if !force, pointerReadsSpawnPanel {
            lingerWhileRead(fadeOver: seconds)
            return
        }
        spawnLinger?.invalidate(); spawnLinger = nil
        spawnPanelHeld = false
        spawnPanelFading = true
        promptAtom.hide(fadeOver: seconds)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = seconds
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self = self, self.spawnPanelFading else { return }
            self.spawnPanelFading = false
            self.panel.ignoresMouseEvents = false
            self.layoutContent()
            self.reposition()
            self.refreshOpacity()
        })
    }

    /// **The pointer on the held dialog keeps it, even after the prompt has gone**
    /// (2026-10-05, Victor: *"dacă țin mouse-ul pe căsuța aceea care are textul,
    /// chiar dacă textul a plecat deja în terminal … chiar dacă nu pot da click să
    /// editez textul, când duc mouse-ul acolo trebuie să rămână pe ecran, să pot
    /// să citesc mai atent"*). The release waits while the pointer is inside the
    /// panel's frame and fades the moment it leaves. Still inactive — no hover,
    /// no ✕, no click (2026-10-04) — so it is read from geometry, polled at 10 Hz.
    /// A pointer that has not moved since the hold began is resting, not
    /// reading (the autosend rule, `promptPointerSlack`), and does not keep it.
    /// Anything that ends the hold — a dictation, a flash — ends this too.
    private var spawnHoldPointer: NSPoint?
    private var spawnLinger: Timer?

    private var pointerReadsSpawnPanel: Bool {
        let p = NSEvent.mouseLocation
        guard panel.isVisible, promptZone.contains(p) else { return false }
        guard let at = spawnHoldPointer else { return true }
        return hypot(p.x - at.x, p.y - at.y) > Self.promptPointerSlack
    }

    private func lingerWhileRead(fadeOver seconds: TimeInterval) {
        guard spawnLinger == nil else { return }
        Log.info("✨ the spawn's dialog stays — the pointer is on it")
        spawnLinger = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] t in
            guard let self = self else { t.invalidate(); return }
            guard self.spawnPanelHeld else { t.invalidate(); self.spawnLinger = nil; return }
            guard !self.pointerReadsSpawnPanel else { return }
            t.invalidate(); self.spawnLinger = nil
            Log.info("✨ the pointer left the spawn's dialog — it goes")
            self.releaseSpawnPanel(fadeOver: seconds)
        }
    }

    /// The hold is over because something else wants the chip. Called from
    /// `layoutContent`, so there is no state change that can draw over a held
    /// dialog and leave it half on screen.
    private func endSpawnHold() {
        spawnLinger?.invalidate(); spawnLinger = nil
        guard spawnPanelHeld || spawnPanelFading else { return }
        spawnPanelHeld = false
        spawnPanelFading = false
        panel.ignoresMouseEvents = false
        // Not `alphaValue = 1`: a fade already in the air is driven by the
        // animator, and only another animation on the same property replaces it.
        refreshOpacity()
    }

    /// Draw the overlay into a PNG — the only way left to *see* it.
    ///
    /// The window is excluded from every screen capture (`sharingType`), and
    /// `RELAY_CAPTURABLE=1` no longer buys it back on macOS 15: `screencapture`
    /// returns a transparent image, whole-display or `-l <windowid>`. So instead
    /// of asking the window server for the pixels, ask the view to draw itself.
    /// `SIGUSR1` triggers it (see `AppDelegate`), which means any state can be
    /// photographed from a shell while it is on screen.
    ///
    /// What comes out is the content, not the composite: the blur behind a panel
    /// is drawn by the window server and is simply absent here, so panel shots
    /// land on transparency. The chip has no blur at all, so it comes out exactly
    /// as Victor sees it — over whatever you composite it onto.
    func snapshot(to path: String) {
        // **Always 2×, never the display's own scale.** `bitmapImageRepForCachingDisplay`
        // answers at the backing scale of whatever screen the window happens to be
        // on, so the catalogue came out 1× when the shooter ran with the external
        // monitors awake and 2× when it ran on the built-in Retina panel — and
        // the whole of `docs/states/` then shows up in the diff, with nothing in
        // the change to explain it. The page lays every picture out at its size
        // in **points** (`build-overlay-states.py` writes `width=`/`height=` from
        // the manifest), so the extra pixels are pure sharpness and the layout is
        // unaffected. Making it a constant is what stops "which screen was
        // plugged in" from being a property of the repository.
        let scale: CGFloat = 2
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                   pixelsWide: Int((root.bounds.width * scale).rounded()),
                                   pixelsHigh: Int((root.bounds.height * scale).rounded()),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                   isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)
        guard let rep = rep else { return }
        // The rep's *size* is in points and its pixel count is twice that, which
        // is the whole of how AppKit is told to draw at 2×.
        rep.size = root.bounds.size
        root.cacheDisplay(in: root.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
        Log.info("snapshot → \(path) (\(Int(root.bounds.width))×\(Int(root.bounds.height)))")
    }

    // MARK: - Hit handling (called from RelayView)

    /// No double-click to disambiguate any more, so a click acts immediately.
    ///
    /// While a prompt is up, clicking the overlay body means "yes, that's right,
    /// go" — it releases the message immediately instead of waiting out the
    /// countdown, and gets the wide panel off his work. The one place where a
    /// click means *no* is the Cancel button, which swallows its own clicks.
    ///
    /// **At rest a click does nothing at all**, and that is the whole of it since
    /// pause was taken out: the chip is a label on his work, not a switch, and it
    /// rides the pointer — a control that moves away as you reach for it was never
    /// a control. `onWords` is true when the click landed on the transcript
    /// itself, which is the one part of the panel that means something other than
    /// "yes, send it".
    fileprivate func handleClick(onWords: Bool = false) {
        if sentPrompt != nil {
            // Inside the field while editing: the field handles its own clicks,
            // so this is a click on the panel *around* it — which is the "click
            // away" that ends the edit and restarts the clock.
            // A click on the panel while the field is open is not an answer.
            // It used to close the field and restart the clock, which turned a
            // stray click into "send this in three seconds" while he was still
            // reading his own correction.
            if editingPrompt { return }
            if onWords, promptWords != nil { return beginPromptEdit() }
            resolvePrompt(send: true)
            return
        }
    }

    /// ⏎ while a prompt is up. It is what the Send button has always said it
    /// was — the button reads `⏎ Send 3s` — and until now the key did nothing,
    /// because the overlay never takes the keyboard. It is caught in the event
    /// tap instead and swallowed, so the Return does not also land in whatever
    /// is behind the panel.
    func sendHeldPrompt() {
        guard sentPrompt != nil else { return }
        resolvePrompt(send: true)
    }

    /// ⎋ while a prompt is up — the other half of ⏎. Sending early already had a
    /// key; stopping the send did not, so the only way to catch a dictation he
    /// did not mean was to find the Cancel button before the clock ran out.
    func cancelHeldPrompt() {
        guard sentPrompt != nil else { return }
        resolvePrompt(send: false)
    }

    /// Whether a prompt is on screen and therefore whether ⏎ belongs to it.
    var isHoldingPrompt: Bool { sentPrompt != nil }

    /// **The words on the panel, replaced from outside** — 🔼 ↓ marking the
    /// held prompt kamikaze (2026-09-26), and `POST /test/prompt {"do":"edit"}`.
    /// A panel whose words are not editable (`promptWords` nil) keeps its
    /// preview; the release hands back nil and the message's own text is used.
    /// The clock is left alone: the words changed, the decision did not.
    func replacePromptWords(_ words: String) {
        guard sentPrompt != nil, promptWords != nil else { return }
        promptWords = words
        if editingPrompt { promptLabel.stringValue = words }
        sentPrompt = [promptWords, promptExtras.nilIfEmpty].compactMap { $0 }.joined()
        layoutContent()
    }

    /// **The panel, for `GET /test/state`** (test-plan gap G5): whether a prompt
    /// is held, the green button's verb, seconds left on its clock (nil while
    /// paused or edited), the words, and why it is not counting.
    var promptState: [String: Any] {
        guard let prompt = sentPrompt else { return ["held": false, "cornerTunnel": cornerTunnel?.report ?? NSNull()] }
        var out: [String: Any] = ["held": true, "verb": sendVerb, "text": promptWords ?? prompt,
                                  "buttons": promptButtons, "editing": editingPrompt,
                                  "paused": promptHoverPaused,
                                  "opacity": panelOpacityShown ?? Self.panelRestAlpha,
                                  "atom": promptAtom.frame != nil,
                                  "cornerTunnel": cornerTunnel?.report ?? NSNull(),
                                  "clickThrough": panel.ignoresMouseEvents]
        out["deadline"] = promptDeadline.map { max(0, $0.timeIntervalSinceNow) } ?? NSNull()
        out["heard"] = promptHeard ?? NSNull()
        // The words' full height against the row they got — `true` when the scroller is up.
        out["scrolls"] = !promptScroll.isHidden && promptScrolls
        out["scrollGeometry"] = ["words": promptLabel.frame.height, "row": promptScroll.frame.height,
                                 "clipWidth": promptScroll.contentView.bounds.width, "wordsWidth": promptLabel.frame.width,
                                 "visibleY": promptScroll.contentView.bounds.origin.y,
                                 "scroller": promptScroll.scrollerStyle == .overlay ? "overlay" : "legacy"]
        return out
    }

    /// `POST /test/prompt {"do":"edit"}` — what an edit that ended does: the
    /// words replaced and the clock restarted whole, like leaving the field.
    /// Without `text` it opens the field, which stops the clock.
    func testEditPrompt(_ text: String?) {
        guard sentPrompt != nil else { return }
        guard let text else { return beginPromptEdit() }
        if editingPrompt { promptLabel.stringValue = text; endPromptEdit() }
        replacePromptWords(text)
        startPromptCountdown(hold: promptHold)
    }

    /// Dragging is a panel gesture. The chip is pinned to the cursor, so hauling
    /// it around would only mean fighting the thing that puts it back.
    fileprivate func beginDrag() { draggingSelf = !anchored }
    fileprivate func endDrag() { draggingSelf = false }

    fileprivate func moveBy(dx: CGFloat, dy: CGFloat) {
        guard draggingSelf else { return }
        let origin = panel.frame.origin
        panel.setFrameOrigin(NSPoint(x: origin.x + dx, y: origin.y + dy))
        laidOutFrame = panel.frame
    }

    /// **Where the held prompt's panel is settling** — the frame the last
    /// layout asked for, not the one mid-unfold — for the halo to dock on
    /// (`CaretHalo.dock(onto:)`, 2026-10-07). Nil once no prompt is held. **The
    /// atom's corner at rest** (2026-11-06): docked on the dialog's empty rectangle
    /// the effect would be the very thing over his page that the atom replaced.
    var sentPromptFrame: NSRect? {
        guard sentPrompt != nil, panel.isVisible else { return nil }
        return panelRevealed ? laidOutFrame : promptAtomHome
    }
}

// MARK: - The transcript, which is also a text field

/// The words of the dictation: a plain label until it is clicked, an editable
/// field afterwards.
///
/// One view for both states rather than a label swapped for a field, because the
/// two have to occupy the same place in a panel whose height is measured from its
/// rows — a swap would be a row disappearing and another appearing at the moment
/// the panel should be doing nothing but growing a caret.
///
/// The `mouseDown` override exists because a label *does* swallow the click that
/// lands on it: without this, clicking the words reached nothing at all, and the
/// panel's own "click to send" only ever fired on the empty space around them.
final class PromptField: NSTextField {
    var onClickWhenIdle: (() -> Void)?

    override func mouseDown(with event: NSEvent) {
        guard isEditable else {
            onClickWhenIdle?()
            return
        }
        super.mouseDown(with: event)
    }
}

// MARK: - Panel

final class RelayPanel: NSPanel {
    /// True only while the transcript is being edited. The overlay has no text
    /// entry the rest of the time and must never take the caret away from the app
    /// Victor is working in — but the one moment it does have text entry, it has
    /// to have the keyboard as well. `.nonactivatingPanel` in the style mask is
    /// what makes that affordable: the panel becomes key without the app
    /// activating, so the terminal stays frontmost and gets the keyboard straight
    /// back when the field is done with it.
    var wantsKey = false
    override var canBecomeKey: Bool { wantsKey }
    override var canBecomeMain: Bool { false }

    // AppKit likes to pull windows back onto the screen. The chip is pinned to
    // the cursor, so at the right-hand edge that help is precisely wrong: it
    // would shove the label off its anchor to keep it whole.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

// MARK: - Close button

/// The round ✕ in the top-right, in the style of a macOS notification: hidden
/// until the pointer is over the overlay, then a grey disc with a dark cross.
/// A view whose y runs downward — the prompt panel's scroll document, so the
/// top of the words is the anchor the clip view keeps (`RelayWindow.promptDoc`).
final class FlippedBox: NSView {
    override var isFlipped: Bool { true }
}

final class CloseButton: NSView {
    var onClick: (() -> Void)?
    private var hot = false

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        // Dynamic system colours, resolved against `effectiveAppearance` at draw
        // time, so the button reads correctly in both light and dark mode:
        //   disc  = secondaryLabelColor — dark grey on light, light grey on dark
        //   cross = textBackgroundColor — the inverse of that in both modes
        // A hardcoded white cross looked fine on light mode's dark disc and
        // vanished against dark mode's light one.
        let disc = NSBezierPath(ovalIn: bounds.insetBy(dx: 0.5, dy: 0.5))
        if hot {
            NSColor.systemRed.withAlphaComponent(0.90).setFill()
        } else {
            NSColor.secondaryLabelColor.withAlphaComponent(0.45).setFill()
        }
        disc.fill()

        let inset = bounds.width * 0.32
        let cross = NSBezierPath()
        cross.move(to: NSPoint(x: inset, y: inset))
        cross.line(to: NSPoint(x: bounds.width - inset, y: bounds.height - inset))
        cross.move(to: NSPoint(x: inset, y: bounds.height - inset))
        cross.line(to: NSPoint(x: bounds.width - inset, y: inset))
        cross.lineWidth = 1.6
        cross.lineCapStyle = .round
        // On the red hover disc, white always wins in either appearance.
        (hot ? NSColor.white : NSColor.textBackgroundColor).withAlphaComponent(0.95).setStroke()
        cross.stroke()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hot = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent)  { hot = false; needsDisplay = true }

    // Swallow the whole click so it never reaches RelayView's own click handling.
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { onClick?() }
}

// MARK: - Cancel button

/// The button that stops a held prompt from ever reaching the agent.
///
/// Drawn rather than an `NSButton` because the overlay's panel never becomes key:
/// standard controls in a non-activating panel look permanently disabled and
/// swallow the first click activating the window. This one is always live.
final class PillButton: NSView {
    var onClick: (() -> Void)?
    /// What it looks like under the cursor: green on Send, red on Cancel.
    var accent: NSColor = .systemRed
    var title: String = "" {
        didSet { guard title != oldValue else { return }; needsDisplay = true }
    }
    private var hot = false

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let pill = NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2)
        // **Coloured at rest, not only under the cursor.** Both buttons were grey
        // until touched, on the argument that a permanently red control reads as
        // an error — true of a button that is on screen all day, and this pair is
        // not: it exists for the few seconds a dictation is held, with a clock
        // running, and in those seconds the colours *are* the instruction. Green
        // goes, red stops; the hand picks one without reading either.
        //
        // Tinted rather than filled at rest so the panel is not two poster
        // colours; the cursor brings the full one up.
        accent.withAlphaComponent(hot ? 0.92 : 0.30).setFill()
        pill.fill()
        accent.withAlphaComponent(hot ? 0.0 : 0.55).setStroke()
        pill.lineWidth = 1
        pill.stroke()

        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .medium),
            .foregroundColor: NSColor.white,
            .paragraphStyle: style,
        ]
        let size = (title as NSString).size(withAttributes: attrs)
        (title as NSString).draw(
            in: NSRect(x: 0, y: (bounds.height - size.height) / 2, width: bounds.width, height: size.height),
            withAttributes: attrs)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hot = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent)  { hot = false; needsDisplay = true }

    // Swallow the whole click — reaching RelayView would release the very
    // prompt this button exists to stop.
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { onClick?() }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

// MARK: - Content view (drag + click)

/// **The brick wash that creeps across `Listening...` in the last two minutes**
/// — see `RelayWindow.placeOverrun` for what it means and when it moves.
///
/// A view of its own, and drawn rather than a layer colour, for the rule the
/// chip's every surface is written under: **never hardcode a literal colour on
/// a variable backdrop**. The ink is resolved inside `draw(_:)`, where
/// `NSAppearance.current` is the one the chip is actually being painted in — a
/// `CALayer.backgroundColor` is a fixed `CGColor` and would be the same brick
/// over a dark terminal and a white page.
///
/// **Brick, not yellow.** Victor asked for *"galben … sau ceva, o culoare
/// vizibilă, cărămiziu"*, i.e. for the property rather than the hue: the chip
/// spends its life over a terminal, an editor and a photograph, and yellow is
/// the one signal colour that vanishes on half of them. Red blended a third of
/// the way to orange is a warmth that is legible on all three, and it is mixed
/// out of two *dynamic* system colours, so it follows the appearance like
/// everything else on the row.
///
/// Translucent, because the point is the words: at 0.55 the letters read
/// through the wash the whole way across, and what he loses to it is the
/// backdrop, which was never the message.
final class OverrunWash: NSView {
    override var isOpaque: Bool { false }

    override func draw(_ dirty: NSRect) {
        // **Converted before blended, and both inside `draw`.** A system colour
        // is a catalogue entry rather than three numbers, and `blended` answers
        // nil for one it cannot resolve; `usingColorSpace` resolves it against
        // `NSAppearance.current`, which is set for the duration of this call and
        // nowhere else.
        let red = NSColor.systemRed.usingColorSpace(.sRGB) ?? .red
        let orange = NSColor.systemOrange.usingColorSpace(.sRGB) ?? .orange
        let brick = red.blended(withFraction: 0.30, of: orange) ?? red
        brick.withAlphaComponent(0.55).setFill()
        // Rounded like a highlighter's stroke rather than a box: a square edge
        // reads as a field the words sit in, and this is something spreading
        // *over* them.
        NSBezierPath(roundedRect: bounds, xRadius: 3, yRadius: 3).fill()
    }
}

/// **The yellow flash behind a tally row whose value just changed** — see
/// `RelayWindow.shotsPulse`. Drawn like `OverrunWash`, its colour resolved in
/// `draw(_:)`. Amber rather than pure yellow, for the reason the brick wash
/// gives: yellow alone vanishes over a white page, and Victor asked for
/// *"galben, nu galben … ceva ce să se vadă"* — the property, not the hue.
/// Black at 30 % behind a chip row's glyph or words — see `placeBands`.
final class RowBand: NSView {
    override var isOpaque: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        isHidden = true
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirty: NSRect) {
        NSColor.black.withAlphaComponent(0.3).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill()
    }
}

final class ChangePulse: NSView {
    var startedAt: CFTimeInterval?

    override var isOpaque: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        isHidden = true
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirty: NSRect) {
        let yellow = NSColor.systemYellow.usingColorSpace(.sRGB) ?? .yellow
        let orange = NSColor.systemOrange.usingColorSpace(.sRGB) ?? .orange
        let amber = yellow.blended(withFraction: 0.35, of: orange) ?? yellow
        amber.withAlphaComponent(0.6).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill()
    }
}

final class RelayView: NSView {
    weak var owner: RelayWindow?
    var blur: NSVisualEffectView?

    private var dragOrigin: NSPoint?
    private var dragged = false

    override var isFlipped: Bool { false }

    override func mouseDown(with event: NSEvent) {
        dragOrigin = NSEvent.mouseLocation
        dragged = false
        owner?.beginDrag()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragOrigin else { return }
        let now = NSEvent.mouseLocation
        let dx = now.x - start.x, dy = now.y - start.y
        if abs(dx) > 1 || abs(dy) > 1 { dragged = true }
        owner?.moveBy(dx: dx, dy: dy)
        dragOrigin = now
    }

    override func mouseUp(with event: NSEvent) {
        defer { dragOrigin = nil; owner?.endDrag() }
        guard !dragged else { return }     // a drag is not a click
        owner?.handleClick()
    }

    /// The transcript is a label, and a label swallows the click that lands on
    /// it rather than passing it up here — which is why the field reports its own
    /// (see `PromptField`) instead of this view testing the point against a frame
    /// it would have to be told about.


    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        // .activeAlways: the overlay belongs to an accessory app that is never
        // frontmost, so .activeInActiveApp would never fire.
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { owner?.setHovering(true) }
    override func mouseExited(with event: NSEvent)  { owner?.setHovering(false) }
}

private extension String {
    /// A blank window title and a blank selection are both "there is none" — the
    /// panel should not open a row to say so.
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
