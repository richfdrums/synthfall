import Foundation

/// A board coordinate. `y` counts up from the floor.
struct Cell: Hashable {
    var x: Int
    var y: Int
    static func + (a: Cell, b: Cell) -> Cell { Cell(x: a.x + b.x, y: a.y + b.y) }
}

enum PieceKind: Int, CaseIterable {
    case i, o, t, s, z, j, l

    private var spawnCells: [Cell] {
        switch self {
        case .i: return [Cell(x: -1, y: 0), Cell(x: 0, y: 0), Cell(x: 1, y: 0), Cell(x: 2, y: 0)]
        case .o: return [Cell(x: 0, y: 0), Cell(x: 1, y: 0), Cell(x: 0, y: 1), Cell(x: 1, y: 1)]
        case .t: return [Cell(x: -1, y: 0), Cell(x: 0, y: 0), Cell(x: 1, y: 0), Cell(x: 0, y: 1)]
        case .s: return [Cell(x: -1, y: 0), Cell(x: 0, y: 0), Cell(x: 0, y: 1), Cell(x: 1, y: 1)]
        case .z: return [Cell(x: -1, y: 1), Cell(x: 0, y: 1), Cell(x: 0, y: 0), Cell(x: 1, y: 0)]
        case .j: return [Cell(x: -1, y: 1), Cell(x: -1, y: 0), Cell(x: 0, y: 0), Cell(x: 1, y: 0)]
        case .l: return [Cell(x: 1, y: 1), Cell(x: -1, y: 0), Cell(x: 0, y: 0), Cell(x: 1, y: 0)]
        }
    }

    /// Cells for every rotation state, computed once.
    private static let table: [[[Cell]]] = allCases.map { kind in
        var states = [kind.spawnCells]
        for _ in 1..<4 {
            states.append(states.last!.map { c in
                switch kind {
                case .o: return c
                case .i: return Cell(x: c.y + 1, y: -c.x) // pivots on a grid corner
                default: return Cell(x: c.y, y: -c.x)
                }
            })
        }
        return states
    }

    func cells(rotation: Int) -> [Cell] { Self.table[rawValue][rotation] }

    /// Super Rotation System kick tests, `y` up.
    func kicks(from: Int, to: Int) -> [Cell] {
        func c(_ p: [(Int, Int)]) -> [Cell] { p.map { Cell(x: $0.0, y: $0.1) } }
        if self == .o { return [Cell(x: 0, y: 0)] }
        if self == .i {
            switch (from, to) {
            case (0, 1), (3, 2): return c([(0, 0), (-2, 0), (1, 0), (-2, -1), (1, 2)])
            case (1, 0), (2, 3): return c([(0, 0), (2, 0), (-1, 0), (2, 1), (-1, -2)])
            case (1, 2), (0, 3): return c([(0, 0), (-1, 0), (2, 0), (-1, 2), (2, -1)])
            default: return c([(0, 0), (1, 0), (-2, 0), (1, -2), (-2, 1)])
            }
        }
        switch (from, to) {
        case (0, 1), (2, 1): return c([(0, 0), (-1, 0), (-1, 1), (0, -2), (-1, -2)])
        case (1, 0), (1, 2): return c([(0, 0), (1, 0), (1, -1), (0, 2), (1, 2)])
        case (2, 3), (0, 3): return c([(0, 0), (1, 0), (1, 1), (0, -2), (1, -2)])
        default: return c([(0, 0), (-1, 0), (-1, -1), (0, 2), (-1, 2)])
        }
    }
}

struct Piece: Equatable {
    var kind: PieceKind
    var origin: Cell
    var rotation = 0
    var cells: [Cell] { kind.cells(rotation: rotation).map { $0 + origin } }
}

/// Small deterministic generator, so games can be replayed in tests.
struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
