import AVFoundation

/// What the scenery hears each frame. Values run 0-1.
struct MusicPulse {
    var bass: Float = 0, mid: Float = 0, high: Float = 0
    var beat: Float = 0
    var sinceBeat: Float = 10
}

struct Track: Decodable {
    var file: String
    var title: String
    var artist: String
    var root: Int
    var minor: Bool
    var beats: [Double]
    var envelopeFPS: Double
    var envelope: Data

    /// For an .mp3 that Tools/analyze_music.py has not seen: it plays, without beats.
    init(unanalyzed file: String) {
        self.file = file
        title = (file as NSString).deletingPathExtension.replacingOccurrences(of: "+", with: " ")
        artist = ""
        root = 9
        minor = true
        beats = []
        envelopeFPS = 30
        envelope = Data()
    }

    /// Index of the last beat at or before `time`.
    func beatIndex(at time: Double) -> Int? {
        var lo = 0, hi = beats.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if beats[mid] <= time { lo = mid + 1 } else { hi = mid }
        }
        return lo > 0 ? lo - 1 : nil
    }
}

/// Shuffles the soundtrack forever with crossfades.
final class MusicPlayer: NSObject, AVAudioPlayerDelegate {
    private(set) var tracks: [Track] = []
    private(set) var current: Track?
    var onTrackChange: ((Track) -> Void)?

    private let folder = Bundle.main.bundleURL.appendingPathComponent("music")
    private var order: [Track] = []
    private var player: AVAudioPlayer?
    private var outgoing: AVAudioPlayer?
    private var ducked = false

    var volume: Float = 0.8 { didSet { player?.setVolume(level, fadeDuration: 0.1) } }
    private var level: Float { volume * (ducked ? 0.35 : 1) }

    override init() {
        super.init()
        let known = Bundle.main.url(forResource: "tracks", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode([Track].self, from: $0) } ?? []
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { $0.lowercased().hasSuffix(".mp3") }
        tracks = files.map { file in known.first { $0.file == file } ?? Track(unanalyzed: file) }
    }

    func skip(fade: Double = 1.2) {
        if order.isEmpty {
            order = tracks.shuffled()
            if order.count > 1, order.last?.file == current?.file { order.swapAt(0, order.count - 1) }
        }
        guard let track = order.popLast(),
              let next = try? AVAudioPlayer(contentsOf: folder.appendingPathComponent(track.file)) else { return }
        outgoing?.stop()
        outgoing = player
        outgoing?.delegate = nil
        outgoing?.setVolume(0, fadeDuration: fade)
        let old = outgoing
        DispatchQueue.main.asyncAfter(deadline: .now() + fade + 0.1) { old?.stop() }
        next.delegate = self
        next.volume = 0
        next.play()
        next.setVolume(level, fadeDuration: fade)
        player = next
        current = track
        onTrackChange?(track)
    }

    func duck(_ on: Bool) {
        guard ducked != on else { return }
        ducked = on
        player?.setVolume(level, fadeDuration: 0.5)
    }

    func suspend() { player?.pause() }
    func resume() { if let player, !player.isPlaying { player.play() } }

    func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { self.skip(fade: 0.3) }
    }

    /// Position of the sound now leaving the speaker.
    private var heardTime: Double? {
        guard let player, player.isPlaying else { return nil }
        return player.currentTime - AVAudioSession.sharedInstance().outputLatency
    }

    /// Signed seconds to the nearest beat, or nil when there is none to follow.
    var beatOffset: Double? {
        guard volume > 0, let t = heardTime, let track = current, let i = track.beatIndex(at: t) else { return nil }
        let since = t - track.beats[i]
        guard i + 1 < track.beats.count else { return since }
        let until = track.beats[i + 1] - t
        return since < until ? since : -until
    }

    var pulse: MusicPulse {
        var p = MusicPulse()
        guard let t = heardTime, t >= 0, let track = current else { return p }
        let f = Int(t * track.envelopeFPS) * 3
        if f + 2 < track.envelope.count {
            p.bass = Float(track.envelope[f]) / 255
            p.mid = Float(track.envelope[f + 1]) / 255
            p.high = Float(track.envelope[f + 2]) / 255
        }
        if let i = track.beatIndex(at: t) {
            p.sinceBeat = Float(t - track.beats[i])
            p.beat = exp(-p.sinceBeat * 6)
        }
        return p
    }
}
