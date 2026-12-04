import AppKit
import CProjectM
import AVFoundation
import QuartzCore

/// **A halo round the pointer for the whole of every dictation — breathing and
/// brightening on his own voice, and turning while it does.**
///
/// ## It was the caret's alone until 2026-09-11, and now it is the microphone's
///
/// It came up for `at caret` dictations and for nothing else, so its presence
/// *was* the message: these words land wherever the focus happens to be, go and
/// put the focus somewhere. Victor took that reading away deliberately and knew
/// what it cost — *"asta va implica și că va trebui să arăți fulgii de zăpadă,
/// haloul de fulgi de zăpadă și când dictezi cu țintă. Însă, da? Fac și eu
/// schimbarea asta"* — because the ring is the better **beacon**: it is the one
/// thing this app draws that is big, alive, and already at the pointer.
///
/// So it took `RecordingBeacon`'s job whole, and that class is gone with it:
/// *"în loc de microfonul care apare jos pe centrul ecranului, aș dori ca
/// fulgerele să pulseze în același ritm al discuției, cu același fade-out care
/// se întâmplă acum la microfon"*. `level` is the beacon's envelope verbatim,
/// spent on `loud` and on `swellScale` at once. The microphone on the bottom
/// edge answered *is it hearing me?* from a fixed spot he had to look at; this
/// answers it round the thing his hand is already on.
///
/// **What the caret dictation lost, `DropArrow` gives back** — and gives back
/// better, since an arrow pointing down at the cursor says *put it somewhere*
/// where a ring only ever said *something is different about this one*.
///
/// Since 2026-09-10 the ring itself is a **picture** — `assets/caret-halo.png`,
/// the electric blue-and-magenta ring Victor picked — resampled so its band sits
/// exactly where the drawn one's did and faded by exactly the same rules. Every
/// texture that came before it is still here, behind `WT_HALO_DESIGN`, and the
/// geometry, the envelope and the swell below are unchanged: only what fills the
/// band is different.
///
/// Victor's ask, 2026-09-09: *"when this mode is activated … draw a little halo
/// ring around the mouse … about 100 pixels, to warn me that I need to basically
/// pick somewhere to paste it"*.
///
/// ## What it is warning about
///
/// Every other destination this app has is a thing he **pointed at** and a thing
/// the chip **names**: a terminal's icon and `petclinic@main`, a picked folder,
/// `✨` for a session that does not exist yet. A caret dictation names its
/// destination too — `at caret` — and that is exactly the problem: it is the one
/// destination that is not a place, it is *wherever the focus happens to be when
/// the words arrive*. A sentence spoken with the focus in the wrong window is
/// pasted into the wrong window, discovered afterwards, with nothing having said
/// so at the time.
///
/// **Whether or not a terminal is bound**, and it shipped the other way for an
/// hour. The gate was `pasteMode && !isBound`, on the reading that a binding is
/// a second answer to *where do these words go*. It is not — in this mode they
/// go to the caret either way, so the failure is exactly as available bound as
/// unbound. Victor: *"nu ne-legat e cheia, ci dacă transcriu at caret (legat sau
/// nu)"*. If anything bound is the worse case: the chip carries a terminal's
/// name and icon all day, so `at caret` is the row that has to be *noticed*
/// changing.
///
/// The chip cannot carry this. It rides beside the pointer, and macOS hides the
/// pointer the moment he touches the keyboard — which is precisely the gesture
/// this is about. So the warning is drawn round the pointer instead of beside
/// it: a ring is visible at the edge of vision without being read, and what it
/// is drawn round is the thing he has to move.
///
/// ## The swell used to be the message, and silence used to trigger it
///
/// *"this halo should increase in opacity the moment there is no voice coming
/// any more … by default it's 10% … but grows up to 50% after two seconds of low
/// voice … over another two seconds"* — the ring sat at `rest` all sentence and
/// climbed over two seconds of quiet, on the argument that **stopping is the
/// signal**: the sentence just finished is about to be pasted, and that is the
/// last moment placing the caret is still free.
///
/// That argument is intact and has simply moved. `DropArrow` keeps its schedule
/// whole — `patience` then `swell`, both still defined here — and says the thing
/// in a shape that can only mean one thing. What the ring does with the same
/// two seconds now is *fall quiet*, because what it is answering is no longer
/// *where do these words go* but *is the microphone still open*, and the honest
/// answer to that when nobody is talking is a dim ring rather than a bright one.
///
/// **The two seconds are still two seconds, and for the old reason**: the gaps
/// *inside* a sentence are ordinary — he pauses to think mid-dictation all the
/// time, and anything that arrived on every breath would be a light flashing at
/// the corner of his eye for the length of every sentence, the same failure that
/// keeps the `HQ` tag's pop edge-triggered.
///
/// ## The breath, and the turn it rides on
///
/// *"acestea ar trebui să pulseze, crescând dimensiunea cu … 20% față de cât e
/// default, și apoi să se contracte înapoi, în timp ce se rotește totodată"*
/// (2026-09-11). The scale is `swellScale` off `level`, the rotation is the
/// `spin` that has been here since the day before, and the two are on separate
/// layers because Core Animation gives a layer one `transform` — see `makePanel`.
///
/// **Scale and opacity from one sample**, so a syllable is one event rather than
/// two effects that coincide. And **from the voice, never from a timer**: a ring
/// breathing on a clock proves a clock is running, which is exactly the
/// substitution that took the beacon's own free-running blink out.
///
/// ## What it does not do
///
/// It does not move the caret, name a window, or refuse anything. It is drawn on
/// `ignoresMouseEvents`, so a click through it lands where it would have landed,
/// and there is nothing to press: the correction is to click where the words
/// should go, which is a gesture he already makes.
///
/// **Never in a screenshot** (`sharingType = .none`) — the shutter is live in
/// Replace Wispr, so this would otherwise be a blue ring burned into the very
/// frames it is standing over. Same rule the capture flash and the menu-bar
/// mirror follow, and the same consequence: it cannot be reviewed with
/// a screenshot, only through `CGWindowListCopyWindowInfo` and his own eyes.
final class CaretHalo {

    /// **The core of the halo sits at 150pt out**, three times the radius the
    /// ring shipped at a few hours earlier.
    ///
    /// 100pt across was picked as the smallest circle that still reads as one
    /// round a 20pt cursor, which answered the wrong question: this is not a
    /// mark *on* the pointer, it is the only thing on screen saying where a
    /// whole sentence is about to land. At that size and 10% it was polite to
    /// the point of being missable — exactly the failure it exists to prevent.
    /// This is a presence in the periphery rather than an ornament to be looked
    /// at, which is the one place it has to work: he is reading something else
    /// while he talks.
    /// **105 since 2026-09-10, which is 0.7× what it was** (Victor's ask). The
    /// texture that replaced the smooth band carries its light in many small
    /// marks spread over the whole annulus, so at 150 it covered more of the
    /// screen than the band ever did while saying the same thing — the mark got
    /// bigger the moment it stopped being a single soft ring. Everything else
    /// here is expressed in multiples of this, so the plateau, the ramps and the
    /// panel all follow.
    private static let core: CGFloat = 105
    /// How far the glow reaches either side of the core, as a multiple of it.
    /// Twice what the halo shipped at (Victor, 2026-09-09: *"2× mai lat … mai
    /// gros adică"*), and now the **same** number on both sides — see `profile`.
    private static let spread: CGFloat = 0.66
    /// The panel has to hold the whole falloff: a gradient clipped by its own
    /// window ends in a hard circular edge, which is the one thing this shape
    /// must not have.
    ///
    /// **Times `1 + swellScale` since 2026-09-11**, and the contact sheet is
    /// what found it: at the top of his voice the ring is a fifth larger than
    /// the box that was measured to hold exactly its falloff, so the outer glow
    /// was being cut off square by its own window on every loud syllable —
    /// which is the one thing the sentence above says this shape must not have.
    /// The window is sized for the biggest the ring ever gets; everything drawn
    /// inside it is still placed off `core` and `half`, so nothing else moves.
    static var side: CGFloat { (core * (1 + spread) * (1 + swellScale)).rounded() * 2 + 4 }

    /// **The halo's cross-section**, as `(distance from the pointer ÷ core,
    /// alpha)`. One colour, and symmetric about the core.
    ///
    /// It was neither for an hour. It was read off the reference picture Victor
    /// sent — a near-white inner rim, a gold body, an amber tail, and a long
    /// outer falloff against a short inner one — and he took all of that back
    /// the same evening: *"să nu fie multi-color. doar galben, gradient similar
    /// de opacitate și înăuntru și afară"*.
    ///
    /// **The picture was of a picture, and this is a signal.** In that image the
    /// hues are what make it read as *light* — a photograph of a glow, looked at
    /// on its own. This is drawn over Victor's actual work at a fraction of an
    /// opacity, and there a second and third hue do not survive being that faint:
    /// they read as a smudge with a colour cast, and on a dark editor the white
    /// rim came out grey. One colour at one falloff is the same shape with
    /// nothing left in it that the opacity can spoil.
    ///
    /// **Symmetric for the same reason.** The asymmetry was borrowed from how a
    /// glow behaves round a bright hole, and there is no bright hole here — what
    /// is in the middle is the pointer. A band that is heavier on one side reads
    /// as a ring lit from somewhere, which is a fact about a light source that
    /// does not exist.
    ///
    /// Every stop is still zero at one end, so there is no radius at which the
    /// alpha steps.
    /// **A plateau since 2026-09-10, not a peak** — Victor drew it. He marked a
    /// render of the chosen texture with two circles and said it should be fully
    /// opaque *only* between them, with the fade to either side much more
    /// pronounced: *"să fie full opac doar între cercul verde și cercul roșu …
    /// poza tre să aibă transparență parțială pe periferie/interior"*. Measured
    /// off his markup: green at **r 103**, red at **r 193**, which in multiples
    /// of the core radius is 0.687 and 1.287.
    ///
    /// **What that changes is what the shape *is*.** A single peak at the core
    /// is a glow — one bright radius with everything else on the way to it. A
    /// plateau is a *band* with soft edges: a wide region that is simply the
    /// halo, and two ramps that stop it having an edge. That is the honest
    /// envelope for a texture made of many small marks, because with a peak the
    /// marks nearest the core are lit and the rest are on a gradient toward not
    /// existing — the field reads as a ring with a bright middle rather than as
    /// a field.
    ///
    /// The two ramps are 0.347 and 0.373 core-units wide, i.e. not quite equal.
    /// They come from circles he drew by hand and are left as measured: the
    /// asymmetry is a third of a percent of the radius and no eye will find it,
    /// where rounding them to a matched pair would be preferring tidiness to
    /// what he actually asked for.
    /// **Full opacity across the central fifth of the ring's thickness, and a
    /// straight line to nothing at both rims.** Victor's spec, and it is exact:
    /// *"a linear, progressive fade out from the center 20% of thickness of the
    /// ring which is full opacity (before overall fadeout at animation time)"*.
    ///
    /// The parenthesis is the important half. There are **two** fades and they
    /// compose: this one is *spatial* and fixed — where the ring is solid and
    /// where it thins — and the temporal one (`rest` → `alert`, on silence) is a
    /// single alpha over the whole panel. This envelope is what the picture *is*;
    /// that one is what it is *doing*.
    ///
    /// It replaces two earlier shapes in one step. A single peak at the core was
    /// a glow — one bright radius with everything on the way to it. Then came a
    /// wide plateau between two circles he drew (r 103 and 193 at the old size),
    /// with the ramps curved by a gamma to make them more transparent. Both are
    /// gone: the plateau is now a fifth of the thickness rather than a half, and
    /// the ramps are **linear**, which he asked for by name. The result is more
    /// transparent than the gamma ever made it, because the ramps are simply
    /// much longer — most of the ring is now fading rather than solid.
    private static let opaqueFraction: CGFloat = 0.20

    /// The plateau's edges, in multiples of the core. **Named because the
    /// texture reads them too** — a number that appears in a drawing and in the
    /// alpha multiplying it must not be able to drift.
    static let plateauInner = 1 - spread * opaqueFraction
    static let plateauOuter = 1 + spread * opaqueFraction

    private static let profile: [(CGFloat, CGFloat)] = [
        (1 - spread,     0),
        (plateauInner,   1),
        (plateauOuter,   1),
        (1 + spread,     0),
    ]

    /// **Where the ring's ink begins**, in points from the pointer — the first
    /// stop of `profile`, which is the radius inside which nothing is drawn.
    /// At rest, i.e. the smallest the ring ever is: `swellScale` only ever
    /// makes it bigger, so a shape that clears this clears every frame of it.
    ///
    /// Public because the yellow capture receipt has to stop exactly here
    /// (`CaptureEffect.playTapRipple`). The two are drawn at the same point,
    /// one handing off to the other — the bubble marks the spot, the ring comes
    /// out of it (`grow()`) — and Victor's rule for the pair is that they never
    /// share a pixel: *"bula galbenă nu trebuie niciodată să se suprapună pe
    /// sub sau peste cercul de fulgere"*. Derived rather than copied, so the
    /// disc follows any future change to `core` or `spread` on its own.
    static var innerRadius: CGFloat { core * (1 - spread) }

    /// **One yellow, and nothing else.** `NSColor.systemYellow` is deliberately
    /// not used: it is a dynamic colour that shifts with the appearance, and
    /// this is drawn over whatever is on screen rather than over the app's own
    /// surfaces — it has to be the same gold on a white page and on a dark
    /// terminal.
    private static let ink = NSColor(srgbRed: 1.0, green: 0.82, blue: 0.25, alpha: 1)

    /// **5% while he is talking** — the faintest this has ever drawn itself, and
    /// arrived at from both directions in one evening.
    ///
    /// It was **10%**, on the argument that a mark present and ignorable is one
    /// he learns to recognise before he ever needs it. That number was chosen
    /// for a 100pt ring and did not survive the halo becoming 300pt across: at
    /// that size a tenth of an opacity is not a faint mark, it is a wash over
    /// everything under his hand, all sentence, every sentence. So Victor set it
    /// to **zero** — and then, minutes later, to five.
    ///
    /// Zero was the overcorrection. It is the halo *arriving* that says the
    /// paste is imminent, and something has to be there for the arrival to be a
    /// change in — with nothing at rest, the swell is a shape materialising out
    /// of empty desktop, which is a bigger event than the thing it reports. At
    /// 5% it is at the edge of visible: enough to have been there, not enough to
    /// be in the way.
    /// **×1.5 on 2026-09-10** (Victor: *"overall, să fie haloul 1.5× mai
    /// opac"*), which is the second correction in the same direction: 10 → 0 →
    /// 5 → 7.5. The spoked designs are part of why it can afford it — a pattern
    /// of thin lines covers a fraction of the pixels a solid band does, so the
    /// same nominal alpha is a far lighter wash over the work underneath.
    private static let rest: CGFloat = 0.075
    /// **The bright end, and since 2026-09-11 it is reached by talking rather
    /// than by stopping.**
    ///
    /// It was `alert`: the ring sat at `rest` all sentence and climbed here over
    /// two seconds of silence, because stopping is the moment the paste is
    /// imminent. That argument has not gone away — it has moved to `DropArrow`,
    /// which says the same thing in a shape that can only mean one thing, and
    /// says it only in the mode it is true of.
    ///
    /// What the ring does instead is the job the microphone at the bottom of the
    /// screen used to do. Victor, 2026-09-11: *"în loc de microfonul care apare
    /// jos pe centrul ecranului, aș dori ca fulgerele să pulseze în același ritm
    /// al discuției, cu același fade-out care se întâmplă acum la microfon"*.
    /// The envelope is therefore `RecordingBeacon`'s, verbatim — a floor plus
    /// the voice's share of the way to the top, resampled at `tick` — and the
    /// number is unchanged, because what that number was calibrated for is *how
    /// much of this ring a screen can carry while he works under it*, which the
    /// reason for lighting it does not change.
    ///
    /// **+20% on 2026-09-16** (Victor: *"mărește cu 20% opacitatea fulgerelor
    /// când detectează vocea mea … opacitatea maximă pe care o atinge cercul
    /// acela de fulgere"*) — 0.225 → 0.27. Only the bright end moves: `rest` is
    /// unchanged, so what gets louder is the *difference* a syllable makes,
    /// which is the thing the ring is on screen to show. Still well under the
    /// 0.6 rail in `opacity(_:for:)`, so the gain a sparse artwork asks for is
    /// not clipped by it.
    private static let loud: CGFloat = 0.27
    /// How long a silence has to last before it reads as a stop rather than as
    /// him thinking mid-sentence. The ring no longer acts on it — `DropArrow`
    /// does — but the threshold is the ring's own, kept here because it is the
    /// same judgement about the same pauses.
    static let patience: TimeInterval = 2
    /// And how long the arrow then takes to arrive.
    static let swell: TimeInterval = 2

    /// **How much bigger the ring gets at the top of his voice.**
    ///
    /// Victor, 2026-09-11: *"crescând dimensiunea cu zece la sută. Nu, chiar 20%
    /// față de cât e default, și apoi să se contracte înapoi, în timp ce se
    /// rotește totodată"* — he corrected himself mid-sentence, so this is 0.2
    /// and not 0.1.
    ///
    /// It rides the same `level` the opacity does, which is what makes the two
    /// one gesture rather than two: the ring swells *and* brightens on a
    /// syllable and falls back between them, at the rate `MicRecorder.level`
    /// falls. **Scale and not a free-running pulse** for the reason the beacon's
    /// own timer-blink was taken out: a ring breathing on a timer proves a timer
    /// is running and says nothing about the audio path, and this one is on
    /// screen precisely to answer *is it hearing me*.
    ///
    /// The spin is untouched and composes with it — the scale is set on a layer
    /// of its own between `stage` and the rotating film, so neither animation is
    /// reaching for the same property as the other. The collapse on the way out
    /// keeps `stage` to itself for the same reason.
    private static let swellScale: CGFloat = 0.2

    /// 20 Hz, the beacon's rate and for the beacon's reason: the value is a
    /// continuous function of how long he has been quiet, so it is *sampled*
    /// rather than animated — an animation would be interpolating toward a
    /// target that has already moved.
    private static let tick: TimeInterval = 1.0 / 20

    /// **One turn round the pointer, and it takes sixteen seconds.**
    ///
    /// Victor, 2026-09-10: *"în timp ce e activ, să aibă o mișcare de rotație în
    /// jurul mouse-ului continuă"*. The film already crackles in place — 25
    /// frames of lightning, coming round every 3.75s — and that says *alive*
    /// without saying anything about the pointer it is drawn round. A rotation
    /// does: it is the one motion that has the cursor as its subject, because
    /// the centre is the only part of the picture that stays still.
    ///
    /// Sixteen seconds is 41pt/s at the rim, which is slower than a hand moves
    /// and slower than the crackle it rides on — an 84° drift over one loop of
    /// the film. Anything brisker turns a mark he is meant to see out of the
    /// corner of his eye into a thing spinning next to what he is reading, which
    /// is the objection that already took the film itself down to a third of its
    /// authored rate.
    ///
    /// Clockwise, which is `CursorMarker`'s direction and the app's only other
    /// rotation. Nothing rests on it beyond the two agreeing.
    private static let spin: TimeInterval = 16

    /// **How long the ring takes to collapse into the pointer when it goes.**
    ///
    /// *"când se oprește dictarea … să se micșoreze către mouse, făcând fade pe
    /// ultimele 20% din drum"*. It used to be `orderOut` — there one frame, gone
    /// the next — and a mark that vanishes says only that it stopped being
    /// drawn. Shrinking says where the sentence went: everything this ring has
    /// been warning about converges on the point it converges on.
    ///
    /// Half a second, on `BindFlight`'s argument at a smaller scale: this is a
    /// receipt glanced at on the way back to work, not a gesture to be studied,
    /// and the words are still a decode away from being pasted behind it.
    private static let collapse: TimeInterval = 0.5

    /// The last fifth of the **travel** — not of the time — is where it fades.
    ///
    /// Those are two different instants under any curve but a straight line, and
    /// his sentence is about the way in ("din drum"), so both halves are sampled
    /// against the same eased progress and the fade is keyed off that. Which
    /// also settles what the ring does for the first four fifths: nothing but
    /// get smaller, at the brightness the swell had left it at, so the collapse
    /// is read as one motion rather than as a dissolve that happens to shrink.
    private static let collapseFade: CGFloat = 0.2

    /// Not to zero: a layer scaled to nothing is a layer whose last drawn frame
    /// is undefined, and 2% of 210pt is four points — below the ink of the
    /// filaments it is made of, so it is gone as a picture before it is gone as
    /// a number.
    private static let collapseEnd: CGFloat = 0.02

    /// The way out, for a ring that opens at the pointer (`grow`): the same
    /// half-second as the way in, eased the same way, so the two read as one
    /// gesture reversed.
    private static let expand: TimeInterval = 0.5

    /// How long a ring held at the pointer waits for the bubble before growing
    /// on its own. The receipt fires within a frame or two of the microphone
    /// opening; a capture that never announces (no destination, a refused
    /// screen) must not leave a four-point dot standing for a whole sentence.
    private static let growGrace: TimeInterval = 1.5

    /// **How a ring comes up.** The close is a collapse into the pointer, so
    /// the way in is described in the same terms as the way out — and since
    /// 2026-09-14 every dictation takes one of the two blooming cases. Victor:
    /// *"acel cerc de fulgere să apară din mouse, să se mărească în momentul în
    /// care începe să asculte … se mărește din centru spre exterior când începe
    /// dictarea, pentru o durată comparabilă cu cea de închidere"*.
    enum Opening {
        /// Full size, where it is — the state shots and anything that is not a
        /// dictation opening.
        case whole
        /// Small at the pointer, blooming the moment the panel is up: nothing
        /// else is going to mark that point, so the bloom *is* the arrival.
        case fromPointer
        /// Small at the pointer, blooming when `grow()` says the yellow receipt
        /// has landed — a bound dictation, which marks the pointer first.
        case afterFlash
    }

    /// The ring is being held at the pointer's dot, waiting for `grow()`.
    private var small = false
    /// `grow()` was asked for before the ring was up; honoured by `show`.
    private var growOnShow = false
    private var growGraceTimer: Timer?

    /// **Off `sharingType = .none` for a demo, and only for a demo.**
    ///
    /// The panel is invisible to every screen capture on purpose (see the class
    /// note), which is also why *"show me that it animates"* has no answer: a
    /// recording of it is a recording of the desktop behind it. `WT_HALO_DEMO`
    /// flips this, and nothing else does — what it puts on screen is the halo
    /// over an empty desktop with no dictation running, so there is nothing in
    /// the frame the flag could leak.
    static var capturable = false

    private var panel: RelayPanel?

    // MARK: - Which halo (2026-09-20)

    /// **Which effect is drawn round the pointer.** `.lightning` is the film
    /// this file has always drawn, natively; every other case is an effect of
    /// the `voice-halo` page, run by the page itself in a web view
    /// (`HaloPage`, 2026-09-20) on a panel the size of the pointer's screen,
    /// with the panel, the pointer-following and the collapse kept as they
    /// are. Read once at launch (`HaloStyle.current`: `UserDefaults`,
    /// `WT_HALO_STYLE` overriding for a run) and changed only through
    /// `setStyle`, which the menu's `Halo` row and the wheel's dial call.
    private(set) var style: HaloStyle = HaloStyle.current
    /// **What the panel actually draws**: `style`, unless the page could not
    /// be had — missing, failed to load, no WebGL, a preset that would not
    /// pin — in which case it is `.lightning`, the film, which depends on
    /// nothing. Never the preference itself: the next `setStyle` tries again.
    private var drawn: HaloStyle = .lightning
    /// The page failed once this style; stop asking it until the style changes.
    private var pageBroken = false
    /// The clock that feeds the page its audio, 30 Hz while the ring is up.
    /// The film needs no such thing — its reel and spin are Core Animation's.
    private var renderTimer: Timer?
    /// **The microphone's recent samples**, for the effects that deform on the
    /// shape of a syllable rather than on its loudness. Asked of the same
    /// meter `level` is; nil when no meter is running, in which case the
    /// effect idles on its own slow wave.
    var samples: (() -> [Float]?)?

    /// **macOS's own adjustment of the microphone gain, divided back out** —
    /// Victor's idea, and it is the right instrument where two of mine were
    /// not (*"să citim auto ajustarea aceea, să o luăm în seamă"*).
    ///
    /// A MilkDrop preset is written against a signal at music level. What
    /// arrives is a voice whose gain macOS moves underneath us: the input
    /// slider is driven by the voice-processing AGC and walked 100 → 60 % in
    /// five minutes of his dictation (`AudioDevices.inputVolume`). At 60 % the
    /// waveform Tunnel draws is too small to break its own circle, so the
    /// preset renders a clean red ring and nothing else — the artefact reported
    /// all evening.
    ///
    /// **Why not measure the samples instead.** That was tried and shipped and
    /// reverted the same hour. An RMS-following gain cannot tell *he has
    /// stopped talking* from *the device got quieter*, so it spends every pause
    /// amplifying breath into a clean circle — measured: at his loud clip, six
    /// frames with no ring became two frames with one. The slider is not a
    /// guess: it is the exact number by which the signal was reduced, so
    /// dividing by it restores the level and **leaves silence silent**.
    ///
    /// Capped at 4× (the slider can go to 0, and 1/0 is not a picture), read
    /// every half second because an AGC moves in steps and a property read per
    /// frame buys nothing. `WT_HALO_UNDO_GAIN=0` turns it off.
    private static let undoGain = ProcessInfo.processInfo.environment["WT_HALO_UNDO_GAIN"] != "0"
    private static var inputGain: Float = 1
    private static var inputGainReadAt: CFAbsoluteTime = 0
    /// **Citirea volumului de intrare NU se face pe firul apelantului** (2026-09-22).
    /// `AudioDevices.inputVolume()` ajunge la `AudioObjectGetPropertyData`, care la
    /// PRIMUL apel pornește `HALSystem::InitializeDevices` și face sute de `mach_msg`
    /// prin `coreaudiod`: cronometrat pe Mac-ul ăsta, **3172 ms** prima dată, 1,5–33 ms
    /// după. Iar primul apel cădea pe firul principal, la fiecare deschidere de halou
    /// (`show` → `undoInputGain`), unde `sample` l-a prins cu 1697 din 1714 eșantioane.
    /// Consecința măsurată nu era o încetinire, era o tăcere: în ferestrele afectate
    /// `feed()` a fost apelat **de 0 ori în 5 secunde** în loc de 150 — adică motorul
    /// nativ nu primea deloc vocea exact la începutul dictării, când te uiți la el.
    ///
    /// E a treia oară când regula din `.claude/rules/dictation-source.md` — *never
    /// open or close a microphone on the main thread* — se plătește, de data asta pe
    /// un apel care doar CITEȘTE o proprietate. Deci: valoarea din cache se folosește
    /// imediat, iar împrospătarea pleacă pe o coadă de fundal. Până la primul răspuns
    /// câștigul e 1, adică semnalul neatins — o jumătate de secundă de sunet nemodificat
    /// e nimic pe lângă trei secunde de niciun sunet.
    private static let gainQueue = DispatchQueue(label: "ro.victorrentea.wispr-relay.halo-gain")
    private static var gainReadInFlight = false

    static func undoInputGain(_ samples: [Float]) -> [Float] {
        guard undoGain, !samples.isEmpty else { return samples }
        let now = CFAbsoluteTimeGetCurrent()
        if now - inputGainReadAt > 0.5, !gainReadInFlight {
            inputGainReadAt = now
            gainReadInFlight = true
            gainQueue.async {
                // No input gain to read is not a failure: several virtual devices
                // have none, and then there is nothing being taken away either.
                let g = AudioDevices.inputVolume().map { $0 > 0.01 ? min(1 / $0, 4) : 4 } ?? 1
                DispatchQueue.main.async { inputGain = g; gainReadInFlight = false }
            }
        }
        guard inputGain > 1.01 else { return samples }
        return samples.map { min(max($0 * inputGain, -1), 1) }
    }

    /// **Quiet speech lifted on a logarithmic curve, with a floor under it so
    /// the pauses are not lifted with it** (Victor, 2026-09-21: *"coboară și
    /// mai mult limita de sunet de la care amplifică, cumva logaritmic,
    /// volumele încete, ca să nu fie nevoie să zbier să văd efectul ăsta … eu
    /// vorbesc de la jumătate de metru de laptop și tunelul face urme foarte
    /// firave"*).
    ///
    /// **Tuned on his own recordings, as he asked.** Eight dictations of
    /// 2026-09-21, window RMS: his **pauses cluster at 0.0017 and his speech at
    /// 0.060**, a factor of 35 apart, and the catalogue was tuned on a clip
    /// whose median is 0.067 while his median is 0.027. So there is a wide, safe
    /// gap to put a floor in, and the reason he has to shout is that his
    /// ordinary voice sits at four tenths of what the presets expect.
    ///
    /// - **floor 0.010** — 6× under his speech, 6× over his pauses. Under it
    ///   nothing is touched, which is the whole difference from the RMS AGC
    ///   that was tried and reverted (6ba30f8): that one followed a *two-second
    ///   mean*, so a pause still carried the gain speech had earned and got
    ///   amplified into the clean red circle. This is the window's own level,
    ///   so a pause is quiet by its own measure and is left alone.
    /// - **target 0.10**, half again over the demo clip — measured, his loud
    ///   clip at ×1.8 of demo draws no ring in six frames while ×0.6 draws one,
    ///   so aiming at the level that is known clean rather than at the edge.
    /// - **exponent 0.8**, which is the *logarithmic* part: the gain is
    ///   `(target/rms)^0.8`, so a whisper is lifted hard and a shout barely, and
    ///   the swell of a syllable survives instead of being flattened into one
    ///   loudness. Full normalisation (1.0) would make the ring stop answering
    ///   his voice, which is the one thing it is on screen to do.
    /// - **never below 1×**, capped at 8×.
    ///
    /// `WT_HALO_LIFT=0` off, `WT_HALO_LIFT_FLOOR`, `WT_HALO_LIFT_TARGET`.
    private static let lifting = ProcessInfo.processInfo.environment["WT_HALO_LIFT"] != "0"
    private static let liftFloor = ProcessInfo.processInfo.environment["WT_HALO_LIFT_FLOOR"]
        .flatMap { Float($0) } ?? 0.010
    private static let liftTarget = ProcessInfo.processInfo.environment["WT_HALO_LIFT_TARGET"]
        .flatMap { Float($0) } ?? 0.10
    private static var liftGain: Float = 1

    static func lift(_ samples: [Float]) -> [Float] {
        guard lifting, !samples.isEmpty else { return samples }
        var sum: Float = 0
        for v in samples { sum += v * v }
        let rms = (sum / Float(samples.count)).squareRoot()
        let want: Float = rms <= liftFloor ? 1 : min(max(pow(liftTarget / rms, 0.8), 1), 8)
        // Eased over ~4 frames at 30 Hz. Not to smooth the *level* — that is the
        // point of the curve — but so a gain that steps between two frames does
        // not read as a click in the picture.
        liftGain += 0.3 * (want - liftGain)
        guard liftGain > 1.01 else { return samples }
        return samples.map { min(max($0 * liftGain, -1), 1) }
    }

    /// **A tail on the signal, so the picture does not snap home the moment he
    /// stops** (Victor, 2026-09-21, on Stars: *"în momentul în care eu tac,
    /// imediat se duc înapoi la origine steluțele. Vreau să le întârzii puțin
    /// … un fel de reverb, sau să prelungești undele sonore pe care le dai"*).
    ///
    /// His word for it is the right one, and so is the place: not an animation
    /// on the picture but a **release on the signal**, because every one of
    /// these presets is already a physical thing driven by sound — give it
    /// sound that fades instead of sound that stops, and the fading is the
    /// preset's own, in its own idiom. An easing curve bolted onto the layer
    /// would be a second motion arguing with the first.
    ///
    /// **The last window of real speech is what is prolonged**, replayed under
    /// an envelope that falls 60 dB over `tailSeconds`, its read position
    /// advancing so it never repeats itself into a standing pattern. Not the
    /// live samples scaled up: those are room tone during a pause, and a smooth
    /// signal is what draws Tunnel's clean circle — the tail has to be shaped
    /// like a voice because that is what the presets answer to.
    ///
    /// Only under `liftFloor`, i.e. only when he has actually stopped; a
    /// syllable arriving takes over immediately, the way it does with the seed.
    private static let tailSeconds = ProcessInfo.processInfo.environment["WT_HALO_TAIL"]
        .flatMap { Double($0) } ?? 0.6
    private static var tailBuf: [Float] = []
    private static var tailEnv: Float = 0
    private static var tailPos = 0

    static func tailed(_ samples: [Float]) -> [Float] {
        guard tailSeconds > 0, !samples.isEmpty else { return samples }
        var sum: Float = 0
        for v in samples { sum += v * v }
        let rms = (sum / Float(samples.count)).squareRoot()
        if rms > liftFloor {
            tailBuf = samples
            tailEnv = max(tailEnv, rms)
            return samples
        }
        // −60 dB over the window, at the feed timer's 30 Hz.
        tailEnv *= Float(pow(0.001, 1.0 / (tailSeconds * 30)))
        guard tailEnv > liftFloor * 0.5, !tailBuf.isEmpty else { return samples }
        var bsum: Float = 0
        for v in tailBuf { bsum += v * v }
        let bRms = (bsum / Float(tailBuf.count)).squareRoot()
        guard bRms > 1e-6 else { return samples }
        let k = tailEnv / bRms
        var out = samples
        for i in out.indices {
            tailPos = (tailPos + 1) % tailBuf.count
            out[i] = min(max(out[i] + tailBuf[tailPos] * k, -1), 1)
        }
        return out
    }

    /// **A breath of signal at the start, so the ring opens with a picture on
    /// it** (Victor, 2026-09-21: *"când pornește animația, să i se dea un input
    /// suficient cât să deseneze un input bogat … toate cele patru efecte, fără
    /// să fie nevoie eu să vorbesc în avans"*).
    ///
    /// Every one of these presets is a **feedback** composition: what it shows
    /// is fifty frames of its own decayed output, so from an empty buffer it
    /// has nothing to show and the first second of a dictation is a bare ring
    /// however loud he starts. There is nothing to tune about that — it is what
    /// *starting* looks like — so the buffer is given something to work on
    /// instead: three quarters of a second of broadband noise at the level the
    /// catalogue was tuned against, fading out on a cosine.
    ///
    /// **Mixed in, never substituted.** His first syllable lands on top of it
    /// and takes over as the seed fades, so the opening is the effect arriving
    /// rather than a canned animation being replaced by a live one. And it is
    /// seeded at the shared timer, so all four destinations get it — the
    /// film (`lightning`) reads no samples and is unaffected.
    ///
    /// **1.25 s and not 0.75** (Victor, minutes after the first one: *"contracția
    /// înapoi să fie oleacă mai lentă la start; forța sau viteza cu care vine
    /// înapoi spre poziția originală să fie mai mică un pic"*). What contracts
    /// is this: the seed swells the picture and the picture falls back as it
    /// goes, so the *speed* he is asking about is the envelope's steepest
    /// slope, π/2T, and the window is the only thing it depends on. 0.75 → 1.25
    /// takes 40 % off it and leaves the peak where he approved it — a longer
    /// window rather than a flatter curve, because flattening the curve moves
    /// the top as well.
    private static let seedSeconds = ProcessInfo.processInfo.environment["WT_HALO_SEED"]
        .flatMap { Double($0) } ?? 1.25
    private static var seedFrom: CFAbsoluteTime = 0
    private static var seedPhase: Float = 0

    static func seeded(_ samples: [Float]) -> [Float] {
        guard seedSeconds > 0, !samples.isEmpty else { return samples }
        let age = CFAbsoluteTimeGetCurrent() - seedFrom
        guard age >= 0, age < seedSeconds else { return samples }
        // Cosine out: full at the first frame, nothing at the last, no step at
        // either end — a linear ramp is audible as a shape in the tunnel.
        let envelope = Float((cos(age / seedSeconds * .pi) + 1) / 2) * 0.086
        var out = samples
        for i in out.indices {
            // A cheap coloured noise: white through a one-pole, so it has the
            // low end a voice has and does not read as a hiss ring.
            seedPhase += 0.35 * (Float.random(in: -1...1) - seedPhase)
            out[i] = min(max(out[i] + seedPhase * envelope * 3, -1), 1)
        }
        return out
    }

    /// **The panel's frame for what is drawn**, in screen coordinates. The
    /// film gets the ring's square centred on the pointer; a page effect gets
    /// the frame of the screen the pointer is on — the page lays out from the
    /// viewport, and the pointer is handed in as the origin every move rather
    /// than the window moved, so nothing an effect draws to the screen's edge
    /// is ever clipped by a window smaller than the screen.
    private func panelFrame() -> NSRect {
        if drawn.isAnchored, let a = anchor ?? anchoredFrame() { return a }
        let mouse = aim
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main ?? NSScreen.screens[0]
        if drawn.coversScreen { return screen.frame }
        if let preset = drawn.preset {
            // The engine's "cover": a square of side max(w, h) of the screen ×
            // the preset's scale, its `centerAt` point on the pointer, following it.
            let s = parallaxes ? (Self.retina ?? screen).frame.height.rounded()
                               : (max(screen.frame.width, screen.frame.height) * preset.scale).rounded()
            return NSRect(x: (mouse.x - s * preset.centerAt.x + preset.offset.x).rounded(),
                          y: (mouse.y - s * (1 - preset.centerAt.y) + preset.offset.y).rounded(), width: s, height: s)
        }
        return NSRect(origin: Self.origin(), size: NSSize(width: Self.side, height: Self.side))
    }

    /// **Where an `anchored` preset stands for this sentence** — set in `show`,
    /// read by `panelFrame` and `follow`, so the square never moves after it.
    private var anchor: NSRect?

    /// The square of an `anchored` preset, placed from the pointer as it is now:
    /// centred on it, then pushed back so as much of it as possible is on the
    /// pointer's screen. Along an axis where the square fits, it is wholly inside,
    /// moved no further than it has to be; along one where it is bigger than the
    /// screen, the overflow is split by where the pointer is — at the left edge,
    /// all of it hangs off the right — so the placement still says where he was.
    /// A `centred` one ignores the pointer's place: the middle of its screen.
    ///
    /// **Always on the Retina** (2026-10-05, Victor, of Stars and the puzzle —
    /// the only two anchored ones: *"aș vrea atât timpul efectele să fie astea …
    /// să fie mereu pe retina când apar"*), whichever screen the pointer is on;
    /// with the pointer elsewhere, the puzzle has no place to start from there
    /// and sits in the Retina's middle like Stars. No built-in display (lid
    /// shut): the pointer's screen, as before.
    ///
    /// **Superseded 2026-12-02: the pointer's screen, and it follows the pointer
    /// there** (Victor: *"când promptez / dictez la caret, puzzle-ul să se miște pe
    /// ecranul pe care am și mouse-ul, exact cum se mișcă și efectul de edge"*) —
    /// `follow` moves it with the edge's `ScreenFollow` dwell.
    private func anchoredFrame() -> NSRect? {
        let mouse = NSEvent.mouseLocation
        let f = Self.pointerScreenFrame()
        // The question mark is the screen itself, not a square on it.
        if drawn == .questionMark { return f }
        guard let preset = drawn.preset else { return nil }
        let s = (max(f.width, f.height) * preset.scale).rounded()
        if preset.centred || !NSMouseInRect(mouse, f, false) { return NSRect(x: (f.midX - s / 2).rounded(), y: (f.midY - s / 2).rounded(), width: s, height: s) }
        func place(_ p: CGFloat, _ lo: CGFloat, _ len: CGFloat) -> CGFloat {
            if s <= len { return min(max(p - s / 2, lo), lo + len - s) }
            return lo - (s - len) * min(max((p - lo) / len, 0), 1)
        }
        return NSRect(x: place(mouse.x, f.minX, f.width).rounded(), y: place(mouse.y, f.minY, f.height).rounded(), width: s, height: s)
    }

    /// The screen under the pointer (the main one if it is on none).
    static func pointerScreenFrame() -> NSRect {
        EdgeDust.screen(under: NSEvent.mouseLocation, of: NSScreen.screens.map(\.frame))
            ?? (NSScreen.main ?? NSScreen.screens[0]).frame
    }

    /// The screen an `anchored` dress was placed on this sentence, and the dwell
    /// that moves it to the pointer's (2026-12-02, the edge's own rule).
    private var anchorScreen: NSRect?
    private var screenFollow = EdgeDust.ScreenFollow()
    private var screenRecheck = false

    /// The built-in display, if the lid is open.
    static var retina: NSScreen? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID).map { CGDisplayIsBuiltin($0) != 0 } ?? false
        }
    }

    /// **A preset's host, by `HaloEngine.current`**: butterchurn in a web view
    /// (`MilkDropHalo`) or projectM natively (`ProjectMHalo`, the `projectm`
    /// branch). Nil when the chosen engine cannot draw this preset.
    static func engineHost(preset: HaloStyle.Preset, side: CGFloat, screen: CGSize) -> HaloWebHost? {
        // A trail is drawn only by the native glue (`pmh_set_canvas`), and a
        // `nativeOnly` preset's `.milk` only exists for the native engine.
        if preset.trail > 0 || preset.nativeOnly { return ProjectMHalo(preset: preset, side: side, screen: screen) }
        switch HaloEngine.current {
        // **A `webOnly` preset is butterchurn's whichever engine is picked** —
        // the reason lives with the preset (`HaloStyle.Preset.webOnly`), because
        // it is a fact about that preset and not about this switch.
        // `WT_HALO_IGNORE_WEBONLY=1`: the native engine even for a `webOnly`
        // preset — the knob the engine-against-engine recordings need
        // (`docs/projectm/captures/mosaic-match-2026-09-21/`), nothing else.
        case .native where preset.webOnly && ProcessInfo.processInfo.environment["WT_HALO_IGNORE_WEBONLY"] == nil:
            return MilkDropHalo(preset: preset, side: side, screen: screen)
        case .native: return ProjectMHalo(preset: preset, side: side, screen: screen)
        case .web:    return MilkDropHalo(preset: preset, side: side, screen: screen)
        }
    }

    /// The web view — the page (`HaloPage`) for a hand-written effect, the
    /// engine's page (`MilkDropHalo`) for a preset; nil for the film. It
    /// stands in the panel's content view beside the (empty) stage, and the
    /// panel's alpha is what fades it in and out — a web view cannot be a
    /// sublayer of the stage the collapse scales.
    private var web: HaloWebHost?
    /// **The layer under the page for a hybrid style** (Water Dream): the
    /// engine's view, pinned to the screen inside the same panel. Fed, started
    /// and stopped alongside `web`; it never follows the pointer.
    private var under: HaloWebHost?

    /// The pointer in the page's coordinates (CSS px, y down from the
    /// panel's top-left), written on every `follow` and `show`.
    private func aimEffectAtPointer() {
        // Docked, the content is scaled by `sublayerTransform` and the window
        // is the prompt panel's: the effect's centre stays where it was.
        guard dock == nil, let web = web, let panel = panel else { return }
        let p = aim, f = panel.frame
        web.center(CGPoint(x: p.x - f.origin.x, y: f.maxY - p.y))
        // The bloom and the collapse scale `stage` about its anchor; on a
        // screen-sized panel that anchor has to be the pointer, or the ring
        // would converge on the middle of the screen.
        if let stage = stage {
            let ax = (p.x - f.origin.x) / f.width, ay = (p.y - f.origin.y) / f.height
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            stage.anchorPoint = CGPoint(x: ax, y: ay)
            stage.position = CGPoint(x: ax * f.width, y: ay * f.height)
            CATransaction.commit()
        }
    }

    /// **Which destination's dress is on** — `.caret` until a dictation says
    /// otherwise. Written by `setDestination` from the one expression in
    /// `syncBorrowedGestures` that knows where a sentence is going.
    private(set) var destination: HaloDestination = .caret

    /// **This dictation is headed there; wear that** (2026-09-21). Called on
    /// the edge that raises the ring, and again on any sync while it is up —
    /// a ⌘⌃B made mid-sentence changes the destination, and the ring changes
    /// with it, the same way the arrow stops asking for a place to paste.
    func setDestination(_ new: HaloDestination) {
        destination = new
        use(rewinding ? rewindStyle : HaloStyle.current(for: new))
    }

    /// **A ⚡ quick question has one effect** (2026-10-09, Victor: *"no second
    /// effect … then getting smaller until it disappears, fading out around the
    /// mouse"*). Which one is the `Question` row's (`HaloDestination.quick`,
    /// the electric question mark since 2026-10-11) — it was Reverse tunnel,
    /// forced here, until the row existed; forcing it after 2026-10-10 made the
    /// row a dead switch. Set from `syncBorrowedGestures` before
    /// `setDestination`; the same sync keeps the rewind, the coast and the heads
    /// off, so at the close the ring goes straight into `hide`'s collapse —
    /// stretched to `quickCollapse` and fading the whole way, under the reply
    /// pop-up that opens on the answer's first words.
    var quick = false
    private static let quickCollapse: TimeInterval = 1.0

    /// Pick another halo **for one destination**, and write it down. If that
    /// destination is the one being worn, the change is seen at once.
    func setStyle(_ new: HaloStyle, for dest: HaloDestination) {
        HaloStyle.save(new, for: dest)
        Log.info("◯ caret halo style for \(dest.rawValue): \(new.rawValue)")
        guard dest == destination else { return }
        // A destination that wears the dust keeps it (2026-12-04, `HaloStyle.dustIsForced`).
        guard !HaloStyle.dustIsForced(for: dest) else { return }
        use(new)
    }

    /// **All three at once** — the top-level list in the menu, which is the
    /// answer to *"dacă îl selectez precis, atunci toate trei sunt puse pe
    /// același"* (Victor, 2026-09-21).
    func setStyleEverywhere(_ new: HaloStyle) {
        for dest in HaloDestination.allCases { HaloStyle.save(new, for: dest) }
        Log.info("◯ caret halo style for all three destinations: \(new.rawValue)")
        guard !HaloStyle.dustIsForced(for: destination) else { return }
        use(new)
    }

    /// **Draw this, without writing anything down.** Every change of dress
    /// lands here: the destination's own pick, the menu's, F7/F9's preview.
    /// If the ring is up the panel is rebuilt on the spot so the choice is
    /// seen at once — the old panel goes out in a cut rather than a collapse,
    /// because what replaces it is the same ring in another dress, not a
    /// sentence ending.
    func use(_ new: HaloStyle) {
        guard new != style else { return }
        Log.info("◯ caret halo draws: \(style.rawValue) → \(new.rawValue)")
        style = new
        pageBroken = false
        rebuild()
    }

    /// **Which engine draws a preset** — the `Halo engine` row. Written as a
    /// preference (`HaloEngine.defaultsKey`); the panel is rebuilt only when a
    /// preset is what is drawn, the way a style change rebuilds it.
    func setEngine(_ engine: HaloEngine) {
        UserDefaults.standard.set(engine.rawValue, forKey: HaloEngine.defaultsKey)
        Log.info("◯ caret halo engine → \(engine.rawValue)")
        pageBroken = false
        if style.isPreset { rebuild() }
    }

    /// Tear the panel down and build it again for `style` — a style change,
    /// a screen change, or the page giving up. Straight out and back, not a
    /// collapse: what replaces it is the same ring in another dress.
    /// When the last style change began — the zero every `+N ms` in the web
    /// hosts' log lines counts from, so *how long after F9 does it show* is
    /// answerable from the log (Victor, 2026-09-20 late: *"the label shows
    /// first, and only then the animation starts"*).
    static var styleChangedAt: CFAbsoluteTime = 0
    static var sinceStyleChange: String { String(format: "+%.0f ms", (CFAbsoluteTimeGetCurrent() - styleChangedAt) * 1000) }

    /// **The panel before this one, kept on screen until the new one has
    /// something to show** (2026-09-20, late; Victor: *"the label shows first,
    /// and only then the animation starts"*). A style change rebuilds the
    /// panel, and a preset warms up unseen for 1.5 s — so with the ring up
    /// the old effect goes on running underneath until the new host says
    /// `onVisible`, or 3 s at most, and only then is ordered out. No blink
    /// to empty between F9 presses.
    ///
    /// **It goes out in a 300 ms fade, never a cut** (Victor, 2026-09-29: *"when
    /// the puzzle effect ends, it should not disappear abruptly, but instead fade
    /// out smoothly over 300 ms"*). The mic's close swaps Mosaic for the rewind
    /// here, and the `orderOut` alone had it vanish in one frame.
    private var retiring: (panel: RelayPanel, web: HaloWebHost?, under: HaloWebHost?)?
    private static let retireFade: TimeInterval = 0.3
    private func retireOld() {
        guard let old = retiring else { return }
        retiring = nil
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = Self.retireFade
            old.panel.animator().alphaValue = 0
        } completionHandler: {
            old.web?.stop(); old.under?.stop()
            old.panel.orderOut(nil)
        }
        Log.info("◯ halo: the previous panel retiring — a \(Int(Self.retireFade * 1000)) ms fade \(Self.sinceStyleChange)")
    }

    private func rebuild() {
        // The docked panel is about to be replaced: back in its own geometry
        // first, so the retiring copy is not left over the prompt panel.
        settleDock()
        settleLanding()
        Self.styleChangedAt = CFAbsoluteTimeGetCurrent()
        renderTimer?.invalidate(); renderTimer = nil
        timer?.invalidate(); timer = nil
        retireOld()
        if live, let old = panel {
            retiring = (old, web, under)
        } else {
            panel?.orderOut(nil)
            web?.stop()
            under?.stop()
        }
        panel = nil; stage = nil; pulse = nil; web = nil; under = nil
        // **The last sentence's anchor is not this panel's** (2026-10-05):
        // after a Sparks sentence `panelFrame` sized Mosaic from Sparks' 2254pt
        // square, `show` then moved only the origin, and the puzzle stood
        // ~950pt tall above the Retina — on the screen over it. `show` sets
        // the new one.
        anchor = nil
        pageRunning = false
        _ = makePanel()
        Log.info("◯ halo panel rebuilt \(Self.sinceStyleChange)")
        if retiring != nil {
            if let host = web {
                host.onVisible = { [weak self] in self?.retireOld() }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.retireOld() }
            } else {
                retireOld()          // the film is instant
            }
        }
        // `live` stays as it is: `show` reads it through `follow`, which is
        // what puts the new panel on the pointer before it is ordered front.
        if live { show(opening: .whole) }
    }

    /// **The page could not be had; the film takes over** for this style,
    /// until the style is changed again. Called from `HaloPage.onFailure`,
    /// possibly mid-dictation: the ring must not go blank, so the film comes
    /// up in the same call, on the pointer.
    private func fallBack(_ why: String) {
        pageBroken = true
        Log.error("◯ caret halo: \(style.rawValue) → lightning film, because \(why)")
        rebuild()
    }

    /// The style one step along the offered list from what is drawn.
    private func stepped(by step: Int) -> HaloStyle {
        let all = HaloStyle.offered.filter { $0.isAvailable || $0 == style }
        let i = all.firstIndex(of: style) ?? 0
        return all[((i + step) % all.count + all.count) % all.count]
    }

    /// **The next halo, or the previous one, and nothing written down** —
    /// F7/F9 (Victor, 2026-09-21: *"F7, F9 rămân doar de preview așa"*). They
    /// are pressed outside a dictation to look at effects; a keystroke that
    /// silently rewrote one of the three preferences is how a destination's
    /// pick would get lost while he browsed. Returns what it landed on, for
    /// the flash.
    @discardableResult
    func cycleStyle(by step: Int) -> HaloStyle {
        let next = stepped(by: step)
        use(next)
        return next
    }

    /// **The wheel's dial** (`HotkeyTap.haloDial`), which turns only while the
    /// ring is up — so the destination is known, and the pick is written to
    /// *that* destination's preference. This is the gesture that changes what
    /// a kind of dictation looks like; F7/F9 only look.
    ///
    /// **Nothing over a sentence that wears the dust** (2026-12-04): one notch past Smoke
    /// was the lightning film, for the rest of that sentence — `HaloStyle.dustIsForced`.
    /// Nil = the dial did nothing.
    @discardableResult
    func dialStyle(by step: Int) -> HaloStyle? {
        guard !HaloStyle.dustIsForced(for: destination) else {
            Log.info("✨ the dial does nothing — a \(destination.rawValue) sentence wears the dust, whatever is picked")
            return nil
        }
        let next = stepped(by: step)
        setStyle(next, for: destination)
        return next
    }

    /// The layer the collapse is played on. It sits between the panel's own view
    /// and the halo so that the two motions never share a matrix: **this one
    /// scales, the halo underneath turns**, and Core Animation rebuilds
    /// `transform` from the model value for each animation it is given — two
    /// animations on one layer's transform overwrite rather than compose, which
    /// is written down in `CursorMarker` and is why its bloom and its quarter
    /// turn had to become a single `CATransform3D`. Two layers is the other way
    /// out of the same trap, and the cheaper one here: the spin never stops and
    /// the collapse is one-shot, so there is no pair to keep in step.
    private var stage: CALayer?
    /// The layer the voice-driven scale is written on, between `stage` and the
    /// turning film — see `makePanel` for why each motion gets a layer of its
    /// own.
    private var pulse: CALayer?
    private var monitors: [Any] = []
    private var timer: Timer?
    /// **Is the ring on screen** — `private(set)` since 2026-09-13 so
    /// `GET /test/state` can answer `ringUp` without a screenshot. On 2026-09-13
    /// the ring stood for twelve seconds over a dictation that had already been
    /// pasted into Word, and the only witness was Victor watching it.
    private(set) var live = false
    /// A collapse in flight, and which one. The generation is what a `show`
    /// arriving mid-collapse invalidates: the panel is reused between
    /// dictations, so the delayed `orderOut` at the end of the old collapse
    /// would otherwise put the *new* dictation's ring away half a second after
    /// it came up.
    private var closingGeneration = 0
    private var closing = false

    /// **How long since he last said anything**, asked of whoever is holding the
    /// microphone. A closure for the reason `RecordingBeacon.level` is one: what
    /// is listening is the delegate's business, not this class's.
    var quietSeconds: (() -> TimeInterval)?

    /// **How loud he is right now, 0…1**, asked of the same microphone. This is
    /// what the ring breathes on since 2026-09-11 — see `loud` and `swellScale`.
    var level: (() -> Float)?

    /// Whether *this* dictation has somewhere to go.
    ///
    /// The ring is up for every dictation now, so it can no longer be the thing
    /// that says *this one is headed for the caret* — it says *the microphone is
    /// open*, which is true in both. The distinction moved to `DropArrow`, and
    /// this is the flag that decides whether the arrow is armed at all.
    private var atCaret = false
    private let arrow = DropArrow()

    /// **Out of sight while he frames a crop** (2026-09-23). Victor: *"în timpul
    /// în care trag cu rotița o selecțiune pe ecran … trebuie să fie ascunsă pe
    /// durata când trag poza, ca să pot să mă concentrez pe ce selectez"*. The
    /// ring and the heads ride the pointer, which during a wheel drag is the
    /// corner of the box he is placing — the one spot he is looking at.
    ///
    /// A veil, not a `hide`: nothing about the dictation changed, so the
    /// timers, the page and the follow all keep running and the ring is simply
    /// back, where the pointer is, the moment the drag ends. Only the content
    /// view is hidden, because `refresh` rewrites `alphaValue` twenty times a
    /// second and would undo a fade within one tick.
    ///
    /// **It comes back in a 0.5 s fade, not a cut** (2026-09-24) — Victor:
    /// *"after screen cut in walkie, the halo effect appears too brutal. fade it
    /// in over 0.5s"*. The fade is on the content view's own alpha, the one
    /// thing `refresh` never writes, so the voice keeps riding the panel's.
    static let unveilFade: TimeInterval = 0.5

    var veiled = false {
        didSet {
            guard veiled != oldValue else { return }
            if let view = panel?.contentView { Self.veil(view, veiled) }
            arrow.veiled = veiled
            Log.info(veiled ? "◯ halo veiled while the crop is framed" : "◯ halo back after the crop")
        }
    }

    /// Hides at once; shows from alpha 0 up to 1 over `unveilFade`. Shared with
    /// `DropArrow`, so the heads and the ring come back on one curve.
    static func veil(_ view: NSView, _ on: Bool) {
        if on { view.isHidden = true; return }
        view.alphaValue = 0
        view.isHidden = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = unveilFade
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            view.animator().alphaValue = 1
        }
    }

    /// **The microphone is shut and the words are still travelling to the
    /// caret** (2026-09-15) — see `setDelivering`.
    private(set) var delivering = false

    /// **The microphone is shut and the ring keeps turning while the words are
    /// transcribed** (2026-09-22) — see `setCoasting`.
    private(set) var coasting = false
    private var coastFrom: CFAbsoluteTime = 0
    private var coastSpan: TimeInterval = 0
    /// Where the fade stops if the words are later than the estimate: a faint
    /// ring still turning says *still working*; one that has vanished says
    /// nothing, and the give-up is what takes it down.
    private static let coastFloor: CGFloat = 0.15

    /// **The ring does not go down at the stop gesture any more; it fades over
    /// the time the transcription is expected to take** (2026-09-22).
    ///
    /// Victor: *"animația să nu se oprească instantaneu la încetarea dictării,
    /// ci doar la transcriere completă — lasă animația să-și continue mersul cât
    /// transcrierea e în curs, eventual scazi opacitatea progresiv cu timpul
    /// estimat cât mai ia dictarea."* This reverses the 2026-09-13 split (*the
    /// ⚡ ring is microphone open, and the chip carries the wait*), which was
    /// made because a ring at full strength over a sentence already delivered
    /// could not be told from one still listening. The fade is what tells them
    /// apart now: a ring at full ink is a microphone, a ring going out is words
    /// on their way, and the collapse at `setActive(false)` is still the words
    /// landing.
    ///
    /// `estimate` is the chip's own number (`DecodeRate.seconds(for:)`, the same
    /// one the `Transcribing...` bar counts down), so the two never disagree
    /// about how long *about now* is. Linear to `coastFloor` over the estimate,
    /// held there past it. Driven from `syncBorrowedGestures`, **before**
    /// `setActive`, like `setDelivering`.
    func setCoasting(_ on: Bool, estimate: TimeInterval = 0) {
        guard coasting != on else { return }
        coasting = on
        coastFrom = CFAbsoluteTimeGetCurrent()
        coastSpan = max(1, estimate)
        if on {
            Log.info(String(format: "◯ the ring coasts while the words are transcribed — fading over ~%.0f s", coastSpan))
        }
    }

    /// 1 while the microphone is open; then down to `coastFloor` over the
    /// estimate. Multiplied into whatever the voice would have set.
    private var coastFactor: CGFloat {
        // The rewind does not fade: *"cât timp încă lucrează, el curge în
        // continuare"* — it runs at full ink until the words land.
        guard coasting, !rewinding else { return 1 }
        let t = (CFAbsoluteTimeGetCurrent() - coastFrom) / coastSpan
        return max(Self.coastFloor, 1 - CGFloat(t))
    }

    /// On or off, and whether the words have a destination. Idempotent, and
    /// driven from `syncBorrowedGestures` — the one switch every edge of a
    /// dictation already passes through, so this cannot drift out of step with
    /// the chip or the borrowed buttons.
    ///
    /// `atCaret` is read on every call rather than only on the rising edge: a
    /// ⌘⌃B made mid-sentence gives the words a terminal, and the arrow has to
    /// stop asking him to place them the moment that happens.
    /// - Parameter opening: how the ring comes up — see `Opening`. A bound
    ///   dictation has been growing out of the pointer since 2026-09-12 (*"să
    ///   apară din cursor și să se mărească inelul dictării"*, after the yellow
    ///   bubble); **since 2026-09-14 every dictation does**, because the thing
    ///   he is describing is the collapse played backwards and that is true
    ///   whatever the words are aimed at. The two cases differ only in what they
    ///   wait for: `.afterFlash` for the receipt, so the bound order he asked
    ///   for survives, `.fromPointer` for nothing at all. Both bloom over
    ///   `expand`, which is `collapse` — *"o durată comparabilă cu cea de
    ///   închidere"*.
    func setActive(_ on: Bool, atCaret: Bool = false, opening: Opening = .whole) {
        if live == on, self.atCaret == atCaret { return }
        self.atCaret = atCaret
        // **`delivering` holds the heads past the microphone's close.** The
        // dictation is over as far as `live` is concerned and the words are not
        // there yet, which is the whole of the state `setDelivering` names.
        // …and only where there is a caret to point at (2026-10-13) — see `headsAt`
        // — or a window known to have none (`noCaretAt`, 2026-10-14).
        arrow.armed = ((on && atCaret) || pinAlone || delivering) && pinAt != nil
        guard live != on else { return }
        live = on
        if on { frozeThisRing = false; stillLanding = false }
        // Both edges, for the reason the selection watcher logs both: "why did
        // the ring not come up" has to be answerable from the file, and the
        // conditions behind it are not all visible on screen.
        Log.info(on ? "◯ caret halo on — the microphone is open\(atCaret ? ", and these words go wherever the caret is" : "")\(opening == .whole ? "" : ", growing out of the pointer")"
                    : "◯ caret halo off")
        on ? show(opening: opening) : hide()
    }

    /// **The pin without the ring** (2026-11-27, Victor: *"show me the red pin when I
    /// dictate or I prompt at the caret, even if I'm on battery"*). On battery the ring
    /// is held (`BatteryFx`), and the pin was drawn only from the ring's 20 Hz `refresh`,
    /// so it went down with it. The pin is not an effect — it says where the words go —
    /// so while the ring is held at the caret it gets its own 10 Hz tick: a window
    /// moved and a shine set, no web view, no GPU film.
    private(set) var pinAlone = false
    private var pinTimer: Timer?

    func setPinAlone(_ on: Bool) {
        guard pinAlone != on else { return }
        pinAlone = on
        pinTimer?.invalidate()
        pinTimer = nil
        arrow.armed = ((live && atCaret) || pinAlone || delivering) && pinAt != nil
        Log.info(on ? "📍 the pin alone — the ring is held, the caret still gets its pin" : "📍 the pin alone ends")
        guard on else { return }
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self, self.pinAlone, !self.delivering, let o = self.headsOrigin else { return }
            self.arrow.refresh(quiet: self.quietSeconds?() ?? 0, at: o)
        }
        RunLoop.main.add(t, forMode: .common)
        pinTimer = t
    }

    /// **A few seconds of the ring, on his own voice, with no dictation** —
    /// what F7/F9 and `POST /test/halo` show after a change (Victor: *"ca să
    /// văd ce aleg"*). The meter's samples stand in for the dictation's for the
    /// length of the preview and the app's closures are put back after; a
    /// real dictation opening meanwhile takes the ring over (`live` is
    /// already true, `setActive` is a no-op) and the preview's end is
    /// ignored (`previewGeneration`). Nothing is played aloud.
    ///
    /// **The microphone, live, since 2026-09-23** (Victor: *"la efectul dust din
    /// preview f7/f9 sa iei in seama si vocea, exact ca atunci cand e live
    /// dictarea"*). It was a bundled clip played silently, so the effect moved to
    /// a voice nobody could hear and ignored the one in the room — no way to
    /// judge a *Voice threshold* by talking at it. `previewMic` is metered only
    /// (`startMetering`: nothing written, nothing kept), opened and closed off
    /// the main thread like every microphone here; until it is open, and if it
    /// will not open, the clip stands in.
    var previewMic: MicRecorder?
    private static let previewMicQueue = DispatchQueue(label: "ro.victorrentea.wispr-relay.preview-mic")
    private var previewGeneration = 0
    private var savedClosures: (samples: (() -> [Float]?)?, level: (() -> Float)?, quiet: (() -> TimeInterval)?)?
    func preview(seconds: TimeInterval) {
        guard !live || previewGeneration > 0 else { return }   // a real ring is up: leave it
        previewGeneration &+= 1
        let generation = previewGeneration
        if savedClosures == nil { savedClosures = (samples, level, quietSeconds) }
        if let mic = previewMic {
            let clip = ClipVoice.load()
            Self.previewMicQueue.async {
                guard !mic.isRecording else { return }
                if let why = mic.startMetering() { Log.error("◯ halo preview: no microphone — \(why); the clip instead") }
            }
            samples = { mic.isRecording ? mic.recentSamples : clip?.samples() }
            level = { mic.isRecording ? mic.level : clip?.level ?? 0 }
            quietSeconds = { mic.isRecording ? mic.quietSeconds : clip?.quietSeconds ?? 0 }
        } else if let voice = ClipVoice.load() {
            samples = { voice.samples() }; level = { voice.level }; quietSeconds = { voice.quietSeconds }
        } else {
            let voice = DemoVoice()
            samples = { voice.samples() }; level = { voice.level }; quietSeconds = { voice.quietSeconds }
            Log.error("◯ halo preview: no halo-voice.wav bundled — noise instead")
        }
        if !live { setActive(true, atCaret: false, opening: .fromPointer) }
        FluidTuner.shared.effectTitle = style.title
        FluidTuner.shared.previewing = true
        Log.info("◯ halo preview: \(style.rawValue) for \(Int(seconds)) s on \(previewMic != nil ? "the microphone" : "the clip")")
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self = self, self.previewGeneration == generation else { return }
            self.setActive(false)
            self.retireOld()
            if let saved = self.savedClosures { self.samples = saved.samples; self.level = saved.level; self.quietSeconds = saved.quiet }
            self.savedClosures = nil
            self.previewGeneration = 0
            FluidTuner.shared.previewing = false
            if let mic = self.previewMic { Self.previewMicQueue.async { if mic.isRecording { mic.stopMetering() } } }
        }
    }

    /// **The ring is down, the words are still coming, and the heads stay up
    /// pointing at the place they will land** (2026-09-15).
    ///
    /// Victor: *"dacă dictez la caret, după ce dictarea se oprește, fulgerul
    /// dispare, doar că rămân săgețile care curg până când efectiv se inseră
    /// textul la caret … să nu plec cu cursorul de acolo."*
    ///
    /// It is the one state the 2026-09-13 split left with nothing on screen. The
    /// ring means *the microphone is open* and goes down at the stop gesture,
    /// deliberately — a ring standing over a sentence already pasted into Word
    /// is indistinguishable from one still hearing him. But a **caret** sentence
    /// has a second promise to keep that a bound one does not: it lands wherever
    /// the pointer is when it arrives, so the seconds between the close and the
    /// ⌘V are seconds in which moving the mouse costs him the sentence's
    /// destination. The chip says `Transcribing...`, which is the right thing to
    /// say and the wrong place to say it — he is looking at the cursor.
    ///
    /// **Only the heads, never the ring.** Bringing the ring back for the settle
    /// is the thing that was measured to be a lie; these were never about the
    /// microphone at all, which is why they are the half that can stay.
    ///
    /// Driven from `syncBorrowedGestures` with `settling && settlingAtCaret`,
    /// **before** `setActive`, so the collapse that follows knows to leave them
    /// standing. It ends at `endSettling` — which for this mode is the ⌘V — and
    /// they go in a cut, because what replaces them is the words.
    func setDelivering(_ on: Bool, estimate: TimeInterval = 0) {
        guard delivering != on else { return }
        delivering = on
        // The pin's ring falls back on it with no AutoLocal budget running.
        deliverEstimate = on ? estimate : 0
        // **The ring's clock is the close, kept for the whole flight**
        // (2026-10-21): every `hold` — the first, and each one that raises the
        // pin again after a focus change took it down — fills from here.
        deliverFrom = CFAbsoluteTimeGetCurrent()
        Log.info(on ? "⬇︎ the pin stays up while the words travel to the caret"
                    : "⬇︎ the pin goes — the words landed")
        guard on else {
            // `armed` going down hides them; the monitors only outlive the
            // collapse for their sake, so they go too unless the ring is up.
            arrow.armed = false
            // The budget was this sentence's; the next one pushes its own.
            arrow.localClock = nil
            releaseMonitorsIfIdle()
            return
        }
        // **Through the rewind too, since 2026-10-14** — the effect says which
        // window, the pin says where in it. (2026-09-23 to 10-13 the rewind
        // replaced the heads.)
        guard let o = headsOrigin else { return }
        arrow.armed = true
        // Placed from here as well as from `follow`: the pointer may not move
        // again between the stop gesture and the delivery, and the heads have to
        // be up either way.
        arrow.hold(at: o, estimate: deliverEstimate, since: deliverFrom)
    }
    private var deliverEstimate: TimeInterval = 0
    private var deliverFrom: CFAbsoluteTime = 0

    /// **The AutoLocal budget, for the pin's ring** (2026-10-20) — the close
    /// and its length while a budget is running, nil otherwise.
    func setLocalClock(since: CFAbsoluteTime, seconds: TimeInterval) { arrow.localClock = (since, seconds) }
    func clearLocalClock() { arrow.localClock = nil }

    // MARK: - The rewind (2026-09-23)

    /// **While a caret sentence is transcribed, the ring wears Reverse tunnel
    /// and is fed what he has just said, played backwards** — in place of the
    /// heads. Victor: *"pe durata transcrierii … să redai efectul de reverse
    /// tunnel pe baza sunetului la ceea ce ai abia dictat, astfel încât, în loc
    /// de acele săgeți care se duc spre cursor, să-mi atragă atenția că trebuie
    /// să las acel cursor într-un câmp text … condensat ca să încapă în timpul
    /// transcrierii … Dacă ai greu să faci condensarea, poți să iei pur și
    /// simplu, în sens invers, audio abia înregistrat … Ce face fade out foarte
    /// repede, după ce dictarea s-a injectat cu succes. În timp cât încă
    /// lucrează, el curge în continuare."*
    ///
    /// - **Condensed**: the take is read backwards at `take / estimate` × speed
    ///   (the chip's own estimate), between 1× and `rewindMaxSpeed`, by
    ///   skipping samples — nothing is played aloud, so the only listener is the
    ///   engine and a pitch shift costs nothing.
    /// - **Looped**: past the start it comes round again, and the ring stays at
    ///   full ink (`coastFactor` is 1) for as long as the words are late.
    /// - **Out fast**: `hide` fades a rewound ring in `rewindFade`, not the
    ///   half-second collapse.
    /// - **Instead of the heads**: `setDelivering` and `setActive` leave them
    ///   unarmed while this runs. If Reverse tunnel cannot be drawn (the web
    ///   engine is picked, the preset is missing) or the take is too short, it
    ///   does not start and the heads keep the job — the answer is `false`.
    ///
    /// Driven from `syncBorrowedGestures` **before** `setDelivering`, with the
    /// take snapshotted at the close. `WT_HALO_REWIND=0` turns it off.
    @discardableResult
    func setRewind(_ on: Bool, take: @autoclosure () -> [Int16], estimate: TimeInterval) -> Bool {
        guard on != rewinding else { return rewinding }
        guard on else {
            fadeAim = aim
            // **The dust goes on circling while it fades** (2026-10-09) — see
            // `orbitFading`; its path needs `rewindStart` until the fade is over.
            orbitFading = flies && rewindStyle.hasTrail && rewindStart != nil && web != nil && !stillLanding
            rewinding = false
            rewindEndedAt = CFAbsoluteTimeGetCurrent()
            // The take is kept until the next rewind replaces it: a ring docked
            // on the prompt panel goes on playing it backwards (2026-10-07).
            if !orbitFading { rewindStart = nil }
            anchorStart = nil
            Log.info("⏪ the rewind ends")
            // The dress goes back once the ring is out of sight — changing it
            // now would rebuild the panel under the fade. A docked ring is
            // still in sight: `undock` puts the dress back when it goes.
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.collapse + 0.1) { [weak self] in
                guard let self, !self.live, !self.rewinding, self.dock == nil else { return }
                self.use(HaloStyle.current(for: self.destination))
            }
            return false
        }
        // **A spawn's stars freeze and go** (2026-10-29) — see `freezeAndFade`.
        // A bound sentence's effect freezes too, then lands on the terminal below.
        let freezes = frozeThisRing || freezesAtClose
        if freezes && destination == .spawn {
            freezeAndFade(lands: false)
            return false
        }
        guard !Self.rewindOff, rewindStyle.isAvailable, !delivering else {
            if freezes { freezeAndFade(lands: false) }
            return false
        }
        let samples = take()
        guard samples.count >= Self.rewindMinSamples else {
            Log.info("⏪ no rewind — only \(samples.count) samples in the take; the heads keep the job")
            if freezes { freezeAndFade(lands: false) }
            return false
        }
        rewindTake = samples.map { Float($0) / 32768 }
        let seconds = Double(samples.count) / 16000
        // **Fitted to this engine's typical round trip, not the chip's ceiling**
        // (2026-09-23) — see `RewindTimeline`. `estimate` (the chip's number,
        // `DecodeRate.seconds`) is the near-worst case, and an approach timed to
        // it was still a third of the way in when the words landed.
        let predicted = DecodeRate.predict(audio: seconds)
        rewindSpeed = min(max(seconds / max(predicted, 0.5), 1), Self.rewindMaxSpeed)
        rewindFrom = CFAbsoluteTimeGetCurrent()
        rewindEstimate = predicted
        rewindStart = pointerAim
        anchorStart = anchoredFlight ? anchor : nil
        stillLanding = freezes
        fitApproach(to: rewindAim ?? NSEvent.mouseLocation)
        rewinding = true
        Log.info(String(format: "⏪ the rewind: %.1f s of his voice, backwards at %.1f×, fitted to %.2f s on %@ (chip's ceiling %.1f s, visible from %.2f s), on %@%@",
                        seconds, rewindSpeed, predicted, DecodeRate.activeEngine, estimate,
                        flies || anchoredFlight ? 0 : Self.rewindVisibleFrom, rewindStyle.rawValue,
                        stillLanding ? " — frozen and faded on the pointer, then on the terminal's middle"
                            : flies ? " — flying from the pointer to the window"
                            : anchoredFlight ? (destination == .spawn ? " — shrinking onto the new terminal" : " — shrinking onto the caret") : ""))
        if stillLanding { freezeAndFade(lands: true) } else { use(rewindStyle) }
        return true
    }

    private(set) var rewinding = false

    /// **At the close the picture freezes where it was and fades out; a bound
    /// one then comes back still, on the terminal's middle** (2026-10-29,
    /// Victor: *"din efectul de stars actual să înghețe în modul în care era la
    /// momentul închiderii dictării și să facă fade-out pe durata de juma de
    /// secundă sau și mai puțin … și să nu se ducă spre locul în care apare
    /// preview-ul … La fel … când dictez bound la un terminal … ulterior să
    /// apară pe terminalul … fără să mai facă slide … pe centrul … ariei
    /// terminalului, fără să se rotească ca acum"*). Supersedes, for a spawn,
    /// the flight into the prompt panel's corner and the dock on it (2026-10-14);
    /// for a bound sentence whose dress rides the pointer, the flight to the
    /// caret and the orbit round it (2026-10-08…14). The engine's loop stops
    /// (`stop` leaves its last frame on the layer), the panel fades over
    /// `stillFade`; a spawn's stays out until `hide`, a bound one is placed on
    /// `rewindAim` — the window's middle, not the caret — once both the fade is
    /// over and the window has answered, and fades back in over `stillReturn`,
    /// fed the take backwards as before. `WT_HALO_STILL=0` brings the flights back.
    private func freezeAndFade(lands: Bool) {
        // The press froze it already: the wave has it, or has done with it.
        if frozeThisRing {
            if lands { landStill() }
            return
        }
        guard let panel else { return }
        let generation = freeze()
        Log.info(lands ? "⏪ the effect freezes at the close and fades — it comes back on the terminal's middle"
                       : "⏪ the \(drawn.rawValue) freeze at the close and fade — nothing flies to the prompt panel")
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = Self.stillFade
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            guard let self, self.stillGeneration == generation else { return }
            self.stillFaded = true
            if lands { self.landStill() }
        }
    }

    /// The engine stops on its last frame and the panel stops riding. Answers the
    /// generation an end of the fade must still hold.
    private func freeze() -> Int {
        frozeThisRing = true
        frozenAt = CFAbsoluteTimeGetCurrent()
        stillFaded = false
        renderTimer?.invalidate(); renderTimer = nil
        web?.stop(); under?.stop()
        pageRunning = false
        stillGeneration &+= 1
        return stillGeneration
    }

    /// **The stop's wave wipes the frozen effect off the screen** (2026-11-06,
    /// Victor: *"ringul acela să curețe orice animație care a înghețat pe ecran la
    /// momentul opririi dictării … pe măsură ce merge … un fel de ștergere a
    /// ecranului"*). Supersedes `stillFade` for every stop that sends a wave, which
    /// leaves that fade to a sentence ended by no press of his.
    ///
    /// **At the press, not at the close**, because that is when the wave leaves: on
    /// Wispr the close comes 171 ms later at the median and 6.5 s at worst, and a
    /// picture frozen there would stay alive under the passing ring, then lose in
    /// one frame everything the ring had already crossed. His voice is cut at the
    /// press, so nothing is lost by stopping the engine there. The close finds the
    /// ring frozen and only says where a bound effect lands.
    func wipeWithTheWave() {
        guard !frozeThisRing, freezesAtClose, let panel, let view = panel.contentView,
              let left = StopWave.wipe(view, in: panel.frame) else { return }
        let generation = freeze()
        // A caret sentence keeps its pin (2026-11-10): the wave wipes effects, not it.
        if Self.quietSettle, !atCaret { arrow.hide() }
        Log.info("⏪ the \(drawn.rawValue) freeze at the press — the stop's wave wipes them")
        DispatchQueue.main.asyncAfter(deadline: .now() + left) { [weak self] in
            guard let self, self.stillGeneration == generation else { return }
            panel.alphaValue = 0
            view.layer?.mask = nil
            self.stillFaded = true
            self.landStill()
        }
    }

    /// Puts a frozen bound effect back on the terminal's middle — the fade is
    /// over and `rewindAim` is known; whichever comes second calls it.
    private func landStill() {
        guard stillLanding, rewinding, stillFaded, frozenAt != nil, rewindAim != nil,
              let panel, let web else { return }
        frozenAt = nil
        // On the window's screen, the stamp on its middle, before the first frame.
        follow()
        // `follow` rebuilt the page for a screen of another size: the new one
        // comes up through `show`, warm-up and all.
        guard self.panel === panel, self.web === web else { return }
        web.start(); under?.start()
        pageRunning = true
        startRenderTimer(web)
        stillReturnUntil = CFAbsoluteTimeGetCurrent() + Self.stillReturn
        panel.alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = Self.stillReturn
            panel.animator().alphaValue = 1
        }
        if let p = rewindAim { Log.info(String(format: "⏪ the effect is back on the terminal's middle (%.0f, %.0f)", p.x, p.y)) }
    }
    /// **This ring's picture stops where it is when the sentence does**, rather
    /// than flying or turning into the tunnel: a spawn's, and a bound one that rides.
    private var freezesAtClose: Bool {
        !Self.stillOff && web != nil && live && !quick
            && (Self.quietSettle || destination == .spawn || (destination == .bound && flies))
    }

    /// **The transcription is a background process: nothing moves on screen
    /// while it runs** (2026-11-09, Victor: *"când valul … curăță ecranul, pe
    /// durata transcrierii nu mai vreau să văd niciun alt efect pe ecran. Ajunge
    /// doar acel atom din colț … efectul grafic este când eu dictez. Transcrierea
    /// e un proces de background"*). The wave wipes every dress, whatever the
    /// destination, and nothing takes its place until the words land: no rewind,
    /// no flight, no landing on the terminal, no coasting ring, no heads, no
    /// orange outline (`AppDelegate.syncBorrowedGestures` gates those on this).
    /// The screen the wave leaves is the screen for the next sentence.
    /// `WT_QUIET_SETTLE=0` brings the settle's effects back.
    static let quietSettle = ProcessInfo.processInfo.environment["WT_QUIET_SETTLE"] != "0"
    /// This rewind ends still on the window's middle (`freezeAndFade(lands: true)`).
    private var stillLanding = false
    /// The ring froze at its close — no second freeze, and no dock on the
    /// prompt panel; a new ring clears it (`setActive`).
    private var frozeThisRing = false
    /// The picture is frozen (fading, or faded and waiting for the window).
    private var frozenAt: CFAbsoluteTime?
    private var stillFaded = false
    private var stillGeneration = 0
    /// Until then `refresh` leaves the panel's alpha to the landing's fade-in.
    private var stillReturnUntil: CFAbsoluteTime = 0
    private static let stillFade: TimeInterval = 0.4
    private static let stillReturn: TimeInterval = 0.2
    private static let stillOff = ProcessInfo.processInfo.environment["WT_HALO_STILL"] == "0"

    /// **The rewind converges on the middle of the window the words go to, not
    /// on the pointer** (2026-09-30). Victor: *"the reverse tunnel … shouldn't be
    /// following the mouse but should be placed in the center of the terminal or
    /// whatever window is receiving the input … (or the bound terminal if I'm
    /// dictating to a bound terminal)"*. Written by `AppDelegate` at the close —
    /// nil first, then the window's centre once `TerminalBinding.receivingWindowFrame`
    /// answers (AppleScript for a Terminal tab, so it can land inside the 0.6 s
    /// warm-up). Nil — a spawn, a sentence held for a bind, no window found —
    /// and it stays on the pointer as before.
    var rewindAim: NSPoint? {
        didSet {
            guard rewindAim != oldValue, rewinding else { return }
            // Sized to the screen the window is on, not the pointer's.
            if let aim = rewindAim { fitApproach(to: aim) }
            guard live || closing else { return }
            follow()
            landStill()
        }
    }
    /// **The dust's ring round the receiving window** (2026-10-08): ¼ of its
    /// shorter side, written by `AppDelegate.aimRewind` with `rewindAim`; nil →
    /// `RewindTimeline.orbitRadiusFallback`.
    var rewindOrbitRadius: CGFloat?
    /// **The receiving window's caret, when Accessibility can name it**
    /// (2026-10-10, Victor: *"shouldn't go and circle around the window, but
    /// should circle around the cursor if we can locate a cursor into the
    /// window … the diameter … a bit smaller"*). The dust alone circles it, on
    /// `RewindTimeline.caretOrbitRadius`; every other dress keeps `rewindAim`.
    /// Written by `AppDelegate.aimRewind` before `rewindAim`.
    var rewindCaret: NSPoint?
    /// `rewindAim` as it was when the rewind ended, kept until the next ring
    /// comes up — the settle clears the sentence's aim before the 0.15 s fade is
    /// over, and the fade must stay where the tunnel converged.
    private var fadeAim: NSPoint?
    /// Where the effect is centred: the pointer, or the rewind's path.
    private var aim: NSPoint {
        if let f = cornerFlight {
            let now = CFAbsoluteTimeGetCurrent(), since = now - f.at - Self.cornerFlightTime
            guard since > 0, let centre = cornerWheelCentre else { return Self.cornerFlightPoint(f, at: now) }
            // There: the same dust goes round, on the wheel's own path.
            return Self.wheelPoint(at: since, centre: centre, entry: cornerEntryAngle)
        }
        return (rewinding || orbitFading ? rewindPoint : fadeAim) ?? pointerAim
    }

    // MARK: - The dust flies to the corner's wheel (2026-11-16)

    /// **At the stop the dust leaves the pointer for the wheel in the corner**
    /// (2026-11-16, Victor: *"when the dictation finishes, the dust, wherever it is
    /// at that point, should head towards the spinning wheel, which stays in the
    /// top-left corner of the screen … The feeling should be that the dust around
    /// the mouse moves in that direction and then starts spinning while the
    /// transcription is performed"*). For the three prompts (`HaloDestination.isPrompt`)
    /// in the dust's dress, in place of the wave's wipe: nothing is frozen — the
    /// stamp is driven from where it was to the point `CornerTunnel`'s dust starts
    /// its ring on (`dustPoint(at: 0)`), over `cornerFlightTime`, smoothstep, the
    /// engine drawing the trail a fast hand would. `CornerTunnel` comes up as it
    /// arrives (`onCornerFlight` → `notBefore`) and this panel fades under it over
    /// `cornerFlightFade`. The quiet settle's rule otherwise stands: nothing else
    /// moves until the words land.
    ///
    /// **The same smoke, not a second one, and one unbroken movement** (later that
    /// evening: *"dustul din spin wheel e mai mic și mai intens. dustul care vine de
    /// la mouse trebuie să devină mai mic și mai intens pentru a da senzația că
    /// chiar el începe să se învârtă. ideal chiar acel smoke să se învârtă pe bune …
    /// ca o animație continuă"*). So the pointer's own engine **is** the wheel:
    /// arrived, `aim` goes on along `CornerTunnel.dustPoint` round the atom's
    /// centre, and on the way its knobs run from his sliders to the corner dust's
    /// (`cornerKnobs`: the puff shrinks to the wheel's 9 pt, gain and fade the
    /// wheel's, and the force and the *knee* — a new knob, `PMH_FLUID_KNEE` — are
    /// scaled so a 46 pt ring on a screen-wide canvas stirs the fluid as it does on
    /// the wheel's 230 pt one; at the standard knee that ring would splat 1 % dye).
    /// `CornerTunnel` draws nothing meanwhile and only says when it would have gone
    /// (`standIn` → `endCornerOrbit`); the sliders come back when this panel is out.
    private var cornerFlight: (from: NSPoint, to: NSPoint, at: CFAbsoluteTime)?
    private var cornerWheelCentre: NSPoint?
    /// Where on the ring the dust comes in (radians, clockwise from 3 o'clock).
    private var cornerEntryAngle: Double = 0

    /// **The dust joins the ring the way it was going** (2026-11-16, Victor: *"când
    /// fumul din mouse ajunge în spin wheel, să nu se «întoarcă». de ex acum a ajuns
    /// la ora 2-3 pe cerc și a pornit cw, «împotriva» direcției pe care a venit"*).
    /// The flight always ended at 3 o'clock, and from most of the screen that is
    /// the side where the clockwise ring runs back at the pointer. Now it ends on
    /// the tangent: of the two points where a line from `from` touches the ring,
    /// the one where the ring's clockwise direction is the flight's own.
    /// Clockwise from 3 o'clock, as `CornerTunnel.dustPoint` turns.
    static func entryAngle(from: NSPoint, centre: NSPoint, radius: CGFloat) -> Double {
        let dx = Double(from.x - centre.x), dy = Double(centre.y - from.y)      // y down, as the ring is drawn
        let distance = (dx * dx + dy * dy).squareRoot()
        guard distance > Double(radius) * 1.05 else { return atan2(dy, dx) }   // on the ring already
        let towards = atan2(dy, dx), spread = acos(Double(radius) / distance)
        func gain(_ a: Double) -> Double {
            // the flight's direction (from → that point) along the ring's clockwise tangent there
            let px = Double(radius) * cos(a) - dx, py = Double(radius) * sin(a) - dy
            return px * -sin(a) + py * cos(a)
        }
        return gain(towards + spread) >= gain(towards - spread) ? towards + spread : towards - spread
    }

    /// The wheel's path (`CornerTunnel.dustPoint`), turned so it starts at `entry`, on screen.
    static func wheelPoint(at t: Double, centre: NSPoint, entry: Double) -> NSPoint {
        let p = CornerTunnel.dustPoint(at: t), half = Double(CornerTunnel.side) / 2
        let qx = Double(p.x) - half, qy = Double(p.y) - half
        // The path does not start at 3 o'clock exactly (its pace wanders from the first frame).
        let first = CornerTunnel.dustPoint(at: 0)
        let turn = entry - atan2(Double(first.y) - half, Double(first.x) - half)
        let rx = qx * cos(turn) - qy * sin(turn), ry = qx * sin(turn) + qy * cos(turn)
        return NSPoint(x: Double(centre.x) + rx, y: Double(centre.y) - ry)
    }
    /// His sliders as they were when the flight began, to put back.
    private var cornerKnobsBefore: [Int32: Float] = [:]
    private var cornerKnobsTarget: [Int32: Float] = [:]
    /// `CornerTunnel` has taken the orbit as its picture; until then a ceiling ends it.
    private var cornerOrbitAdopted = false
    var cornerOrbiting: Bool { cornerFlight != nil }
    static let cornerOrbitOrphan: TimeInterval = 2.5

    /// The corner dust's look on a canvas `canvas` points in size (the pointer's screen).
    static func cornerKnobs(canvas: CGSize) -> [Int32: Float] {
        let own = CornerTunnel.dustKnobs
        let w = Float(max(canvas.width, 1)), h = Float(max(canvas.height, 1)), side = Float(CornerTunnel.side)
        let scale = Float(ProjectMHalo.renderScale)
        var out: [Int32: Float] = [:]
        // The splat's Gaussian is in canvas heights: the same points across.
        out[Int32(PMH_FLUID_RADIUS)] = (own[Int32(PMH_FLUID_RADIUS)] ?? 0.003) * (side / h) * (side / h)
        out[Int32(PMH_FLUID_GAIN)] = own[Int32(PMH_FLUID_GAIN)] ?? 0.35
        out[Int32(PMH_FLUID_FADE)] = own[Int32(PMH_FLUID_FADE)] ?? 0.9
        out[Int32(PMH_FLUID_OPACITY)] = own[Int32(PMH_FLUID_OPACITY)] ?? 1
        // The wheel's canvas is `dustGrain` × its square, 5 × its pixel width of force:
        // the same push per point moved.
        out[Int32(PMH_FLUID_FORCE)] = 5 * side * Float(CornerTunnel.dustGrain) * scale * (w / side)
        // …and the same weight for the ring's pace: 0.5 of the wheel's width a second.
        out[Int32(PMH_FLUID_KNEE)] = 0.5 * side / w
        return out
    }

    private func rampCornerKnobs() {
        guard let f = cornerFlight, let engine = web as? ProjectMHalo, !cornerKnobsTarget.isEmpty else { return }
        let t = Float(min(max((CFAbsoluteTimeGetCurrent() - f.at) / Self.cornerFlightTime, 0), 1))
        guard t < 1 || !cornerKnobsSettled else { return }
        // Late in the flight: the long streak is drawn with his own look, the wheel's comes in as it arrives.
        let p = t * t * t
        for (which, to) in cornerKnobsTarget {
            guard let from = cornerKnobsBefore[which] else { continue }
            engine.setFluid(which, from + (to - from) * p)
        }
        cornerKnobsSettled = t >= 1
    }
    private var cornerKnobsSettled = false

    private func restoreCornerKnobs() {
        if let engine = web as? ProjectMHalo { for (which, was) in cornerKnobsBefore { engine.setFluid(which, was) } }
        cornerKnobsBefore = [:]; cornerKnobsTarget = [:]; cornerKnobsSettled = false
    }

    /// `CornerTunnel` would be up now: it leaves the corner to this dust.
    func adoptCornerOrbit() -> Bool {
        guard cornerFlight != nil else { return false }
        cornerOrbitAdopted = true
        return true
    }

    /// The words are in (or the prompt left the corner): the wheel fades where it turns.
    func endCornerOrbit() {
        guard cornerFlight != nil, let panel, let web else { return }
        // Still on its way: let it arrive and turn a moment first.
        let wait = max(0, (cornerFlight?.at ?? 0) + Self.cornerFlightTime + 0.3 - CFAbsoluteTimeGetCurrent())
        let generation = closingGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, self.closingGeneration == generation, !self.live, self.cornerFlight != nil else { return }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = Self.cornerFlightFade
                ctx.timingFunction = CAMediaTimingFunction(name: .linear)
                panel.animator().alphaValue = 0
            } completionHandler: { [weak self] in
                guard let self, self.closingGeneration == generation, !self.live else { return }
                self.restoreCornerKnobs()
                self.cornerFlight = nil
                self.cornerOrbitAdopted = false
                self.closing = false
                self.renderTimer?.invalidate()
                self.renderTimer = nil
                web.stop(); self.under?.stop()
                self.pageRunning = false
                self.releaseMonitorsIfIdle()
                panel.orderOut(nil)
                Log.info("💨 the wheel of the pointer's dust is out")
            }
        }
    }
    static let cornerFlightTime: TimeInterval = 0.7
    /// **Half a lap, fading as it turns** (2026-11-20, Victor: *"când dispare, acel loading icon
    /// făcut cu dust să facă fade out, să mai facă încă o jumătate de tur, … să se piardă, nu să
    /// dispară brusc"*): 0.6 s eased in and out read as a cut. Linear over `dustLap` / 2.
    static let cornerFlightFade: TimeInterval = CornerTunnel.dustLap / 2
    /// How long the arrived dust stays whole over the wheel before it fades.
    static let cornerFlightLinger: TimeInterval = 0.25
    /// The flight has begun; the argument is when the dust is there.
    var onCornerFlight: ((CFAbsoluteTime) -> Void)?

    static func cornerFlightPoint(_ f: (from: NSPoint, to: NSPoint, at: CFAbsoluteTime), at now: CFAbsoluteTime) -> NSPoint {
        let t = CGFloat(min(max((now - f.at) / cornerFlightTime, 0), 1))
        let p = t * t * (3 - 2 * t)
        return NSPoint(x: f.from.x + (f.to.x - f.from.x) * p, y: f.from.y + (f.to.y - f.from.y) * p)
    }

    /// **Off since the same evening** (Victor, 2026-11-16, after four passes at it:
    /// *"m-am răzgândit în privința fumului: la terminarea dictării, să revenim la
    /// inelul care se mărește din dreptul mouse-ului și șterge ecranul. nu mai vreau
    /// ca dustul să se ducă la spin wheel. revenim și la spin wheel de dust cum era
    /// ieri în colțul stânga sus"*). The stop's wave wipes the dust again and
    /// `CornerTunnel` draws its own wheel. The flight stays in the file, unreachable;
    /// `WT_DUST_FLIGHT=1` brings it back for a run.
    static let dustFliesToCorner = ProcessInfo.processInfo.environment["WT_DUST_FLIGHT"] == "1"
    private var fliesToCorner: Bool {
        Self.dustFliesToCorner && Self.quietSettle && HaloStyle.promptsWearDust && web != nil && !quick && !frozeThisRing && !cancelled
            && drawn == .smoke && destination.isPrompt && CornerTunnel.dress == .dust && dock == nil
    }

    /// **A cancel is wiped where it is, by the wave** (2026-11-16, Victor: *"când dau
    /// cancel să nu meargă în colț stânga sus, ci să facă acel wave în jurul
    /// mouse-ului care să curețe animația"*). The cancel's short settle used to
    /// send the dust to the corner like a stop. `AppDelegate` fires the wave.
    ///
    /// **And then no wave either: a cancel takes everything off the screen at once**
    /// (later that evening: *"iar la cancel dispare brusc toată grafica de pe ecran
    /// (fără inel)"*). The panel is out in this call; `hide`, a moment later, has
    /// only the engine to stop.
    private var cancelled = false
    func vanishForCancel() {
        guard live || closing, let panel else { return }
        cancelled = true
        cornerFlight = nil
        stillGeneration &+= 1
        closingGeneration &+= 1
        panel.contentView?.layer?.mask = nil
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            panel.animator().alphaValue = 0
        }
        panel.alphaValue = 0
        panel.orderOut(nil)
        arrow.hide()
        Log.info("◯ caret halo cut — the sentence was cancelled")
    }

    /// **A film starts: everything of the ring is off the screen in this call**
    /// (2026-11-23, Victor's *"cât durează recordul de ecran să nu se afișeze niciun
    /// alt efect"*, held to the letter after a take where the dust already in the air
    /// went on drifting for ~4 s). No collapse, no fade, no flight to the corner: the
    /// panel is ordered out here — a live ring, one still collapsing, one docked on
    /// the prompt panel, the dust on its way to the corner's wheel — and the pin with
    /// it. `AppDelegate.startFilm` calls it **before** its sync, so the
    /// `setActive(false)` that follows finds `cancelled` and only stops the engine
    /// (`hide`'s short branch). Not a cancel: `show` clears the flag, and the ring
    /// blooms again at the film's stop if the sentence is still open.
    func vanishForFilm() {
        // A dock gives the window its own frame and level back first (`show` assumes them).
        settleDock()
        arrow.hide()
        guard let panel, live || closing || panel.isVisible else { return }
        cancelled = true
        if cornerFlight != nil { restoreCornerKnobs() }
        cornerFlight = nil
        cornerOrbitAdopted = false
        orbitFading = false
        // Whatever was taking it down slowly is called off: its delayed `orderOut`
        // (the generation), the wave's wipe, the collapse's scale and ink.
        stillGeneration &+= 1
        closingGeneration &+= 1
        closing = false
        growGraceTimer?.invalidate(); growGraceTimer = nil
        growOnShow = false
        stage?.removeAnimation(forKey: "collapse")
        stage?.removeAnimation(forKey: "collapse-ink")
        stage?.removeAnimation(forKey: "bloom")
        stage?.removeAnimation(forKey: "question-fly")
        panel.contentView?.layer?.mask = nil
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            panel.animator().alphaValue = 0
        }
        panel.alphaValue = 0
        panel.orderOut(nil)
        // A ring that was not live (collapsing, docked) gets no `hide`: its engine stops here.
        if !live {
            timer?.invalidate(); timer = nil
            renderTimer?.invalidate(); renderTimer = nil
            web?.stop(); under?.stop()
            pageRunning = false
            releaseMonitorsIfIdle()
        }
        Log.info("◯ caret halo cut — the screen is being filmed")
    }

    /// Tests only (`FxHoldTests`): a ring that believes it is up on `panel`, which is
    /// never ordered front. `collapsing`: the microphone closed and the collapse is in the air.
    func standForTest(on panel: RelayPanel, collapsing: Bool = false) {
        self.panel = panel
        live = !collapsing
        closing = collapsing
    }

    /// The stop's press (`AppDelegate.endDictation`), or the settle of a sentence no
    /// press ended (`syncBorrowedGestures`) — never a cancel. Answers whether the
    /// dust flies; then nothing is wiped.
    @discardableResult
    func flyToCorner() -> Bool {
        if cornerFlight != nil { return true }
        guard fliesToCorner, panel != nil else { return false }
        let from = aim
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(from, $0.frame, false) }) ?? NSScreen.main else { return false }
        let square = CornerTunnel.frame(onAtom: PromptAtom.home(in: screen.visibleFrame))
        let centre = NSPoint(x: square.midX, y: square.midY)
        let start = CornerTunnel.dustPoint(at: 0), half = CornerTunnel.side / 2
        let radius = hypot(start.x - half, start.y - half)
        let entry = Self.entryAngle(from: from, centre: centre, radius: radius)
        let to = Self.wheelPoint(at: 0, centre: centre, entry: entry)
        let now = CFAbsoluteTimeGetCurrent()
        cornerFlight = (from, to, now)
        cornerOrbitAdopted = false
        cornerWheelCentre = centre
        cornerEntryAngle = entry
        if let engine = web as? ProjectMHalo, let panel {
            cornerKnobsTarget = Self.cornerKnobs(canvas: panel.frame.size)
            cornerKnobsBefore = [:]
            for which in cornerKnobsTarget.keys { if let v = engine.fluid(which) { cornerKnobsBefore[which] = v } }
            cornerKnobsSettled = false
        }
        // No wipe, no freeze, no dock on the prompt panel after this.
        frozeThisRing = true
        if !atCaret { arrow.hide() }
        Log.info(String(format: "💨 the dust leaves the pointer (%.0f, %.0f) for the corner's wheel (%.0f, %.0f)", from.x, from.y, to.x, to.y))
        onCornerFlight?(now + Self.cornerFlightTime)
        follow()
        return true
    }
    /// The point the effect rides while he talks: the pointer, or half way to it.
    private var pointerAim: NSPoint {
        let mouse = NSEvent.mouseLocation
        guard parallaxes, let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
        else { return mouse }
        return Self.parallax(of: mouse, on: screen.frame)
    }
    /// **A bound sentence's effect is the height of the Retina and rides at half
    /// the pointer's travel** (2026-11-05, Victor: *"să fie practic cât înălțimea
    /// ecranului retina și să se miște … 50%, în stil paralax. Să nu urmeze direct
    /// mouse-ul de fiecare dată, ci să rămână pe centru"*). He drew where its
    /// centre may go: 396,274 → 1553,909 on a 1920×1080 frame, and half the
    /// pointer's offset from the middle is 480,270 → 1440,810, inside it. The
    /// bound row's own dress only, so a Reverse tunnel worn for a bound sentence
    /// keeps its size, and only a square that rides: a screen-sized page already
    /// moves nothing but the point it is handed.
    private var parallaxes: Bool {
        // Cheapest first: this is asked on every mouse event. (2026-11-16: with every
        // prompt in the dust, `current(for:)` came to stat the preset's file here,
        // hundreds of times a second through a bound sentence — *"ai stricat
        // fluiditatea animației de bază. la mișcarea mouse-ului e sacadat"*.)
        guard destination == .bound, drawn.preset != nil, !drawn.coversScreen, Self.rides(drawn),
              drawn == HaloStyle.current(for: .bound) else { return false }
        return true
    }
    static let parallaxShare: CGFloat = 0.5
    static func parallax(of pointer: NSPoint, on screen: NSRect) -> NSPoint {
        NSPoint(x: screen.midX + (pointer.x - screen.midX) * parallaxShare,
                y: screen.midY + (pointer.y - screen.midY) * parallaxShare)
    }
    /// **The tunnel starts where the pointer was and travels to the window as
    /// it shrinks** (2026-10-02, Victor: *"întâi pe mouse și să apară mare ca
    /// acum, și apoi să-și mute centrul, pe măsură ce se micșorează, către
    /// terminalul care va primi dictarea"* — and *"dacă mișc mouse-ul în timp ce
    /// reverse tunnel se deplasează, asta să nu-i influențeze traiectoria"*). So
    /// the start is the pointer **latched at the close** (`rewindStart`), never
    /// re-read, and the centre slides from it to `rewindAim` with the approach's
    /// own progress — at the start of the shrink on the pointer, on the window
    /// once the ring is half the screen across (2026-10-02, the same evening:
    /// *"să meargă repede … și apoi să stea acolo, centrat"*; it used to land
    /// only at rest), and **since 2026-10-04 at half the predicted transcription**
    /// — `RewindTimeline.travel`. No window to go to: it stays where it started.
    ///
    /// **Superseded 2026-10-07: no travel — it falls straight onto the window.**
    /// Victor: *"the tunnel effect … should just land directly onto the target
    /// terminal. Not move from around the mouse like before … coming from
    /// outside, the reverse tunnel should focus on the window and fit on it on
    /// its screen, on its center"*. The pointer is only where it waits while
    /// the window is still being asked for (an `osascript`, usually inside the
    /// warm-up), and where it stays when there is no window.
    ///
    /// **A bound or caret prompt's own effect flies there instead** (2026-10-08)
    /// — see `flies`: from the pointer latched at the close to the window's
    /// centre on `flight`'s clock — straight, or for the dust (`hasTrail`)
    /// straight to the nearest point of a ring round it and then round the ring
    /// like a loading icon (`orbit`) until the words land. Until the window
    /// answers it waits on the pointer.
    private var rewindPoint: NSPoint? {
        // Frozen on the pointer at the close, then still on the window's middle (2026-10-29).
        if stillLanding { return frozenAt != nil ? rewindStart : (rewindAim ?? rewindStart) }
        if flies, let from = rewindStart, let to = rewindAim {
            let t = CFAbsoluteTimeGetCurrent() - rewindFrom
            // Only the dust (a trail or fluid effect) circles once it is there;
            // Tendrils and the rest go to the centre and stay (2026-10-08).
            guard rewindStyle.hasTrail else {
                // To the caret when one was found, like the dust (2026-10-10).
                let to = rewindCaret ?? to
                let p = RewindTimeline.flight(elapsed: t, predicted: rewindEstimate)
                return NSPoint(x: from.x + (to.x - from.x) * CGFloat(p), y: from.y + (to.y - from.y) * CGFloat(p))
            }
            // **The dust is there by half the prediction, and circles the rest**
            // (2026-10-08, Victor: *"… moves towards the window, leaving a trail
            // of dust, and then it circles in there inside while the transcription
            // works"*): over the whole prediction it landed as the words did
            // (15:27:56, 1.8 s), and the ring was never seen.
            let flightTime = max(rewindEstimate * RewindTimeline.dustArriveShare, RewindTimeline.minimumSpan)
            let span = flightTime
            let p = RewindTimeline.flight(elapsed: t, predicted: flightTime)
            // Along the lane right of the caret, where the words land (2026-10-14).
            if let caret = rewindCaret {
                let screen = NSScreen.screens.first(where: { NSMouseInRect(caret, $0.frame, false) }) ?? NSScreen.main
                let lane = RewindTimeline.caretLane(caret: caret, screenWidth: screen?.frame.width ?? 1440,
                                                    rightEdge: rewindLanding?.maxX)
                let angle = RewindTimeline.entryAngle(on: lane, from: from)
                if t < span {
                    let entry = RewindTimeline.orbit(on: lane, since: 0, from: angle)
                    return NSPoint(x: from.x + (entry.x - from.x) * CGFloat(p), y: from.y + (entry.y - from.y) * CGFloat(p))
                }
                return RewindTimeline.orbit(on: lane, since: t - span, from: angle)
            }
            // Round the window's middle when no caret was found (2026-10-10).
            let r = rewindOrbitRadius ?? RewindTimeline.orbitRadiusFallback
            // Straight to the ring's nearest point, and round from there (2026-10-09).
            let angle = RewindTimeline.entryAngle(around: to, from: from)
            if t < span {
                let entry = RewindTimeline.orbitEntry(around: to, radius: r, angle: angle)
                return NSPoint(x: from.x + (entry.x - from.x) * CGFloat(p), y: from.y + (entry.y - from.y) * CGFloat(p))
            }
            return RewindTimeline.orbit(around: to, radius: r, since: t - span, from: angle)
        }
        return rewindAim ?? rewindStart
    }

    /// The ring starts as tall as **the screen holding `point`** (2026-10-04,
    /// the pointer's; since 2026-10-07 the receiving window's) —
    /// `RewindTimeline.from`; the old fixed 7× when no screen holds it.
    private func fitApproach(to point: NSPoint) {
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }) {
            let f = screen.frame
            rewindApproachFrom = RewindTimeline.from(screenHeight: Double(f.height),
                                                     longSide: Double(max(f.width, f.height)),
                                                     restRing: Self.restRing)
        } else {
            rewindApproachFrom = Double(Self.approachFrom)
        }
    }
    private var rewindStart: NSPoint?
    /// **The words have landed and the dust is fading where it circles**
    /// (2026-10-09, Victor: *"când dustul dispare din mișcarea ei de rotație să
    /// se facă fade, nu să dispară brusc când transcrierea este terminată și
    /// injectată"*). It stopped dead and went in `rewindFade` (0.15 s — the
    /// tunnel's *"fade out foarte repede"*, 2026-09-23); now its orbit and the
    /// backwards take keep running through `dustFade`. Only a flying dress with
    /// a trail on the page engine; the others keep their quick exit.
    private var orbitFading = false
    private static let dustFade: TimeInterval = 0.9
    /// This rewind's `approachFrom`, fitted to the pointer's screen at the close.
    private var rewindApproachFrom = Double(approachFrom)
    private var rewindTake: [Float] = []
    private var rewindFrom: CFAbsoluteTime = 0
    private var rewindSpeed: Double = 1
    private var rewindEndedAt: CFAbsoluteTime = 0
    private var rewindEstimate: TimeInterval = 0

    /// **The tunnel comes in from outside the screen** (Victor, 2026-09-23:
    /// *"sa para ca vine din exterior ecranului, de la transparenta 100% pana la
    /// converge in jurul mouseului pe durata transcrierii"*), shrunk
    /// geometrically from `approachFrom` × with the opacity rising ahead of it
    /// (the second pass, same evening: *"inca nu vine din exteriorul
    /// ecranului"*) — the shape is `RewindTimeline.stamp`.
    ///
    /// **Timed to the transcription, not to twice it** (2026-09-23, late:
    /// *"sometimes takes too long, and the transcription finishes earlier than
    /// the animation completes"*). It ran over `max((estimate − warm-up) × 2, 3)`
    /// — slowed on purpose after *"prelungeste-l"*, against an estimate that was
    /// the local model's ceiling whatever engine was live — so a 3 s Scribe
    /// sentence landed a third of the way in and a Wispr one before it was
    /// visible at all. Now it runs from the moment the picture can be seen to
    /// the engine's typical round trip (`DecodeRate.predict`), reaches 90 % there,
    /// and creeps toward 97 % for as long as the words are late — never at rest,
    /// never *done* before they are. An early answer is `hide`'s: out in
    /// `RewindTimeline.collapse`, from wherever it got to.
    ///
    /// **Ends at 1.2× the prediction, eased out** (2026-09-25) — then
    /// **never quite ends** (2026-09-28: *"logarithmically decreasing so that we
    /// rarely hit the final size … 60 % of what it's currently at"*): a
    /// hyperbola, 80 % in at the prediction and creeping ever slower toward a
    /// rest it never reaches; every size 0.42 × — then **slow from the start,
    /// at rest at twice the prediction, shrinking past it** (2026-10-01) —
    /// `RewindTimeline`.
    private var approachScale: (scale: CGFloat, alpha: CGFloat) {
        let pose = RewindTimeline.pose(elapsed: CFAbsoluteTimeGetCurrent() - rewindFrom,
                                       predicted: rewindEstimate, visibleFrom: Self.rewindVisibleFrom)
        let s = RewindTimeline.stamp(pose, from: rewindApproachFrom)
        return (CGFloat(s.scale), CGFloat(s.alpha))
    }
    /// When Reverse tunnel can first be seen after the close: its own warm-up
    /// (`HaloStyle.Preset.warmup`, shorter than the other presets') — the engine
    /// renders hidden before that. **Since 2026-10-05 that warm-up is a burst**
    /// (`Preset.burstWarmup`): what is left is loading the preset (~0.17 s in
    /// the log) and the burst itself, so `burstVisibleFrom`.
    static var rewindVisibleFrom: TimeInterval {
        if tunnelStyle.preset?.burstWarmup == true { return burstVisibleFrom }
        return tunnelStyle.preset?.warmup ?? ProjectMHalo.warmup
    }
    private static let burstVisibleFrom: TimeInterval = 0.25
    /// The stamp's size at the start, × its resting size: the ring (0.66 of the
    /// picture's radius) then spans ~1.5 of the screen's long side —
    /// 1.5 / (0.66 × 0.317) ≈ 7.2.
    private static let approachFrom: CGFloat = 7
    /// The ring's diameter at rest (stamp scale 1), × the long side: 0.66 of the
    /// picture, which is the preset's `scale` (0.317) of the long side.
    private static let restRing = 0.66 * Double(tunnelStyle.preset?.scale ?? 0.317)
    /// `WT_HALO_APPROACH=<seconds>`: play the approach on any ring that comes up,
    /// as if a rewind with that estimate had begun — the only way to film it
    /// (`WT_HALO_DEMO`) without a real dictation.
    private static let approachDemo = TimeInterval(ProcessInfo.processInfo.environment["WT_HALO_APPROACH"] ?? "") ?? 0
    private static let tunnelStyle: HaloStyle = .milkdrop7Reversed
    /// **A new session keeps its stars through the transcription** (2026-10-02,
    /// Victor: *"mi-ar plăcea ca efectul principal de stars să fie animat pe
    /// durata transcripției, practic redând la o rată mai mare sunetul care acum
    /// intră în transcripție"*): the spawn's own dress, fed the take the same way
    /// the tunnel is, and left where it stands — Sparks is `centred`, the middle
    /// of the screen, so no approach and no travel. It does shrink, at the
    /// tunnel's rate (`sparksShrink`, the same evening).
    private var rewindStyle: HaloStyle {
        if destination == .spawn || anchoredFlight { return HaloStyle.current(for: destination) }
        return flies ? HaloStyle.current(for: destination) : Self.tunnelStyle
    }
    /// **A bound sentence keeps its own effect and flies it to the terminal**
    /// (2026-10-08, Victor: *"instead of the reverse tunnel that goes towards the
    /// receiving terminal, [in] bound dictation, bound prompting, I would like
    /// that effect from around the mouse to move from where it was currently
    /// towards that terminal by replaying the sound recorded up to that point
    /// backwards … condensed to fit the time estimated for the flight"*). The
    /// bound dress is already on, so `use` changes nothing and nothing warms up:
    /// the picture he watched while talking leaves the pointer at the close
    /// (`rewindStart`) and lands on the terminal's centre (`rewindAim`) at the
    /// predicted end of the transcription (`RewindTimeline.flight`), at its own
    /// size and full ink, fed the take backwards at `rewindSpeed` — one pass
    /// over the flight. Late words find it on the terminal, the take looping.
    /// Only a dress that rides the pointer can fly; an anchored one (Stars, the
    /// puzzle), a pinned canvas or the film keeps the Reverse tunnel. `WT_HALO_FLIGHT=0`
    /// brings the tunnel back for bound sentences.
    ///
    /// **And a prompt at the caret, the same way** (2026-10-08, Victor: *"Unify
    /// the experience … if I prompt at caret … I don't want to see the reverse
    /// tunnel … the [caret's] effect would move on a certain trajectory towards
    /// the center of the recipient window, and then there start circling like a
    /// loading icon … a bit elliptical"*). Since the third ask that afternoon
    /// only the dust (`hasTrail`) waves its way there (`RewindTimeline.wave`)
    /// and circles (`RewindTimeline.orbit`); Tendrils and the rest go straight.
    /// `WT_HALO_FLIGHT=0` brings the tunnel back for both.
    private var flies: Bool {
        (destination == .bound || destination == .caret) && !Self.flightOff
            && Self.rides(HaloStyle.current(for: destination))
    }
    private static func rides(_ style: HaloStyle) -> Bool {
        // The film is placed by the pointer itself (`Self.origin()`), not by `aim`.
        (style.preset != nil || style.coversScreen) && style.isAvailable
            && style.preset?.anchored != true && style.preset?.pinnedHorizon == nil
    }
    private static let flightOff = ProcessInfo.processInfo.environment["WT_HALO_FLIGHT"] == "0"
    /// **The puzzle and the stars shrink onto where the words go** (2026-10-10,
    /// Victor: *"dictation-ul simplu să se micșoreze … puzzle … să se ducă …
    /// pe poziția cursorului. Și la fel și stars"*). An anchored dress — the
    /// plain dictation's Mosaic, a spawn's Sparks — is kept through the
    /// transcription instead of the Reverse tunnel: its square slides from
    /// where it stood to the target on `flight`'s clock while it shrinks at the
    /// tunnel's rate (`sparksShrink`). The target is the receiving window's caret
    /// (else its middle) for the plain dictation, the prompt panel's corner
    /// for a spawn — its terminal does not exist yet (`spawnLanding`).
    private var anchoredFlight: Bool {
        (destination == .wispr || destination == .spawn) && !Self.flightOff
            && HaloStyle.current(for: destination).preset?.anchored == true
            && HaloStyle.current(for: destination).isAvailable
    }
    /// The anchored square as the rewind began; `anchor` moves off it.
    private var anchorStart: NSRect?
    private var anchoredTarget: NSPoint? {
        guard destination == .spawn else { return rewindCaret ?? rewindAim }
        // Holds still when there is no landing (no screen to estimate on).
        return spawnLanding ?? anchorStart.map { NSPoint(x: $0.midX, y: $0.midY) }
    }
    /// **Where a spawn's Sparks flies: the corner where the prompt panel is
    /// about to come up** (2026-10-14, Victor: *"rather than going directly to
    /// where the new terminal will land, you don't know where the new terminal
    /// is going to land"*). One journey from where the stars stood to the
    /// corner (`RelayWindow.promptCornerEstimate`), then the dock fits them onto
    /// the real panel. Supersedes 2026-10-10's flight onto the terminal's
    /// predicted slot, which was never docked. Written by `AppDelegate.aimRewind`.
    var spawnLanding: NSPoint?
    /// **The plain dictation's puzzle zooms into the receiving window, inside
    /// its orange outline — not onto the caret** (2026-10-14, Victor: *"at the
    /// end of the dictation the puzzle effect should zoom into the receiving
    /// border, not on the cursor that receives but on the receiving border of
    /// the application that we input. And also display … the arrowheads going
    /// towards where the cursor is placed"*). Written by `AppDelegate.aimRewind`
    /// with the window's frame (Cocoa); nil → the caret / the middle, as before.
    var rewindLanding: NSRect?
    /// The puzzle lands in the window with `coverFlight` — the dock's move —
    /// instead of sliding and shrinking: the window's frame becomes the
    /// receiving window's, inset by `FocusFrame.lineWidth` so the outline stays
    /// in sight round it, and the picture is scaled to cover it.
    private var landsInWindow: Bool { destination == .wispr && anchorStart != nil && rewindLanding != nil }
    /// The window's own size while it wears a landing's frame — `settleLanding`
    /// gives it back.
    private var landingSize: NSSize?

    private func land(_ panel: NSPanel, from: NSRect, in window: NSRect, p: CGFloat) {
        guard let view = panel.contentView, let layer = view.layer else { return }
        if landingSize == nil {
            landingSize = from.size
            view.autoresizesSubviews = false
            Log.info(String(format: "⏪ the puzzle zooms into the receiving window — %.0f×%.0f at (%.0f, %.0f)",
                            window.width, window.height, window.minX, window.minY))
        }
        let seen = Self.seenPart(of: from)
        let visible = seen.offsetBy(dx: -from.minX, dy: -from.minY)
        let to = window.insetBy(dx: FocusFrame.lineWidth, dy: FocusFrame.lineWidth)
        Self.coverFlight(panel, layer, from: from, focus: CGPoint(x: visible.midX, y: visible.midY),
                         visible: visible, to: to, u: p)
    }

    /// **Before anything else puts the panel somewhere**, like `settleDock`: a
    /// window still in a landing's frame gets its own size and scale back.
    private func settleLanding() {
        guard let size = landingSize else { return }
        landingSize = nil
        guard let panel else { return }
        panel.contentView?.layer?.sublayerTransform = CATransform3DIdentity
        panel.contentView?.autoresizesSubviews = true
        panel.setFrame(NSRect(origin: panel.frame.origin, size: size), display: false)
    }

    /// Moves an anchored dress's square towards `anchoredTarget` — `anchor`
    /// itself, so the fade at the end stays where it got to.
    private func flyAnchor() {
        guard let panel, let from = anchorStart else { return }
        let p = CGFloat(RewindTimeline.flight(elapsed: CFAbsoluteTimeGetCurrent() - rewindFrom, predicted: rewindEstimate))
        if landsInWindow, let window = rewindLanding { land(panel, from: from, in: window, p: p); return }
        guard let to = anchoredTarget else { return }
        let c = NSPoint(x: from.midX + (to.x - from.midX) * p, y: from.midY + (to.y - from.midY) * p)
        let f = NSRect(x: (c.x - from.width / 2).rounded(), y: (c.y - from.height / 2).rounded(),
                       width: from.width, height: from.height)
        anchor = f
        if panel.frame.origin != f.origin { panel.setFrameOrigin(f.origin) }
    }
    private var rewindApproaches: Bool { rewindStyle == Self.tunnelStyle }
    /// **A spawn's Sparks shrinks through the transcription like the tunnel**
    /// (2026-10-02) — `RewindTimeline.shrink` on the same clock, from its full
    /// size and at full ink: it is on screen already, so there is no warm-up to
    /// wait out (`visibleFrom` 0) and nothing to fade in.
    private var sparksShrink: CGFloat {
        let pose = RewindTimeline.pose(elapsed: CFAbsoluteTimeGetCurrent() - rewindFrom,
                                       predicted: rewindEstimate, visibleFrom: 0)
        return CGFloat(RewindTimeline.shrink(pose, from: Double(Self.approachFrom)))
    }
    private static let rewindOff = ProcessInfo.processInfo.environment["WT_HALO_REWIND"] == "0"
    /// Half a second of audio: under it there is nothing to rewind.
    private static let rewindMinSamples = 8000
    /// Faster than this and a syllable is shorter than one frame of the engine.
    private static let rewindMaxSpeed: Double = 8
    /// *"fade out foarte repede"* — `RewindTimeline.collapse`, ≤ 150 ms.
    private static let rewindFade: TimeInterval = RewindTimeline.collapse

    /// The engine's next window of the take, backwards: `count` samples ending
    /// at the output clock's now, each `rewindSpeed` samples of the take apart,
    /// wrapping at the start so it loops.
    private func rewindWindow(count: Int = 1024) -> [Float] {
        let n = rewindTake.count
        guard n > 0 else { return [Float](repeating: 0, count: count) }
        let now = (CFAbsoluteTimeGetCurrent() - rewindFrom) * 16000
        var out = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let k = now - Double(count - 1 - i)
            let back = Int((max(k, 0) * rewindSpeed).rounded(.down)) % n
            out[i] = rewindTake[n - 1 - back]
        }
        return out
    }

    /// **The bubble is on screen — let the ring out.** Called where
    /// `CaptureFlash.announce` is, so the growth follows the receipt. A ring
    /// that is not being held small is left alone — a `.fromPointer` ring has
    /// bloomed already by the time a stray receipt arrives, and a second bloom
    /// over a full-size ring is the flicker this file keeps removing. Before
    /// `show` it is remembered, because `dictationBegan` takes the picture a
    /// line before it raises the ring.
    func grow() {
        guard live else { growOnShow = true; return }
        guard small, let stage = stage else { return }
        small = false
        growGraceTimer?.invalidate()
        growGraceTimer = nil

        let steps = 24
        var scale: [CGFloat] = []
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let u = t * t * (3 - 2 * t)
            scale.append(Self.collapseEnd + u * (1 - Self.collapseEnd))
        }
        let bloom = CAKeyframeAnimation(keyPath: "transform.scale")
        bloom.values = scale
        bloom.duration = Self.expand
        // The model is written to full size underneath, in the same transaction,
        // so the layer lands where the animation leaves it — the opposite of the
        // collapse, which holds its last frame because the panel is about to go.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.transform = CATransform3DIdentity
        CATransaction.commit()
        stage.add(bloom, forKey: "bloom")
    }

    /// **Build the panel at launch, so the first dictation of the day does not
    /// pay for it.**
    ///
    /// `makePanel` is not cheap and never was: it decodes a 236×236 ×25 sprite
    /// sheet, then integrates the alpha of every cell of it twice — once for the
    /// centroid and mean radius, once for the flux the panel's opacity is
    /// matched against (`artworkGain`). Measured on this Mac it is the whole of
    /// the gap between `◯ caret halo on` and `◯ caret halo film` in the log, and
    /// it was being spent on the main thread inside `show()` — i.e. between
    /// Wispr Flow opening the microphone and the ring for it appearing, which is
    /// the one place in the day it must not be spent (Victor, 2026-09-12: the
    /// ring is up *when Wispr starts recording*).
    ///
    /// It is the same trade `applicationDidFinishLaunching` already makes for
    /// the Whisper weights, for the same reason: the relay is a login item that
    /// is up before he is, and login is the one moment nobody is waiting.
    func prewarm() {
        guard panel == nil else { return }
        let t0 = CFAbsoluteTimeGetCurrent()
        _ = makePanel()
        Log.info(String(format: "◯ caret halo warmed at launch in %.0f ms — the first dictation pays nothing",
                        (CFAbsoluteTimeGetCurrent() - t0) * 1000))
    }

    /// The 30 Hz feed of a page effect: the microphone, or the take backwards
    /// while the rewind runs — and, docked on the prompt panel after a rewind,
    /// still the take, so the picture over the panel keeps moving on his voice.
    private func startRenderTimer(_ web: HaloWebHost) {
        renderTimer?.invalidate()
        let r = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self, weak web] _ in
            guard let self = self else { return }
            let rewound = self.rewinding || self.orbitFading
                || (self.dock != nil && !self.rewindTake.isEmpty && self.style == self.rewindStyle)
            let samples = rewound
                ? Self.lift(Self.undoInputGain(self.rewindWindow()))
                : Self.seeded(Self.tailed(Self.lift(Self.undoInputGain(self.samples?() ?? nil ?? [Float](repeating: 0, count: 1024)))))
            web?.feed(samples)
            if (self.rewinding && self.rewindApproaches) || Self.approachDemo > 0 { web?.approach(scale: self.approachScale.scale, alpha: self.approachScale.alpha) }
            else if self.rewinding && !self.flies { web?.approach(scale: self.landsInWindow ? 1 : self.sparksShrink, alpha: 1) }
            // Tendrils and the other straight flyers shrink to a fifth on the way (2026-10-08).
            else if self.rewinding && !self.rewindStyle.hasTrail && !self.stillLanding {
                web?.approach(scale: CGFloat(RewindTimeline.flightScale(elapsed: CFAbsoluteTimeGetCurrent() - self.rewindFrom,
                                                                        predicted: self.rewindEstimate)), alpha: 1)
            }
            // The tunnel's centre travels on its own clock, not the pointer's.
            if self.rewinding && self.rewindApproaches && self.rewindAim != nil { self.aimEffectAtPointer() }
            // A bound sentence's effect flies to the terminal on its own clock too.
            if (self.rewinding || self.orbitFading) && self.flies { self.follow() }
            // …and the dust to the corner's wheel (2026-11-16).
            if self.cornerFlight != nil { self.rampCornerKnobs(); self.follow() }
            // The puzzle and the stars slide onto the caret / the pointer (2026-10-10).
            if self.rewinding && self.anchorStart != nil && self.dock == nil { self.flyAnchor() }
            self.under?.feed(samples)
            // The panel being replaced stays on screen until the new one has
            // warmed up (1.7 s for a projectM preset) — fed meanwhile, so the
            // switch into the rewind does not freeze the picture.
            self.retiring?.web?.feed(samples)
        }
        renderTimer = r
        RunLoop.main.add(r, forMode: .common)
    }

    private func show(opening: Opening) {
        // **The ❓ opens whole, in a flash** (2026-10-15) — no bloom out of
        // the pointer under it; see `flashQuestion`.
        let opening: Opening = drawn == .questionMark ? .whole : opening
        // A ring opening while the last sentence's is still docked on the
        // prompt panel takes the panel back to the pointer, in a cut.
        settleDock()
        settleLanding()
        orbitFading = false
        if cornerFlight != nil { restoreCornerKnobs() }
        cornerFlight = nil
        cornerOrbitAdopted = false
        cancelled = false
        frozenAt = nil
        stillGeneration &+= 1
        let panel = self.panel ?? makePanel()
        // A wave's mask whose end the generation above has just cancelled.
        panel.contentView?.layer?.mask = nil
        // **A collapse still in the air is taken back whole**, before anything
        // else: he stopped and started again inside half a second, and what has
        // to be on screen is a full-size ring at rest, not the tail of the last
        // one. Removing the animations is enough — neither writes a model value,
        // so the layer is already at identity underneath them.
        closing = false
        closingGeneration &+= 1
        stage?.removeAnimation(forKey: "collapse")
        stage?.removeAnimation(forKey: "collapse-ink")
        stage?.removeAnimation(forKey: "bloom")
        stage?.removeAnimation(forKey: "question-fly")
        // After `makePanel`, never before: building the layer is what measures
        // the picture and so what sets `artworkGain`.
        panel.alphaValue = drawn == .questionMark ? 0 : Self.opacity(Self.rest)
        if drawn == .questionMark { Self.questionPlayer?.play() }
        // The swell and the arrow are both left wherever the last sentence
        // ended, and a ring that comes up 20% oversized on a syllable nobody has
        // said yet is the same lie a frozen indicator tells. The stage is set
        // to full size or to the pointer's dot, depending on how this one opens.
        small = opening != .whole
        if !rewinding { fadeAim = nil }
        if drawn.isAnchored, let a = anchoredFrame() {
            anchor = a
            anchorScreen = Self.pointerScreenFrame()
            screenFollow = EdgeDust.ScreenFollow()
            panel.setFrameOrigin(a.origin)
        } else {
            anchor = nil
            anchorScreen = nil
        }
        aimEffectAtPointer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pulse?.transform = CATransform3DIdentity
        stage?.transform = small
            ? CATransform3DMakeScale(Self.collapseEnd, Self.collapseEnd, 1) : CATransform3DIdentity
        CATransaction.commit()
        growGraceTimer?.invalidate()
        growGraceTimer = nil
        switch opening {
        case .whole:
            growOnShow = false
        case .fromPointer:
            // **The bloom is the arrival.** Nothing marks the pointer for this
            // one, so there is nothing to wait for and `growGrace` would be a
            // second and a half of a four-point dot. A main-queue hop all the
            // same, so the panel is ordered front first: the ring has to *be*
            // there before it is seen getting bigger.
            growOnShow = false
            DispatchQueue.main.async { [weak self] in self?.grow() }
        case .afterFlash:
            if growOnShow {
                growOnShow = false
                DispatchQueue.main.async { [weak self] in self?.grow() }
            } else {
                let t = Timer(timeInterval: Self.growGrace, repeats: false) { [weak self] _ in self?.grow() }
                growGraceTimer = t
                RunLoop.main.add(t, forMode: .common)
            }
        }
        arrow.hide()
        Self.followTraceLeft = 6
        follow()
        // **The page comes up clean and running.** `start` clears its trail
        // so nothing from the last sentence stands at the pointer, and the
        // 30 Hz feed of the microphone starts; the film needs neither.
        under?.start()
        if let web = web {
            web.start()
            pageRunning = true
            Self.seedFrom = CFAbsoluteTimeGetCurrent()
            if Self.approachDemo > 0, !rewinding { rewindFrom = Self.seedFrom; rewindEstimate = Self.approachDemo }
            startRenderTimer(web)
            // `alphaValue` is the web view's fade — see `hide`.
            panel.alphaValue = 1
        }
        watchShareZoom()
        panel.level = restLevel
        RoomShare.resync(panel)
        panel.orderFrontRegardless()
        if drawn == .questionMark { flashQuestion(panel) }

        // Global catches every other app the pointer moves over; local catches
        // this app's own panels, which never see a global monitor's events —
        // the chip is riding the same cursor and is not click-through, so
        // without the local half the ring would stop dead whenever the pointer
        // crossed it.
        //
        // **Only if there are none.** They outlive a `hide` now, because the
        // collapse has to keep chasing the pointer, so a dictation opening
        // inside those 0.5s would otherwise install a second pair and leave the
        // first pair leaked for the life of the process.
        if monitors.isEmpty {
            let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged,
                                                 .rightMouseDragged, .otherMouseDragged]
            if let m = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] _ in
                self?.follow()
            }) { monitors.append(m) }
            if let m = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] e in
                self?.follow(); return e
            }) { monitors.append(m) }
        }

        let t = Timer(timeInterval: Self.tick, repeats: true) { [weak self] _ in self?.refresh() }
        timer = t
        // `.common`, because the chords that reach this app are held mouse
        // buttons and a tracking loop would otherwise stall the swell.
        RunLoop.main.add(t, forMode: .common)
    }

    /// **It shrinks into the pointer rather than stopping being drawn.**
    ///
    /// The swell stops here — the timer goes and the panel keeps the alpha the
    /// silence had brought it to — so what moves during the collapse is the
    /// picture's size, and its ink only over the last fifth of the way in.
    private func hide() {
        timer?.invalidate()
        timer = nil
        // **Docked on the prompt panel already** (2026-10-07): the words have
        // landed *there*, so the ring stays over the panel instead of going
        // into the pointer — the page keeps its feed, and `undock` fades it
        // when the panel goes. See `dock(onto:)`.
        if dock != nil {
            growGraceTimer?.invalidate()
            growGraceTimer = nil
            growOnShow = false
            small = false
            if !delivering { arrow.hide() }
            Log.info("◯ caret halo off — it stays docked on the prompt panel")
            return
        }
        hiddenAt = CFAbsoluteTimeGetCurrent()
        // Cancelled: the panel went in `vanishForCancel`; no fade, no collapse.
        if cancelled {
            renderTimer?.invalidate(); renderTimer = nil
            growGraceTimer?.invalidate(); growGraceTimer = nil
            growOnShow = false
            small = false
            web?.stop(); under?.stop()
            pageRunning = false
            closing = false
            arrow.hide()
            releaseMonitorsIfIdle()
            panel?.orderOut(nil)
            return
        }
        // **The dust is on its way to the corner's wheel** (2026-11-16): it keeps
        // being drawn until it is there, then fades under the wheel.
        if let flight = cornerFlight, web != nil, let panel {
            growGraceTimer?.invalidate()
            growGraceTimer = nil
            growOnShow = false
            small = false
            if !delivering { arrow.hide() }
            closing = true
            closingGeneration &+= 1
            let generation = closingGeneration
            // Whole, whatever his voice had left the panel's alpha at.
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2
                panel.animator().alphaValue = 1
            }
            // Nobody took it for the wheel (no take to play, the corner in another
            // dress since): it does not turn for ever.
            let orphanAt = max(0, flight.at + Self.cornerFlightTime + Self.cornerOrbitOrphan - CFAbsoluteTimeGetCurrent())
            DispatchQueue.main.asyncAfter(deadline: .now() + orphanAt) { [weak self] in
                guard let self, self.closingGeneration == generation, !self.live, !self.cornerOrbitAdopted else { return }
                Log.info("💨 nobody took the dust for the wheel — it goes")
                self.endCornerOrbit()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 90) { [weak self] in
                guard let self, self.closingGeneration == generation, !self.live else { return }
                self.endCornerOrbit()
            }
            return
        }
        // The effect's last frame is what collapses into the pointer, the
        // same way the film's last frame does. **Not the circling dust's**: it
        // keeps moving while it fades (`orbitFading`).
        let dust = orbitFading
        if !dust {
            renderTimer?.invalidate()
            renderTimer = nil
        }
        growGraceTimer?.invalidate()
        growGraceTimer = nil
        growOnShow = false
        small = false
        stage?.removeAnimation(forKey: "bloom")
        stage?.removeAnimation(forKey: "question-fly")
        // **A web view goes out in a fade**, over `collapse`: it is not on the
        // stage the collapse scales, and a fade is the one thing a window can
        // do to a view it does not draw. The engine's loop stops at the end.
        if let web = web, let panel = panel {
            // A rewound ring goes out fast — the words have just landed.
            let fast = CFAbsoluteTimeGetCurrent() - rewindEndedAt < 1
            // A dock that takes the panel over mid-fade supersedes this
            // animation, which still calls its completion: the page must not
            // be stopped under the panel that is now flying to the prompt.
            let fadeGeneration = closingGeneration &+ 1
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = dust ? Self.dustFade : (fast ? Self.rewindFade : Self.collapse)
                if dust { ctx.timingFunction = CAMediaTimingFunction(name: .easeIn) }
                panel.animator().alphaValue = 0
            } completionHandler: { [weak self] in
                guard let self, self.dock == nil else { return }
                if dust {
                    // A new ring since: it owns the timer and the page now.
                    guard self.closingGeneration == fadeGeneration, !self.live else { return }
                    self.orbitFading = false
                    self.rewindStart = nil
                    self.renderTimer?.invalidate()
                    self.renderTimer = nil
                }
                web.stop(); self.under?.stop()
                self.pageRunning = false
            }
        }
        // **Straight out, not collapsed.** The ring shrinking into the pointer
        // says *the sentence went there*; an arrow still asking him to place the
        // caret while it does would be asking for something already decided.
        //
        // **Unless the sentence has not gone anywhere yet** (2026-09-15): a
        // caret dictation in its settle is precisely the case where the place
        // has *not* been decided — it is decided by where the pointer is when
        // the ⌘V goes out — so the heads stay up through the collapse and
        // `setDelivering(false)` takes them down. See `setDelivering`.
        if !delivering { arrow.hide() }

        // The circling dust does not shrink into a point: it fades where it
        // goes, and the panel leaves with the fade.
        if dust, panel != nil {
            closing = true
            closingGeneration &+= 1
            let generation = closingGeneration
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.dustFade) { [weak self] in
                guard let self, self.closingGeneration == generation, !self.live else { return }
                self.closing = false
                self.releaseMonitorsIfIdle()
                self.panel?.orderOut(nil)
            }
            return
        }

        guard panel != nil, let stage = stage else {
            releaseMonitorsIfIdle()
            self.panel?.orderOut(nil)
            return
        }

        closing = true
        closingGeneration &+= 1
        let generation = closingGeneration
        aimEffectAtPointer()

        // **Sampled, both of them, against one eased progress.** `u` is how far
        // in it has travelled and `t` is how much of the half-second has gone;
        // they are the same number only for a straight line, and the ask is
        // about the travel. Smoothstep rather than the Bézier `ChipWipe` solves
        // by Newton: they are indistinguishable at this length, and this one is
        // an expression.
        let steps = 24
        // A quick question's ring fades the whole way in, over a second (`quick`).
        let asked = quick
        let span = asked ? Self.quickCollapse : Self.collapse
        var scale: [CGFloat] = [], ink: [CGFloat] = []
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let u = t * t * (3 - 2 * t)
            scale.append(1 - u * (1 - Self.collapseEnd))
            ink.append(asked ? 1 - u : u < 1 - Self.collapseFade ? 1 : (1 - u) / Self.collapseFade)
        }

        let shrink = CAKeyframeAnimation(keyPath: "transform.scale")
        shrink.values = scale
        shrink.duration = span
        // **Held at the last frame, and never written into the model.** The
        // panel is ordered out on the beat this ends, so a layer snapping back
        // to full size underneath is invisible — and it has to snap back, or the
        // next dictation's ring would come up 2% of its size.
        shrink.fillMode = .forwards
        shrink.isRemovedOnCompletion = false
        stage.add(shrink, forKey: "collapse")

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = ink
        fade.duration = span
        fade.fillMode = .forwards
        fade.isRemovedOnCompletion = false
        stage.add(fade, forKey: "collapse-ink")

        DispatchQueue.main.asyncAfter(deadline: .now() + span) { [weak self] in
            guard let self = self, self.closingGeneration == generation, !self.live else { return }
            self.closing = false
            self.releaseMonitorsIfIdle()
            self.panel?.orderOut(nil)
            Self.questionPlayer?.pause()
            stage.removeAnimation(forKey: "collapse")
            stage.removeAnimation(forKey: "collapse-ink")
        }
    }

    /// **The pointer monitors belong to whatever is still riding the pointer.**
    ///
    /// They used to be the ring's alone and were torn down with it. Since
    /// 2026-09-15 the heads outlive the collapse (`setDelivering`), and they are
    /// moved by `follow` — off these very monitors — so a teardown that only
    /// asked about the ring would leave them standing still on screen while the
    /// pointer walked away from them, which is the opposite of the thing they
    /// are up to say.
    private func releaseMonitorsIfIdle() {
        guard !live, !closing, !delivering else { return }
        for m in monitors { NSEvent.removeMonitor(m) }
        monitors = []
    }

    // MARK: - Docked on the prompt panel (2026-10-07)

    /// **When the prompt panel opens, the effect flies into it and stays over
    /// it, see-through, until the panel goes** (2026-10-07). Victor: *"atunci
    /// când apare panel acela în colț care sumarizează prompt-ul, vreau ca să mi
    /// se ducă efectul … toate efectele, inclusiv puzzle … în colțul ecranului
    /// unde apare acel panel, micșorându-se … de la mouse … de la centrul
    /// ecranului … peste el, la opacitate 50% ca să pot să citesc prin el. Și la
    /// final dispar."*
    ///
    /// **Whatever is on screen at that moment** is what flies — after a rewind
    /// that is Reverse tunnel, still fed the take backwards
    /// (`startRenderTimer`); the destination's own dress comes back only when
    /// the dock ends, because changing it rebuilds the panel.
    ///
    /// **Scaled, never resized.** The window's frame travels from where the
    /// effect is to the panel's, but the content keeps its own size
    /// (`autoresizesSubviews` off) and is scaled by the content view's
    /// `sublayerTransform`: a page laid out again at the panel's size would be
    /// a different picture, and a screen-sized page or a projectM square cannot
    /// be resized at 60 Hz anyway. The effect's centre (the pointer, the
    /// tunnel's window, or the middle of an anchored square) lands on the
    /// panel's centre, scaled so the effect covers the panel (`fill`, never
    /// above 1 — the film ring stays its size), and the window clips it.
    ///
    /// **Over the panel, click-through**: one level above `.statusBar` for the
    /// length of the dock (the panel is `.statusBar`; the halo normally sits
    /// one under it), and the halo's window ignores the mouse as always, so
    /// the panel's buttons and its hover pause still work under it.
    ///
    /// `target` is asked on every tick: the panel's settled frame, or nil once
    /// it is gone — which is the whole of *"la final dispar"*: a 0.3 s fade.
    /// A ring raised again (`show`) or a style change (`rebuild`) takes it
    /// back in a cut. Only a ring that is up, collapsing or down for under
    /// `dockLate` docks; a prompt that arrives with no ring (typed, a test
    /// route) has nothing to fly.
    private struct Dock {
        var target: () -> NSRect?
        /// The window's frame when the flight began.
        let from: NSRect
        /// The effect's centre, in the content's own coordinates.
        let focus: CGPoint
        /// The part of the content that was on a screen, content coordinates.
        let visible: NSRect
        let startedAt: CFAbsoluteTime
        let level: NSWindow.Level
        /// The target as last applied once landed — re-applied only on change.
        var landedOn: NSRect?
    }
    private var dock: Dock?
    private var dockTimer: Timer?
    /// Which dock a fade-out's completion belongs to.
    private var dockGeneration = 0
    /// When `hide` last ran — a dock may still revive a ring this fresh.
    private var hiddenAt: CFAbsoluteTime = 0
    /// The page's frame loop is running (`start` in `show`, `stop` after the fade).
    private var pageRunning = false
    static let dockFlight: TimeInterval = 0.6
    static let dockAlpha: CGFloat = 0.5
    static let dockFade: TimeInterval = 0.3
    private static let dockLate: TimeInterval = 1.5

    /// Is the ring sitting on the prompt panel — `GET /test/state.halo.docked`.
    var isDocked: Bool { dock != nil }

    func dock(onto target: @escaping () -> NSRect?) {
        if dock != nil { dock?.target = target; return }
        settleDock()
        guard let panel, let view = panel.contentView, let to = target() else { return }
        let now = CFAbsoluteTimeGetCurrent()
        // A ring still hearing a sentence stays on the pointer; one coasting
        // through the transcription is about to go down anyway.
        guard !live || coasting else { return }
        // **A ring frozen at its close is gone, not docked** (2026-10-29) —
        // the prompt panel just comes up when it is ready.
        if frozeThisRing {
            Log.info("◯ halo not docked on the prompt panel — it froze and faded at the close")
            return
        }
        // **The Reverse tunnel stays on the window that got the words**
        // (2026-10-07, Victor: *"I want the reverse tunnel to focus on the
        // target terminal or application that received the dictation and not
        // the preview panel"*) — it ends there in its own fade.
        // **So does a bound sentence's effect that flew there** (2026-10-08).
        if drawn == Self.tunnelStyle || (flies && drawn == rewindStyle), rewinding || fadeAim != nil {
            Log.info("◯ halo not docked on the prompt panel — the \(drawn == Self.tunnelStyle ? "reverse tunnel" : "flight") ends on the window that got the words")
            return
        }
        guard live || closing || now - hiddenAt < Self.dockLate else {
            Log.info(String(format: "◯ halo not docked on the prompt panel — it went down %.1f s ago", now - hiddenAt))
            return
        }
        let from = panel.frame
        let seen = Self.seenPart(of: from)
        let visible = seen.offsetBy(dx: -from.minX, dy: -from.minY)
        // Where the effect is centred: the pointer (or the tunnel's window) for
        // everything that rides it, the middle of what is seen for an anchored
        // square — Stars sits in the middle of the Retina, the puzzle where
        // the pointer was when it rose.
        let rides = !drawn.isAnchored
        let p = aim
        let focus = rides && NSMouseInRect(p, seen, false)
            ? CGPoint(x: p.x - from.minX, y: p.y - from.minY)
            : CGPoint(x: visible.midX, y: visible.midY)

        dockGeneration &+= 1
        // Whatever was taking it down is called off: the collapse's delayed
        // `orderOut` (its generation), its scale and ink, the page's fade.
        closingGeneration &+= 1
        closing = false
        stage?.removeAnimation(forKey: "collapse")
        stage?.removeAnimation(forKey: "collapse-ink")
        stage?.removeAnimation(forKey: "bloom")
        stage?.removeAnimation(forKey: "question-fly")
        dock = Dock(target: target, from: from, focus: focus, visible: visible,
                    startedAt: now, level: panel.level, landedOn: nil)
        if let web, !pageRunning {
            web.start(); under?.start()
            pageRunning = true
        }
        if let web, renderTimer == nil { startRenderTimer(web) }
        view.autoresizesSubviews = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        RoomShare.resync(panel)
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = Self.dockFlight
            panel.animator().alphaValue = Self.dockAlpha
        }
        Log.info(String(format: "◯ halo docks on the prompt panel — %@ from %.0f×%.0f at (%.0f, %.0f) to %.0f×%.0f at (%.0f, %.0f)",
                        drawn.rawValue, from.width, from.height, from.minX, from.minY,
                        to.width, to.height, to.minX, to.minY))
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.dockTick() }
        dockTimer = t
        RunLoop.main.add(t, forMode: .common)
        dockTick()
    }

    private func dockTick() {
        guard let d = dock, let panel, let view = panel.contentView, let layer = view.layer else {
            dockTimer?.invalidate(); dockTimer = nil
            return
        }
        guard let to = d.target() else { undock(now: false); return }
        let elapsed = CFAbsoluteTimeGetCurrent() - d.startedAt
        let landed = elapsed >= Self.dockFlight
        if landed, d.landedOn == to { return }
        let t = CGFloat(min(1, elapsed / Self.dockFlight))
        Self.coverFlight(panel, layer, from: d.from, focus: d.focus, visible: d.visible, to: to, u: t * t * (3 - 2 * t))
        if landed { dock?.landedOn = to }
    }

    /// The part of a window's frame that is on a screen: clipped to the screen
    /// it is mostly on (the whole frame when it is on none).
    private static func seenPart(of from: NSRect) -> NSRect {
        let screen = NSScreen.screens.max { a, b in
            a.frame.intersection(from).width * a.frame.intersection(from).height
                < b.frame.intersection(from).width * b.frame.intersection(from).height
        }
        let seen = screen.map { $0.frame.intersection(from) } ?? from
        return seen.isEmpty ? from : seen
    }

    /// **One frame of a flight that ends covering `to`**, `u` of the way (0…1):
    /// the window's frame goes from `from` to `to`, the content is scaled so
    /// what was `visible` covers `to` (never past full size — the window clips
    /// the rest), and its `focus` slides onto `to`'s middle. The dock onto the
    /// prompt panel and the puzzle's landing in the receiving window
    /// (2026-10-14) are the same move.
    private static func coverFlight(_ panel: NSPanel, _ layer: CALayer, from: NSRect, focus: CGPoint,
                                    visible: NSRect, to: NSRect, u: CGFloat) {
        let fill = min(1, max(to.width / max(visible.width, 1), to.height / max(visible.height, 1)))
        let k = 1 + (fill - 1) * u
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * u }
        let frame = NSRect(x: mix(from.minX, to.minX), y: mix(from.minY, to.minY),
                           width: mix(from.width, to.width), height: mix(from.height, to.height)).integral
        // Where the effect's centre is on screen: from where it was, to the
        // middle of the target.
        let focusOnScreen = CGPoint(x: mix(from.minX + focus.x, to.midX),
                                    y: mix(from.minY + focus.y, to.midY))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if panel.frame != frame { panel.setFrame(frame, display: false) }
        // `sublayerTransform` turns about the layer's anchor point: content
        // point c lands at a + M(c − a); M is scale k then translate τ, chosen
        // so the focus lands on `focusOnScreen` in window coordinates.
        let local = CGPoint(x: focusOnScreen.x - frame.minX, y: focusOnScreen.y - frame.minY)
        let a = CGPoint(x: layer.anchorPoint.x * layer.bounds.width, y: layer.anchorPoint.y * layer.bounds.height)
        let tx = local.x - a.x - k * (focus.x - a.x)
        let ty = local.y - a.y - k * (focus.y - a.y)
        layer.sublayerTransform = CATransform3DScale(CATransform3DMakeTranslation(tx, ty, 0), k, k, 1)
        CATransaction.commit()
    }

    /// The panel went (`now: false`): fade out over `dockFade`, then put the
    /// window back in its own geometry, out of sight. A ring coming up again or
    /// a rebuild (`now: true`): the geometry back at once, nothing faded.
    private func undock(now: Bool) {
        guard let d = dock else { return }
        dock = nil
        dockTimer?.invalidate()
        dockTimer = nil
        guard let panel else { return }
        let restore = { [weak panel] in
            guard let panel else { return }
            panel.contentView?.layer?.sublayerTransform = CATransform3DIdentity
            panel.contentView?.autoresizesSubviews = true
            panel.setFrame(d.from, display: false)
            panel.level = d.level
            RoomShare.resync(panel)
        }
        guard !now else {
            Log.info("◯ halo leaves the prompt panel at once — the ring is wanted elsewhere")
            restore()
            return
        }
        Log.info("◯ halo leaves the prompt panel — the panel went, a \(Int(Self.dockFade * 1000)) ms fade")
        undockRestore = restore
        dockGeneration &+= 1
        let generation = dockGeneration
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = Self.dockFade
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            guard let self, self.dockGeneration == generation, let restore = self.undockRestore else { return }
            self.undockRestore = nil
            self.renderTimer?.invalidate()
            self.renderTimer = nil
            panel.orderOut(nil)
            restore()
            self.web?.stop(); self.under?.stop()
            self.pageRunning = false
            self.releaseMonitorsIfIdle()
            // The dress the rewind's end held back while it was docked.
            if !self.live, !self.rewinding { self.use(HaloStyle.current(for: self.destination)) }
        }
    }

    /// The window's own geometry, still owed by a dock fading out.
    private var undockRestore: (() -> Void)?

    /// **Before anything else puts the panel somewhere**: a dock still up, or
    /// one fading out, gives the window back its own frame, level and scale at
    /// once — `show` and `rebuild` both assume them.
    private func settleDock() {
        if dock != nil {
            undock(now: true)
        } else if let restore = undockRestore {
            undockRestore = nil
            dockGeneration &+= 1          // the fade's completion is not ours any more
            restore()
        }
    }

    // MARK: - The idle sweep (2026-09-15)

    /// **Nothing here may stand at the pointer with no dictation in flight, and
    /// on 2026-09-15 something did.** Victor: *"the mouse was having a caret,
    /// although there was no dictation currently open."* The sentence before it
    /// had begun at the caret, been redirected to the bound terminal a second
    /// later, and taken a highlight, a shot, an area crop and a picked element
    /// on the way; the log had `◯ caret halo off` for it and every flag in
    /// `/test/state` read clean afterwards. Four desk replays of that shape —
    /// cancelled, redirected, settled with the heads up, redirected with the
    /// heads up — each left the window list empty, and an `orderOut` landing
    /// mid-fade in a standalone panel was also clean. Whatever stood was on
    /// screen while every flag said it was not, and that is a state nothing in
    /// the file could see.
    ///
    /// So, as `WisprScratchpad.startIdleSweep` does for the window that stood in
    /// his keystrokes: every half second, while `live`, `closing` and
    /// `delivering` are all false, both panels are asked whether they are
    /// visible. **Two consecutive yeses** — a second, so an `orderOut` the window
    /// server has not yet honoured is not mistaken for a stray — take the window
    /// down and write one line naming the panel and what its flags claimed,
    /// which is the evidence the next look at this starts from.
    private var sweepTimer: Timer?
    private var sweepStrikes = 0
    private static let sweepTick: TimeInterval = 0.5

    func startIdleSweep() {
        guard sweepTimer == nil else { return }
        let t = Timer(timeInterval: Self.sweepTick, repeats: true) { [weak self] _ in self?.sweep() }
        RunLoop.main.add(t, forMode: .common)
        sweepTimer = t
    }

    private func sweep() {
        // A ring docked on the prompt panel is up on purpose, with no dictation.
        guard !live, !closing, !delivering, dock == nil else { sweepStrikes = 0; return }
        let ringUp = panel?.isVisible ?? false
        let headsUp = arrow.isVisible
        guard ringUp || headsUp else { sweepStrikes = 0; return }
        sweepStrikes += 1
        guard sweepStrikes >= 2 else { return }
        sweepStrikes = 0
        Log.error(String(format: "◯ a halo window stood at the pointer with no dictation in flight — ring visible=%@ alpha=%.2f small=%@, heads visible=%@ alpha=%.2f armed=%@ holding=%@ fading=%@, atCaret=%@ monitors=%d — taken down",
                         "\(ringUp)", Double(panel?.alphaValue ?? 0), "\(small)",
                         "\(headsUp)", Double(arrow.alpha), "\(arrow.armed)", "\(arrow.holding)", "\(arrow.fading)",
                         "\(atCaret)", monitors.count))
        panel?.orderOut(nil)
        arrow.hide()
        renderTimer?.invalidate()
        renderTimer = nil
        releaseMonitorsIfIdle()
    }

    /// The windows as they are, beside the flags as they claim to be — the
    /// `halo` field of `GET /test/state`, so the next time a ring or the heads
    /// stand with nothing in flight the question *which panel, and what did it
    /// believe* is answerable from a desk.
    func windowsReport() -> [String: Any] {
        // **`styles` is which dress each destination is wearing**, which until
        // 2026-09-21 could be read nowhere but off a menu he had to open by
        // hand — and a wrong one there was found by Victor dictating into a new
        // terminal and seeing the wrong effect, twice. `destination` is the one
        // this ring is drawn for right now.
        ["ring": ["visible": panel?.isVisible ?? false, "alpha": Double(panel?.alphaValue ?? 0),
                  "live": live, "closing": closing, "small": small, "monitors": monitors.count,
                  "style": style.rawValue, "docked": dock != nil,
                  "frame": panel.map { [$0.frame.minX, $0.frame.minY, $0.frame.width, $0.frame.height] } ?? []],
         "heads": arrow.report,
         "destination": destination.rawValue,
         "styles": Dictionary(uniqueKeysWithValues: HaloDestination.allCases.map {
             ($0.rawValue, ["style": HaloStyle.current(for: $0).rawValue,
                            "title": HaloStyle.current(for: $0).menuTitle,
                            "preset": HaloStyle.current(for: $0).preset?.name ?? ""])
         }),
         "delivering": delivering, "atCaret": atCaret]
    }

    /// **Over Victor Mac' ⌥⇧ zoom while it is on, for a dress placed on the
    /// screen rather than on the pointer** (2026-10-28, Victor: *"dacă fac zoom
    /// sintetic și apăs … de ce nu văd semn întrebări?"*). That zoom is an opaque
    /// window at `.maximumWindow + 3` that films the display magnified, and this
    /// panel is `sharingType = .none` — left out of the film and under the glass,
    /// so the ❓ (and Sparks, Mosaic) were nowhere. Above the glass it is drawn
    /// unmagnified over the zoomed picture, the way it looks unzoomed — Victor
    /// Effects' rule for the same glass. A dress that rides the pointer stays
    /// under it: the zoom draws the cursor elsewhere than the real pointer, and
    /// a ring round the real one would circle nothing.
    private var restLevel: NSWindow.Level {
        ReplyPanel.shareZoomOn && drawn.isAnchored
            ? NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.maximumWindow)) + 4)
            : NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1)
    }
    private var shareZoomWatched = false

    /// The zoom going on or off with the ring up moves the panel at once.
    private func watchShareZoom() {
        guard !shareZoomWatched else { return }
        shareZoomWatched = true
        ReplyPanel.shareZoomChanged.append { [weak self] _ in
            guard let self, self.dock == nil, let panel = self.panel else { return }
            panel.level = self.restLevel
            RoomShare.resync(panel)   // across the glass: in or out of the zoom's film with it
        }
    }

    /// Centred on the pointer, every time the pointer reports. Off the events
    /// rather than off a timer for `RelayWindow.startFollowingMouse`'s measured
    /// reason: a 60 Hz poll trails a fast pointer by a whole tick plus a
    /// window-move round trip, and a ring that lags is a ring that is visibly
    /// not *round* anything.
    private func follow() {
        // **Through the collapse as well**, which is the whole of *towards the
        // mouse*: the hand is usually already moving toward wherever the words
        // are going, and a ring shrinking onto the spot the pointer has left is
        // converging on nothing. Same reason `BindFlight` re-reads the cursor
        // every frame instead of sampling it once.
        // **And through the delivery**, where the ring's own window is already
        // out and the heads are the only thing left: they are what says *the
        // words are landing here* — on the caret since 2026-10-13 (`headsAt`),
        // re-placed here as well as on every caret reading.
        // Docked on the prompt panel, the ring no longer rides the pointer.
        // **Frozen, it rides nothing** (2026-11-06): the wave's mask is cut for the
        // place the picture froze, and `landStill` clears this before it asks.
        guard dock == nil, frozenAt == nil, live || closing || delivering, let panel = panel else { return }
        // **A screen-sized panel stays put and the pointer is handed in.**
        // Unless the pointer has crossed to a screen of another size, in
        // which case the panel is rebuilt for that screen.
        if drawn.coversScreen {
            let frame = panelFrame()
            if frame.size != panel.frame.size {
                Log.info("◯ caret halo: the pointer moved to a \(Int(frame.width))×\(Int(frame.height)) screen — rebuilding the page")
                rebuild()
                return
            }
            if frame.origin != panel.frame.origin { panel.setFrameOrigin(frame.origin) }
            aimEffectAtPointer()
            placeHeads()
            return
        }
        // A preset's square is bigger than the ring's, so the origin is the
        // frame's rather than `Self.origin()`. The heads have their own centre,
        // the caret (`headsAt`, 2026-10-13).
        // An `anchored` preset's square stays where `show` put it; only the arrow rides the pointer.
        if drawn.isAnchored, anchor != nil {
            // **To the pointer's screen, after the edge's dwell** (2026-12-02) — only
            // while he speaks; the collapse and the landing stay where they are.
            if live, let shown = anchorScreen {
                let pointer = Self.pointerScreenFrame()
                if screenFollow.step(shown: shown, pointer: pointer, now: CFAbsoluteTimeGetCurrent()) != nil {
                    Log.info("◯ caret halo: the pointer is on the \(Int(pointer.width))×\(Int(pointer.height)) screen — \(drawn.rawValue) moves there")
                    rebuild()
                    return
                }
                // A pointer that stops just past the seam sends no more events.
                if screenFollow.candidate != nil, !screenRecheck {
                    screenRecheck = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + EdgeDust.ScreenFollow.dwell + 0.05) { [weak self] in
                        self?.screenRecheck = false
                        self?.follow()
                    }
                }
            }
            placeHeads()
            return
        }
        // The Retina's height can change under a sentence — a projector mirrored
        // on — and only this square's size depends on anything but its style.
        if parallaxes, panelFrame().size != panel.frame.size {
            Log.info("◯ caret halo: the bound square is \(Int(panelFrame().width)) pt now — rebuilding it")
            rebuild()
            return
        }
        let wanted = drawn.preset != nil ? panelFrame().origin : Self.origin()
        panel.setFrameOrigin(wanted)
        // **Who moved it?** (2026-09-14). Victor: *"pe retina merge bine, pe
        // ecranul al doilea îmi aleargă, îmi fuge de acolo, acolo"* — a ring that
        // tracks the pointer on the built-in display and runs away on the second
        // one. Nothing that rides the pointer can be screenshot, and the two
        // candidates leave no other trace: either the origin this app asks for is
        // already wrong for that display, or something puts the window somewhere
        // else after it is asked. The read-back tells them apart in one line, and
        // it is the only way this bug can be reviewed at all.
        //
        // Rate-limited to the first few disagreements of a dictation: `follow` is
        // driven by a pointer monitor and a per-event log line would be the
        // sentence's own noise floor. A tolerance of 1 pt, because a rounded
        // origin on a fractional-scale display is not a bug.
        if Self.followTraceLeft > 0 {
            let got = panel.frame.origin
            if abs(got.x - wanted.x) > 1 || abs(got.y - wanted.y) > 1 {
                Self.followTraceLeft -= 1
                let mouse = NSEvent.mouseLocation
                let screen = NSScreen.screens.firstIndex { NSMouseInRect(mouse, $0.frame, false) }
                Log.error(String(format:
                    "◯ halo moved: asked (%.0f, %.0f), got (%.0f, %.0f) — mouse (%.0f, %.0f) on screen %@ of %d",
                    wanted.x, wanted.y, got.x, got.y, mouse.x, mouse.y,
                    screen.map(String.init) ?? "none", NSScreen.screens.count))
            }
        }
        // The arrow's window is placed in the same call — on the caret, not on
        // this origin, since 2026-10-13 (`headsAt`). See `placeHeads`.
        placeHeads()
    }

    /// Where a panel the size of this one has to sit for its centre to be the
    /// pointer. Two windows read it, which is why it is a function.
    /// How many disagreements this dictation may still report — see `follow`.
    /// Reset when the ring comes up, so every sentence gets a fresh few.
    private static var followTraceLeft = 6

    /// **Where the heads converge: the caret the words will be typed at, not
    /// the pointer** (2026-10-13). Victor: *"the arrow heads that move towards
    /// the mouse should be centered on where the cursor is currently, which will
    /// receive the input … If … a hidden terminal or a text file [not] visible
    /// on the screen, don't display the arrowheads."* Written by `FocusFrame`
    /// (via `AppDelegate`) from Accessibility, ~5 times a second while a caret
    /// sentence is open; **nil — no caret found, or its window not visible —
    /// and the heads stay down**: an arrow at the pointer would point at a
    /// place the words are not going, the very thing he asked to stop. The
    /// orange outline round the window still says which one it is.
    var headsAt: NSPoint? {
        didSet { if headsAt != oldValue { pinMoved() } }
    }

    /// **No caret, and Accessibility says there is nowhere to type** (2026-10-14,
    /// Victor: *"when you don't have where to put the pin, there is no cursor,
    /// tell that visually somehow"*): the middle of the window the words would
    /// go to (or of the pointer's screen when the app has no window), from
    /// `FocusFrame`. The pin stands there grey and crossed out
    /// (`DropArrow.crossed`). Nil while a caret is found — and while
    /// Accessibility cannot tell (VS Code, IntelliJ, Word), which is not the
    /// same as *nowhere* (`TerminalBinding.focusTakesNoText`).
    var noCaretAt: NSPoint? {
        didSet { if noCaretAt != oldValue { pinMoved() } }
    }

    /// Where the pin stands: the caret, else the no-caret mark.
    private var pinAt: NSPoint? { headsAt ?? noCaretAt }

    private func pinMoved() {
        arrow.crossed = headsAt == nil && noCaretAt != nil
        let wanted = ((live && atCaret) || pinAlone || delivering) && pinAt != nil
        arrow.armed = wanted
        if wanted { placeHeads() }
    }

    /// `pinAt` as the origin of a panel the size of the ring's.
    private var headsOrigin: NSPoint? {
        // Wiped by the wave, the heads stay down too: the press ended the dictation —
        // except a caret sentence's pin, which waits for its words (2026-11-10).
        if Self.quietSettle, frozenAt != nil, !atCaret, !delivering { return nil }
        return pinAt.map { NSPoint(x: ($0.x - Self.side / 2).rounded(), y: ($0.y - Self.side / 2).rounded()) }
    }

    /// `hold` while the words are in flight rather than `place`: it is
    /// idempotent after the first call and it is also what raises them again.
    private func placeHeads() {
        guard let o = headsOrigin else { return }
        delivering ? arrow.hold(at: o, estimate: deliverEstimate, since: deliverFrom) : arrow.place(at: o)
    }

    private static func origin() -> NSPoint {
        let p = NSEvent.mouseLocation
        return NSPoint(x: (p.x - side / 2).rounded(), y: (p.y - side / 2).rounded())
    }

    /// **One sample of his voice, spent on two things at once**: how bright the
    /// ring is and how big it is. `RecordingBeacon`'s envelope for the first —
    /// a floor plus the voice's share of the way to the top — and the same
    /// fraction applied to a scale for the second, so the swell and the glow are
    /// one breath rather than two effects that happen to coincide.
    ///
    /// The silence clock is still read, but nothing about the ring depends on it
    /// any more: it goes to `DropArrow`, which is the mode-specific half of what
    /// the swell used to say.
    private func refresh() {
        // Docked, the panel's alpha is the dock's `dockAlpha`, not the voice's.
        guard live, dock == nil, let panel = panel else { return }
        // **A page effect carries its own breath.** Every one of them already
        // brightens, swells or emits on the voice from the samples themselves,
        // and the page shows them at full alpha; a second envelope on the
        // panel would be the same syllable said twice. Only the arrow's
        // schedule is kept.
        if web != nil {
            // The page's own alpha is 1 (see `show`); the coast is the one
            // thing allowed over it, because it is not about the voice.
            // The freeze's fade and the landing's fade-in own it meanwhile (2026-10-29).
            if frozenAt == nil, CFAbsoluteTimeGetCurrent() >= stillReturnUntil { panel.alphaValue = coastFactor }
            if let o = headsOrigin { arrow.refresh(quiet: quietSeconds?() ?? 0, at: o) }
            return
        }
        let loud = CGFloat(max(0, min(1, level?() ?? 0)))
        if drawn == .questionMark {
            // **Nothing at all in silence** (2026-10-11, *"să dispară complet
            // atunci când nu se aude niciun zgomot"*): no floor, and the meter's
            // three-second linear fall cut short — past `questionQuiet` of audio
            // with nothing over the voiced bar it is gone within a second. The
            // film runs on underneath, so it comes back mid-crackle.
            // The opening flash owns the alpha for its 0.3 s (`flashQuestion`).
            if CFAbsoluteTimeGetCurrent() < questionFlashUntil { return }
            let q = CGFloat(quietSeconds?() ?? 0)
            let t = min(max((q - Self.questionQuiet.lowerBound) / (Self.questionQuiet.upperBound - Self.questionQuiet.lowerBound), 0), 1)
            panel.alphaValue = Self.questionLoud * loud * (1 - t * t * (3 - 2 * t)) * coastFactor
            if let o = headsOrigin { arrow.refresh(quiet: quietSeconds?() ?? 0, at: o) }
            return
        }
        let floor = Self.opacity(Self.rest), ceiling = Self.opacity(Self.loud)
        panel.alphaValue = (floor + (ceiling - floor) * loud) * coastFactor
        // The scale is set on `pulse` and nowhere else — `stage` belongs to the
        // collapse and the film to the spin, and a layer whose transform is
        // written from a timer cannot also be the one an animation is holding.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let s = 1 + Self.swellScale * loud
        pulse?.transform = CATransform3DMakeScale(s, s, 1)
        CATransaction.commit()
        if let o = headsOrigin { arrow.refresh(quiet: quietSeconds?() ?? 0, at: o) }
    }

    // MARK: - Designs

    /// **What the halo is made of.** Victor, 2026-09-10: *"cercul halou … să fie
    /// alcătuit din «spițe»: linii de 3-5 px grosime concentrice, mai
    /// transparente spre interior și exterior, exact ca haloul ca feeling, dar
    /// stilizat cu liniuțe."*
    ///
    /// Every one of them is the **same falloff** — `profile`, unchanged — with
    /// a different pattern of strokes underneath it. That is what makes them
    /// comparable at all: they differ in texture and in nothing else, so a
    /// choice between them is a choice about texture rather than about which
    /// one happens to be brighter.
    enum Design: String, CaseIterable {
        /// The band as it shipped: a smooth radial gradient, no strokes. Kept as
        /// the reference row on the contact sheet — a set of proposals with
        /// nothing to be different *from* is a set nobody can judge.
        case smooth
        /// **Three thick feathered bands.** The literal reading of the brief that
        /// can also survive being looked *past*: 5pt strokes with soft edges,
        /// spaced about a stroke apart, so the low frequencies the periphery
        /// actually sees are still there.
        case bands
        /// Seven thin rings across the band — the same idea at the other end of
        /// the thickness/count trade.
        case rings
        /// Rings whose **width** carries the falloff as well as their alpha:
        /// fat at the core, hairline at the edges. The only design where the
        /// profile is drawn rather than multiplied in.
        case waves
        /// Radial spokes crossing the whole band, the literal reading of
        /// *spițe* — the one texture orthogonal to every ring above.
        case spokes
        /// Dots rather than dashes, on three radii. A dot has no direction and
        /// no handedness, which is what keeps it from reading as a spinner or a
        /// compass — the failure that killed half of round one.
        case stipple
        /// **The lines cut out of the band rather than drawn on it.** The smooth
        /// halo with a dozen radial slots taken out of it: the mass — and so the
        /// peripheral visibility — is the reference's, and the stylisation is in
        /// the gaps.
        case slots
        /// **The band itself, with the lines taken *out* of its brightness.**
        ///
        /// Three rounds of drawing strokes onto nothing established the ceiling:
        /// the smooth band covers 20.4% of its disc at peak brightness, and
        /// strokes over the same annulus top out at 9–15% before they stop
        /// looking like strokes — so a texture built *up* from lines is short of
        /// light by 2.6× with no headroom left, because its strokes are already
        /// at the reference's peak. The brief as stated is unsatisfiable.
        ///
        /// This is it inverted: start at the reference's own mass and modulate
        /// the alpha ±25% with a radial sinusoid. Flux stays ~1.00× because it is
        /// the halo minus a little, rather than nothing plus a lot; the resting
        /// state survives because it *is* the resting state; and it reads as
        /// concentric banding — stylised with lines — without becoming a
        /// bullseye, because the gaps never go dark. `slots` proved the
        /// mass-preserving half works and failed only because its cuts were 100%
        /// deep and reached the core.
        case ripple
        /// **Four from Codex (GPT-5.5), on Victor's ask** — given the same brief,
        /// the same geometry, and the list of everything already tried and
        /// measured, so they had to be new rather than merely different.
        case codex1, codex2, codex3, codex4
        /// **Not drawn at all: `assets/caret-halo.png`, and what ships.**
        ///
        /// Everything above answers *what can be drawn that reads like the
        /// reference*; this is the reference. Victor, 2026-09-10: *"use this as
        /// the halo when dictating at caret … faded out dynamically by the same
        /// rules"* — so the band is his picture and the rules around it are
        /// untouched: the same radius, the same envelope, the same 5%→22.5%
        /// swell on silence.
        ///
        /// **This is the second time a picture was tried and the first time it
        /// worked**, and the difference is the file rather than the idea. The
        /// reference sent in September was a glow *authored on white*: keying the
        /// background out left olive mud on a dark editor, because the brightness
        /// had been coming from the white all along. This one arrives with a real
        /// alpha channel and saturated ink — blue and magenta filaments over
        /// nothing — so there is nothing to unmultiply and nothing that was
        /// borrowing light from a ground that is about to be removed.
        ///
        /// It also settles the *"doar galben"* rule by superseding it rather than
        /// breaking it. One hue was the answer to hues that read as a smudge at a
        /// twentieth of an opacity; these two do not, because they are opposite
        /// ends of the spectrum at full saturation rather than three shades of the
        /// same gold, and the picture keeps its structure at any alpha for the
        /// same reason the smooth gradient did — the detail is *in* the falloff,
        /// not laid on top of it.
        case storm
    }

    /// Which one is live. `WT_HALO_DESIGN=spokes` runs the app with a candidate
    /// so it can be lived with over a real dictation before it is chosen — a
    /// contact sheet answers *what does it look like*, and this answers the
    /// question that actually decides it, which is whether it is still bearable
    /// an inch from the work after the twentieth sentence.
    /// **`codex3` ships, since 2026-09-10.** Victor picked it out of the gallery
    /// of twelve — short radial reeds that stop short of the centre — and it is
    /// the one texture in the set that no round of this arrived at on its own:
    /// every design drawn here was either concentric or a full-band sunburst,
    /// and this is neither. `smooth`, the gradient band that shipped for a day,
    /// stays as the reference the contact sheet is judged against.
    /// **`storm` ships since 2026-09-10** — Victor's picture, which is where a
    /// day of drawing textures was always headed. `codex3`, the reeds that
    /// shipped for an afternoon, and `smooth`, the gradient band that shipped for
    /// a day, both stay: the first because it is the best thing this file drew on
    /// its own, the second because it is the reference the contact sheet is
    /// judged against.
    static let design: Design = {
        guard let name = ProcessInfo.processInfo.environment["WT_HALO_DESIGN"],
              let picked = Design(rawValue: name) else { return .storm }
        return picked
    }()

    /// **The falloff, sampled.** `profile` is a handful of stops in multiples of
    /// the core radius; this is the same curve as a function, so a pattern of
    /// strokes can be faded by exactly what the gradient fades by.
    static func alpha(atRadius r: CGFloat) -> CGFloat {
        let t = r / core
        guard t > profile.first!.0, t < profile.last!.0 else { return 0 }
        for i in 1..<profile.count where t <= profile[i].0 {
            let (t0, a0) = profile[i - 1], (t1, a1) = profile[i]
            let f = (t - t0) / max(t1 - t0, 0.0001)
            return a0 + (a1 - a0) * f
        }
        return 0
    }

    /// **A radial gradient, not a stroked path**, because the whole shape is a
    /// falloff: a `CAShapeLayer`'s stroke has one alpha across its width and
    /// would give the hard hoop the picture is emphatically not.
    ///
    /// For `.radial` the start point is the centre and the end point sets the
    /// extent, so with (0.5, 0.5) → (1, 1) a stop at `t` sits at radius
    /// `t × side / 2`. That is the whole of the arithmetic: `profile` is in
    /// multiples of the core radius, and this turns it into fractions of the
    /// panel's half-width.
    ///
    /// Built here rather than inline in `makePanel` so `shoot` draws the same
    /// layer the panel does — a contact sheet of a *different* gradient would be
    /// worse than none.
    static func haloLayer(side: CGFloat, design: Design = design) -> CALayer {
        guard design != .smooth else {
            let ring = CAGradientLayer()
            ring.type = .radial
            ring.frame = CGRect(x: 0, y: 0, width: side, height: side)
            ring.startPoint = CGPoint(x: 0.5, y: 0.5)
            ring.endPoint = CGPoint(x: 1, y: 1)
            let half = side / 2
            ring.colors = profile.map { ink.withAlphaComponent($0.1).cgColor }
            ring.locations = profile.map { NSNumber(value: Double(min(1, $0.0 * core / half))) }
            return ring
        }
        if design == .storm {
            // Not through `patternCache`: this one is a layer tree with a mask
            // and a running animation, not a still image.
            if let film = filmLayer(side: side) { return film }
        }
        let layer = CALayer()
        layer.frame = CGRect(x: 0, y: 0, width: side, height: side)
        // **Cached per design.** The panel asks for one, but the contact sheet
        // asks for every design six times over, and each answer is a million
        // pixels stroked, blurred and integrated — 72 of those is a minute of
        // waiting for a picture that has a dozen different things in it.
        let key = "\(design.rawValue)-\(Int(side))"
        if let done = patternCache[key] {
            layer.contents = done
        } else {
            // `.storm` only reaches here when its sheet is missing, and then it
            // is the fallback texture rather than nothing.
            let made = strokes(side: side, design: design == .storm ? .codex3 : design)
            patternCache[key] = made
            layer.contents = made
        }
        layer.contentsGravity = .resize
        return layer
    }

    /// **The picture, resampled onto the band, masked by the same envelope, and
    /// running as a film.**
    ///
    /// Victor, on seeing the still: *"nu e animat!! trebuie să fie multiframe: cu
    /// frame-urile decupate din imaginea pe care ți-am dat-o … trebuie să pară că
    /// se animă ca un clip, nu doar fade in, fade out"*. The swell was never the
    /// animation — it is the *state*. The ring itself has to crackle.
    ///
    /// So the asset is a **sprite sheet**: `caret-halo-5x5.png`, the 25 frames of
    /// his GIF keyed off black, packed row-major, at their own 236px. The grid is
    /// read out of the file name (`-<cols>x<rows>`, absent meaning a single
    /// frame), which is the whole of the configuration — drop a different sheet
    /// in with a different grid in its name and it plays.
    ///
    /// Four things happen, and only four:
    ///
    /// 1. **The film is measured once, not per frame.** The frames share a
    ///    centroid and a ring radius by construction, and measuring each one
    ///    separately would let the ring *breathe* — a wobble of a pixel or two
    ///    per frame, which on a mark this size reads as the halo pulsing in and
    ///    out of true. So the alpha is averaged across all 25 first, and the one
    ///    transform that puts that mean ring on `core` is used for every frame.
    /// 2. **The envelope is a mask, not a pixel pass.** With 25 frames the
    ///    per-pixel multiply the single still used would be 25× the work at
    ///    launch for a result the GPU gives away: a radial `CAGradientLayer`
    ///    built from the *same* `profile` masks the whole film at once. Same
    ///    falloff, one layer, and the frames stay untouched images.
    /// 3. **Discrete keyframes, at the GIF's own 20fps.** `.discrete` because
    ///    lightning does not tween — an interpolated cross-fade between two
    ///    crackles is a blur, which is exactly the *fade* he was objecting to.
    /// 4. **The light is still matched on the panel** (`artworkGain`), measured
    ///    on the mean frame for the reason in point 1.
    private static func filmLayer(side: CGFloat) -> CALayer? {
        guard let (url, cols, rows) = artworkFile(),
              let file = NSImage(contentsOf: url),
              let sheet = file.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            Log.info("◯ caret halo: no caret-halo sheet found — drawing \(Design.codex3.rawValue) instead")
            return nil
        }
        let cw = sheet.width / cols, ch = sheet.height / rows
        guard cw > 0, ch > 0 else { return nil }

        // Every cell, row-major, which is the order they were packed in and so
        // the order the GIF ran in. `cropping` shares the sheet's pixels.
        var frames: [CGImage] = []
        for r in 0..<rows {
            for c in 0..<cols {
                guard let cell = sheet.cropping(to: CGRect(x: c * cw, y: r * ch, width: cw, height: ch))
                else { continue }
                frames.append(cell)
            }
        }
        guard !frames.isEmpty else { return nil }

        // The mean frame's alpha, in the cell's own pixels: the sheet drawn once
        // and accumulated cell by cell.
        guard let probe = CGContext(data: nil, width: sheet.width, height: sheet.height,
                                    bitsPerComponent: 8, bytesPerRow: sheet.width * 4,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        probe.draw(sheet, in: CGRect(x: 0, y: 0, width: CGFloat(sheet.width), height: CGFloat(sheet.height)))
        guard let raw = probe.data else { return nil }
        let buf = raw.bindMemory(to: UInt8.self, capacity: sheet.width * sheet.height * 4)
        var mean = [CGFloat](repeating: 0, count: cw * ch)
        for r in 0..<rows {
            for c in 0..<cols {
                for y in 0..<ch {
                    for x in 0..<cw {
                        let sx = c * cw + x, sy = r * ch + y
                        mean[y * cw + x] += CGFloat(buf[(sy * sheet.width + sx) * 4 + 3]) / 255
                    }
                }
            }
        }
        let cells = CGFloat(cols * rows)
        for i in 0..<mean.count { mean[i] /= cells }

        // Centroid and alpha-weighted mean radius, in cell pixels counted from
        // the *top* — which is how a bitmap context's rows run, and so has to be
        // flipped before it can be a drawing origin.
        var mass: CGFloat = 0, mx: CGFloat = 0, my: CGFloat = 0
        for y in 0..<ch {
            for x in 0..<cw {
                let a = mean[y * cw + x]
                guard a > 0 else { continue }
                mass += a; mx += a * CGFloat(x); my += a * CGFloat(y)
            }
        }
        guard mass > 0 else { return nil }
        let cx = mx / mass, cyTop = my / mass
        var spanned: CGFloat = 0
        for y in 0..<ch {
            for x in 0..<cw {
                let a = mean[y * cw + x]
                guard a > 0 else { continue }
                spanned += a * hypot(CGFloat(x) - cx, CGFloat(y) - cyTop)
            }
        }
        let meanRadius = spanned / mass
        guard meanRadius > 1 else { return nil }
        let k = core / meanRadius                       // points per source pixel

        // Flux against the band, integrated in source pixels — each of which
        // covers k² points once mapped.
        var pictureFlux: CGFloat = 0
        for y in 0..<ch {
            for x in 0..<cw {
                let r = hypot(CGFloat(x) - cx, CGFloat(y) - cyTop) * k
                pictureFlux += mean[y * cw + x] * alpha(atRadius: r) * k * k
            }
        }
        var referenceFlux: CGFloat = 0
        let half = side / 2
        for y in 0..<Int(side) {
            for x in 0..<Int(side) {
                referenceFlux += alpha(atRadius: hypot(CGFloat(x) - half, CGFloat(y) - half))
            }
        }
        artworkGain = min(3, referenceFlux / max(pictureFlux, 1))
        Log.info(String(format: "◯ caret halo film: %d frames of %dpx, ring r=%.0fpx → %.0fpt, %.2f× the band's flux, panel ×%.2f",
                        frames.count, cw, meanRadius, core, pictureFlux / max(referenceFlux, 1), artworkGain))

        let container = CALayer()
        container.frame = CGRect(x: 0, y: 0, width: side, height: side)

        let film = CALayer()
        film.contentsGravity = .resize
        film.magnificationFilter = .trilinear
        // The cell, scaled by `k` and hung so its centroid is on the pointer.
        // `ch - cyTop` is the flip: the measurement counts rows down, the frame
        // counts points up.
        film.frame = CGRect(x: half - cx * k,
                            y: half - (CGFloat(ch) - cyTop) * k,
                            width: CGFloat(cw) * k, height: CGFloat(ch) * k)
        film.contents = frames[0]
        if frames.count > 1 {
            let reel = CAKeyframeAnimation(keyPath: "contents")
            reel.values = frames
            reel.calculationMode = .discrete
            reel.duration = Double(frames.count) / fps
            reel.repeatCount = .infinity
            // **Removed on completion off, and the model value left at frame 0.**
            // The panel is ordered out between dictations rather than rebuilt, so
            // an animation that tidied itself away would leave a still ring the
            // second time the halo came up.
            reel.isRemovedOnCompletion = false
            film.add(reel, forKey: "reel")
        }
        container.addSublayer(film)

        // The envelope, as the mask the whole film runs behind.
        let fade = CAGradientLayer()
        fade.type = .radial
        fade.frame = container.bounds
        fade.startPoint = CGPoint(x: 0.5, y: 0.5)
        fade.endPoint = CGPoint(x: 1, y: 1)
        fade.colors = profile.map { NSColor(white: 1, alpha: $0.1).cgColor }
        fade.locations = profile.map { NSNumber(value: Double(min(1, $0.0 * core / half))) }
        container.mask = fade
        return container
    }

    /// **A third of the GIF's own rate** — Victor, on watching it run at 20fps:
    /// *"mai lentă animația 3×"*. The frames were authored for a clip that is
    /// looked *at*; this one runs an inch from what he is reading while he
    /// dictates, and at 20fps a crackle that fast is a flicker in the corner of
    /// the eye rather than a mark that happens to be alive. At 6.7fps the same
    /// 25 frames take 3.75s to come round, which is slow enough to read as
    /// movement and not as noise.
    private static let fps = 20.0 / 3

    /// **How much the panel is brightened to carry the picture's light**, set
    /// when the film is built and 1 for every drawn design.
    private(set) static var artworkGain: CGFloat = 1

    /// The panel opacity for one of the two states, with that gain in it.
    ///
    /// The ceiling is a rail and nothing more: a replacement picture sparse
    /// enough to need the full 3× would otherwise be asking for a two-thirds
    /// opaque ring over his work, which is the objection that took the resting
    /// opacity from 10% to zero in the first place. It must not bite on a normal
    /// picture — clamping the alarmed state is exactly how the flux match this
    /// gain exists to make would get undone, leaving a swell that is quieter
    /// than the one it replaced.
    static func opacity(_ base: CGFloat, for design: Design = design) -> CGFloat {
        min(0.6, base * (design == .storm ? artworkGain : 1))
    }

    /// **The film and its grid, from the file name.** `caret-halo-5x5.png` is
    /// twenty-five frames packed five across; a name without the suffix is a
    /// single frame, which is what makes a still and a film the same code path.
    ///
    /// Found the way `whisper_helper.py` is: `Bundle.main` when installed,
    /// `assets/` walking up from the binary when run out of `.build` — which is
    /// how the contact sheet is shot — and `WT_HALO_IMAGE` overriding both, so a
    /// candidate sheet can be tried without touching the repo.
    private static func artworkFile() -> (URL, Int, Int)? {
        sheetFile(["caret-halo-5x5.png", "caret-halo.png"], override: "WT_HALO_IMAGE")
    }

    /// A bundled sprite sheet and its grid — the lookup `artworkFile` documents,
    /// shared with the question mark's film and its still on the chip
    /// (`RelayWindow.questionGlyph`).
    static func sheetFile(_ names: [String], override env: String) -> (URL, Int, Int)? {
        var candidates: [URL] = []
        if let override = ProcessInfo.processInfo.environment[env] {
            candidates.append(URL(fileURLWithPath: override))
        }
        if let res = Bundle.main.resourcePath {
            for n in names { candidates.append(URL(fileURLWithPath: res).appendingPathComponent(n)) }
        }
        let exe = URL(fileURLWithPath: CommandLine.arguments[0],
                      relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
            .standardizedFileURL.resolvingSymlinksInPath()
        var dir = exe.deletingLastPathComponent()
        for _ in 0..<4 {
            for n in names { candidates.append(dir.appendingPathComponent("assets/\(n)")) }
            dir = dir.deletingLastPathComponent()
        }
        guard let url = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) })
        else { return nil }
        // `…-<cols>x<rows>` at the end of the stem, or one frame.
        let stem = url.deletingPathExtension().lastPathComponent
        guard let dash = stem.range(of: "-", options: .backwards) else { return (url, 1, 1) }
        let parts = stem[dash.upperBound...].split(separator: "x")
        guard parts.count == 2, let c = Int(parts[0]), let r = Int(parts[1]), c > 0, r > 0
        else { return (url, 1, 1) }
        return (url, c, r)
    }

    /// **The ⚡ quick question's film** (2026-10-11): `question-mark.mov`, a
    /// golden electric `?` over the whole Retina, looped.
    ///
    /// A video, not a sprite sheet: at the screen's size a sheet would be
    /// either 3× upscaled mush or ~100 MB of decoded cells for Core Animation
    /// to hold. HEVC with alpha is decoded in hardware and `AVPlayerLayer`
    /// composites its alpha over the live desktop; the clip is keyed, and its
    /// seam cross-faded, by `tools/build-question-mark.py`, so `AVPlayerLooper`
    /// only has to go round. Aspect-fill: the clip is 16:9, the Retina 16:10,
    /// so a sliver of each side goes, rather than a hard edge top and bottom.
    ///
    /// One player for the app, built once: the reel goes on under a silent
    /// panel (alpha 0), so a voice fades in on lightning already in motion; it
    /// is paused when the panel is ordered out and resumed by `show`.
    static func questionLayer(size: CGSize) -> CALayer? {
        if questionPlayer == nil {
            guard let (url, _, _) = sheetFile(["question-mark.mov"], override: "WT_QUESTION_MOVIE") else {
                Log.info("◯ caret halo: no question-mark film found — drawing the lightning film instead")
                return nil
            }
            let player = AVQueuePlayer()
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
            questionLooper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
            questionPlayer = player
            Log.info("◯ caret halo: question mark film \(url.lastPathComponent), looped over the Retina")
        }
        let layer = AVPlayerLayer(player: questionPlayer)
        layer.frame = CGRect(origin: .zero, size: size)
        layer.videoGravity = .resizeAspectFill
        layer.backgroundColor = .clear
        layer.pixelBufferAttributes = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        return layer
    }

    /// **The question mode says it has opened** (2026-10-15, Victor: *"When
    /// you open the question mode, the question with the lightning around
    /// should appear, fading out for 300 milliseconds, flash basically"*): the
    /// film is invisible in silence, so until he spoke nothing said the ❓ was
    /// listening. Up at `questionLoud` at once, faded out over `questionFlash`
    /// (ease-out); the voice has the alpha back after it.
    ///
    /// **It leaves from under the pointer** (2026-10-29, Victor: *"semnul
    /// întrebării … să plece de sub mouse către centrul ecranului când apare.
    /// Zoomeze in"*): over `questionFly` the stage goes from `questionFrom` of
    /// its size, centred on the pointer (clamped to the Retina), to the whole
    /// screen, at full ink; the 0.3 s fade starts when it has landed.
    private func flashQuestion(_ panel: NSPanel) {
        let now = CFAbsoluteTimeGetCurrent()
        questionFlashUntil = now + Self.questionFly + Self.questionFlash
        let until = questionFlashUntil
        if let stage = stage {
            let f = panel.frame, mouse = NSEvent.mouseLocation
            let x = min(max(mouse.x, f.minX), f.maxX), y = min(max(mouse.y, f.minY), f.maxY)
            let from = CATransform3DConcat(CATransform3DMakeScale(Self.questionFrom, Self.questionFrom, 1),
                                           CATransform3DMakeTranslation(x - f.midX, y - f.midY, 0))
            let fly = CABasicAnimation(keyPath: "transform")
            fly.fromValue = NSValue(caTransform3D: from)
            fly.toValue = NSValue(caTransform3D: CATransform3DIdentity)
            fly.duration = Self.questionFly
            fly.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.3, 1)
            stage.add(fly, forKey: "question-fly")
        }
        panel.alphaValue = Self.questionLoud
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.questionFly) { [weak self, weak panel] in
            guard let self = self, let panel = panel, self.live, self.questionFlashUntil == until else { return }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = Self.questionFlash
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 0
            }
        }
        Log.info("◯ caret halo: the ❓ flies from the pointer to the middle in \(Int(Self.questionFly * 1000)) ms, zooming in, then fades over \(Int(Self.questionFlash * 1000)) ms — question mode open")
    }
    private var questionFlashUntil: CFAbsoluteTime = 0
    static let questionFlash: TimeInterval = 0.3
    static let questionFly: TimeInterval = 0.4
    /// The ❓'s size under the pointer, as a share of the screen it lands on.
    static let questionFrom: CGFloat = 0.08

    private(set) static var questionPlayer: AVQueuePlayer?
    private static var questionLooper: AVPlayerLooper?
    /// Full voice is nearly solid — the screen is his, the `?` is on loan.
    static let questionLoud: CGFloat = 0.92
    /// Seconds of audio with nothing over the voiced bar across which it goes
    /// to nothing: a breath between words dims it, a stop puts it out.
    static let questionQuiet: ClosedRange<CGFloat> = 0.35...1.0

    /// **The strokes, drawn once and faded by the same curve the gradient uses.**
    ///
    /// The pattern is stroked in white into a scratch bitmap and then multiplied,
    /// pixel by pixel, by `alpha(atRadius:)`. Doing it that way rather than
    /// giving each stroke its own alpha is what keeps the promise the whole
    /// family rests on — *mai transparente spre interior și exterior* — true
    /// **along** a line as well as across the set of them: a spoke crosses every
    /// radius in the band, so a per-stroke alpha would make it a bar of one
    /// brightness, which is the hard hoop this shape has always refused.
    ///
    /// It also means the antialiasing is paid for once, in the stroking, and the
    /// result is a still image: no shape layers to composite, nothing to
    /// re-rasterise while the panel chases the pointer.
    private static func strokes(side: CGFloat, design: Design) -> CGImage? {
        let scale: CGFloat = 2
        let px = Int((side * scale).rounded())
        guard let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8,
                                  bytesPerRow: px * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        ctx.setLineCap(.butt)
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setAllowsAntialiasing(true)

        let c = CGPoint(x: side / 2, y: side / 2)
        let inner = core * (1 - spread), outer = core * (1 + spread)
        let band = outer - inner

        func ring(_ r: CGFloat, width: CGFloat, dash: [CGFloat] = [], phase: CGFloat = 0) {
            ctx.setLineWidth(width)
            ctx.setLineDash(phase: phase, lengths: dash)
            ctx.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            ctx.strokePath()
        }
        func spoke(_ angle: CGFloat, from r0: CGFloat, to r1: CGFloat, width: CGFloat) {
            ctx.setLineDash(phase: 0, lengths: [])
            ctx.setLineWidth(width)
            ctx.move(to: CGPoint(x: c.x + cos(angle) * r0, y: c.y + sin(angle) * r0))
            ctx.addLine(to: CGPoint(x: c.x + cos(angle) * r1, y: c.y + sin(angle) * r1))
            ctx.strokePath()
        }

        switch design {
        case .smooth, .storm:
            // Neither is drawn from strokes: `smooth` returns a gradient layer
            // and `storm` a resampled picture, both before this is ever called.
            break

        case .bands:
            // Three, at the full 5pt, one stroke-width apart. Round one drew
            // everything hairline-thin and the whole set lost 86-94% of its
            // contrast to a mild peripheral blur where the smooth reference lost
            // 14% — a line has to be *thick* to survive being seen out of the
            // corner of an eye, which is the one place this mark is ever seen.
            for i in 0..<3 {
                ring(inner + band * (CGFloat(i) + 0.5) / 3, width: 5)
            }

        case .rings:
            let n = 7
            for i in 0..<n { ring(inner + band * (CGFloat(i) + 0.5) / CGFloat(n), width: 4) }

        case .waves:
            // **The falloff drawn twice**: in the alpha, like every other design
            // here, and in the stroke *width* — 10pt at the core down to 3pt at
            // the rim. Measured, this is the one line design whose blurred radial
            // signature is the smooth halo's exactly (correlation 1.00), which is
            // to say it is the only one that is still the same object.
            //
            // **The width is where the missing light comes from, and that is the
            // whole point.** At 5pt it carried a quarter of the reference's flux
            // and the arithmetic fix — four times the alpha — would have put the
            // pair at 30%/90%, a wash over his work and the exact objection that
            // took the halo off 10% in the first place. Mass out of geometry
            // leaves 7.5%/22.5% untouched and keeps the signature that makes this
            // one worth having.
            let n = 4
            for i in 0..<n {
                let t = (CGFloat(i) + 0.5) / CGFloat(n)
                let r = inner + band * t
                let closeness = 1 - abs(t - 0.5) * 2
                ring(r, width: 3 + 7 * closeness)
            }

        case .spokes:
            // 30 of them, at 5pt. The falloff does the rest: a spoke is
            // brightest where it passes the core and gone at both ends, so the
            // set reads as a ring made of radial strokes rather than as a star.
            for i in 0..<30 { spoke(CGFloat(i) * .pi / 15, from: inner, to: outer, width: 5) }

        case .stipple:
            // Three radii, dots sized by how close the radius is to the core, so
            // the texture beads rather than breaking. Isotropic by construction.
            for i in 0..<3 {
                let t = (CGFloat(i) + 0.5) / 3
                let r = inner + band * t
                let d = 4 + 3 * (1 - abs(t - 0.5) * 2)
                let n = max(12, Int((2 * .pi * r) / (d * 2.6)))
                for k in 0..<n {
                    let a = CGFloat(k) * 2 * .pi / CGFloat(n)
                    ctx.setLineDash(phase: 0, lengths: [])
                    ctx.fillEllipse(in: CGRect(x: c.x + cos(a) * r - d / 2,
                                               y: c.y + sin(a) * r - d / 2,
                                               width: d, height: d))
                }
            }

        case .ripple:
            // No strokes at all: the annulus solid, and the lines are put in by
            // the modulation in the alpha pass below.
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: CGRect(x: c.x - outer, y: c.y - outer, width: outer * 2, height: outer * 2))
            ctx.setBlendMode(.clear)
            ctx.fillEllipse(in: CGRect(x: c.x - inner, y: c.y - inner, width: inner * 2, height: inner * 2))
            ctx.setBlendMode(.normal)

        case .slots:
            // The band, solid, with twelve radial slots cut out of it. Everything
            // else here throws away 30-90% of the reference's light to make room
            // for the stylisation; this one keeps it and puts the little lines in
            // the gaps instead.
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: CGRect(x: c.x - outer, y: c.y - outer, width: outer * 2, height: outer * 2))
            ctx.setBlendMode(.clear)
            ctx.fillEllipse(in: CGRect(x: c.x - inner, y: c.y - inner, width: inner * 2, height: inner * 2))
            for i in 0..<12 {
                let a = CGFloat(i) * .pi / 6
                ctx.setLineWidth(9)
                ctx.setLineDash(phase: 0, lengths: [])
                ctx.move(to: CGPoint(x: c.x + cos(a) * (inner - 2), y: c.y + sin(a) * (inner - 2)))
                ctx.addLine(to: CGPoint(x: c.x + cos(a) * (outer + 2), y: c.y + sin(a) * (outer + 2)))
                ctx.strokePath()
            }
            ctx.setBlendMode(.normal)

        case .codex1:
            // Tangential reed-field: dense short concentric linelets at many radii, staggered so blur preserves a soft annular mass.
            // No line crosses the band radially, keeping the centre empty and avoiding sunburst motion.
            ctx.saveGState()
            ctx.setLineCap(.round)
            for i in 0..<18 {
                let t = CGFloat(i) / 17
                let r = inner + band * t
                let crown = 1 - abs(r - core) / (band * 0.5)
                let count = 26 + Int(18 * max(0, crown))
                let width: CGFloat = i % 3 == 0 ? 5 : 4
                let phase = CGFloat(i * 37).truncatingRemainder(dividingBy: 360) * .pi / 180
                for j in 0..<count {
                    if (j + i * 2) % 7 == 0 { continue }
                    let a = phase + CGFloat(j) * 2 * .pi / CGFloat(count)
                    let len = 14 + 22 * crown + CGFloat((j * 11 + i * 5) % 9)
                    ctx.saveGState()
                    ctx.translateBy(x: c.x, y: c.y)
                    ctx.rotate(by: a)
                    ctx.setLineWidth(width)
                    ctx.move(to: CGPoint(x: r, y: -len * 0.5))
                    ctx.addLine(to: CGPoint(x: r, y: len * 0.5))
                    ctx.strokePath()
                    ctx.restoreGState()
                }
            }
            ctx.restoreGState()

        case .codex2:
            // Nested broken contour bands: chunky arc fragments overlap like contour marks, giving high fill without forming a progress ring.
            // Each radius uses uneven fragment lengths and missing beats, so the texture has no clock axes or handedness.
            ctx.saveGState()
            ctx.setLineCap(.round)
            for i in 0..<15 {
                let t = CGFloat(i) / 14
                let r = inner + band * t
                let crown = max(0, 1 - abs(r - core) / (band * 0.5))
                let count = 18 + Int(12 * crown)
                let width: CGFloat = i % 2 == 0 ? 5 : 4
                let phase = CGFloat((i * i * 19) % 360) * .pi / 180
                for j in 0..<count {
                    if (j * 3 + i) % 10 == 0 { continue }
                    let base = phase + CGFloat(j) * 2 * .pi / CGFloat(count)
                    let sweep = (0.075 + 0.06 * crown) * (0.75 + CGFloat((j + i) % 5) * 0.11)
                    let drift = CGFloat(((j * 13 + i * 7) % 9) - 4) * 0.006
                    ctx.setLineWidth(width)
                    ctx.addArc(center: c, radius: r, startAngle: base + drift, endAngle: base + sweep + drift, clockwise: false)
                    ctx.strokePath()
                }
            }
            ctx.restoreGState()

        case .codex3:
            // Codex's reed field — short radial strokes that never span the band,
            // so they cannot line up into rays from a common origin the way a
            // sunburst does. Its stagger and its hashed jitter are kept verbatim.
            //
            // **One field across the whole ring, not three zones.** It arrived as
            // a dense band between two radii plus two thin scatters outside them,
            // which is what the *previous* envelope wanted — a wide plateau with
            // short ramps. Under this one the ring is mostly ramp, so a texture
            // that concentrated its ink in the middle fifth would leave the fade
            // to be carried by a handful of stragglers. The ink is uniform and
            // the envelope does all the fading, which is what *linear,
            // progressive* asks for.
            ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
            ctx.setLineCap(.round)

            let lo = inner + 2, hi = outer - 2
            for i in 0..<260 {
                let a = CGFloat(i) * (.pi * 2 / 260) + CGFloat((i * 37) % 19) * 0.003
                let u = CGFloat((i * 29) % 100) / 99
                // Area-weighted: an annulus at r has 2πr to fill, so a count
                // spread evenly in *radius* thins out as it goes. This is the
                // inverse CDF of a density proportional to r — and it is
                // `sqrt(a² + u(b² − a²))`, not `a + sqrt(u)(b − a)`, which was
                // tried and moved the peak outward instead of flattening it.
                let r = sqrt(lo * lo + u * (hi * hi - lo * lo))
                // Lengths as a fraction of the ring's thickness rather than in
                // points, so the texture survives the halo being resized — it
                // has already been scaled by 0.7 once.
                let len = band * (0.07 + CGFloat((i * 17) % 15) / 15 * 0.07)
                let w = CGFloat(3 + ((i * 11) % 3))
                let r0 = max(lo, r - len * 0.48), r1 = min(hi, r + len * 0.52)
                if r1 > r0 { spoke(a, from: r0, to: r1, width: w) }
            }

        case .codex4:
            // Brick-weave halo: small rounded chord strokes occupy alternating radial lanes, like annular masonry rather than rings.
            // The lanes overlap enough for blur to hold the halo shape, while the broken offsets keep it non-directional.
            ctx.saveGState()
            ctx.setLineCap(.round)
            for lane in 0..<9 {
                let laneT = CGFloat(lane) / 8
                let laneCenter = inner + band * laneT
                let crown = max(0, 1 - abs(laneCenter - core) / (band * 0.5))
                let rows = lane % 2 == 0 ? 3 : 2
                let count = 20 + Int(16 * crown)
                for row in 0..<rows {
                    let r = laneCenter + CGFloat(row - rows / 2) * 6
                    if r <= inner + 4 || r >= outer - 4 { continue }
                    let width: CGFloat = row == 1 ? 5 : 4
                    let phase = (CGFloat(lane * 41 + row * 73) * .pi / 180) + (lane % 2 == 0 ? 0 : .pi / CGFloat(count))
                    for j in 0..<count {
                        if (j * 5 + lane + row) % 11 == 0 { continue }
                        let a = phase + CGFloat(j) * 2 * .pi / CGFloat(count)
                        let len = 18 + 19 * crown + CGFloat((j * 7 + lane * 3 + row) % 6)
                        ctx.saveGState()
                        ctx.translateBy(x: c.x, y: c.y)
                        ctx.rotate(by: a)
                        ctx.setLineWidth(width)
                        ctx.move(to: CGPoint(x: r, y: -len * 0.5))
                        ctx.addLine(to: CGPoint(x: r, y: len * 0.5))
                        ctx.strokePath()
                        ctx.restoreGState()
                    }
                }
            }
            ctx.restoreGState()
        }

        guard let data = ctx.data else { return nil }
        let buf = data.bindMemory(to: UInt8.self, capacity: px * px * 4)

        // **Feathered, because a crisp hairline is invisible in the periphery.**
        // Measured on round one: through a mild peripheral blur the six line
        // designs lost 86–94% of their contrast against the ground, where the
        // smooth band lost 14%. A soft-edged stroke keeps the low frequencies
        // that survive being *looked past*, which is the only way this mark is
        // ever seen — he is reading something else while he talks.
        var alphaMap = [CGFloat](repeating: 0, count: px * px)
        for i in 0..<(px * px) { alphaMap[i] = CGFloat(buf[i * 4 + 3]) / 255 }
        blur(&alphaMap, side: px, radius: Int((1.2 * scale).rounded()))

        // **And normalised to the same light as the band it replaces.** A pattern
        // of strokes covers a tenth of the pixels a solid annulus does, so at the
        // same nominal alpha it is a tenth of the mark — measured at 0.08× to
        // 0.71× of the shipping halo's flux *at full opacity*. Scaling each
        // design so the total light matches is what makes "1.5× more opaque"
        // mean the same thing whichever one is chosen; the cap keeps a very
        // sparse pattern from being pushed to opaque hairlines, which trades one
        // kind of invisibility for one kind of harshness.
        let mid = CGFloat(px) / 2
        var patternFlux: CGFloat = 0, referenceFlux: CGFloat = 0
        for y in 0..<px {
            for x in 0..<px {
                let dx = CGFloat(x) - mid, dy = CGFloat(y) - mid
                let fade = alpha(atRadius: sqrt(dx * dx + dy * dy) / scale)
                patternFlux += alphaMap[y * px + x] * fade
                referenceFlux += fade
            }
        }
        let gain = min(fluxCeiling, referenceFlux / max(patternFlux, 1))
        let r = ink.redComponent, g = ink.greenComponent, b = ink.blueComponent
        for y in 0..<px {
            for x in 0..<px {
                let coverage = alphaMap[y * px + x]
                let i = (y * px + x) * 4
                guard coverage > 0 else { buf[i] = 0; buf[i+1] = 0; buf[i+2] = 0; buf[i+3] = 0; continue }
                let dx = CGFloat(x) - mid, dy = CGFloat(y) - mid
                let radius = sqrt(dx * dx + dy * dy) / scale
                // **The envelope is the last multiplication, and the clamp goes
                // before it.** Written the other way — `min(1, coverage × gain ×
                // envelope)` — the flux gain destroys the very fade it is meant
                // to be filling in: at a gain of 2.5 every pixel whose envelope
                // is above 0.4 saturates, so both ramps are clipped to a hard
                // edge somewhere inside themselves and the picture ends abruptly
                // instead of thinning out. Victor saw it immediately — *"the
                // image itself should be fading out inner/outer"* — and it is
                // the one arrangement in which the envelope cannot shape the
                // light at all. Clamping the **ink** and then applying the
                // envelope means the falloff he drew is exactly the falloff on
                // screen, whatever the gain.
                let ink = min(1, coverage * gain)
                var a = ink * alpha(atRadius: radius)
                if design == .ripple { a *= ripple(atRadius: radius) }
                buf[i]     = UInt8(max(0, min(255, r * a * 255)))
                buf[i + 1] = UInt8(max(0, min(255, g * a * 255)))
                buf[i + 2] = UInt8(max(0, min(255, b * a * 255)))
                buf[i + 3] = UInt8(max(0, min(255, a * 255)))
            }
        }
        return ctx.makeImage()
    }

    /// **The lines, as a dip in brightness rather than a stroke.** Five cycles
    /// across the band at ±25%: deep enough to be seen as banding up close,
    /// shallow enough that no radius is ever dark, which is what keeps the shape
    /// a glow rather than a target. Its own falloff to flat at the rim, so the
    /// modulation cannot put a hard edge where the halo's whole point is that it
    /// has none.
    private static func ripple(atRadius r: CGFloat) -> CGFloat {
        let t = (r - core * (1 - spread)) / (core * spread * 2)
        guard t > 0, t < 1 else { return 1 }
        let envelope = sin(t * .pi)          // zero at both rims, one in the middle
        return 1 + 0.25 * envelope * cos(t * 5 * 2 * .pi)
    }

    private static var patternCache: [String: CGImage?] = [:]

    /// How much a sparse pattern may be brightened to match the band's light.
    /// Past this it stops being a faint texture and becomes thin hard lines,
    /// which is a different mark rather than a dimmer one.
    /// **8×, because 3× was binding on every design and fixing none of them.**
    /// A pattern filling a fifteenth of the annulus needs more gain than that to
    /// carry the same light, so the cap was not a safety rail — it was the thing
    /// defeating the normalisation. It still exists for the case it was written
    /// for: a pattern sparse enough that matching the flux would mean opaque
    /// hairlines, which is a different mark rather than a dimmer one.
    private static let fluxCeiling: CGFloat = 8.0

    /// A separable box blur, run twice — two passes of a box are near enough a
    /// Gaussian for an edge nobody is meant to resolve, and it costs a handful
    /// of milliseconds on the one image this draws per launch.
    private static func blur(_ map: inout [CGFloat], side: Int, radius: Int) {
        guard radius > 0 else { return }
        var tmp = [CGFloat](repeating: 0, count: map.count)
        for _ in 0..<2 {
            for y in 0..<side {
                var sum: CGFloat = 0
                for x in -radius...radius { sum += map[y * side + min(max(x, 0), side - 1)] }
                for x in 0..<side {
                    tmp[y * side + x] = sum / CGFloat(radius * 2 + 1)
                    sum -= map[y * side + min(max(x - radius, 0), side - 1)]
                    sum += map[y * side + min(max(x + radius + 1, 0), side - 1)]
                }
            }
            for x in 0..<side {
                var sum: CGFloat = 0
                for y in -radius...radius { sum += tmp[min(max(y, 0), side - 1) * side + x] }
                for y in 0..<side {
                    map[y * side + x] = sum / CGFloat(radius * 2 + 1)
                    sum -= tmp[min(max(y - radius, 0), side - 1) * side + x]
                    sum += tmp[min(max(y + radius + 1, 0), side - 1) * side + x]
                }
            }
        }
    }

    private func makePanel() -> RelayPanel {
        let side = Self.side
        // **What this panel draws.** The page, if the style asks for one and
        // it can be had; the film otherwise — and the film always for
        // `.lightning`, which never touches a web view.
        drawn = style.isFilm || (!pageBroken && style.isAvailable) ? style : .lightning
        if drawn != style {
            Log.error("◯ caret halo: \(style.rawValue) asked for, drawing the film — \(pageBroken ? "the page failed this style" : (style.unavailableReason ?? "unavailable"))")
        }
        let frame = panelFrame()
        // `RelayPanel`, not `NSPanel`: AppKit's `constrainFrameRect` drags a
        // borderless window back onto the display and below the menu bar, which
        // for something pinned to the pointer is precisely wrong — at the top of
        // the screen it would shove the ring off the cursor to keep it whole.
        let p = RelayPanel(contentRect: NSRect(origin: .zero, size: frame.size),
                           styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        // **One level under the chip and the heads** (both `.statusBar`): the
        // effects are drawn under the tooltip, never over it (Victor, 2026-09-20
        // late — a screen-sized web view ordered front had covered the chip).
        p.level = restLevel
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        // **Never in a screenshot or a recording**, previews included — the
        // standing rule; `WT_HALO_DEMO` is the only exception, and it never
        // runs on his screen (`.claude/rules`).
        p.sharingType = Self.capturable ? .readOnly : .none

        let view = NSView(frame: NSRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        // **A stage of our own, rather than the view's backing layer.** AppKit
        // owns that one and resets its transform on any layout it feels like
        // doing; the collapse would then be undone mid-flight by something with
        // no opinion about the halo at all.
        let stage = CALayer()
        stage.frame = CGRect(origin: .zero, size: frame.size)
        let halo: CALayer
        web = nil
        if drawn.isHybrid, let preset = drawn.preset, let page = HaloPage(size: frame.size) {
            // **Two web views, one panel**: the preset pinned with its horizon
            // at the pool's edge, the page's comets over it on the pointer.
            halo = CALayer()
            let long = max(frame.width, frame.height)
            let side = (long * preset.scale).rounded()
            if let engine = Self.engineHost(preset: preset, side: side, screen: frame.size) {
                engine.frame = NSRect(x: ((frame.width - side) / 2).rounded(),
                                      y: (frame.height * (preset.pinnedHorizon ?? 0.5) - side / 2).rounded(),
                                      width: side, height: side)
                engine.autoresizingMask = []
                engine.onFailure = { [weak self] why in self?.fallBack(why) }
                view.addSubview(engine)
                under = engine
            }
            page.onFailure = { [weak self] why in self?.fallBack(why) }
            page.pick(drawn)
            view.addSubview(page)
            web = page
            Log.info("◯ caret halo: \(drawn.rawValue) — \(drawn.title), the preset pinned in a \(Int(side))pt square under the page's comets")
        } else if let preset = drawn.preset, let host = Self.engineHost(preset: preset,
                                                              // a trail's panel is the screen; its square is the preset's
                                                              side: drawn.hasTrail ? (max(frame.width, frame.height) * preset.scale).rounded() : frame.width,
                                                              screen: preset.anchored ? Self.pointerScreenFrame().size
                                                                  : (NSScreen.screens.first { NSMouseInRect(aim, $0.frame, false) } ?? NSScreen.main)?.frame.size ?? frame.size) {
            // **The engine, in its own page** (`MilkDropHalo`) or natively
            // (`ProjectMHalo`, `HaloEngine.current`). The square follows the
            // pointer as a window (`follow`).
            halo = CALayer()
            host.onFailure = { [weak self] why in self?.fallBack(why) }
            view.addSubview(host)
            web = host
            // **The engine that actually drew it, not the one that was picked.**
            // A `webOnly` preset is butterchurn's under a `native` preference, so
            // reading `HaloEngine.current` here would have this line say *native
            // engine* over a frame the web view produced — and a log that names
            // the wrong engine is how an afternoon goes looking at the wrong one.
            Log.info("◯ caret halo: \(drawn.rawValue) — \(drawn.title), a \(Int(frame.width))pt square in the \(host is ProjectMHalo ? "native engine" : "engine's web view")")
        } else if drawn.pageIndex != nil, let host = HaloPage(size: frame.size) {
            // **The page, in a web view** — see `HaloPage`. The stage stays,
            // empty, so the bloom and the collapse have something to animate
            // without moving the web view: what fades it is the panel's
            // alpha, in `show` and `hide`. The page is told which effect now
            // and where the pointer is on every move; if it gives up, the
            // film takes its place in the same panel slot.
            halo = CALayer()
            host.onFailure = { [weak self] why in self?.fallBack(why) }
            host.pick(drawn)
            view.addSubview(host)
            web = host
            Log.info("◯ caret halo: \(drawn.rawValue) — \(drawn.title), the page in a \(Int(frame.width))×\(Int(frame.height))pt web view")
        } else {
            if !drawn.isFilm {
                // The host found no page after `isAvailable` said there was
                // one — a race with an install; the film, on the film's own
                // frame, and no retry until the style changes.
                pageBroken = true
                Log.error("◯ caret halo: the page vanished between the check and the load — drawing the film")
                return makePanel()
            }
            if drawn == .questionMark, let film = Self.questionLayer(size: frame.size) {
                // No spin: a question mark turning round the pointer is a
                // question mark upside down half the time.
                halo = film
            } else {
                halo = Self.haloLayer(side: side)
                // **The turn goes on the halo, not on the stage** — see `stage` for why
                // the two motions may not share a layer. Its box is the whole panel, so
                // its centre is the pointer, and the picture inside is hung with its own
                // centroid on that same point: the rotation therefore has no radius to
                // wobble around. The envelope goes round with it and cannot tell,
                // because a radial mask turned about its centre is the same mask.
                let turn = CABasicAnimation(keyPath: "transform.rotation.z")
                turn.fromValue = 0
                turn.toValue = -2 * Double.pi
                turn.duration = Self.spin
                turn.repeatCount = .infinity
                // Like the film's own reel, and for the film's own reason: the panel is
                // ordered out between dictations rather than rebuilt, so an animation
                // that tidied itself away would leave a ring that turns for one sentence
                // and stands still for every one after it.
                turn.isRemovedOnCompletion = false
                halo.add(turn, forKey: "spin")
            }
        }
        // **A third layer, for a third motion.** `stage` belongs to the collapse
        // and the film to the spin, and the swell is written from a timer 20
        // times a second — three claims on one `transform`, where Core Animation
        // gives each layer exactly one. The rule is `CursorMarker`'s, arrived at
        // the same way: two animations on one transform overwrite rather than
        // compose. Its box is the whole panel, so it scales about the pointer.
        let pulse = CALayer()
        pulse.frame = CGRect(origin: .zero, size: frame.size)
        pulse.addSublayer(halo)
        stage.addSublayer(pulse)
        view.layer?.addSublayer(stage)
        self.stage = stage
        self.pulse = pulse
        p.contentView = view
        view.isHidden = veiled

        panel = p
        return p
    }
}

// MARK: - Looking at it

extension CaretHalo {
    /// **The halo on the real screen, round the real pointer, without a
    /// dictation** — `WT_HALO_DEMO=20 ./.build/debug/WalkieTalkie`.
    ///
    /// `shoot` answers *what does the picture look like*; this answers the other
    /// half, which a still cannot: *does it move*. It runs the actual panel on a
    /// **fabricated sentence** — an 12s cycle of six seconds of "speech", at
    /// syllable rate, and six of silence — so one loop shows everything there is
    /// to see: the ring breathing and brightening on the voice, falling back
    /// between syllables, and then the drop arrow fading up two seconds into the
    /// quiet and marching until he starts again.
    ///
    /// `atCaret` is on, because the arrow is half of what there is to look at.
    ///
    /// **`WT_HALO_DEMO_AUDIO=1` gives the demo a voice** (2026-09-20): with no
    /// dictation there are no samples, so every ported effect sits in its
    /// idle state and the film breathes only on the fabricated `level`.
    /// `DemoVoice` fills the same `samples` closure `MicRecorder.recentSamples`
    /// normally fills — broadband noise under a slow beat, not a tone, because
    /// a tone traces a clean circle and proves nothing — and `level` follows
    /// its envelope, so the film and the effects react to the same thing.
    /// Without the flag the demo is exactly what a foreign microphone gives.
    ///
    /// It is the only path that sets `capturable`, so it is also the only way a
    /// screenshot of this app can contain the ring — which is what makes any of
    /// this provable rather than merely asserted.
    static func demo(seconds: Double) {
        capturable = true
        let halo = CaretHalo()
        // `WT_HALO_DEMO_DEST=bound` wears that destination's dress and its ride.
        if let dest = ProcessInfo.processInfo.environment["WT_HALO_DEMO_DEST"].flatMap(HaloDestination.init(rawValue:)) {
            halo.setDestination(dest)
        }
        let started = Date()
        /// Where in the 12s loop we are.
        let phase = { Date().timeIntervalSince(started).truncatingRemainder(dividingBy: 12) }
        halo.level = {
            let t = phase()
            guard t < 6 else { return 0 }
            // Three syllables a second, never quite to zero between them — which
            // is what `MicRecorder.level`'s three-second fall actually looks like
            // under ordinary speech.
            return Float(0.25 + 0.75 * abs(sin(t * .pi * 3)))
        }
        halo.quietSeconds = { max(0, phase() - 6) }
        if let kind = ProcessInfo.processInfo.environment["WT_HALO_DEMO_AUDIO"] {
            // `WT_HALO_DEMO_AUDIO=clip`: the bundled voice clip (`ClipVoice`, the
            // preview's signal) instead of the noise — the same samples on every
            // run, which an engine-against-engine comparison of two recordings
            // needs; `DemoVoice` draws its noise fresh each run.
            // `clip:<path.wav>`: another 16 kHz mono clip in place of the bundled one.
            if kind.hasPrefix("clip"), let voice = ClipVoice.load(path: kind.hasPrefix("clip:") ? String(kind.dropFirst(5)) : nil) {
                halo.samples = { voice.samples() }
                halo.level = { voice.level }
                halo.quietSeconds = { voice.quietSeconds }
                Log.info("◯ demo voice: halo-voice.wav looped, through the samples path")
            } else {
                let voice = DemoVoice()
                halo.samples = { voice.samples() }
                halo.level = { voice.level }
                halo.quietSeconds = { voice.quietSeconds }
                Log.info("◯ demo voice: broadband noise under a slow beat, through the samples path")
            }
        }
        halo.setActive(true, atCaret: true, opening: .fromPointer)
        // **`WT_HALO_CYCLE=<seconds>` turns the dial on the live ring**, the
        // way the wheel would — the one path a `.build/debug` binary cannot
        // reach through the tap, and the one that rebuilds the panel under a
        // dictation.
        if let every = ProcessInfo.processInfo.environment["WT_HALO_CYCLE"].flatMap(Double.init), every > 0 {
            Timer.scheduledTimer(withTimeInterval: every, repeats: true) { _ in
                Log.info("◯ demo dial → \(halo.cycleStyle(by: 1).title)")
            }
        }
        // **It ends the way a dictation ends, not with `exit(0)`.** The collapse
        // is the half of this that no still can show and that a demo cut off
        // mid-frame cannot either — so the last half-second of every demo is the
        // ring going where it goes, and a capture taken then is the only proof
        // available that it does.
        // **`WT_HALO_DEMO_REPEAT=<n>` raises the ring n times on the same panel**
        // (2026-09-26), `WT_HALO_DEMO_GAP` seconds apart (default 1) — the second
        // ring onwards is what a dictation after a dictation looks like: the same
        // engine, started again, which is where Tunnel opened on a line.
        let rings = max(1, ProcessInfo.processInfo.environment["WT_HALO_DEMO_REPEAT"].flatMap(Int.init) ?? 1)
        let gap = ProcessInfo.processInfo.environment["WT_HALO_DEMO_GAP"].flatMap(Double.init) ?? 1
        func ring(_ left: Int) {
            Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in
                halo.setActive(false)
                guard left > 1 else {
                    Timer.scheduledTimer(withTimeInterval: collapse + 0.3, repeats: false) { _ in exit(0) }
                    return
                }
                Timer.scheduledTimer(withTimeInterval: collapse + gap, repeats: false) { _ in
                    halo.setActive(true, atCaret: true, opening: .fromPointer)
                    ring(left - 1)
                }
            }
        }
        ring(rings)
        // **`WT_HALO_DEMO_WIPE=<s>`: the stop's wave at that second** (2026-11-06),
        // capturable, wiping the effect. Needs `WT_HALO_DEMO_DEST=spawn` or `bound`,
        // the two that freeze; the only way to see the mask on the real page.
        if let at = ProcessInfo.processInfo.environment["WT_HALO_DEMO_WIPE"].flatMap(Double.init) {
            Timer.scheduledTimer(withTimeInterval: at, repeats: false) { _ in
                StopWave.fire(at: NSEvent.mouseLocation, capturable: true)
                halo.wipeWithTheWave()
            }
        }
        NSApplication.shared.run()
    }
}

/// **Draw the halo onto a dark ground and a light one, and quit** —
/// `WT_SHOOT_HALO=/tmp/halo.png`.
///
/// The panel is `sharingType = .none` like everything else this app puts near
/// the pointer, so **no screen capture can contain it**: the only way to judge a
/// falloff was to start a caret dictation and look, which answers *is it there*
/// and not *does it look like the picture he sent*. Same problem
/// `docs/overlay-states.html`, `WT_SHOOT_MENU` and `WT_SHOOT_WIPE` were built
/// for, same answer — the real layer drawing itself.
///
/// **Two grounds, because this shape spends its life over both** and a halo that
/// reads on one can vanish on the other; that is precisely the fault that took
/// the ring off blue. Each is drawn twice, at the resting opacity and at the
/// alarmed one, which are the two states there are.
extension CaretHalo {
    static func shoot(to path: String) {
        let side = Self.side
        let cell = NSSize(width: side, height: side)
        let grounds: [NSColor] = [NSColor(white: 0.11, alpha: 1), NSColor(white: 0.97, alpha: 1)]
        // The two states there are, and then the profile at full strength —
        // which is the only way to judge a falloff at all once it is drawn at a
        // twentieth of an opacity.
        let alphas: [CGFloat] = [rest, loud, 1]
        // **One row per design, and the current halo is the top row.** A sheet
        // of proposals with nothing to be different *from* is one nobody can
        // judge — and the question being asked of it is precisely whether the
        // spokes still feel like the halo.
        // **One design when one is named.** The sheet is twelve million pixels
        // stroked, blurred and integrated; iterating on a single texture through
        // the whole catalogue is two minutes a look. `WT_HALO_DESIGN=codex3`
        // narrows it to the reference and that one.
        let designs = ProcessInfo.processInfo.environment["WT_HALO_DESIGN"] == nil
            ? Design.allCases : [.smooth, design]
        let columns = alphas.count * grounds.count
        let sheet = NSImage(size: NSSize(width: cell.width * CGFloat(columns),
                                         height: cell.height * CGFloat(designs.count)))
        sheet.lockFocus()
        for (row, design) in designs.enumerated() {
            for (i, ground) in grounds.enumerated() {
            for (j, alpha) in alphas.enumerated() {
                let col = i * alphas.count + j
                // Top row first: `NSImage` counts up from the bottom.
                let box = NSRect(x: cell.width * CGFloat(col),
                                 y: cell.height * CGFloat(designs.count - 1 - row),
                                 width: cell.width, height: cell.height)
                ground.setFill()
                box.fill()
                let host = NSView(frame: NSRect(origin: .zero, size: cell))
                host.wantsLayer = true
                host.layer?.addSublayer(haloLayer(side: side, design: design))
                // **The opacity is applied once, in the draw.** Setting it on
                // the host *as well* squared it — the resting column came out at
                // 1% and looked like a bug in the gradient rather than in the
                // sheet, which is the exact way a contact sheet can lie.
                if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: rep)
                    // **The picture's row is drawn at the picture's opacity.**
                    // `storm` makes its missing flux up on the panel rather than
                    // in the bitmap, so a sheet that used the bare `rest` for
                    // every row would show it at half the light it actually runs
                    // at — which is the one thing a contact sheet exists to get
                    // right. Read after the layer is built: that is what sets
                    // it. The last column is the profile at full strength and
                    // takes no gain — it is there to judge the falloff, not the
                    // state.
                    let lit = alpha < 1 ? opacity(alpha, for: design) : alpha
                    NSImage(size: cell, flipped: false) { r in rep.draw(in: r) }
                        .draw(in: box, from: .zero, operation: .sourceOver, fraction: lit)
                }
                // The name, so a sheet of seven near-identical circles can be
                // talked about at all.
                if col == 0 {
                    (design.rawValue as NSString).draw(
                        at: NSPoint(x: box.minX + 12, y: box.minY + 12),
                        withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: 22, weight: .bold),
                                         .foregroundColor: NSColor.white])
                }
            }
            }
        }
        sheet.unlockFocus()
        guard let tiff = sheet.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
        shootArrow(to: (path as NSString).deletingPathExtension + "-arrow.png")
    }

    /// **The same sheet for the two things the picture gained on 2026-09-11**:
    /// the ring at both ends of its voice-driven swell, and `DropArrow` over it.
    ///
    /// It is a second file rather than two more rows, because neither of these
    /// is a *design* — the sheet above is a gallery of textures and this is one
    /// texture in two states with something drawn on top of it.
    ///
    /// The arrow is the reason it had to exist at all. The ring can at least be
    /// watched through `WT_HALO_DEMO`; the arrow only appears two seconds into a
    /// silence in the middle of a caret dictation, on a panel no screen capture
    /// can contain — so without this there is no way to look at it that does not
    /// involve talking into a microphone and then stopping.
    static func shootArrow(to path: String) {
        let side = Self.side
        let cell = NSSize(width: side, height: side)
        let grounds: [NSColor] = [NSColor(white: 0.11, alpha: 1), NSColor(white: 0.97, alpha: 1)]
        // Quiet with the arrow up (which is the state that goes together), and
        // full voice at the top of the swell, which is where the 20% lives.
        // **Three, since 2026-09-22**: the third is the arrow's *other* size —
        // `hold`, the seconds between the microphone closing and the ⌘V, when
        // the heads double. It is the one state of this shape that is on screen
        // for a fixed short stretch of every caret dictation and can therefore
        // never be looked at for long enough to judge.
        // **The pin since 2026-10-14**: up while he talks (plain), shining in
        // the quiet and in flight, grey and crossed where nothing takes text.
        let states: [(String, CGFloat, CGFloat, CGFloat, Bool, Bool)] = [
            ("quiet + pin", rest, 1, 1, true, false),
            ("words in flight", rest, 1, DropArrow.holdScale, true, false),
            ("full voice", loud, 1 + swellScale, 1, false, false),
            ("no caret", rest, 1, 1, false, true),
        ]
        let sheet = NSImage(size: NSSize(width: cell.width * CGFloat(states.count),
                                         height: cell.height * CGFloat(grounds.count)))
        sheet.lockFocus()
        for (row, ground) in grounds.enumerated() {
            for (col, state) in states.enumerated() {
                let (name, alpha, scale, arrowScale, shining, crossed) = state
                let box = NSRect(x: cell.width * CGFloat(col),
                                 y: cell.height * CGFloat(grounds.count - 1 - row),
                                 width: cell.width, height: cell.height)
                ground.setFill()
                box.fill()
                let host = NSView(frame: NSRect(origin: .zero, size: cell))
                host.wantsLayer = true
                // The same three-layer stack `makePanel` builds, posed rather
                // than animated — `ChipWipe.shoot`'s rule, and for its reason: a
                // sheet drawn from a different arrangement than the one that
                // ships is a picture of something nobody sees.
                let pulse = CALayer()
                pulse.frame = CGRect(x: 0, y: 0, width: side, height: side)
                pulse.addSublayer(haloLayer(side: side))
                pulse.transform = CATransform3DMakeScale(scale, scale, 1)
                host.layer?.addSublayer(pulse)
                if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: rep)
                    NSImage(size: cell, flipped: false) { r in rep.draw(in: r) }
                        .draw(in: box, from: .zero, operation: .sourceOver,
                              fraction: opacity(alpha))
                }
                // **Drawn separately, at its own opacity, because on screen it
                // is its own window** — compositing it through the ring's would
                // be the sheet reproducing the bug that gave it one.
                if arrowScale > 0 {
                    let arrowHost = NSView(frame: NSRect(origin: .zero, size: cell))
                    arrowHost.wantsLayer = true
                    arrowHost.layer?.addSublayer(DropArrow.picture(scale: arrowScale, shining: shining, crossed: crossed,
                                                                        // In flight, the ring two thirds full (2026-10-20).
                                                                        progress: name == "words in flight" ? 0.66 : 0))
                    if let rep = arrowHost.bitmapImageRepForCachingDisplay(in: arrowHost.bounds) {
                        arrowHost.cacheDisplay(in: arrowHost.bounds, to: rep)
                        NSImage(size: cell, flipped: false) { r in rep.draw(in: r) }
                            .draw(in: box, from: .zero, operation: .sourceOver,
                                  fraction: CGFloat(DropArrow.ceiling))
                    }
                }
                (name as NSString).draw(
                    at: NSPoint(x: box.minX + 12, y: box.minY + 12),
                    withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: 20, weight: .bold),
                                     .foregroundColor: NSColor.systemGray])
            }
        }
        sheet.unlockFocus()
        guard let tiff = sheet.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
    }
}

/// **A voice for the demo** — see `CaretHalo.demo`. Broadband noise shaped by
/// a slow beat (syllables at ~2.4 Hz under a ~0.2 Hz swell, with a breath of
/// near-silence every cycle) plus a little low hum so the bass bands have
/// something to read. Generated on the audio clock, 16 kHz, into a ring the
/// size of `MicRecorder.recentSamples`.
/// **His own voice, looped, as the demo's signal** (2026-09-20, late; Victor:
/// *"după ce schimb efectul, redă câteva secunde de semnal audio simulat …
/// eventual un wav din corpusul înregistrat"*). `assets/halo-voice.wav` is
/// one 3.5 s clip copied out of the corpus (`2026-09-18/21-05-35-11l735.wav`,
/// *"If I dictate now, how good is this dictation, I wonder?"*) — copied, not
/// read from the corpus at run time, because that folder is a harvest that
/// gets pruned. 16 kHz mono Int16, the recorder's own format, so the samples
/// go down the same path `MicRecorder.recentSamples` fills. Never played
/// aloud: it drives the picture and nothing else.
final class ClipVoice {
    private let clip: [Float]
    private var ring = [Float](repeating: 0, count: MicRecorder.recentCount)
    private var head = 0
    private var produced: Double = 0
    private let started = CFAbsoluteTimeGetCurrent()
    private(set) var level: Float = 0
    private(set) var quietSeconds: TimeInterval = 0

    /// `Resources/halo-voice.wav` installed, `assets/halo-voice.wav` from a
    /// `.build` binary; nil when neither is there (the demo falls back to
    /// `DemoVoice`'s noise).
    static func load(path: String? = nil) -> ClipVoice? {
        var candidates: [URL] = []
        if let path = path { candidates.append(URL(fileURLWithPath: path)) }
        if let res = Bundle.main.resourcePath { candidates.append(URL(fileURLWithPath: res).appendingPathComponent("halo-voice.wav")) }
        var dir = URL(fileURLWithPath: CommandLine.arguments[0], relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
            .standardizedFileURL.resolvingSymlinksInPath().deletingLastPathComponent()
        for _ in 0..<4 { candidates.append(dir.appendingPathComponent("assets/halo-voice.wav")); dir = dir.deletingLastPathComponent() }
        guard let url = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }),
              let data = try? Data(contentsOf: url), data.count > 44 else { return nil }
        // A canonical 44-byte PCM header; the recorder writes exactly that.
        let pcm = data.dropFirst(44)
        var samples = [Float](repeating: 0, count: pcm.count / 2)
        pcm.withUnsafeBytes { raw in
            let i16 = raw.bindMemory(to: Int16.self)
            for i in 0..<samples.count { samples[i] = Float(Int16(littleEndian: i16[i])) / 32768 }
        }
        guard samples.count > 1600 else { return nil }
        return ClipVoice(clip: samples)
    }
    private init(clip: [Float]) { self.clip = clip }

    /// The last 128 ms, oldest first — the clip advanced to the wall clock, looping.
    func samples() -> [Float] {
        let now = CFAbsoluteTimeGetCurrent() - started
        var peak: Float = 0
        while produced < now {
            let v = clip[Int(produced * 16000) % clip.count]
            ring[head] = v; head = (head + 1) % ring.count
            produced += 1.0 / 16000
            peak = max(peak, abs(v))
        }
        let e = min(1, peak * 4)
        level = max(e, level - 1 / 60 / 3)
        quietSeconds = e > 0.1 ? 0 : quietSeconds + 1 / 60
        var out = [Float](repeating: 0, count: ring.count)
        for i in 0..<ring.count { out[i] = ring[(head + i) % ring.count] }
        return out
    }
}

final class DemoVoice {
    private var ring = [Float](repeating: 0, count: MicRecorder.recentCount)
    private var head = 0
    private var produced: Double = 0
    private let started = CFAbsoluteTimeGetCurrent()
    private(set) var level: Float = 0
    private(set) var quietSeconds: TimeInterval = 0

    private func envelope(at t: Double) -> Float {
        let swell = 0.55 + 0.45 * sin(t * 2 * .pi * 0.2)
        let syllable = max(0, sin(t * 2 * .pi * 2.4))
        let breath: Double = sin(t * 2 * .pi * 0.2) < -0.8 ? 0.05 : 1
        return Float(pow(syllable, 0.6) * swell * breath)
    }

    /// The last 128 ms, oldest first — advanced to the wall clock.
    func samples() -> [Float] {
        let now = CFAbsoluteTimeGetCurrent() - started
        while produced < now {
            let e = envelope(at: produced)
            let hum = 0.25 * sin(produced * 2 * .pi * 130) + 0.12 * sin(produced * 2 * .pi * 260)
            ring[head] = (Float.random(in: -1...1) * 0.6 + Float(hum)) * e * 0.5
            head = (head + 1) % ring.count
            produced += 1.0 / 16000
        }
        let e = envelope(at: now)
        level = max(e, level - 1 / 60 / 3)         // the beacon's three-second fall
        quietSeconds = e > 0.1 ? 0 : quietSeconds + 1 / 60
        var out = [Float](repeating: 0, count: ring.count)
        for i in 0..<ring.count { out[i] = ring[(head + i) % ring.count] }
        return out
    }
}
