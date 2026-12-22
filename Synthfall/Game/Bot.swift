#if DEBUG
import Foundation

/// A simple stacking player for unattended playtests. Debug builds only.
struct Bot {
    private var plan: (rotation: Int, x: Int)?
    private var plannedFor: PieceKind?
    private var wait = 0.0
    private var age = 0.0

    mutating func think(_ e: GameEngine, dt: Double, onBeat: Bool) -> [Control] {
        guard e.phase == .falling, let p = e.current else { plan = nil; return [] }
        if e.overdriveReady { return [.overdrive] }
        wait -= dt
        age += dt
        if plan == nil || plannedFor != p.kind {
            plan = best(e, p)
            plannedFor = p.kind
            age = 0
        }
        guard wait <= 0, let plan else { return [] }
        wait = 0.06
        if p.rotation != plan.rotation { return [.clockwise] }
        if p.origin.x != plan.x { return [p.origin.x < plan.x ? .right : .left] }
        guard onBeat || age > 0.9 else { return [] }
        self.plan = nil
        return [.drop]
    }

    private func best(_ e: GameEngine, _ p: Piece) -> (Int, Int) {
        var top = (-Double.infinity, 0, p.origin.x)
        for r in 0..<4 {
            for x in -1...GameEngine.width {
                let q = Piece(kind: p.kind, origin: Cell(x: x, y: p.origin.y), rotation: r)
                guard e.fits(q) else { continue }
                let s = rate(e.board, e.dropped(q))
                if s > top.0 { top = (s, r, x) }
            }
        }
        return (top.1, top.2)
    }

    private func rate(_ board: [[PieceKind?]], _ p: Piece) -> Double {
        var b = board
        for c in p.cells { b[c.y][c.x] = p.kind }
        let before = b.count
        b.removeAll { $0.allSatisfy { $0 != nil } }
        let cleared = before - b.count
        let heights = (0..<GameEngine.width).map { x in (b.lastIndex { $0[x] != nil } ?? -1) + 1 }
        let holes = (0..<GameEngine.width).reduce(0) { n, x in n + (0..<heights[x]).filter { b[$0][x] == nil }.count }
        let bumps = zip(heights, heights.dropFirst()).reduce(0) { $0 + abs($1.0 - $1.1) }
        return -0.51 * Double(heights.reduce(0, +)) + 0.76 * Double(cleared) - 0.9 * Double(holes) - 0.18 * Double(bumps)
    }
}
#endif
