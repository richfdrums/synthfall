import AVFoundation
import SwiftUI

struct Popup: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var detail: String?
    var color: Color
    var big = false
}

/// Runs the game: feeds input to the engine and its events to light, sound and the HUD.
@Observable
final class GameSession {
    enum Screen { case menu, playing, paused, over }

    // Observed by the HUD. Assigned only on change to keep SwiftUI idle between events.
    private(set) var screen = Screen.menu
    private(set) var mode = GameMode.outrun
    private(set) var score = 0
    private(set) var level = 1
    private(set) var lines = 0
    private(set) var overdriveReady = false
    private(set) var isOverdrive = false
    private(set) var countdown = 0 // 3, 2, 1, then 0 while playing
    private(set) var popups: [Popup] = []
    private(set) var isNewBest = false
    private(set) var trackTitle = ""
    private(set) var trackArtist = ""
    var layout = GameLayout(size: CGSize(width: 1, height: 1), safe: .init(), classic: false)

    let settings = Settings()
    @ObservationIgnored private(set) var engine = GameEngine()
    @ObservationIgnored let fx = SceneFX()
    @ObservationIgnored private(set) var pulse = MusicPulse()
    @ObservationIgnored private let music = MusicPlayer()
    @ObservationIgnored private let sfx = SoundEffects()
    @ObservationIgnored private let haptics = Haptics()
    @ObservationIgnored private var hardware = HardwareInput()
    @ObservationIgnored private var touch = TouchInput()
    @ObservationIgnored private var countdownTime = 0.0
    @ObservationIgnored private var overSince = 0.0
    @ObservationIgnored private var safeArea = EdgeInsets()
    #if DEBUG
    /// `-autoplay YES` plays by itself; `-charge YES` starts with a full sun.
    @ObservationIgnored private var bot = Bot()
    private var autoplay: Bool { UserDefaults.standard.bool(forKey: "autoplay") }
    #endif

    /// How far from the beat a drop may land, in seconds.
    private static let beatWindow = 0.085

    init() {
        // Unlike the ambient categories, .playback is heard with the silent switch on.
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        music.onTrackChange = { [weak self] track in
            self?.trackTitle = track.title
            self?.trackArtist = track.artist
            self?.sfx.setKey(root: track.root, minor: track.minor)
        }
        applySettings()
        sfx.start()
        music.skip(fade: 2)
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil,
                                               queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw == AVAudioSession.InterruptionType.began.rawValue { self?.pause() } else { self?.wake() }
        }
    }

    func applySettings() {
        music.volume = Float(settings.music)
        sfx.volume = Float(settings.effects)
        haptics.enabled = settings.haptics
        fx.calm = settings.calm
    }

    func setView(size: CGSize, safe: EdgeInsets) {
        safeArea = safe
        layout = GameLayout(size: size, safe: safe, classic: mode == .classic)
    }

    // MARK: Flow

    func start(_ mode: GameMode) {
        self.mode = mode
        layout = GameLayout(size: layout.size, safe: safeArea, classic: mode == .classic)
        var charge = 0.0
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "charge") { charge = 0.99 }
        bot = Bot()
        #endif
        engine = GameEngine(mode: mode, charge: charge)
        _ = engine.drainEvents()
        fx.reset()
        popups = []
        isNewBest = false
        touch.cancel()
        syncHUD()
        if screen != .menu { music.skip() } // a fresh track for every new run
        music.duck(false)
        beginCountdown()
    }

    func pause() {
        guard screen == .playing else { return }
        screen = .paused
        touch.cancel()
        engine.softDropping = false
        music.duck(true)
    }

    func resume() {
        guard screen == .paused else { return }
        music.duck(false)
        beginCountdown()
    }

    func quit() {
        saveBest()
        screen = .menu
        popups = []
        fx.reset()
        music.duck(false)
    }

    var soundtrack: [Track] { music.tracks.sorted { $0.title < $1.title } }

    func skipTrack() { music.skip() }

    /// The app is leaving the foreground.
    func sleep() { pause(); music.suspend() }
    func wake() {
        try? AVAudioSession.sharedInstance().setActive(true)
        sfx.start()
        music.resume()
    }

    private func beginCountdown() {
        screen = .playing
        countdownTime = 2.1
        countdown = 3
        sfx.play(.tick, gain: 0.5)
    }

    private func saveBest() {
        guard score > settings.best(mode) else { return }
        settings.setBest(score, mode)
        isNewBest = true
    }

    // MARK: Frame

    func frame(_ dt: Double) {
        pulse = music.pulse
        let fired = hardware.poll(dt)
        switch screen {
        case .playing:
            if countdownTime > 0 {
                countdownTime -= dt
                let n = max(0, Int((countdownTime / 0.7).rounded(.up)))
                if n != countdown {
                    countdown = n
                    sfx.play(.tick, gain: n == 0 ? 1 : 0.5)
                }
                if fired.contains(.pause) { pause() }
            } else {
                play(dt, fired)
            }
        case .paused:
            if fired.contains(where: { $0 == .pause || $0 == .drop || $0 == .clockwise }) { resume() }
        case .over:
            overSince += dt
            if overSince > 1.2, fired.contains(where: { $0 == .drop || $0 == .clockwise }) { start(mode) }
        case .menu:
            if fired.contains(where: { $0 == .drop || $0 == .overdrive }) { start(.outrun) }
        }
        fx.tick(dt, session: self)
    }

    private func play(_ dt: Double, _ fired: [Control]) {
        for c in fired { perform(c) }
        guard screen == .playing else { return }
        #if DEBUG
        if autoplay { for c in bot.think(engine, dt: dt, onBeat: isOnBeat) { perform(c) } }
        #endif
        touch.tick(at: CACurrentMediaTime())
        engine.softDropping = touch.softDrop || hardware.held.contains(.down)
        engine.update(dt)
        flush()
    }

    private var isOnBeat: Bool { music.beatOffset.map { abs($0) < Self.beatWindow } ?? false }

    private func perform(_ control: Control) {
        guard screen == .playing, countdown == 0 else { return }
        switch control {
        case .left: engine.move(-1)
        case .right: engine.move(1)
        case .down: break // read as a held state
        case .drop: engine.hardDrop(onBeat: isOnBeat)
        case .clockwise: engine.rotate(clockwise: true)
        case .counterclockwise: engine.rotate(clockwise: false)
        case .hold: engine.hold()
        case .overdrive: engine.triggerOverdrive()
        case .pause: pause()
        }
        flush()
    }

    func triggerOverdrive() { perform(.overdrive) }

    // MARK: Touch

    func touchBegan(_ p: CGPoint) {
        guard screen == .playing, countdown == 0 else { return }
        if mode == .outrun, layout.hold.insetBy(dx: -6, dy: -6).contains(p) { perform(.hold); return }
        touch.begin(p, at: CACurrentMediaTime())
    }

    func touchMoved(_ p: CGPoint) {
        for a in touch.move(p, at: CACurrentMediaTime(), cell: layout.cell) { performTouch(a) }
    }

    func touchEnded(_ p: CGPoint) {
        if let a = touch.end(p, at: CACurrentMediaTime(), width: layout.size.width) { performTouch(a) }
    }

    func touchCancelled() { touch.cancel() }

    private func performTouch(_ a: TouchInput.Action) {
        switch a {
        case .move(let d): perform(d < 0 ? Control.left : .right)
        case .rotate(let cw): perform(cw ? Control.clockwise : .counterclockwise)
        case .drop: perform(Control.drop)
        case .hold: perform(Control.hold)
        }
    }

    // MARK: Events

    private func flush() {
        for event in engine.drainEvents() {
            fx.handle(event, engine: engine, layout: layout)
            react(event)
        }
        syncHUD()
    }

    private func react(_ event: GameEvent) {
        switch event {
        case .moved:
            sfx.play(.move, gain: 0.35)
            haptics.tap()
        case .rotated(let spin):
            sfx.play(.rotate, gain: 0.4)
            haptics.turn()
            if spin != .none { sfx.arpeggio([9], gain: 0.25) }
        case .held:
            sfx.play(.hold, gain: 0.5)
            haptics.turn()
        case .hardDropped(_, _, let onBeat):
            sfx.play(onBeat ? .beatDrop : .drop, gain: onBeat ? 0.9 : 0.6)
            if onBeat { sfx.arpeggio([5, 8], spacing: 0.03, gain: 0.22) }
            haptics.drop()
        case .locked:
            touch.pieceLocked()
            sfx.play(.lock, gain: 0.35)
        case .cleared(let info):
            announce(info)
        case .spinNoLines(let points):
            show(Popup(title: "T-SPIN", detail: "+\(points)", color: Color(PieceKind.t.rgb)))
        case .allClear(let points):
            show(Popup(title: "CLEAR SKIES", detail: "+\(points.formatted())", color: .neonCyan, big: true))
            sfx.arpeggio([0, 2, 5, 7, 10, 12, 15], spacing: 0.07)
            haptics.success()
        case .levelUp(let n):
            show(Popup(title: "LEVEL \(n)", color: .neonGold))
            sfx.arpeggio([5, 7, 10, 12], spacing: 0.09, gain: 0.35)
        case .overdriveReady:
            show(Popup(title: "SUN CHARGED", detail: "Overdrive ready", color: .neonGold))
            sfx.arpeggio([10, 12, 15], spacing: 0.1, gain: 0.4)
            haptics.success()
        case .overdriveStarted:
            show(Popup(title: "OVERDRIVE", detail: "Double score", color: .neonPink, big: true))
            sfx.play(.riser)
            haptics.boom()
        case .overdriveEnded:
            sfx.play(.powerDown, gain: 0.6)
        case .gameOver:
            screen = .over
            overSince = 0
            score = engine.score
            saveBest()
            sfx.play(.gameOver)
            haptics.failure()
            music.duck(true)
        case .spawned, .collapsed:
            break
        }
    }

    private func announce(_ info: ClearInfo) {
        let n = info.rows.count
        // Each combo step starts the run one note higher.
        let base = min(info.combo, 8)
        sfx.arpeggio([[0, 2], [0, 2, 4], [0, 2, 4, 5], [0, 2, 4, 5, 7, 10]][n - 1].map { $0 + base }, gain: 0.5)
        if n == 4 || info.spin == .full { sfx.play(.beatDrop); haptics.boom() } else { haptics.drop() }

        let count = ["SINGLE", "DOUBLE", "TRIPLE", "SYNTHFALL"][n - 1]
        var title = info.spin == .none ? (n == 1 ? "" : count) : "\(info.spin == .mini ? "MINI " : "")T-SPIN \(count)"
        var extras: [String] = []
        if info.backToBack { extras.append("Back to back") }
        if info.combo > 0 { extras.append("Combo ×\(info.combo + 1)") }
        if title.isEmpty, info.combo > 0 {
            title = "COMBO ×\(info.combo + 1)"
            extras = []
        }
        guard !title.isEmpty else { return }
        extras.append("+\(info.points.formatted())")
        show(Popup(title: title, detail: extras.joined(separator: "  ·  "),
                   color: n == 4 ? .neonGold : info.spin != .none ? Color(PieceKind.t.rgb) : .neonCyan,
                   big: n == 4 || info.spin == .full))
    }

    private func show(_ p: Popup) {
        popups.append(p)
        if popups.count > 3 { popups.removeFirst() }
        DispatchQueue.main.asyncAfter(deadline: .now() + (p.big ? 1.6 : 1.1)) { [weak self] in
            self?.popups.removeAll { $0.id == p.id }
        }
    }

    private func syncHUD() {
        if score != engine.score { score = engine.score }
        if level != engine.level { level = engine.level }
        if lines != engine.lines { lines = engine.lines }
        if overdriveReady != engine.overdriveReady { overdriveReady = engine.overdriveReady }
        if isOverdrive != engine.isOverdrive { isOverdrive = engine.isOverdrive }
    }
}
