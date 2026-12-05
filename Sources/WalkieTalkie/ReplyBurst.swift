import AppKit

/// **🔼 → over the reply pop-up: it dissolves to the right** (2026-10-09, Victor:
/// *"that panel should swipe to right, fade out, and then in the same time turn
/// into pieces … something to suggest that I took my focus and send it to it"*,
/// then, over the first build's 9-column burst: *"I don't want to make it an
/// explosion, more of a dissolve effect, in smaller pieces"*). The pop-up's
/// picture is cut into ~`grain`-point grains; each, at its own moment — the
/// left edge first, with a random scatter — drifts a little right and up while
/// it shrinks and fades. `seconds` long, then gone.
///
/// Driven by a timer through `apply(_:)`, like `ReplyPanel.zoom`, so a test can
/// stop it at any moment and render it (`REPLY_BURST_PNG=<dir> swift test
/// --filter ReplyBurstTests`). `sharingType = .none` and mouse-transparent, like
/// the pop-up it replaces.
///
/// **☠️ blows it up** (2026-10-14, Victor: *"when I click on the skull to kill a
/// session … the dialogue should explode … breaking down into pieces and
/// exploding out"*) — `.explode(from:)`: the picture cracks into ~`shard`-point
/// triangles on a jittered grid, a flash goes off at the skull, and each shard,
/// as the blast front reaches it, flies away from the skull — the nearest
/// fastest, each a little off its ray — spinning, slowed by air, pulled down, fading over the
/// last half of `blastSeconds`.
///
/// **🔼 → over a ⚡ answer: question marks over it as it goes** (2026-10-22,
/// Victor: *"dacă apăs din nou … semnul de follow-up questions, fac gestul, să
/// apară semne de întrebare peste acest dialog pe măsură ce el dispare. Simt că
/// fac gestul de tras în dreapta"*) — `.questions`: the same grains drifting
/// right, and over them `marks` ❓, each popping up at its own moment (a small
/// overshoot), then riding right and up with the grains, fading, `askSeconds`.
///
/// **The ❓ are the left edge's, and the pop-up turns into them** (2026-12-03, Victor:
/// *"nu niște semne de întrebare roșii, ci același semn al întrebării … din efectul de
/// edge din partea stângă … să se transforme panelul în semne de întrebare, cumva să se
/// dizolve în semne de întrebare"*): the red emoji is gone. The grains shrink where they
/// are while dots in the edge's palette leave from them and gather into question marks
/// drawn like `EdgeDustV7`'s (`v7_qmark`, its five cuts, upright), which drift right and
/// lose their dots one by one, as the edge's marks do.
///
/// **A session's pop-up goes in TV snow** (2026-12-03, Victor: *"panelul să dispară într-un
/// efect de dizolvare … purici albi și negri, ca un televizor vechi când pierde semnalul
/// … să meargă cu sunetul de inițierea unei noi conversații bound"*) — `.snow`: the
/// picture tears in horizontal lines, snow comes up over it, flickers and goes, ~0.65 s —
/// the length of the bound start's radio squelch as it was then (0.15 s silence + 0.26 s
/// hiss). Since 2026-12-05 the bound start is the two beeps alone (`StartChime.boundFile`,
/// 0.32 s), so the snow now outlasts it.
final class ReplyBurst {
    enum Style {
        /// 🔼 →: grains drift off to the right.
        case dissolve
        /// ☠️: shards blown out from this point (pop-up points, bottom-left origin).
        case explode(from: CGPoint)
        /// 🔼 → over a ⚡ answer (a follow-up): the pop-up turns into the edge's question marks.
        case questions
        /// 🔼 → over a session's pop-up (an answer to the agent): an old TV losing its signal.
        case snow
    }

    static let seconds = 0.75
    static let blastSeconds = 0.9
    static let askSeconds = 1.45
    static let snowSeconds = 0.65
    /// How far a torn line of `.snow` slides sideways, at most (points).
    static let tear: CGFloat = 16
    /// Room round the pop-up for the question marks' drift.
    static let askRoom: CGFloat = 50, askReach: CGFloat = 140
    /// Room round the pop-up for the shards' flight.
    static let blastSide: CGFloat = 520, blastTop: CGFloat = 320, blastBottom: CGFloat = 720
    /// A shard's cell side, in points — larger on a large pop-up (≤ ~90 cells).
    static let shard: CGFloat = 30
    /// How far right a grain drifts.
    static let reach: CGFloat = 70
    /// Room above and below for the grains' drift.
    static let spread: CGFloat = 30
    /// A grain's side, in points — larger on a large pop-up (≤ ~`maxGrains`).
    static let grain: CGFloat = 8
    /// **The dissolve's ceiling** (2026-11-25, found by the Fable review): one
    /// layer per grain, every one moved from a 120 Hz timer on main — a pop-up
    /// wheel-zoomed to the whole screen was 14-29 k layers, a hang where a
    /// dissolve should be. Past this many 8 pt grains the grain grows instead.
    static let maxGrains = 6000

    /// Columns and rows of grains over a pop-up of `panel` points: 8 pt each
    /// up to `maxGrains`, coarser beyond — the count stays about the ceiling.
    static func grains(for panel: CGSize) -> (cols: Int, rows: Int) {
        let side = max(grain, (panel.width * panel.height / CGFloat(maxGrains)).squareRoot())
        return (max(1, Int((panel.width / side).rounded())), max(1, Int((panel.height / side).rounded())))
    }

    private struct Tile {
        let layer: CALayer
        let dx: CGFloat, dy: CGFloat, spin: CGFloat
        /// When it starts: the left edge first, then a scatter.
        let delay: Double
        /// How long it takes to go.
        let span: Double
    }

    /// A shard of the blast: its launch velocity (pt/s) and spin (rad/s).
    private struct Shard {
        let layer: CALayer
        let vx: CGFloat, vy: CGFloat, spin: CGFloat
        /// When the blast front reaches it.
        let delay: Double
    }

    let host: CALayer
    let size: CGSize
    /// Where the pop-up's bottom-left sits inside `host`.
    let inset: CGPoint
    let style: Style
    private var tiles: [Tile] = []
    private var shards: [Shard] = []
    private var flash: CALayer?
    /// A dot of a question mark: it leaves a grain of the pop-up (`from`, host
    /// points), lands on its mark (`to`) and rides with it, then drops out.
    private struct Dot {
        let layer: CALayer
        let from: CGPoint, to: CGPoint
        /// Which mark it belongs to (`drift`).
        let mark: Int
        /// The sideways bow of its flight, points.
        let bend: CGFloat
        let leave: Double, land: Double, drop: Double
        let twinkle: Double, phase: Double
        let alpha: Float
    }
    private var dots: [Dot] = []
    /// Each mark's ride once formed: how far right and up, its bob's phase.
    private var drift: [(dx: CGFloat, dy: CGFloat, phase: Double)] = []
    /// `.snow`: the picture in horizontal lines, the snow over it, its frames.
    private var lines: [CALayer] = []
    private var snowLayer: CALayer?
    private var snowFrames: [CGImage] = []
    private var lineSeed: UInt64 = 0
    private static let lag = 0.3

    /// `image` is the pop-up at `scale` pixels per point; `panel` its size in points.
    init(image: CGImage, scale: CGFloat, panel: CGSize, style: Style = .dissolve, seed: UInt64 = 0x5eed) {
        self.style = style
        if case .explode(let o) = style {
            inset = CGPoint(x: Self.blastSide, y: Self.blastBottom)
            size = CGSize(width: panel.width + 2 * Self.blastSide, height: panel.height + Self.blastTop + Self.blastBottom)
            host = CALayer()
            host.frame = CGRect(origin: .zero, size: size)
            crack(image, scale: scale, panel: panel, from: o, seed: seed)
            return
        }
        if case .snow = style {
            inset = CGPoint(x: Self.tear, y: 0)
            size = CGSize(width: panel.width + 2 * Self.tear, height: panel.height)
            host = CALayer()
            host.frame = CGRect(origin: .zero, size: size)
            static_(image, scale: scale, panel: panel, seed: seed)
            return
        }
        let asking: Bool
        if case .questions = style { asking = true } else { asking = false }
        // The question marks need room to drift right and up; the plain dissolve its 70 pt.
        let room = asking ? Self.askRoom : Self.spread
        inset = CGPoint(x: 0, y: room)
        size = CGSize(width: panel.width + (asking ? Self.askReach : Self.reach + 80), height: panel.height + 2 * room)
        host = CALayer()
        host.frame = CGRect(origin: .zero, size: size)
        var rng = SplitMix(seed)
        let (cols, rows) = Self.grains(for: panel)
        let w = panel.width / CGFloat(cols), h = panel.height / CGFloat(rows)
        for r in 0..<rows {
            for c in 0..<cols {
                let fx = (CGFloat(c) + 0.5) / CGFloat(cols)        // 0 left … 1 right
                let fy = (CGFloat(r) + 0.5) / CGFloat(rows) - 0.5  // −½ bottom … ½ top
                let l = CALayer()
                // Whole pixels, no edge antialiasing: grains at fractional edges
                // drew a faint grid over the pop-up before it had moved.
                func px(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
                let x0 = px(CGFloat(c) * w), x1 = px(CGFloat(c + 1) * w)
                let y0 = px(CGFloat(r) * h), y1 = px(CGFloat(r + 1) * h)
                l.frame = CGRect(x: x0, y: inset.y + y0, width: x1 - x0, height: y1 - y0)
                l.edgeAntialiasingMask = []
                l.contents = image
                l.contentsScale = scale
                // Unit coordinates of the image, bottom-left origin like the layer.
                l.contentsRect = CGRect(x: CGFloat(c) / CGFloat(cols), y: CGFloat(r) / CGFloat(rows),
                                        width: 1 / CGFloat(cols), height: 1 / CGFloat(rows))
                l.contentsGravity = .resize
                l.actions = ["position": NSNull(), "transform": NSNull(), "opacity": NSNull(), "bounds": NSNull()]
                host.addSublayer(l)
                let delay = Self.lag * Double(fx) * 0.6 + Double(rng.range(0, CGFloat(Self.lag) * 0.4))
                // Asking, a grain shrinks about where it is: its picture goes into the dots.
                tiles.append(Tile(layer: l,
                                  dx: asking ? rng.range(6, 22) : Self.reach * rng.range(0.5, 1),
                                  dy: asking ? rng.range(-4, 8) : fy * Self.spread * 0.6 + rng.range(-12, 18),
                                  spin: rng.range(-0.5, 0.5),
                                  delay: delay,
                                  span: asking ? Double(rng.range(0.22, 0.32))
                                               : Double(rng.range(0.35, 0.45)) * Self.seconds / 0.75))
            }
        }
        if asking { gather(panel: panel, rng: &rng) }
    }

    /// The edge's five cuts of a question mark (`v7_mark`'s `cR`, `cHw`, `cOpen`): the
    /// hook's radius, the stroke's half-width, where the hook's free end stops.
    static let cuts: [(r: CGFloat, hw: CGFloat, open: CGFloat)] =
        [(15, 4.2, 2.97), (16.5, 5.8, 3.05), (14, 2.7, 2.9), (12.5, 3.6, 2.7), (17, 3.1, 3.3)]

    /// `v7_qmark` in Swift: the signed distance (glyph units, negative inside) to a
    /// question mark standing upright, the dot's foot near y = 0, ~68 tall.
    static func qmark(_ g: CGPoint, r: CGFloat, hw: CGFloat, open: CGFloat) -> CGFloat {
        let c = CGPoint(x: 0, y: 34 + r)
        let vx = g.x - c.x, vy = g.y - c.y
        let ang = atan2(vy, vx)
        let arc: CGFloat
        if ang >= -1.5708 && ang <= open { arc = abs(hypot(vx, vy) - r) }
        else { arc = min(hypot(g.x - (c.x + r * cos(open)), g.y - (c.y + r * sin(open))), hypot(g.x - c.x, g.y - (c.y - r))) }
        // The stem, from the hook's foot (0, 34) down to (0, 25).
        let sy = max(25, min(34, g.y))
        let stem = hypot(g.x, g.y - sy)
        let dot = hypot(g.x, g.y - 7) - hw * 1.1
        return min(min(arc, stem) - hw, dot)
    }

    /// The edge's palette (`v7_palette`): rose, amber, green, sky, violet, round a circle.
    static func palette(_ x: CGFloat) -> NSColor {
        let c: [(CGFloat, CGFloat, CGFloat)] = [(1, 0.40, 0.62), (1, 0.70, 0.28), (0.42, 0.92, 0.52), (0.36, 0.72, 1), (0.70, 0.48, 1)]
        let k = (x - floor(x)) * 5
        let i = min(4, Int(k)), a = c[i], b = c[(i + 1) % 5]
        var f = k - CGFloat(i)
        f = f * f * (3 - 2 * f)
        return NSColor(srgbRed: a.0 + (b.0 - a.0) * f, green: a.1 + (b.1 - a.1) * f, blue: a.2 + (b.2 - a.2) * f, alpha: 1)
    }

    /// How many marks a pop-up of `panel` turns into: one per ~140 pt, 2…7.
    static func markCount(for panel: CGSize) -> Int { max(2, min(7, Int((panel.width / 140).rounded()))) }

    /// **The pop-up gathers into question marks** (2026-12-03): `markCount` of them in a
    /// row across it, each in one of the edge's cuts, ~85 % of its height (64…170 pt).
    /// A dot every `pitch` points inside each stroke (a few loose ones round it, fainter,
    /// like the edge's dust), each leaving from a grain within ~70 pt of where it lands.
    private func gather(panel: CGSize, rng: inout SplitMix) {
        let n = Self.markCount(for: panel)
        let tall = max(64, min(170, panel.height * 0.85))
        var plans: [(cut: Int, sc: CGFloat, centre: CGPoint, hue: CGFloat)] = []
        for i in 0..<n {
            let cut = min(4, Int(rng.range(0, 5)))
            let k = Self.cuts[cut]
            let sc = tall * rng.range(0.85, 1.08) / (34 + 2 * k.r + k.hw)
            let x = (CGFloat(i) + 0.5 + rng.range(-0.15, 0.15)) / CGFloat(n) * panel.width
            plans.append((cut, sc, CGPoint(x: x, y: panel.height / 2 + rng.range(-8, 8)), rng.range(0, 1)))
            drift.append((dx: rng.range(35, 70), dy: rng.range(6, 22), phase: Double(rng.range(0, 6.28))))
        }
        // ~720 glyph units² of stroke in a mark: ≤ ~1600 dots in all, sparser on a big pop-up.
        let ink = plans.reduce(CGFloat(0)) { $0 + 720 * $1.sc * $1.sc }
        let pitch = max(3.0, (ink / 1600).squareRoot())
        let grow = (pitch / 3).squareRoot()
        for (m, p) in plans.enumerated() {
            let k = Self.cuts[p.cut]
            let top = 34 + 2 * k.r + k.hw
            let mid = (7 - 1.1 * k.hw + top) / 2
            let step = pitch / p.sc
            let half = k.r + k.hw + 3
            var gy = -4.0 as CGFloat
            while gy <= top + 3 {
                var gx = -half
                while gx <= half {
                    let g = CGPoint(x: gx + rng.range(-0.35, 0.35) * step, y: gy + rng.range(-0.35, 0.35) * step)
                    let sd = Self.qmark(g, r: k.r, hw: k.hw, open: k.open) * p.sc
                    gx += step
                    let loose = sd > 0.5
                    if loose && (sd > 9 || rng.range(0, 1) > 0.16) { continue }
                    let to = CGPoint(x: p.centre.x + g.x * p.sc, y: p.centre.y + (g.y - mid) * p.sc)
                    let a = rng.range(0, 2 * .pi), far = 70 * rng.range(0, 1).squareRoot()
                    let from = CGPoint(x: max(2, min(panel.width - 2, to.x + cos(a) * far)),
                                       y: max(2, min(panel.height - 2, to.y + sin(a) * far)))
                    let leave = Self.lag * 0.6 * Double(from.x / max(panel.width, 1)) + Double(rng.range(0, 0.15))
                    let land = leave + Double(rng.range(0.32, 0.5))
                    let side = rng.range(1.6, 3.4) * grow
                    let l = CALayer()
                    l.bounds = CGRect(x: 0, y: 0, width: side, height: side)
                    l.cornerRadius = side / 2
                    // Each mark its own hue, drifting a little up the glyph; some grains paler, as the edge's near its base.
                    let colour = Self.palette(p.hue + (g.y / top) * 0.18 + rng.range(-0.06, 0.06))
                    l.backgroundColor = colour.blended(withFraction: rng.range(0, 0.3), of: .white)?.cgColor ?? colour.cgColor
                    l.position = CGPoint(x: inset.x + from.x, y: inset.y + from.y)
                    l.opacity = 0
                    l.actions = ["position": NSNull(), "transform": NSNull(), "opacity": NSNull(), "bounds": NSNull()]
                    host.addSublayer(l)
                    dots.append(Dot(layer: l, from: l.position, to: CGPoint(x: inset.x + to.x, y: inset.y + to.y),
                                    mark: m, bend: rng.range(-14, 14), leave: leave, land: land,
                                    drop: Double(rng.range(CGFloat(max(land + 0.12, 0.8)), CGFloat(Self.askSeconds - 0.1))),
                                    twinkle: Double(rng.range(2.5, 7.5)), phase: Double(rng.range(0, 6.28)),
                                    alpha: loose ? 0.5 : 1))
                }
                gy += step
            }
        }
    }

    /// **`.snow`'s layers** (2026-12-03): the picture cut in lines ~6 pt tall (each
    /// tears sideways on its own), and over them one layer of snow whose picture is
    /// one of `snowFrames`, a new one every 1/30 s.
    private func static_(_ image: CGImage, scale: CGFloat, panel: CGSize, seed: UInt64) {
        lineSeed = seed
        let rows = max(4, Int((panel.height / 6).rounded()))
        let h = panel.height / CGFloat(rows)
        func px(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        for r in 0..<rows {
            let y0 = px(CGFloat(r) * h), y1 = px(CGFloat(r + 1) * h)
            let l = CALayer()
            l.frame = CGRect(x: inset.x, y: inset.y + y0, width: panel.width, height: y1 - y0)
            l.edgeAntialiasingMask = []
            l.contents = image
            l.contentsScale = scale
            l.contentsRect = CGRect(x: 0, y: CGFloat(r) / CGFloat(rows), width: 1, height: 1 / CGFloat(rows))
            l.contentsGravity = .resize
            l.actions = ["position": NSNull(), "transform": NSNull(), "opacity": NSNull(), "bounds": NSNull()]
            host.addSublayer(l)
            lines.append(l)
        }
        snowFrames = Self.snow(image, panel: panel, seed: seed)
        let s = CALayer()
        s.frame = CGRect(x: inset.x, y: inset.y, width: panel.width, height: panel.height)
        s.contents = snowFrames.first
        s.contentsGravity = .resize
        s.magnificationFilter = .nearest
        s.opacity = 0
        s.actions = ["contents": NSNull(), "transform": NSNull(), "opacity": NSNull()]
        host.addSublayer(s)
        snowLayer = s
    }

    /// TV snow in the pop-up's own outline (its alpha, rounded corners and all):
    /// `count` frames of fleas ~1.5 pt each (coarser past ~120 k of them), mostly
    /// black or white, each frame with a band or two brighter or darker across it,
    /// as a lost signal rolls.
    static func snow(_ image: CGImage, panel: CGSize, seed: UInt64, count: Int = 8) -> [CGImage] {
        let pitch = max(1.5, (panel.width * panel.height / 120_000).squareRoot())
        let w = max(1, Int(panel.width / pitch)), h = max(1, Int(panel.height / pitch))
        let space = CGColorSpaceCreateDeviceRGB(), info = CGImageAlphaInfo.premultipliedLast.rawValue
        var mask = [UInt8](repeating: 0, count: w * h * 4)
        let drawn: Bool = mask.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: space, bitmapInfo: info) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return [] }
        var rng = SplitMix(seed ^ 0x5a0f_5a0f)
        var out: [CGImage] = []
        for _ in 0..<count {
            var px = [UInt8](repeating: 0, count: w * h * 4)
            let bands = (0..<2).map { _ in (y: Int(rng.range(0, CGFloat(h))), half: Int(rng.range(1, CGFloat(max(2, h / 7)))),
                                            gain: rng.range(0.5, 1.4)) }
            for y in 0..<h {
                var gain: CGFloat = 1
                for b in bands where abs(y - b.y) <= b.half { gain = b.gain }
                for x in 0..<w {
                    let i = (y * w + x) * 4
                    let a = mask[i + 3]
                    guard a > 0 else { continue }
                    let r = rng.next()
                    let f = CGFloat(r >> 40) / CGFloat(1 << 24)               // 0…1
                    let v = min(1, ((r & 1) == 0 ? f * 0.22 : 0.7 + f * 0.3) * gain)
                    let c = UInt8(v * CGFloat(a))
                    px[i] = c; px[i + 1] = c; px[i + 2] = c; px[i + 3] = a
                }
            }
            let frame: CGImage? = px.withUnsafeMutableBytes { buf in
                CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                          space: space, bitmapInfo: info)?.makeImage()
            }
            if let frame { out.append(frame) }
        }
        return out
    }

    /// `.snow` at `u` ∈ 0…1 of `snowSeconds`: torn lines for ~0.2 s, the snow coming
    /// up over them from 0.03 s and full by 0.23 s, the lines gone under it by ~0.4 s,
    /// the snow flickering until it fades from 0.42 s to the end.
    private func tvAt(_ u: Double) {
        let now = u * Self.snowSeconds
        let tick = Int(now * 30)
        var rng = SplitMix(lineSeed &+ UInt64(tick) &* 0x9E37_79B9)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let amp = Self.tear * CGFloat(min(1, now / 0.22))
        var torn: CGFloat = 0
        for (i, l) in lines.enumerated() {
            var own = SplitMix(lineSeed &+ UInt64(i) &* 7919)
            let goes = 0.14 + Double(own.range(0, 0.22))
            // Lines tear in runs: a line mostly follows the one under it, now and then a new shift.
            if rng.range(0, 1) < 0.35 { torn = rng.range(0, 1) < 0.4 ? 0 : rng.range(-1, 1) * amp }
            l.transform = CATransform3DMakeTranslation(torn, 0, 0)
            l.opacity = u >= 1 ? 0 : Float(max(0, min(1, 1 - (now - goes) / 0.06)))
        }
        if let s = snowLayer, !snowFrames.isEmpty {
            s.contents = snowFrames[tick % snowFrames.count]
            let up = max(0, min(1, (now - 0.03) / 0.2))
            let down = 1 - max(0, min(1, (now - 0.42) / (Self.snowSeconds - 0.42)))
            let flicker = 0.82 + 0.18 * Double(rng.range(0, 1))
            s.opacity = u >= 1 ? 0 : Float(up * down * flicker)
            s.transform = CATransform3DMakeTranslation(rng.range(-1.5, 1.5), 0, 0)
        }
        CATransaction.commit()
    }

    /// Cracks the picture into triangles on a jittered grid — every shard its
    /// own small image, clipped (a layer mask is skipped by `render(in:)`, so a
    /// test could not look at it) and grown ½ pt round its centre so no seam
    /// shows before it moves.
    private func crack(_ image: CGImage, scale: CGFloat, panel: CGSize, from o: CGPoint, seed: UInt64) {
        var rng = SplitMix(seed)
        let side = max(Self.shard, (panel.width * panel.height / 90).squareRoot())
        let cols = max(1, Int((panel.width / side).rounded()))
        let rows = max(1, Int((panel.height / side).rounded()))
        let w = panel.width / CGFloat(cols), h = panel.height / CGFloat(rows)
        var grid = [[CGPoint]](repeating: [], count: rows + 1)
        for r in 0...rows {
            for c in 0...cols {
                let inner = c > 0 && c < cols && r > 0 && r < rows
                grid[r].append(CGPoint(x: CGFloat(c) * w + (inner ? rng.range(-0.35, 0.35) * w : 0),
                                       y: CGFloat(r) * h + (inner ? rng.range(-0.35, 0.35) * h : 0)))
            }
        }
        let reach = hypot(max(o.x, panel.width - o.x), max(o.y, panel.height - o.y))
        for r in 0..<rows {
            for c in 0..<cols {
                let a = grid[r][c], b = grid[r][c + 1], cc = grid[r + 1][c + 1], d = grid[r + 1][c]
                let tris = rng.range(0, 1) < 0.5 ? [[a, b, cc], [a, cc, d]] : [[a, b, d], [b, cc, d]]
                for tri in tris {
                    guard let l = shardLayer(tri, image: image, scale: scale, panel: panel) else { continue }
                    host.addSublayer(l)
                    let centre = CGPoint(x: (tri[0].x + tri[1].x + tri[2].x) / 3, y: (tri[0].y + tri[1].y + tri[2].y) / 3)
                    var dx = centre.x - o.x, dy = centre.y - o.y
                    let dist = hypot(dx, dy)
                    if dist < 1 { let t = rng.range(0, 2 * .pi); dx = cos(t); dy = sin(t) } else { dx /= dist; dy /= dist }
                    let turn = rng.range(-0.6, 0.6)                 // not every shard on its ray
                    let ux = dx * cos(turn) - dy * sin(turn), uy = dx * sin(turn) + dy * cos(turn)
                    let speed = (1900 - 700 * dist / max(reach, 1)) * rng.range(0.55, 1.3)
                    shards.append(Shard(layer: l, vx: ux * speed, vy: uy * speed + rng.range(80, 260),
                                        spin: rng.range(-12, 12), delay: Double(dist) / 2600))
                }
            }
        }
        // The flash: white at the skull, through yellow and orange, to nothing.
        let f = CAGradientLayer()
        f.type = .radial
        f.bounds = CGRect(x: 0, y: 0, width: 260, height: 260)
        f.position = CGPoint(x: inset.x + o.x, y: inset.y + o.y)
        f.colors = [NSColor.white, NSColor(calibratedRed: 1, green: 0.85, blue: 0.35, alpha: 0.95),
                    NSColor(calibratedRed: 1, green: 0.4, blue: 0.05, alpha: 0.55),
                    NSColor(calibratedRed: 1, green: 0.3, blue: 0, alpha: 0)].map(\.cgColor)
        f.locations = [0, 0.18, 0.5, 1]
        f.startPoint = CGPoint(x: 0.5, y: 0.5)
        f.endPoint = CGPoint(x: 1, y: 1)
        f.actions = ["transform": NSNull(), "opacity": NSNull()]
        host.addSublayer(f)
        flash = f
    }

    private func shardLayer(_ tri: [CGPoint], image: CGImage, scale: CGFloat, panel: CGSize) -> CALayer? {
        let centre = CGPoint(x: (tri[0].x + tri[1].x + tri[2].x) / 3, y: (tri[0].y + tri[1].y + tri[2].y) / 3)
        let grown = tri.map { p -> CGPoint in
            let dx = p.x - centre.x, dy = p.y - centre.y, len = max(hypot(dx, dy), 0.01)
            return CGPoint(x: p.x + dx / len * 0.5, y: p.y + dy / len * 0.5)
        }
        func px(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        let minX = px(max(0, grown.map(\.x).min()! - 1)), maxX = px(min(panel.width, grown.map(\.x).max()! + 1))
        let minY = px(max(0, grown.map(\.y).min()! - 1)), maxY = px(min(panel.height, grown.map(\.y).max()! + 1))
        let box = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        guard box.width > 0, box.height > 0 else { return nil }
        // `cropping(to:)` counts pixels from the top.
        let crop = CGRect(x: box.minX * scale, y: (panel.height - box.maxY) * scale,
                          width: box.width * scale, height: box.height * scale).integral
        guard let piece = image.cropping(to: crop),
              let ctx = CGContext(data: nil, width: Int(crop.width), height: Int(crop.height), bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        ctx.move(to: CGPoint(x: grown[0].x - box.minX, y: grown[0].y - box.minY))
        ctx.addLine(to: CGPoint(x: grown[1].x - box.minX, y: grown[1].y - box.minY))
        ctx.addLine(to: CGPoint(x: grown[2].x - box.minX, y: grown[2].y - box.minY))
        ctx.closePath()
        ctx.clip()
        ctx.draw(piece, in: CGRect(origin: .zero, size: box.size))
        guard let cg = ctx.makeImage() else { return nil }
        let l = CALayer()
        l.frame = box.offsetBy(dx: inset.x, dy: inset.y)
        l.contents = cg
        l.contentsScale = scale
        l.contentsGravity = .resize
        l.edgeAntialiasingMask = []
        l.actions = ["position": NSNull(), "transform": NSNull(), "opacity": NSNull(), "bounds": NSNull()]
        return l
    }

    /// The burst at `u` ∈ 0…1 of `seconds` (`blastSeconds` for a blast, `askSeconds`
    /// for the question marks, `snowSeconds` for the snow).
    func apply(_ u: Double) {
        if case .explode = style { return blast(u) }
        if case .snow = style { return tvAt(u) }
        let now: Double
        if case .questions = style { now = u * Self.askSeconds } else { now = u * Self.seconds }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for t in tiles {
            let local = u >= 1 ? 1 : max(0, min(1, (now - t.delay) / t.span))
            let move = CGFloat(local * local)                  // ease-in: it lifts off, no burst
            var m = CATransform3DMakeTranslation(t.dx * move, t.dy * move, 0)
            m = CATransform3DRotate(m, t.spin * move, 0, 0, 1)
            let k = 1 - 0.7 * move
            m = CATransform3DScale(m, k, k, 1)
            t.layer.transform = m
            t.layer.opacity = Float(max(0, 1 - local))
        }
        // The marks ride right and up once formed (from ~0.55 s), bobbing a little.
        let ride = CGFloat(max(0, min(1, (now - 0.55) / (Self.askSeconds - 0.55))))
        let rode = ride * ride * (3 - 2 * ride)
        for d in dots {
            let fly = CGFloat(max(0, min(1, (now - d.leave) / (d.land - d.leave))))
            let e = fly * fly * (3 - 2 * fly)
            let r = drift[d.mark]
            let bob = CGFloat(sin(now * 3 + r.phase)) * 2.5 * rode
            let to = CGPoint(x: d.to.x + r.dx * rode, y: d.to.y + r.dy * rode + bob)
            let vx = to.x - d.from.x, vy = to.y - d.from.y, len = max(hypot(vx, vy), 0.01)
            let bow = sin(.pi * e) * d.bend
            d.layer.position = CGPoint(x: d.from.x + vx * e - vy / len * bow, y: d.from.y + vy * e + vx / len * bow)
            // In as it leaves its grain, out as it drops from its mark, twinkling in between.
            let on = max(0, min(1, (now - d.leave) / 0.1))
            let off = 1 - max(0, min(1, (now - d.drop) / 0.12))
            let twinkle = 0.72 + 0.28 * sin(2 * .pi * d.twinkle * now + d.phase)
            let k = 0.5 + 0.5 * CGFloat(off)
            d.layer.transform = CATransform3DMakeScale(k, k, 1)
            d.layer.opacity = u >= 1 ? 0 : Float(on * off * twinkle) * d.alpha
        }
        CATransaction.commit()
    }

    /// Air slows a shard (`drag`/s), gravity pulls it down (pt/s²).
    private static let drag: CGFloat = 1.9, gravity: CGFloat = 900

    private func blast(_ u: Double) {
        let now = u * Self.blastSeconds
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for s in shards {
            let t = CGFloat(max(0, now - s.delay))
            let fly = (1 - exp(-Self.drag * t)) / Self.drag
            var m = CATransform3DMakeTranslation(s.vx * fly, s.vy * fly - Self.gravity * t * t / 2, 0)
            m = CATransform3DRotate(m, s.spin * t, 0, 0, 1)
            let k = 1 + 0.25 * min(1, t / 0.3)                      // toward the eye, a little
            m = CATransform3DScale(m, k, k, 1)
            s.layer.transform = m
            s.layer.opacity = u >= 1 ? 0 : Float(max(0, min(1, (1 - u) / 0.5)))
        }
        if let f = flash {
            let v = CGFloat(min(1, now / 0.22))                   // the flash: ~¼ s, out from the skull
            let k = 0.15 + 0.85 * (1 - (1 - v) * (1 - v))
            f.transform = CATransform3DMakeScale(k, k, 1)
            f.opacity = Float(v >= 1 ? 0 : 1 - v * v)
        }
        CATransaction.commit()
    }

    // MARK: On screen

    private static var live: [NSWindow] = []

    /// The pop-up whose picture this is sat at `frame` (screen points).
    static func play(image: CGImage, scale: CGFloat, from frame: NSRect, level: NSWindow.Level, style: Style = .dissolve) {
        let burst = ReplyBurst(image: image, scale: scale, panel: frame.size, style: style,
                               seed: UInt64(truncatingIfNeeded: Int(Date().timeIntervalSince1970 * 1000)))
        let total: Double
        switch style {
        case .explode: total = blastSeconds
        case .questions: total = askSeconds
        case .snow: total = snowSeconds
        case .dissolve: total = seconds
        }
        let w = NSWindow(contentRect: NSRect(x: frame.minX - burst.inset.x, y: frame.minY - burst.inset.y,
                                             width: burst.size.width, height: burst.size.height),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.level = level
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        w.sharingType = .none
        w.isReleasedWhenClosed = false
        let view = NSView(frame: NSRect(origin: .zero, size: burst.size))
        view.wantsLayer = true
        view.layer?.addSublayer(burst.host)
        w.contentView = view
        burst.apply(0)
        w.orderFrontRegardless()
        live.append(w)
        let start = Date()
        let t = Timer(timeInterval: 1.0 / 120, repeats: true) { timer in
            let u = min(1, Date().timeIntervalSince(start) / total)
            burst.apply(u)
            if u >= 1 {
                timer.invalidate()
                w.orderOut(nil)
                live.removeAll { $0 === w }
            }
        }
        RunLoop.main.add(t, forMode: .common)
    }
}

/// A seeded generator, so a test renders the same burst every time.
private struct SplitMix {
    private var s: UInt64
    init(_ seed: UInt64) { s = seed }
    mutating func next() -> UInt64 {
        s &+= 0x9E3779B97F4A7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func range(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        a + (b - a) * CGFloat(Double(next() >> 11) / Double(1 << 53))
    }
}
