import SwiftUI
import simd

typealias RGB = SIMD3<Float>

extension PieceKind {
    var rgb: RGB {
        switch self {
        case .i: return RGB(0.10, 0.92, 1.00)
        case .o: return RGB(1.00, 0.80, 0.18)
        case .t: return RGB(0.74, 0.26, 1.00)
        case .s: return RGB(0.12, 1.00, 0.62)
        case .z: return RGB(1.00, 0.16, 0.45)
        case .j: return RGB(0.24, 0.42, 1.00)
        case .l: return RGB(1.00, 0.46, 0.14)
        }
    }
}

/// Scenery colors. The drive moves to a new one every two levels.
struct Palette {
    var skyTop, skyMid, skyLow, sunTop, sunBottom, grid: RGB

    static let all: [Palette] = [
        // Sunset strip
        Palette(skyTop: RGB(0.035, 0.012, 0.11), skyMid: RGB(0.17, 0.03, 0.30), skyLow: RGB(0.62, 0.10, 0.45),
                sunTop: RGB(1.00, 0.80, 0.25), sunBottom: RGB(1.00, 0.16, 0.52), grid: RGB(0.95, 0.20, 0.95)),
        // Ultraviolet
        Palette(skyTop: RGB(0.02, 0.015, 0.12), skyMid: RGB(0.09, 0.05, 0.36), skyLow: RGB(0.36, 0.14, 0.70),
                sunTop: RGB(1.00, 0.55, 0.85), sunBottom: RGB(0.52, 0.20, 1.00), grid: RGB(0.15, 0.80, 1.00)),
        // Miami teal
        Palette(skyTop: RGB(0.01, 0.03, 0.10), skyMid: RGB(0.02, 0.14, 0.27), skyLow: RGB(0.05, 0.42, 0.48),
                sunTop: RGB(1.00, 0.86, 0.45), sunBottom: RGB(1.00, 0.30, 0.42), grid: RGB(0.10, 1.00, 0.80)),
        // Blood moon
        Palette(skyTop: RGB(0.05, 0.008, 0.05), skyMid: RGB(0.24, 0.02, 0.12), skyLow: RGB(0.66, 0.14, 0.14),
                sunTop: RGB(1.00, 0.66, 0.20), sunBottom: RGB(1.00, 0.10, 0.16), grid: RGB(1.00, 0.36, 0.16)),
        // Midnight chrome
        Palette(skyTop: RGB(0.008, 0.012, 0.06), skyMid: RGB(0.04, 0.07, 0.24), skyLow: RGB(0.16, 0.26, 0.58),
                sunTop: RGB(0.90, 0.97, 1.00), sunBottom: RGB(0.25, 0.55, 1.00), grid: RGB(1.00, 0.24, 0.70)),
    ]

    static func forLevel(_ level: Int) -> Palette { all[((level - 1) / 2) % all.count] }

    func mixed(_ o: Palette, _ t: Float) -> Palette {
        func m(_ a: RGB, _ b: RGB) -> RGB { a + (b - a) * t }
        return Palette(skyTop: m(skyTop, o.skyTop), skyMid: m(skyMid, o.skyMid), skyLow: m(skyLow, o.skyLow),
                       sunTop: m(sunTop, o.sunTop), sunBottom: m(sunBottom, o.sunBottom), grid: m(grid, o.grid))
    }
}

extension Color {
    init(_ c: RGB) { self.init(red: Double(c.x), green: Double(c.y), blue: Double(c.z)) }
    static let neonPink = Color(red: 1, green: 0.22, blue: 0.62)
    static let neonCyan = Color(red: 0.25, green: 0.93, blue: 1)
    static let neonGold = Color(red: 1, green: 0.8, blue: 0.3)
}
