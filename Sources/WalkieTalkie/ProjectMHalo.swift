import AppKit
import CProjectM
import ImageIO

/// **The MilkDrop presets, run natively by projectM 4** (the `projectm` branch,
/// 2026-09-21) — the "route B" of the halo rule file, built out. Same contract
/// as `MilkDropHalo` (`HaloWebHost`: start/stop, the microphone's samples
/// pushed in, the square following the pointer as a window), same keying and
/// the same radial mask, no web view: the engine renders into an FBO of our own
/// in a CGL context (`pmhalo.cpp`), a keying pass turns its black into alpha
/// and writes an IOSurface, and a `CALayer` shows that surface. No WebContent
/// process, no WebKit GPU process, no JavaScript bridge, no base64 audio.
///
/// - **Presets are `.milk` files** in `assets/projectm/presets/`, one per
///   `HaloStyle.Preset`, named by the preset's butterchurn name; the textures
///   they reference in `assets/projectm/textures/`. All six are the originals
///   butterchurn's JSON was converted from (three had to be found upstream —
///   `assets/projectm/README.md` says where, and the one line edited).
/// - **`gain`, `rot`, `pinCenter`, the fade** are honoured the way the page
///   honours them: the mask and the gain in the keying shader; `rot` and the
///   pinned centre as `per_frame_` lines appended to our copy of the preset's
///   text before it is handed to the engine.
/// - **Selected by `HaloEngine.current`** (`WT_HALO_ENGINE=native`, or the
///   `haloEngine` default); **the default since 2026-11-22** — the web route
///   (`MilkDropHalo`) was until then.
/// - **Resolution**: `WT_PM_SCALE` pixels per point of the square. The default
///   is the **display's backing scale**, which is what the web route has always
///   rendered at; it was a flat `1` until 2026-09-21 and that is what *"mozaic …
///   e pixelat cumva"* was — see `renderScale`.
final class ProjectMHalo: NSView, HaloWebHost {
    private let preset: HaloStyle.Preset
    private let screen: CGSize
    /// The square the engine renders, in points. The view is this square — or,
    /// for a preset that leaves a trail, the whole screen it is stamped into.
    private let side: CGFloat
    private var trail: Bool { preset.trail > 0 }
    private var renderer: OpaquePointer?
    private let picture = CALayer()
    /// **The engine renders off the main thread** — its own serial queue, where
    /// the CGL context is made current for each frame; the main thread only
    /// receives the finished surface. The tap and the chip never wait on a frame.
    private let renderQueue = DispatchQueue(label: "ro.victorrentea.wispr-relay.projectm", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var configured = false
    private var failed = false
    private var frames = 0, totalFrames = 0
    private var engineMs = 0.0, keyMs = 0.0, statAt = CFAbsoluteTimeGetCurrent()
    /// **Cat trece intre doua intrari in `frame()`, fata de cat se lucreaza in
    /// ele.** Fara asta, un `engine 2 ms` langa 11 fps masurate nu spune nimic:
    /// cele ~85 ms lipsa sunt fie inainte de cadru (temporizatorul nu e chemat),
    /// fie in el, in afara motorului (predarea IOSurface, sincronizarea GL).
    private var lastFrameAt = 0.0, gapMs = 0.0, insideMs = 0.0
    var onFailure: ((String) -> Void)?
    var onVisible: (() -> Void)?
    /// Whether a pure fluid hands itself to `FluidTuner` (2026-11-13: not
    /// `CornerTunnel`'s dust — the saved values still apply). Set before `start`.
    var tunes = true
    /// Knobs (`PMH_FLUID_*`) this host sets over the saved sliders — a canvas far
    /// smaller than a screen needs its own size and brightness. Set before `start`.
    var fluidOverrides: [Int32: Float] = [:]

    /// The microphone's rate, as `MicRecorder` and `DemoVoice` fill `samples`.
    static let sampleRate = 16000
    /// **The samples are resampled to 44.1 kHz before the engine** (2026-09-21
    /// evening; `WT_PM_RESAMPLE=0` hands them over raw, declared as 44.1 kHz).
    /// Until then they went in raw, on the grounds that the web route gave
    /// butterchurn the same raw samples and so the two engines saw the same
    /// (wrong) spectrum. That stopped being true with `403044b`: `halo.audio`
    /// now resamples to the AudioContext's rate, so raw here meant the native
    /// beat detector alone read speech three times too low. Measured on Mosaic
    /// over the same looped clip (`docs/projectm/captures/mosaic-match-2026-09-21/`):
    /// the preset's beat peak `q22` — the brightness of its `wave_0` dots —
    /// averaged 2.5 raw against 1.2–1.5 on the web route, and 1.4 resampled.
    /// Neither choice makes the beat *index* follow the web's (it does not
    /// even follow itself run to run: 1–82 % same-index agreement between
    /// web runs, see `beat-index.txt` there), so this is about magnitudes.
    static let resample = ProcessInfo.processInfo.environment["WT_PM_RESAMPLE"] != "0"
    /// **The engine's spectrum scale, re-measured for the resampled feed.**
    /// `PM_SPECTRUM_SCALE` (`vendor/projectm/walkie.patch`) was 5.3 for the
    /// raw feed; the spectrum's sum over the same clip is 214 raw, 48
    /// resampled, 112–124 on the web route, so 12.7 lands the resampled feed
    /// on the web's level. Beat detection is a ratio and does not see this;
    /// the presets' spectrum-driven waves do (none of the six is one).
    /// **Does the linked engine honour `PM_TIME_SCALE`?** Asked of the library
    /// that is actually linked in, not of a version number: the patch that adds
    /// it lives outside the vendored `.a` until someone rebuilds it, and the two
    /// states are indistinguishable from Swift otherwise.
    static let engineHonoursTimeScale: Bool = pmh_honours_time_scale() != 0
    static let spectrumScale: Double = ProcessInfo.processInfo.environment["PM_SPECTRUM_SCALE"].flatMap(Double.init) ?? (resample ? 12.7 : 5.3)
    /// `WT_PM_AUDIO_GAIN=<k>`: the samples multiplied before the engine — the knob for
    /// matching the beat response of the web route.
    static let audioGain: Float = ProcessInfo.processInfo.environment["WT_PM_AUDIO_GAIN"].flatMap { Float($0) } ?? 1
    /// **Pixels per point of the square — the display's own backing scale.**
    ///
    /// It was a flat `1` from the day this engine went in, while the web route
    /// has always rendered at the backing scale (2 on every Retina here). So on
    /// the built-in display every native preset was drawn at **half** the web
    /// route's resolution and stretched back up by the `CALayer`, and on
    /// 2026-09-21 Victor saw it: *"mozaic, care e pixelat cumva"*.
    ///
    /// Mosaic showed it first and worst because that preset lays its tile
    /// lattice out in **texture pixels** rather than canvas fractions
    /// (`zz = uv1*texsize.xy*.015*q27`), so half the pixels is not merely softer
    /// — every tile is drawn twice the size, and the 8-texel warp displacement
    /// twice as far. The captures are in `docs/projectm/captures/mosaic-2026-09-21/`;
    /// `crop-run3-6s.png` shows the device-pixel blocks at 1× beside the web
    /// route and beside 2×.
    ///
    /// **It costs nothing measurable**, which `REPORT.md` had already written
    /// down before anything read it: the engine's frame is CPU-bound in the
    /// per-frame and per-vertex code, not in pixels — Water Dream 1× 17.6 ms
    /// against 2× 16.7 ms. The default was simply never moved.
    ///
    /// The **maximum** over the attached screens rather than the one the pointer
    /// is on: this is read once at launch and the halo follows the pointer
    /// across displays, so the alternative is a ring that renders coarse after
    /// the hand crosses onto the Retina. Over-rendering on a 1× display is the
    /// cost that was just measured at nothing. `WT_PM_SCALE` still wins, which
    /// is what `docs/projectm/shoot.sh` and `sweep.sh` set.
    static let renderScale: CGFloat = ProcessInfo.processInfo.environment["WT_PM_SCALE"].flatMap { Double($0) }.map { CGFloat($0) }
        ?? NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
    /// **The native engine's own gain per preset**, multiplied into the style's
    /// `gain` before keying — measured 2026-09-21 as the ratio of the web
    /// twin's mean luminance to the native one over the same three seconds
    /// of the demo voice (`docs/projectm/lum.py`), then iterated until the
    /// means agree (`REPORT.md`, *Brightness*). `WT_PM_GAIN_SCALE='{"7": 0.7}'`
    /// overrides a value for a run.
    ///
    /// **Bipolar (1) was removed on 2026-09-21**, the evening of the day it was
    /// added: *"acest efect nu îmi place, scoate-l de tot"*. It never got a number
    /// here — the ratio this table is made of needs a web twin, and the web route
    /// refused to start in the `.build/debug` binary for it — so nothing is missing
    /// now that it is gone.
    static let gainScale: [Int: CGFloat] = {
        // **Tunnel is 0.34 since 2026-09-21 evening, and the number is a
        // repair.** The whole table was measured at `renderScale` 1; moving the
        // default to the backing scale halved Tunnel, because its bright
        // structures are drawn in *texture* pixels and twice the resolution
        // spreads them over half the screen area. Measured paired, same display,
        // 18 frames a side: **0.55× the mean luminance and 0.58× the lit area**
        // at 2× — and Victor saw it within the hour (*"efectul de tunel
        // într-adevăr e abia vizibil"*). Shrinking the canvas 30 % took it from
        // 4.89 back to 7.05 on its own (a smaller canvas is fewer engine pixels,
        // so the structures are thicker relative to it); the gain carries the
        // rest and then the *"mai pregnant vizibil"* he asked for on top.
        // Swept at the new canvas: 0.12 → mean 7.05, 0.22 → 11.3, 0.34 → 19.6,
        // 0.50 → 20.3 with the lit area going *down* — 0.34 is the knee, and
        // nothing saturates at any of them (0.000 % of pixels at 255).
        // **The other five are still 1× numbers.** They were not reported and are
        // not re-measured here; if one of them looks washed out, this is why.
        // **Tunnel 0.34 → 0.65 because `resample` came on**, and that is the third
        // time today this table has had to follow something underneath it. The
        // resampled feed hands the engine a different spectrum, and Tunnel lost
        // 43 % of its light to it — paired runs, same display, 12 frames a side:
        // mean 15.02 → 8.61, lit area 20.4 % → 12.8 %. Left alone that would have
        // quietly undone the *"mai pregnant vizibil"* of an hour earlier.
        // Swept back at 0.45 / 0.59 / 0.75 and measured at 0.65: mean **15.49**
        // against the 15.02 he approved, p99 145.9 against 116.9 — brighter
        // peaks, slightly less spread (lit 17.9 % against 20.4 %: the resampled
        // feed concentrates the light rather than widening it), nothing
        // saturating. **Cauldron, Tendrils and Water Dream were not re-measured**
        // for the resampled feed; nobody has reported them and their numbers are
        // still the 1×, raw-feed ones.
        var table: [Int: CGFloat] = [7: 0.65, 8: 0.3, 20: 0.9, 85: 1.05, 87: 1.2, 103: 1.1]
        if let raw = ProcessInfo.processInfo.environment["WT_PM_GAIN_SCALE"], let data = raw.data(using: .utf8),
           let o = try? JSONSerialization.jsonObject(with: data) as? [String: Double] {
            for (k, v) in o { if let n = Int(k) { table[n] = CGFloat(v) } }
        }
        return table
    }()

    /// Same warm-up as the web route: a feedback preset's first frames are the
    /// bare waveform on an empty buffer.
    static let warmup: TimeInterval = MilkDropHalo.warmup

    // MARK: Where the presets are

    /// `Resources/projectm` installed, `assets/projectm` walking up from a
    /// `.build` binary, `WT_PROJECTM_DIR` overriding both.
    static func folder() -> URL? {
        var candidates: [URL] = []
        if let override = ProcessInfo.processInfo.environment["WT_PROJECTM_DIR"] {
            candidates.append(URL(fileURLWithPath: override))
        }
        if let res = Bundle.main.resourcePath {
            candidates.append(URL(fileURLWithPath: res).appendingPathComponent("projectm"))
        }
        let exe = URL(fileURLWithPath: CommandLine.arguments[0],
                      relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
            .standardizedFileURL.resolvingSymlinksInPath()
        var dir = exe.deletingLastPathComponent()
        for _ in 0..<4 {
            candidates.append(dir.appendingPathComponent("assets/projectm"))
            dir = dir.deletingLastPathComponent()
        }
        return candidates.first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("presets").path) }
    }

    /// The preset's `.milk`: by its butterchurn name, else by its number
    /// (`md<n>.milk`, for a stand-in).
    static func milkFile(for preset: HaloStyle.Preset) -> URL? {
        guard let dir = folder()?.appendingPathComponent("presets") else { return nil }
        let byName = dir.appendingPathComponent("\(preset.name).milk")
        if FileManager.default.fileExists(atPath: byName.path) { return byName }
        let byNumber = dir.appendingPathComponent("md\(preset.number).milk")
        if FileManager.default.fileExists(atPath: byNumber.path) { return byNumber }
        return nil
    }

    static func available(for preset: HaloStyle.Preset) -> Bool { milkFile(for: preset) != nil }

    // MARK: Life

    init?(preset: HaloStyle.Preset, side: CGFloat, screen: CGSize) {
        guard Self.milkFile(for: preset) != nil else { return nil }
        self.preset = preset
        self.screen = screen
        self.side = side
        let size = preset.trail > 0 ? screen : CGSize(width: side, height: side)
        super.init(frame: NSRect(origin: .zero, size: size))
        // **Layer-hosting, not layer-backed**: `layer` set before `wantsLayer`,
        // so the tree is ours from this line — `wantsLayer` alone leaves `layer`
        // nil until AppKit's next display pass, and a sublayer added to nil is
        // a halo that never shows (measured: an empty capture, a rendered surface).
        let root = CALayer()
        root.frame = CGRect(origin: .zero, size: size)
        root.isOpaque = false
        layer = root
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        picture.frame = root.bounds
        picture.contentsGravity = .resize
        picture.isOpaque = false
        picture.magnificationFilter = .linear
        picture.minificationFilter = .linear
        root.addSublayer(picture)
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit {
        stopTimer()
        if preset.pureFluid {
            let me = ObjectIdentifier(self)
            DispatchQueue.main.async { FluidTuner.shared.detach(id: me) }
        }
        // **Async, never sync** (2026-11-25, Fable review): the last release can
        // be a render-queue block's own `self`, and then this deinit runs *on*
        // `renderQueue`, where a `sync` onto it traps. Queued after every block
        // already holding `r`, so nothing uses it once destroyed.
        if let r = renderer { renderQueue.async { pmh_destroy(r) } }
    }

    override var isFlipped: Bool { false }
    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        picture.frame = bounds
        CATransaction.commit()
    }

    /// **The preset's text, with our two amendments** appended as the last
    /// `per_frame_` lines — the page appends the same to the compiled frame
    /// equations (`halo.html`): `rot=rot*k` multiplies the whole per-frame turn,
    /// sine terms included; `cx=cy=0.5` pins a centre the preset wanders.
    static func amend(_ milk: String, rot: CGFloat, pinCenter: Bool) -> String {
        guard rot != 1 || pinCenter else { return milk }
        var maxN = 0
        for line in milk.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            guard line.hasPrefix("per_frame_"), let eq = line.firstIndex(of: "=") else { continue }
            let n = Int(line[line.index(line.startIndex, offsetBy: 10)..<eq].trimmingCharacters(in: .whitespaces)) ?? 0
            maxN = max(maxN, n)
        }
        var out = milk
        if !out.hasSuffix("\n") { out += "\n" }
        if rot != 1 { maxN += 1; out += "per_frame_\(maxN)=rot=rot*\(rot);\n" }
        if pinCenter { maxN += 1; out += "per_frame_\(maxN)=cx=0.5;cy=0.5;\n" }
        return out
    }

    /// Per-run options, as `MilkDropHalo.optionsOverride` / `WT_HALO_PRESET_OPTS` carry them
    /// (`{"gain": 4, "rot": 2, "fadeFloor": 0, "fadeStart": 0.5, "pinCenter": true}`).
    private func options() -> (gain: CGFloat, rot: CGFloat, floor: CGFloat, start: CGFloat, pin: Bool, fadeAtEdge: Bool, fadeRadius: CGFloat?, trail: CGFloat, lag: CGFloat) {
        var trail = preset.trail, lag = preset.lag
        var gain = preset.gain, rot = preset.rot, floor = preset.fadeFloor, start = preset.fadeStart
        var pin = preset.pinCenter, atEdge = preset.fadeAtEdge, radius = preset.fadeRadius
        let raw = MilkDropHalo.optionsOverride ?? ProcessInfo.processInfo.environment["WT_HALO_PRESET_OPTS"] ?? "{}"
        if let data = raw.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let v = o["gain"] as? Double { gain = CGFloat(v) }
            if let v = o["rot"] as? Double { rot = CGFloat(v) }
            if let v = o["fadeFloor"] as? Double { floor = CGFloat(v) }
            if let v = o["fadeStart"] as? Double { start = CGFloat(v) }
            if let v = o["pinCenter"] as? Bool { pin = v }
            if let v = o["fadeAtEdge"] as? Bool { atEdge = v }
            if let v = o["fadeRadius"] as? Double { radius = CGFloat(v) }
            if let v = o["trail"] as? Double, preset.trail > 0 { trail = CGFloat(max(0.05, v)) }
            if let v = o["lag"] as? Double { lag = CGFloat(max(0, v)) }
        }
        return (gain, rot, floor, start, pin, atEdge, radius, trail, lag)
    }

    private func configure() -> Bool {
        guard let dir = Self.folder(), let file = Self.milkFile(for: preset),
              let milk = try? String(contentsOf: file, encoding: .isoLatin1) else {
            fail("the preset file for \(preset.number) could not be read"); return false
        }
        let px = max(64, Int((side * Self.renderScale).rounded()))
        var err = [CChar](repeating: 0, count: 512)
        // `Preset.speed`, honoured the way the web route honours it: the engine's
        // clock runs at that rate (`PM_TIME_SCALE`, read by the patched
        // `TimeKeeper` every frame — see `vendor/projectm/walkie.patch`).
        // `PM_TIME_SCALE=<k>` set by hand in the environment wins, for a run.
        setenv("PM_TIME_SCALE", "\(preset.speed)", 0)
        // **And say so out loud when nothing will read it.** The engine committed
        // in `vendor/` carries no `PM_TIME_SCALE` — `strings` on the `.a` finds
        // the symbol zero times, against one for `PM_SPECTRUM_SCALE` — so on an
        // unpatched build the line above is a no-op and the preset runs at full
        // speed. That is a thing to be told rather than to discover by watching:
        // a `speed` that silently does nothing is how a knob gets turned twice
        // and then blamed. `Preset.speed` says it too, and a preset that sets it
        // must keep `webOnly` until the patched library ships
        // (`docs/projectm/captures/mosaic-match-2026-09-21/walkie-audio-time.patch`
        // plus the recipe in `vendor/projectm/README.md`).
        if preset.speed != 1, !Self.engineHonoursTimeScale {
            Log.error("○ projectM \(preset.number): speed ×\(preset.speed) ignored — this engine has no PM_TIME_SCALE; keep the style webOnly or rebuild the library with walkie-audio-time.patch")
        }
        setenv("PM_SPECTRUM_SCALE", "\(Self.spectrumScale)", 0)
        let texDirs = [dir.appendingPathComponent("textures").path, dir.appendingPathComponent("presets").path]
        var cstrs: [UnsafeMutablePointer<CChar>?] = texDirs.map { strdup($0) } + [nil]
        defer { cstrs.forEach { free($0) } }
        let r = cstrs.withUnsafeMutableBufferPointer { buf -> OpaquePointer? in
            buf.baseAddress!.withMemoryRebound(to: UnsafePointer<CChar>?.self, capacity: buf.count) { p in
                pmh_create(Int32(px), Int32(haloFrameCap > 0 ? haloFrameCap : 60), p, &err, 512)
            }
        }
        guard let renderer = r else { fail("projectM could not start: \(String(cString: err))"); return false }
        self.renderer = renderer
        Self.sayRendererOnce(software: pmh_software(renderer) != 0)
        let o = options()
        if trail {
            // The surface becomes the screen, in pixels; the square is stamped
            // into it at the pointer (`center`).
            let w = Int32((screen.width * Self.renderScale).rounded()), h = Int32((screen.height * Self.renderScale).rounded())
            if pmh_set_canvas(renderer, w, h, preset.pureFluid ? (preset.smoke ? 6 : preset.ink ? 5 : preset.liquid ? 4 : 3) : preset.fluid ? 2 : 1, Float(o.trail), Float(o.lag), &err, 512) != 0 {
                fail("the trail could not be set up: \(String(cString: err))"); return false
            }
            if preset.pureFluid {
                // The sliders' saved values over the mode's constants, then the panel.
                let mode = preset.smoke ? 6 : preset.ink ? 5 : preset.liquid ? 4 : 3
                // The app's own values over the solver's first, so the tuner's Reset
                // goes back to what a fresh install shows (`FluidTuner.builtIn`).
                for knob in FluidTuner.knobs { if let v = FluidTuner.builtIn[mode]?[knob.key] { pmh_set_fluid_param(renderer, knob.id, v) } }
                let defaults = FluidTuner.knobs.map { pmh_fluid_param(renderer, $0.id) }
                for knob in FluidTuner.knobs { if let v = FluidTuner.saved(mode: mode, knob: knob) { pmh_set_fluid_param(renderer, knob.id, v) } }
                for (which, value) in fluidOverrides { pmh_set_fluid_param(renderer, which, value) }
                let title = mode == 6 ? "Smoke" : mode == 5 ? "Ink" : mode == 4 ? "Liquid cursor" : "Fluid cursor"
                // Liquid cursor's voice dust and Smoke's puffs answer a threshold
                // of their own (`pmh_set_voice_threshold`, the tuner's *Effect
                // threshold*), on top of the global gate every effect hears
                // through `VoicePrep`.
                let voiceKey = mode == 4 ? "liquidCursor" : mode == 6 ? "smoke" : nil
                if let key = voiceKey { pmh_set_voice_threshold(renderer, FluidTuner.threshold(key)) }
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    let hook = voiceKey.map { key in
                        FluidTuner.VoiceHook(key: key) { [weak self] t in self?.setVoiceThreshold(t) }
                    }
                    // A second fluid (the corner's dust) leaves the sliders to the pointer's.
                    guard self.tunes else { return }
                    FluidTuner.shared.attach(self, mode: mode, title: title, defaults: defaults, voice: hook)
                }
            }
            if let p = lastPointer { pmh_set_pointer(renderer, Float(p.x * Self.renderScale), Float(p.y * Self.renderScale)) }
            Log.info("◯ projectM \(preset.number): \(preset.pureFluid ? "pure fluid" : preset.fluid ? "fluid" : "trail") on a \(w)×\(h)px canvas, τ \(o.trail) s, lag \(o.lag) s")
        }
        let text = Self.amend(milk, rot: o.rot, pinCenter: o.pin)
        if pmh_load_preset(renderer, text, &err, 512) != 0 {
            fail("projectM refused preset \(preset.number) (\(file.lastPathComponent)): \(String(cString: err))"); return false
        }
        // The mask's radii as fractions of the square's side — `halo.html`'s
        // three cases: to the canvas edge, a fraction of the screen's width, or
        // the screen's own ellipse.
        var rx: CGFloat = 0.5, ry: CGFloat = 0.5
        if o.fadeAtEdge { rx = 0.5; ry = 0.5 }
        else if let f = o.fadeRadius { rx = screen.width * f / side; ry = rx }
        else { rx = screen.width / 2 / side; ry = screen.height / 2 / side }
        let gain = o.gain * (Self.gainScale[preset.number] ?? 1)
        pmh_set_mask(renderer, preset.fade, Float(rx), Float(ry), Float(o.floor), Float(gain), Float(o.start),
                     Float(preset.hole), Float(preset.peak), Float(preset.core), Float(preset.tailTop))
        pmh_set_invert(renderer, Float(preset.invert))
        pmh_set_zoom(renderer, Float(preset.zoom), 1)
        Log.info("◯ projectM \(preset.number): \(file.lastPathComponent) at \(px)px (\(Self.renderScale)× of \(Int(side))pt), gain \(o.gain) × \(Self.gainScale[preset.number] ?? 1) = \(gain), rot ×\(o.rot)\(o.pin ? ", centre pinned" : "") \(CaretHalo.sinceStyleChange)")
        return true
    }

    /// **App Nap opreste ceasul cadrelor, si el se vede exact asa cum l-a descris
    /// Victor** (2026-09-22: *"lagul apare pe la jumatatea animatiei, si se
    /// amelioreaza daca mut mouse-ul"*). macOS coaleseaza temporizatoarele unui
    /// proces fara input de la utilizator si il pune in App Nap dupa cateva
    /// secunde; `DispatchSource` cu `leeway` intra direct sub topor, iar orice
    /// miscare de mouse il trezeste. Masurat inainte: 46–118 cadre pe aceeasi
    /// fereastra de 5 s, adica 9–24 fps in loc de 30, la fel in release si in debug
    /// si la fel pe ambele marimi de panza — ceea ce exclude si compute-ul, si
    /// optimizarea. `beginActivity` e felul documentat de a spune „nu ma adormi".
    private var activity: NSObjectProtocol?

    func start() {
        guard !failed else { return }
        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
                reason: "halo frame loop")
        }
        let fresh = !configured
        if fresh {
            configured = true
            guard configure() else { return }
        }
        // A ring raised again starts its trail clean, at the pointer — not with
        // the smear of the last sentence, nor gliding in from where it ended.
        if !fresh, trail, let r = renderer { renderQueue.async { pmh_reset_trail(r) } }
        // …and whole again: a flight shrank it to a fifth on the same panel
        // (`RewindTimeline.flightScale`), and nothing rebuilds it after.
        if !fresh, let r = renderer { let z = Float(preset.zoom); renderQueue.async { pmh_set_zoom(r, z, 1) } }
        starts += 1
        if !fresh, !trail, prerollSeconds > 0 || centreFadeSeconds > 0 {
            // **Nothing of the last sentence's last frame stands on screen.** The
            // layer still holds it — for Tunnel that is the quiet at the end of
            // the sentence, the waveform's clean ring in the middle — and it
            // would be shown from `orderFront` until the first new frame. The
            // first new frame is the pre-rolled one, centre faded.
            CATransaction.begin(); CATransaction.setDisableActions(true)
            picture.contents = nil
            CATransaction.commit()
            renderQueue.async { [weak self] in
                guard let self = self else { return }
                self.preroll(seconds: self.prerollSeconds, why: "pre-rolled")
                self.visibleFrame = self.totalFrames
                self.visibleWall = CFAbsoluteTimeGetCurrent()
                self.visibleFading = false
                self.centreFading = true
            }
        } else if fresh {
            renderQueue.async { [weak self] in self?.visibleFrame = -1; self?.centreFading = false }
        } else {
            renderQueue.async { [weak self] in
                guard let self = self else { return }
                self.centreFading = false
                self.visibleFrame = self.totalFrames
                self.visibleWall = CFAbsoluteTimeGetCurrent()
                self.visibleFading = false
            }
        }
        startTimer()
        if !fresh { onVisible?(); return }
        picture.opacity = 0
        let warmup = preset.warmup ?? Self.warmup
        if preset.burstWarmup {
            // The warm-up's frames at once, off screen — see `Preset.burstWarmup`.
            renderQueue.async { [weak self] in
                guard let self = self else { return }
                self.preroll(seconds: warmup, why: "the warm-up in one burst")
                DispatchQueue.main.async { [weak self] in self?.reveal() }
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + warmup) { [weak self] in self?.reveal() }
    }

    /// A fresh engine's picture, out of its warm-up: shown over 0.25 s.
    private func reveal() {
        self.renderQueue.async { [weak self] in
            guard let self = self else { return }
            self.visibleFrame = self.totalFrames
            self.visibleWall = CFAbsoluteTimeGetCurrent()
            self.visibleFading = true
        }
        CATransaction.begin()
        let fade = CABasicAnimation(keyPath: "opacity"); fade.fromValue = 0; fade.toValue = 1; fade.duration = 0.25
        self.picture.add(fade, forKey: "fadeIn"); self.picture.opacity = 1
        CATransaction.commit()
        Log.info("◯ projectM \(self.preset.number): fading in after the warm-up \(CaretHalo.sinceStyleChange)")
        self.onVisible?()
    }

    // MARK: Opening on a picture already in flow (2026-09-26)

    /// How many ring-ups this engine has had — the shoot's file names.
    private var starts = 0
    /// `totalFrames` when the picture became visible — at `start` on a reused
    /// engine, at the end of the warm-up on a fresh one; −1 while hidden. Read
    /// and written on the render queue only.
    private var visibleFrame = -1
    private var visibleWall: CFAbsoluteTime = 0
    /// The fresh path's layer fade (0.25 s, linear) is on top of what the shoot
    /// reads back; the shoot writes it into the file name.
    private var visibleFading = false
    /// Only a reused engine fades its centre in; a fresh one comes up whole
    /// out of its warm-up under the layer's own fade, as it always did.
    private var centreFading = false
    /// RMS of the loudest window fed to the engine during the last ring, after
    /// every gain — 0 until a voice arrives. Render queue only; the pre-roll
    /// spends it and starts the count again.
    private var voicedRms: Float = 0

    static let prerollOverride = ProcessInfo.processInfo.environment["WT_PM_PREROLL"].flatMap(Double.init)
    static let centreFadeOverride = ProcessInfo.processInfo.environment["WT_PM_CENTRE_FADE"].flatMap(Double.init)
    private var prerollSeconds: Double { Self.prerollOverride ?? preset.preroll }
    private var centreFadeSeconds: Double { Self.centreFadeOverride ?? preset.centreFade }
    private var fps: Int { haloFrameCap > 0 ? haloFrameCap : 60 }

    /// **The frames nobody sees, run before the first one somebody does.**
    ///
    /// Victor, 2026-09-26: *"Tunelul pleacă ca o linie inițială, care apoi curge
    /// și se mărește. În loc să văd linia, vreau să văd urmele lungi deja
    /// construite, ca și cum ar fi trecut 100–200 ms."* A ring raised again on
    /// the same engine picked up from the frozen last frame of the sentence
    /// before — near-empty — and the seed's noise then drew the waveform as a
    /// thin clean circle at frame 2–3 that thickened into the tunnel over the
    /// next ten (`WT_PM_SHOOT_FIRST` + `WT_HALO_DEMO_REPEAT`, the captures in
    /// the journal entry of that day). So `preroll` seconds of frames are
    /// rendered here, on the render queue, off screen, on the coloured noise
    /// `CaretHalo.seeded` opens every ring with; the warp carries the waveform
    /// outward once per frame, and after six of them the trails are built.
    ///
    /// **Cost, measured and logged**: one engine frame each — 5–15 ms for six
    /// at 1118 px, under the 33 ms of one frame at 30 fps — spent on the render
    /// queue before the first visible frame. The fresh path has the 1.5 s
    /// warm-up for this already and is left alone — except a `burstWarmup`
    /// preset, whose warm-up is this, run on a fresh engine (trail included:
    /// the trail's τ forgets the burst's stamps within a frame).
    private func preroll(seconds: Double, why: String) {
        guard let r = renderer, !failed, !trail || preset.burstWarmup else { return }
        let n = Int((seconds * Double(fps)).rounded())
        guard n > 0 else { return }
        let t0 = CFAbsoluteTimeGetCurrent()
        let per = Self.sampleRate / max(1, fps) + 16
        // The key pass runs too (it is part of `pmh_render`); with the centre at
        // 0, nothing it writes could show the line even if a compositor pass
        // caught one of these surfaces.
        let band = preset.centreBand
        if !trail { pmh_set_centre(r, centreFadeSeconds > 0 ? 0 : 1, Float(band.lowerBound), Float(band.upperBound)) }
        // **Its loudness is the last voice's, not the seed's alone** (measured
        // 2026-09-26): the engine judges a sound against what it has been
        // hearing, so after four seconds of lifted speech the seed's level is
        // near-silence to it — the pre-rolled frames came out black and the ring
        // still opened on the line five frames later. At the seed's level or the
        // loudest window of the last ring, whichever is louder, the flow is there
        // either way (the LAST voiced window was tried first: it is usually the
        // soft end of a sentence, and gave the same thin ring).
        let seedGain = 0.086 * 3 * Float(preset.audioGain) * Self.audioGain
        var noise = [Float](repeating: 0, count: per * n)
        var phase: Float = 0
        for i in noise.indices {
            phase += 0.35 * (Float.random(in: -1...1) - phase)
            noise[i] = phase
        }
        var sum: Float = 0
        for v in noise { sum += v * v }
        let rawRms = max(1e-6, (sum / Float(noise.count)).squareRoot())
        let k = max(seedGain, voicedRms / rawRms)
        voicedRms = 0
        for i in noise.indices { noise[i] = min(max(noise[i] * k, -1), 1) }
        for f in 0..<n {
            let window = Array(noise[(f * per)..<((f + 1) * per)])
            window.withUnsafeBufferPointer { pmh_add_pcm(r, $0.baseAddress, UInt32(per), Self.resample ? Int32(Self.sampleRate) : 44100) }
            _ = pmh_render(r)
        }
        let ms = (CFAbsoluteTimeGetCurrent() - t0) * 1000
        Log.info(String(format: "◯ projectM %d: %@ — %d frames (%.0f ms of flow, noise at rms %.3f) in %.1f ms — %@ one frame (%.1f ms)",
                        preset.number, why, n, Double(n) * 1000 / Double(fps), rawRms * k, ms,
                        ms <= 1000 / Double(fps) ? "under" : "OVER", 1000 / Double(fps)))
    }

    /// The centre's share this frame: 0 while hidden, then a smoothstep to 1
    /// over `centreFade` seconds of frames from the first visible one. Counted
    /// in frames, like the pre-roll, so it does not depend on the clock.
    private func centreAmount() -> Float {
        let secs = centreFadeSeconds
        guard secs > 0, centreFading, visibleFrame >= 0 else { return 1 }
        let u = min(1, max(0, Double(totalFrames + 1 - visibleFrame) / (secs * Double(fps))))
        return Float(u * u * (3 - 2 * u))
    }

    static let shootFirst = ProcessInfo.processInfo.environment["WT_PM_SHOOT_FIRST"]

    /// `WT_PM_SHOOT_FIRST=<dir/name>`: the first 12 frames after the picture
    /// becomes visible, and the one 1 s after the first, for every ring-up —
    /// `<name>-s<start>-f<frame>-a<layer opacity>.png`, the engine's keyed output
    /// read back (the layer fade of a fresh engine is not in the pixels; its
    /// value is in the name).
    private func shootFirstFrames() {
        guard let base = Self.shootFirst, visibleFrame >= 0 else { return }
        let k = totalFrames - visibleFrame
        guard (1...12).contains(k) || k == fps + 1, let img = snapshot() else { return }
        let alpha = visibleFading ? min(1, (CFAbsoluteTimeGetCurrent() - visibleWall) / 0.25) : 1
        let path = String(format: "%@-s%d-f%02d-a%.2f.png", base, starts, k, alpha)
        if let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            _ = CGImageDestinationFinalize(dest)
        }
    }

    func stop() {
        stopTimer()
        if let a = activity { ProcessInfo.processInfo.endActivity(a); activity = nil }
    }

    /// The tuner's *Voice threshold* moved: into the engine before its next frame.
    func setVoiceThreshold(_ t: Float) {
        guard let r = renderer else { return }
        renderQueue.async { pmh_set_voice_threshold(r, t) }
    }

    /// A slider moved (`FluidTuner`): into the engine before its next frame.
    func setFluid(_ which: Int32, _ value: Float) {
        guard let r = renderer else { return }
        renderQueue.async { pmh_set_fluid_param(r, which, value) }
    }
    /// A knob as the engine holds it now (waits for the frame in flight).
    func fluid(_ which: Int32) -> Float? {
        guard let r = renderer else { return nil }
        return renderQueue.sync { pmh_fluid_param(r, which) }
    }

    /// The square follows the pointer as a window; nothing to tell the engine —
    /// unless it leaves a trail, in which case the panel is the screen and the
    /// pointer (points, y down from its top) is where the next stamp goes.
    func center(_ p: CGPoint) {
        guard trail else { return }
        lastPointer = p
        guard let r = renderer else { return }
        let s = Self.renderScale, x = Float(p.x * s), y = Float(p.y * s)
        renderQueue.async { pmh_set_pointer(r, x, y) }
    }
    func approach(scale: CGFloat, alpha: CGFloat) {
        guard let r = renderer else { return }
        let z = Float(preset.zoom * scale), a = Float(alpha)
        renderQueue.async { pmh_set_zoom(r, z, a) }
    }

    /// **The pointer as last handed in, kept for a renderer that did not exist
    /// yet.** The halo aims itself once when it shows and then only when the
    /// mouse moves, so a call that lands before `configure` was lost for good —
    /// and with the hand off the mouse (dictating at the caret) the fluid never
    /// learnt where the pointer was: Smoke's voice puffs had nowhere to come out
    /// of (2026-09-23, `havePointer` 0 through a whole demo).
    private var lastPointer: CGPoint?

    /// The microphone's last 2048 samples at 16 kHz, thirty times a second: the
    /// newest 1/30 s of them go to the engine (resampled to 44.1 kHz in the glue).
    func feed(_ samples: [Float]) {
        guard let r = renderer else { return }
        // Pushed on the render queue, behind whatever frame is in flight: the
        // engine's PCM ring is not written from two threads.
        let fresh = min(samples.count, Self.sampleRate / max(1, haloFrameCap > 0 ? haloFrameCap : 30) + 16)
        var tail = Array(samples.suffix(fresh))
        // Vocea pregătită ÎNAINTE de câștigul global, ca `WT_PM_AUDIO_GAIN` să
        // rămână ce a fost — potrivirea cu ruta web — și nu un al doilea volum
        // peste compresor. Pe `.direct` (implicit) nu atinge nimic.
        VoicePrep.shared.process(&tail)
        // **Cat de tare aude ACEST preset.** Linia care decide forma lui Tunnel e
        // chiar forma de unda: cu semnalul la maximum se indoaie in trifoi, cu
        // adancituri care intra in centru (Victor, 2026-09-22: *"inainte era prea
        // «inerta», acum e un pic prea «activa» ... ocupa prea mult din centrul
        // formei"*). Nu e o problema de luminozitate (`gain`) si nici de rotatie
        // (`rot`) — e amplitudinea semnalului, si ea se dozeaza per preset.
        let a = preset.audioGain
        if a != 1 { for i in tail.indices { tail[i] *= Float(a) } }
        if Self.audioGain != 1 { for i in tail.indices { tail[i] *= Self.audioGain } }
        // Resampled to 44.1 kHz in the glue (see `resample`): the engine reads
        // its beat bands off spectrum bins and assumes that rate.
        renderQueue.async { [weak self] in
            tail.withUnsafeBufferPointer { pmh_add_pcm(r, $0.baseAddress, UInt32(tail.count), Self.resample ? Int32(Self.sampleRate) : 44100) }
            // The level the engine last heard a voice at — the pre-roll speaks
            // at it (see `preroll`).
            guard let self = self, self.prerollSeconds > 0, !tail.isEmpty else { return }
            var sum: Float = 0
            for v in tail { sum += v * v }
            let rms = (sum / Float(tail.count)).squareRoot()
            if rms > 0.02 { self.voicedRms = max(self.voicedRms, rms) }
        }
    }

    // MARK: The frame loop

    /// **The clock is `.strict`, and without that flag it runs at a third of the
    /// rate asked for** (2026-09-22). A plain `DispatchSource` timer is a
    /// *coalescing* timer: the kernel is free to slide every fire into whatever
    /// wake-up window it is already planning, and on this Mac it slides them
    /// into roughly one in three. Measured on a 40-line program with nothing in
    /// it but this timer — no halo, no GL, no App Nap to blame, and the handler
    /// burning a fixed number of milliseconds so the cost is a constant:
    ///
    /// | handler | plain timer | `.strict` | `asyncAfter` on a grid |
    /// |---|---|---|---|
    /// | 0 ms | **9.2 fps**, 110.0 ms | 29.3 fps, 34.2 ms | 30.3 fps, 32.9 ms |
    /// | 12 ms | **9.5 fps**, 105.0 ms | 28.7 fps, 35.4 ms | 29.8 fps, 33.4 ms |
    /// | 20 ms | **9.2 fps**, 109.6 ms | 27.7 fps, 36.1 ms | 29.8 fps, 32.8 ms |
    ///
    /// The rate does not depend on the handler at all, which is what says the
    /// work was never the problem: the frame that was measured taking 4–8 ms
    /// then waited 80 ms for its turn on an *empty* queue. `leeway` is the knob
    /// that reads as though it controlled this and does not — at
    /// `.nanoseconds(0)` the plain timer measured *worse* (9.8 fps), because
    /// leeway bounds the slide a coalescing timer is asked for and `.strict` is
    /// the only thing that says do not coalesce at all. It is documented as
    /// costing power, which is the whole trade: this clock runs only while the
    /// ring is up, and `stop()` cancels it.
    ///
    /// This is also the real answer to the App Nap note above — `beginActivity`
    /// changed nothing because the app was never asleep.
    private func startTimer() {
        stopTimer()
        let interval = 1.0 / Double(haloFrameCap > 0 ? haloFrameCap : 60)
        let t = DispatchSource.makeTimerSource(flags: .strict, queue: renderQueue)
        t.schedule(deadline: .now(), repeating: interval, leeway: .nanoseconds(0))
        t.setEventHandler { [weak self] in self?.frame() }
        t.resume()
        timer = t
    }
    private func stopTimer() { timer?.cancel(); timer = nil }

    /// One frame, on the render queue: the engine and the key pass, the
    /// surface's seed bumped, the layer told on the main thread.
    private func frame() {
        let entered = CFAbsoluteTimeGetCurrent()
        if lastFrameAt > 0 { gapMs += (entered - lastFrameAt) * 1000 }
        lastFrameAt = entered
        defer { insideMs += (CFAbsoluteTimeGetCurrent() - entered) * 1000 }
        guard let r = renderer, !failed else { return }
        // `WT_PM_ORBIT=1`: a trail's stamp driven along a figure-eight across
        // the screen instead of by the pointer — the only way to capture a trail
        // (`WT_PM_SHOOT`) without taking the mouse.
        if trail, Self.orbit {
            var t = Double(totalFrames) / Double(haloFrameCap > 0 ? haloFrameCap : 60)
            // `WT_PM_ORBIT=bursts`: moving for 1.5 s, still for 1.5 s — a hand, not a motor
            if ProcessInfo.processInfo.environment["WT_PM_ORBIT"] == "bursts" {
                let cycle = floor(t / 3), inCycle = t - cycle * 3
                t = cycle * 1.5 + min(inCycle, 1.5)
            }
            // `WT_PM_ORBIT=fast`: four times the pace — a flick, ~2 screen widths
            // a second, the sweep that left beads (2026-12-02)
            if ProcessInfo.processInfo.environment["WT_PM_ORBIT"] == "fast" { t *= 4 }
            let w = Double(screen.width * Self.renderScale), h = Double(screen.height * Self.renderScale)
            pmh_set_pointer(r, Float(w / 2 + w * 0.32 * sin(t * 1.3)), Float(h / 2 + h * 0.3 * sin(t * 2.6)))
        }
        if !trail { let band = preset.centreBand; pmh_set_centre(r, centreAmount(), Float(band.lowerBound), Float(band.upperBound)) }
        // A CF object out of a C function comes back `Unmanaged`; handed to
        // `contents` as it is, the layer shows nothing and says nothing.
        guard let surface = pmh_render(r)?.takeUnretainedValue() else {
            DispatchQueue.main.async { [weak self] in self?.fail("a GL error in the keying pass") }
            return
        }
        // **CA does not see a GPU write.** It reads an IOSurface's *seed*, which
        // only a CPU lock bumps, and the object alternates between two surfaces
        // it has already seen — so without one of these it keeps showing the
        // first frame each surface ever held (measured: a dark disc at alpha
        // ≤ 20 on screen while the readback was bright). `WT_PM_SYNC=nil`
        // clears the contents first; the default bumps the seed with an empty lock.
        if Self.syncMode != "nil" { IOSurfaceLock(surface, [], nil); IOSurfaceUnlock(surface, [], nil) }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            CATransaction.begin(); CATransaction.setDisableActions(true)
            if Self.syncMode == "nil" { self.picture.contents = nil }
            self.picture.contents = surface
            CATransaction.commit()
        }
        frames += 1
        totalFrames += 1
        if Self.shootFirst != nil { shootFirstFrames() }
        if ProcessInfo.processInfo.environment["WT_PM_DEBUG_ALPHA"] != nil, totalFrames == 60 || totalFrames == 100 { pmh_debug_alpha(r) }
        engineMs += pmh_last_engine_ms(r); keyMs += pmh_last_key_ms(r)
        // `WT_PM_SHOOT=<dir/name>` writes the frame at every whole second from 3
        // to 8 s (by frame count at the cap) read back from the surface — the
        // engine's output with nothing of the screen in it — as `<dir/name>-3s.png`…
        let fps = haloFrameCap > 0 ? haloFrameCap : 60
        if totalFrames % fps == 0, (3...8).contains(totalFrames / fps), let base = ProcessInfo.processInfo.environment["WT_PM_SHOOT"], let img = snapshot() {
            let path = "\(base)-\(totalFrames / fps)s.png"
            if let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, img, nil)
                Log.info("◯ projectM \(preset.number): frame \(totalFrames) written to \(path): \(CGImageDestinationFinalize(dest))")
            }
        }
        if Self.stats, CFAbsoluteTimeGetCurrent() - statAt > 5, frames > 0 {
            Log.info(String(format: "◯ projectM %d: %d frames, %.1f fps, %.1f ms between frames of which %.1f ms inside, engine %.2f ms + key %.2f ms a frame (CPU submit%@), %u GL errors left by the engine",
                            preset.number, frames, Double(frames) / max(0.001, CFAbsoluteTimeGetCurrent() - statAt),
                            gapMs / Double(frames), insideMs / Double(frames),
                            engineMs / Double(frames), keyMs / Double(frames),
                            ProcessInfo.processInfo.environment["WT_PM_FINISH"] != nil ? " + GPU finish" : "", pmh_engine_gl_errors(r)))
            frames = 0; engineMs = 0; keyMs = 0; gapMs = 0; insideMs = 0; statAt = CFAbsoluteTimeGetCurrent()
        }
    }
    static let stats = ProcessInfo.processInfo.environment["WT_PM_STATS"] != nil

    /// **Which OpenGL draws, said once a launch** (2026-11-22). A virtual machine
    /// has no accelerated renderer; `pmh_create` then takes Apple's software one
    /// instead of failing into the film — slower, so a slow halo there has its
    /// reason in the log.
    private static var saidRenderer = false
    private static func sayRendererOnce(software: Bool) {
        guard !saidRenderer else { return }
        saidRenderer = true
        Log.info(software
            ? "◯ projectM: no accelerated OpenGL here (a virtual machine?) — drawing on Apple's software renderer; the same picture, slower (WT_PM_SCALE=1 keeps it fluid)"
            : "◯ projectM: drawing on the accelerated OpenGL renderer")
    }
    static let orbit = ProcessInfo.processInfo.environment["WT_PM_ORBIT"] != nil
    static let syncMode = ProcessInfo.processInfo.environment["WT_PM_SYNC"] ?? "seed"

    /// **The last frame as an image**, read back from the surface — for the
    /// captures in `docs/projectm/` and for tests. Nil before the first frame.
    func snapshot() -> CGImage? {
        guard let r = renderer else { return nil }
        // From the render queue (the shoot) or from main with the queue drained.
        var w32: Int32 = 0, h32: Int32 = 0
        pmh_output_size(r, &w32, &h32)
        let w = Int(w32), h = Int(h32)
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        guard pmh_read_pixels(r, &buf) == 0 else { return nil }
        let data = Data(buf)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    private func fail(_ why: String) {
        guard !failed else { return }
        failed = true
        stopTimer()
        Log.error("◯ projectM: \(why) — falling back to the film")
        onFailure?(why)
    }
}

/// **Which engine draws a preset**: the web route (`MilkDropHalo`, butterchurn
/// in a `WKWebView`) or the native one (`ProjectMHalo`). `WT_HALO_ENGINE=native`
/// for a run, the `haloEngine` default otherwise.
///
/// **Native when nothing is saved** (2026-11-22; web until then, *"until the
/// native one is judged"*). The dust every prompt wears (`HaloStyle.smoke`, a
/// trail) is drawn by the native engine alone, so on a fresh install — the lab
/// VM the teaser was filmed in — `smoke.isAvailable` was false, the prompt fell
/// to its destination's preset and that to the film: Victor saw *"cercul de
/// fulgere"* where his own Mac, with `haloEngine = native` saved,
/// shows dust. *"Default trebuie să fie dust … ia setările actuale din aplicația
/// reală … și setează-le ca default-uri."* `defaults write … haloEngine web` is
/// still the escape hatch.
enum HaloEngine: String {
    case web, native
    static let defaultsKey = "haloEngine"
    static var current: HaloEngine {
        if let name = ProcessInfo.processInfo.environment["WT_HALO_ENGINE"], let e = HaloEngine(rawValue: name) { return e }
        if let name = UserDefaults.standard.string(forKey: defaultsKey), let e = HaloEngine(rawValue: name) { return e }
        return unset
    }
    /// What an unset preference reads as — pinned by `FreshInstallLookTests`.
    static let unset: HaloEngine = .native
}
