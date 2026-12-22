import AVFoundation

/// Synthesizes every effect in code. Melodic ones follow the current track's key.
final class SoundEffects {
    enum Effect: Hashable { case move, rotate, lock, drop, beatDrop, hold, riser, powerDown, gameOver, tick }

    var volume: Float = 0.8 { didSet { engine.mainMixerNode.outputVolume = volume } }

    private static let rate = 44100.0
    private let engine = AVAudioEngine()
    private let reverb = AVAudioUnitReverb()
    private let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private let work = DispatchQueue(label: "synthfall.sfx", qos: .userInitiated)
    private var effects: [Effect: AVAudioPCMBuffer] = [:]
    private var plucks: [Int: AVAudioPCMBuffer] = [:] // by MIDI note
    private var scale: [Int] = []

    init() {
        engine.attach(reverb)
        reverb.loadFactoryPreset(.largeHall2)
        reverb.wetDryMix = 24
        let bus = AVAudioMixerNode()
        engine.attach(bus)
        for _ in 0..<18 {
            let v = AVAudioPlayerNode()
            engine.attach(v)
            engine.connect(v, to: bus, format: format)
            voices.append(v)
        }
        engine.connect(bus, to: reverb, format: nil)
        engine.connect(reverb, to: engine.mainMixerNode, format: nil)
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                                               queue: .main) { [weak self] _ in self?.start() }
        renderEffects()
        setKey(root: 9, minor: true)
    }

    func start() {
        guard !engine.isRunning else { return }
        engine.mainMixerNode.outputVolume = volume
        try? engine.start()
        if engine.isRunning { voices.forEach { $0.play() } }
    }

    /// Pentatonic notes of the track's key, so effects never clash with the music.
    func setKey(root: Int, minor: Bool) {
        let steps = minor ? [0, 3, 5, 7, 10] : [0, 2, 4, 7, 9]
        let base = 60 + (root > 6 ? root - 12 : root)
        let notes = (0..<4).flatMap { octave in steps.map { base + $0 + 12 * octave } }
        work.async {
            let made = notes.map { note in (note, self.render(1.1) { t in Self.pluck(note: note, t) }) }
            DispatchQueue.main.async {
                for (n, b) in made { self.plucks[n] = b }
                self.scale = notes
            }
        }
    }

    func play(_ effect: Effect, gain: Float = 1) {
        if let b = effects[effect] { schedule(b, gain: gain) }
    }

    /// Plays scale degrees one after another.
    func arpeggio(_ degrees: [Int], spacing: Double = 0.06, gain: Float = 0.5) {
        guard !scale.isEmpty else { return }
        for (i, d) in degrees.enumerated() {
            if let b = plucks[scale[min(max(d, 0), scale.count - 1)]] {
                schedule(b, gain: gain, delay: Double(i) * spacing)
            }
        }
    }

    private func schedule(_ buffer: AVAudioPCMBuffer, gain: Float, delay: Double = 0) {
        guard engine.isRunning, volume > 0 else { return }
        let v = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        v.volume = gain
        let when = delay > 0 ? AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: delay)) : nil
        v.scheduleBuffer(buffer, at: when, options: .interrupts)
        if !v.isPlaying { v.play() }
    }

    // MARK: Synthesis

    private func render(_ seconds: Double, _ f: (Double) -> Double) -> AVAudioPCMBuffer {
        let n = AVAudioFrameCount(seconds * Self.rate)
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: n)!
        b.frameLength = n
        let out = b.floatChannelData![0]
        for i in 0..<Int(n) {
            let t = Double(i) / Self.rate
            let edge = min(1, t / 0.002, (seconds - t) / 0.01) // no clicks
            out[i] = Float(tanh(f(t)) * edge)
        }
        return b
    }

    private static func pluck(note: Int, _ t: Double) -> Double {
        let w = 2 * Double.pi * 440 * pow(2, Double(note - 69) / 12) * t
        var s = 0.0
        for h in 1...5 { // brighter partials fade first
            let k = Double(h)
            s += (sin(w * k * 1.003) + sin(w * k * 0.997)) / k * exp(-t * (2.5 + 3.5 * k))
        }
        return s * 0.35
    }

    private func renderEffects() {
        work.async {
            let tau = 2 * Double.pi
            func noise() -> Double { .random(in: -1...1) }
            /// Phase of a sine whose pitch decays from `a` to `b` Hz.
            func sweep(_ a: Double, _ b: Double, _ k: Double, _ t: Double) -> Double {
                tau * (b * t + (a - b) * (1 - exp(-k * t)) / k)
            }
            var low = 0.0
            let made: [Effect: AVAudioPCMBuffer] = [
                .move: self.render(0.05) { t in sin(tau * 620 * t) * exp(-t * 90) * 0.35 },
                .rotate: self.render(0.09) { t in sin(sweep(500, 980, 40, t)) * exp(-t * 45) * 0.4 },
                .hold: self.render(0.22) { t in sin(sweep(900, 380, 14, t)) * exp(-t * 16) * 0.45 },
                .lock: self.render(0.14) { t in sin(sweep(210, 90, 40, t)) * exp(-t * 32) * 0.7 + noise() * exp(-t * 160) * 0.2 },
                .drop: self.render(0.32) { t in sin(sweep(260, 46, 26, t)) * exp(-t * 12) * 1.3 + noise() * exp(-t * 70) * 0.35 },
                .beatDrop: self.render(0.5) { t in
                    sin(sweep(340, 48, 22, t)) * exp(-t * 8) * 1.6 + noise() * exp(-t * 26) * 0.35
                },
                .riser: self.render(1.5) { t in
                    let x = t / 1.5
                    low += (noise() - low) * (0.02 + 0.5 * x * x)
                    let boom = t > 1.0 ? sin(sweep(300, 40, 9, t - 1.0)) * exp(-(t - 1.0) * 5) * 1.5 : 0
                    return low * (t < 1 ? x * 0.9 : exp(-(t - 1) * 7)) + (t < 1 ? sin(tau * (120 * t + 300 * t * t)) * x * 0.25 : 0) + boom
                },
                .powerDown: self.render(0.9) { t in sin(sweep(700, 60, 5, t)) * exp(-t * 3) * 0.5 },
                .gameOver: self.render(2.2) { t in
                    (sin(sweep(330, 41, 2.2, t)) + 0.5 * sin(sweep(332, 82, 2.2, t))) * exp(-t * 1.6) * 0.8
                },
                .tick: self.render(0.12) { t in sin(tau * 880 * t) * exp(-t * 35) * 0.5 },
            ]
            DispatchQueue.main.async { self.effects = made }
        }
    }
}
