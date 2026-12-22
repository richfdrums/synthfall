import SwiftUI
import simd

/// Turns game state and events into light: sprites, particles and scenery uniforms.
final class SceneFX {
    private struct Particle { var p, v: SIMD2<Float>; var life, span, size, gravity: Float; var color: RGB }
    private struct Flash { var rect: CGRect; var life, span: Float; var color: RGB; var style: Float }
    private struct Ring { var center: CGPoint; var life, span, reach: Float; var color: RGB }
    private struct Drifter { var kind: PieceKind; var p, v: SIMD2<Float>; var angle, spin, size: Float }

    /// Less flashing and no shake.
    var calm = false

    private var particles: [Particle] = []
    private var flashes: [Flash] = []
    private var rings: [Ring] = []
    private var lockGlow: [(cells: [Cell], life: Float)] = []
    private var drifters: [Drifter] = []
    private var rowOffset = [Float](repeating: 0, count: GameEngine.height)
    private var slide = SIMD2<Float>()      // piece position minus where it is drawn, in cells
    private var lastPiece: Piece?
    private var spinGlow: Float = 0
    private var shake = SIMD2<Float>()
    private var shakeVelocity = SIMD2<Float>()
    private var flash: Float = 0
    private var overdrive: Float = 0
    private var danger: Float = 0
    private var shownCharge: Float = 0
    private var brightness: Float = 1
    private var scroll: Double = 0
    private var time: Double = 0
    private var overTime: Float = 0
    private var blush: Float = 0
    private var palette = Palette.all[0]

    func reset() {
        particles = []; flashes = []; rings = []; lockGlow = []
        rowOffset = rowOffset.map { _ in 0 }
        lastPiece = nil
        overTime = 0
        shownCharge = 0
    }

    // MARK: Events

    func handle(_ event: GameEvent, engine: GameEngine, layout: GameLayout) {
        let cell = layout.cell
        switch event {
        case .spawned:
            lastPiece = nil
        case .rotated(let spin):
            spinGlow = spin == .none ? 0.25 : 1
            if spin != .none, let p = engine.current {
                rings.append(Ring(center: layout.center(x: CGFloat(p.origin.x), y: CGFloat(p.origin.y)),
                                  life: 0, span: 0.5, reach: Float(cell) * 3.5, color: p.kind.rgb))
            }
        case .hardDropped(let from, let to, let onBeat):
            let distance = from.origin.y - to.origin.y
            kick(SIMD2(0, 3 + Float(min(distance, 18)) * 0.35))
            let columns = Dictionary(grouping: to.cells, by: \.x)
            for (x, cells) in columns {
                let low = cells.map(\.y).min()!
                let foot = layout.center(x: CGFloat(x), y: CGFloat(low) - 0.5)
                if distance > 1 {
                    let h = CGFloat(distance + cells.count) * cell
                    flashes.append(Flash(rect: CGRect(x: foot.x - cell / 2, y: foot.y - h, width: cell, height: h),
                                         life: 0, span: 0.32, color: to.kind.rgb * (onBeat ? 0.9 : 0.55), style: 5))
                }
                burst(at: foot, count: onBeat ? 9 : 4, speed: 130, color: to.kind.rgb, up: true)
            }
            if onBeat {
                let mid = layout.center(x: CGFloat(to.origin.x), y: CGFloat(to.origin.y))
                rings.append(Ring(center: mid, life: 0, span: 0.55, reach: Float(cell) * 5, color: palette.sunTop))
            }
        case .locked(let p):
            lockGlow.append((p.cells, 1))
        case .cleared(let info):
            let big = info.rows.count == 4 || info.spin == .full
            for y in info.rows + info.bonusRows {
                let bonus = info.bonusRows.contains(y)
                let mid = layout.center(x: 4.5, y: CGFloat(y))
                let color = bonus ? palette.sunTop : palette.grid
                flashes.append(Flash(rect: CGRect(x: mid.x - layout.board.width * 0.62, y: mid.y - cell * 0.75,
                                                  width: layout.board.width * 1.24, height: cell * 1.5),
                                     life: 0, span: 0.5, color: color, style: 3))
                for x in 0..<GameEngine.width {
                    let c = engine.board[y][x]?.rgb ?? color
                    burst(at: layout.center(x: CGFloat(x), y: CGFloat(y)), count: big ? 12 : 7,
                          speed: big ? 330 : 210, color: c, up: false)
                }
            }
            flash = max(flash, big ? 0.9 : 0.12 * Float(info.rows.count))
            kick(SIMD2(0, big ? 14 : 4))
            if big {
                let y = info.rows.map(CGFloat.init).reduce(0, +) / CGFloat(info.rows.count)
                for i in 0..<3 {
                    rings.append(Ring(center: layout.center(x: 4.5, y: y), life: -0.09 * Float(i), span: 0.8,
                                      reach: Float(cell) * 13, color: [palette.sunTop, palette.grid, palette.sunBottom][i]))
                }
            }
        case .collapsed(let removed):
            // Rows start where they were and fall into place.
            var new = [Float](repeating: 0, count: GameEngine.height)
            var target = 0
            for y in 0..<GameEngine.height where !removed.contains(y) {
                new[target] = Float(y - target)
                target += 1
            }
            rowOffset = new
        case .allClear, .overdriveStarted:
            flash = 1
            kick(SIMD2(0, 10))
            let c = CGPoint(x: layout.board.midX, y: layout.board.midY)
            for i in 0..<4 {
                rings.append(Ring(center: c, life: -0.08 * Float(i), span: 1.1, reach: Float(layout.board.height * 0.7),
                                  color: i % 2 == 0 ? palette.sunTop : palette.sunBottom))
            }
            for i in 0..<20 {
                burst(at: CGPoint(x: layout.board.midX, y: layout.board.maxY - layout.board.height * CGFloat(i) / 20),
                      count: 8, speed: 420, color: palette.sunTop, up: false)
            }
        case .overdriveReady:
            flash = max(flash, 0.4)
        case .levelUp:
            flash = max(flash, 0.5)
        case .gameOver:
            overTime = 0
            kick(SIMD2(6, 12))
        case .moved, .held, .spinNoLines, .overdriveEnded:
            break
        }
    }

    private func kick(_ v: SIMD2<Float>) { if !calm { shakeVelocity += v * 38 } }

    private func burst(at p: CGPoint, count: Int, speed: Float, color: RGB, up: Bool) {
        guard particles.count < 1400 else { return }
        for _ in 0..<count {
            let a = up ? Float.random(in: .pi * 1.1 ... .pi * 1.9) : Float.random(in: 0 ... 2 * .pi)
            let s = speed * Float.random(in: 0.15...1)
            particles.append(Particle(p: SIMD2(Float(p.x), Float(p.y)), v: SIMD2(cos(a), sin(a)) * s, life: 0,
                                      span: Float.random(in: 0.35...1.1), size: Float.random(in: 2...6),
                                      gravity: up ? 260 : -40, color: color))
        }
    }

    // MARK: Time

    func tick(_ dt: Double, session: GameSession) {
        time += dt
        let d = Float(dt)
        func ease(_ v: inout Float, _ target: Float, _ rate: Float) { v += (target - v) * (1 - exp(-d * rate)) }

        let engine = session.engine
        let live = session.screen == .playing || session.screen == .paused || session.screen == .over
        ease(&overdrive, live && engine.isOverdrive ? 1 : 0, 4)
        let level = live ? engine.level : 1
        let speed = 0.55 + Double(min(level, 20)) * 0.07 + Double(overdrive) * 2.6
        scroll = (scroll + dt * speed * (session.screen == .paused ? 0.25 : 1)).truncatingRemainder(dividingBy: 1000)
        palette = palette.mixed(Palette.forLevel(level), 1 - exp(-d * 0.9))
        ease(&danger, live && engine.stackHeight >= 15 && !engine.isOver ? 1 : 0, 2.5)
        let charge = !live || session.mode == .classic ? 1
            : engine.isOverdrive ? Float(engine.overdriveRemaining / GameEngine.overdriveDuration) : Float(engine.charge)
        ease(&shownCharge, charge, 5)
        ease(&brightness, session.screen == .menu ? 1 : session.screen == .playing ? 0.86 : 0.5, 3)
        ease(&blush, live ? 0.75 : 0, 3)
        flash *= exp(-d * 5)
        spinGlow *= exp(-d * 7)
        slide *= exp(-d * 38)
        for i in rowOffset.indices where rowOffset[i] != 0 {
            rowOffset[i] = rowOffset[i] < 0.01 ? 0 : rowOffset[i] * exp(-d * 16)
        }
        if engine.isOver { overTime += d }

        // Damped spring, stepped finely enough to stay stable on slow frames.
        let steps = max(1, Int(dt / 0.008))
        for _ in 0..<steps {
            let h = d / Float(steps)
            shakeVelocity += (-shake * 700 - shakeVelocity * 26) * h
            shake += shakeVelocity * h
        }

        for i in particles.indices {
            particles[i].life += d
            particles[i].v.y += particles[i].gravity * d
            particles[i].v *= exp(-d * 1.8)
            particles[i].p += particles[i].v * d
        }
        particles.removeAll { $0.life > $0.span }
        for i in flashes.indices { flashes[i].life += d }
        flashes.removeAll { $0.life > $0.span }
        for i in rings.indices { rings[i].life += d }
        rings.removeAll { $0.life > $0.span }
        for i in lockGlow.indices { lockGlow[i].life -= d * 5 }
        lockGlow.removeAll { $0.life <= 0 }

        if live, let p = engine.current {
            if let last = lastPiece, last.kind == p.kind, last.rotation == p.rotation {
                slide += SIMD2(Float(last.origin.x - p.origin.x), Float(last.origin.y - p.origin.y))
                slide = simd_clamp(slide, SIMD2(repeating: -2), SIMD2(repeating: 2))
            } else {
                slide = .zero
            }
            lastPiece = p
        }
        tickDrifters(d, session: session)
    }

    private func tickDrifters(_ d: Float, session: GameSession) {
        guard session.screen == .menu else { drifters = []; return }
        let w = Float(session.layout.size.width), h = Float(session.layout.size.height)
        guard w > 1 else { return }
        while drifters.count < 14 {
            let size = Float.random(in: 7...22)
            drifters.append(Drifter(kind: .allCases.randomElement()!,
                                    p: SIMD2(.random(in: 0...w), .random(in: -h * 0.9 ... -60)),
                                    v: SIMD2(.random(in: -5...5), 14 + size * 2.4),
                                    angle: .random(in: 0...6.28), spin: .random(in: -0.5...0.5), size: size))
        }
        for i in drifters.indices {
            drifters[i].p += drifters[i].v * d
            drifters[i].angle += drifters[i].spin * d
        }
        drifters.removeAll { $0.p.y > h + 80 }
        drifters.sort { $0.size < $1.size }
    }

    // MARK: Output

    func uniforms(session: GameSession, viewSize: CGSize, scale: Float) -> Uniforms {
        func v(_ c: RGB) -> SIMD4<Float> { SIMD4(c, 1) }
        let m = session.pulse
        let w = Float(viewSize.width), h = Float(viewSize.height), unit = min(w, h)
        let horizon = h * (w > h ? 0.68 : 0.66)
        let r = unit * (w > h ? 0.36 : 0.37)
        var u = Uniforms()
        u.view = SIMD4(w, h, scale, Float(time.truncatingRemainder(dividingBy: 3600)))
        u.music = SIMD4(m.bass, m.mid, m.high, m.beat) * (calm ? 0.45 : 1)
        u.state = SIMD4(shownCharge, overdrive, danger, calm ? 0 : flash)
        u.motion = SIMD4(Float(scroll), shake.x, shake.y, m.sinceBeat)
        u.sun = SIMD4(w / 2, horizon - r * 0.72, r, horizon)
        u.tune = SIMD4(brightness, calm ? 0.002 : 0.004 + 0.003 * overdrive + 0.012 * flash,
                       session.mode == .classic && session.screen != .menu ? 0.16 : 0.035, blush)
        u.skyTop = v(palette.skyTop); u.skyMid = v(palette.skyMid); u.skyLow = v(palette.skyLow)
        u.sunTop = v(palette.sunTop); u.sunBottom = v(palette.sunBottom); u.grid = v(palette.grid)
        return u
    }

    func sprites(session: GameSession) -> [Sprite] {
        var out: [Sprite] = []
        out.reserveCapacity(700)
        func add(_ style: Float, _ c: SIMD2<Float>, _ half: SIMD2<Float>, _ color: RGB, _ opacity: Float = 1,
                 a: Float = 0, b: Float = 0, margin: Float = 0, radius: Float = 0, angle: Float = 0) {
            out.append(Sprite(rect: SIMD4(c.x, c.y, half.x, half.y), color: SIMD4(color, opacity),
                              look: SIMD4(style, angle, a, b), shape: SIMD4(margin, radius, 0, 0)))
        }
        func add(_ style: Float, _ r: CGRect, _ color: RGB, _ opacity: Float = 1,
                 a: Float = 0, b: Float = 0, margin: Float = 0, radius: Float = 0) {
            add(style, SIMD2(Float(r.midX), Float(r.midY)), SIMD2(Float(r.width / 2), Float(r.height / 2)),
                color, opacity, a: a, b: b, margin: margin, radius: radius)
        }
        func block(_ p: CGPoint, _ size: Float, _ color: RGB, white: Float = 0, dead: Float = 0,
                   opacity: Float = 1, style: Float = 0) {
            let half = size * 0.5 - max(0.5, size * 0.025)
            guard half > 0.3 else { return }
            add(style, SIMD2(Float(p.x), Float(p.y)), SIMD2(repeating: half), color, opacity, a: white, b: dead,
                margin: style == 1 ? 3 : size * 0.55, radius: size * 0.17)
        }
        func miniature(_ kind: PieceKind, in slot: CGRect, dim: Bool) {
            let cells = kind.cells(rotation: 0)
            let s = min(slot.width / 4.15, slot.height / 2.5, 26)
            let xs = cells.map { CGFloat($0.x) }, ys = cells.map { CGFloat($0.y) }
            let cx = (xs.min()! + xs.max()!) / 2, cy = (ys.min()! + ys.max()!) / 2
            for c in cells {
                block(CGPoint(x: slot.midX + (CGFloat(c.x) - cx) * s, y: slot.midY - (CGFloat(c.y) - cy) * s),
                      Float(s), kind.rgb, dead: dim ? 0.8 : 0, opacity: dim ? 0.6 : 1)
            }
        }

        if session.screen == .menu {
            for d in drifters {
                let xs = d.kind.cells(rotation: 0).map { SIMD2(Float($0.x), -Float($0.y)) }
                let mid = xs.reduce(SIMD2<Float>(), +) / 4
                let sn = sin(d.angle), cs = cos(d.angle)
                for x in xs {
                    let l = (x - mid) * d.size
                    add(0, d.p + SIMD2(l.x * cs - l.y * sn, l.x * sn + l.y * cs), SIMD2(repeating: d.size * 0.47),
                        d.kind.rgb, 0.35 + d.size / 40, margin: d.size * 0.55, radius: d.size * 0.17, angle: d.angle)
                }
            }
        } else {
            let layout = session.layout, engine = session.engine
            let cell = Float(layout.cell)
            let edge = palette.sunBottom
            let glow = 0.75 + 0.35 * session.pulse.beat * (calm ? 0.4 : 1) + overdrive * 0.8 + danger * 0.3

            add(4, layout.board.insetBy(dx: -3, dy: -3), edge, a: 0.70, b: glow, margin: 26, radius: 5)
            add(7, layout.board, palette.grid, 0.22)
            if session.mode == .outrun {
                add(4, layout.hold, palette.grid, a: 0.62, b: 0.45, margin: 12, radius: 10)
                add(8, layout.meter, edge, a: shownCharge, b: engine.overdriveReady || engine.isOverdrive ? 1 : 0.2,
                    margin: 14, radius: 2.5)
                if let k = engine.held { miniature(k, in: layout.holdSlot, dim: !engine.canHold) }
            }
            add(4, layout.next, palette.grid, a: 0.62, b: 0.45, margin: 12, radius: 10)
            for (i, k) in engine.queue.prefix(layout.nextCount).enumerated() {
                miniature(k, in: layout.nextSlot(i), dim: false)
            }

            // The stack
            var clearProgress: Float = 0
            if case .clearing(let remaining) = engine.phase {
                clearProgress = 1 - Float(remaining / GameEngine.clearDuration)
            }
            for y in 0..<(GameEngine.visibleHeight + 2) {
                let clearing = engine.clearingRows.contains(y)
                for x in 0..<GameEngine.width {
                    guard let k = engine.board[y][x] else { continue }
                    var size = cell, white: Float = 0
                    if clearing {
                        // Rows dissolve from the center out.
                        let start = abs(Float(x) - 4.5) / 4.5 * 0.45
                        let t = min(max((clearProgress - start) / 0.5, 0), 1)
                        size *= 1 - t * t
                        white = min(1, clearProgress * 5)
                    } else if let g = lockGlow.first(where: { $0.cells.contains(Cell(x: x, y: y)) }) {
                        white = g.life * 0.65
                    }
                    let dead = engine.isOver ? min(max(overTime * 16 - Float(y), 0), 1) : 0
                    block(layout.center(x: CGFloat(x), y: CGFloat(y) + CGFloat(rowOffset[y])), size, k.rgb,
                          white: white, dead: dead)
                }
            }

            if engine.phase == .falling, session.screen != .over, let p = engine.current {
                if let g = engine.ghost, g != p {
                    for c in g.cells { block(layout.center(x: CGFloat(c.x), y: CGFloat(c.y)), cell, p.kind.rgb, style: 1) }
                }
                for c in p.cells {
                    block(layout.center(x: CGFloat(Float(c.x) + slide.x), y: CGFloat(Float(c.y) + slide.y)), cell,
                          p.kind.rgb, white: spinGlow * 0.5 + 0.04)
                }
            }
        }

        let soften: Float = calm ? 0.5 : 1
        for f in flashes {
            let t = f.life / f.span
            var r = f.rect
            if f.style == 3 { r = r.insetBy(dx: 0, dy: r.height * 0.45 * CGFloat(t)) }
            add(f.style, r, f.color, (1 - t) * (1 - t) * soften, margin: f.style == 3 ? 20 : 0)
        }
        for r in rings where r.life > 0 {
            let t = r.life / r.span, eased = 1 - (1 - t) * (1 - t)
            let radius = r.reach * eased
            add(6, SIMD2(Float(r.center.x), Float(r.center.y)), SIMD2(repeating: radius), r.color,
                (1 - t) * (1 - t) * 0.8 * soften, a: 2 + 5 * t, margin: 30)
        }
        for p in particles {
            let t = p.life / p.span
            add(2, p.p, SIMD2(repeating: p.size * (1 - t * 0.5)), p.color, (1 - t) * 0.9, margin: 4)
        }
        return out
    }
}
