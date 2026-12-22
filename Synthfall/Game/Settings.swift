import SwiftUI

@Observable
final class Settings {
    private let store = UserDefaults.standard

    var music: Double { didSet { store.set(music, forKey: "music") } }
    var effects: Double { didSet { store.set(effects, forKey: "effects") } }
    var haptics: Bool { didSet { store.set(haptics, forKey: "haptics") } }
    var calm: Bool { didSet { store.set(calm, forKey: "calm") } }
    var seenHelp: Bool { didSet { store.set(seenHelp, forKey: "seenHelp") } }

    init() {
        store.register(defaults: ["music": 0.75, "effects": 0.7, "haptics": true,
                                  "calm": UIAccessibility.isReduceMotionEnabled])
        music = store.double(forKey: "music")
        effects = store.double(forKey: "effects")
        haptics = store.bool(forKey: "haptics")
        calm = store.bool(forKey: "calm")
        seenHelp = store.bool(forKey: "seenHelp")
    }

    func best(_ mode: GameMode) -> Int { store.integer(forKey: "best.\(mode.rawValue)") }
    func setBest(_ score: Int, _ mode: GameMode) { store.set(score, forKey: "best.\(mode.rawValue)") }
}
