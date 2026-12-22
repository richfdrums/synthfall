import Foundation

enum GameMode: String, CaseIterable {
    /// Modern rules plus Overdrive.
    case outrun
    /// The old-school rules: one preview, no hold, ghost, kicks or Overdrive.
    case classic
}

enum SpinKind { case none, mini, full }

struct ClearInfo {
    var rows: [Int]        // completed rows
    var bonusRows: [Int]   // rows vaporized by Overdrive
    var spin: SpinKind
    var combo: Int         // 0 for the first clear of a chain
    var backToBack: Bool
    var points: Int
}

enum GameEvent {
    case spawned
    case moved
    case rotated(spin: SpinKind)
    case held
    case hardDropped(from: Piece, to: Piece, onBeat: Bool)
    case locked(Piece)
    case cleared(ClearInfo)
    case spinNoLines(points: Int)
    case collapsed(removed: [Int])
    case allClear(points: Int)
    case levelUp(Int)
    case overdriveReady
    case overdriveStarted
    case overdriveEnded
    case gameOver
}

/// The complete rules, with no knowledge of rendering, audio or input devices.
/// Drive it with `update(_:)` and the action methods, then read `drainEvents()`.
struct GameEngine {
    static let width = 10
    static let height = 40
    static let visibleHeight = 20

    static let lockDelay = 0.5
    static let maxLockResets = 15
    static let clearDuration = 0.38
    static let overdriveDuration = 12.0
    static let overdriveGravityScale = 0.3
    static let onBeatCharge = 0.03

    enum Phase: Equatable { case falling, clearing(remaining: Double), over }

    let mode: GameMode
    private(set) var board: [[PieceKind?]]
    private(set) var current: Piece?
    private(set) var held: PieceKind?
    private(set) var canHold = true
    private(set) var queue: [PieceKind] = []
    private(set) var phase: Phase = .falling

    private(set) var score = 0
    private(set) var lines = 0
    private(set) var level = 1
    private(set) var combo = -1
    private(set) var backToBack = false
    private(set) var charge = 0.0
    private(set) var overdriveRemaining = 0.0
    private(set) var clearingRows: [Int] = []

    var softDropping = false

    private var rng: SeededRNG
    private var fallTimer = 0.0
    private var lockTimer = 0.0
    private var lockResets = 0
    private var lowestY = Int.max
    private var lastSpin: SpinKind = .none
    private var events: [GameEvent] = []

    var isOverdrive: Bool { overdriveRemaining > 0 }
    var overdriveReady: Bool { mode == .outrun && charge >= 1 && !isOverdrive }
    var isOver: Bool { phase == .over }

    init(mode: GameMode = .outrun, seed: UInt64 = .random(in: 0 ... .max),
         board: [[PieceKind?]]? = nil, queue: [PieceKind] = [], charge: Double = 0) {
        self.mode = mode
        self.rng = SeededRNG(seed: seed)
        self.board = board ?? Self.emptyBoard
        self.queue = queue
        self.charge = charge
        spawn()
    }

    static var emptyBoard: [[PieceKind?]] {
        Array(repeating: Array(repeating: nil, count: width), count: height)
    }

    mutating func drainEvents() -> [GameEvent] {
        defer { events.removeAll(keepingCapacity: true) }
        return events
    }

    // MARK: Queries

    func fits(_ piece: Piece) -> Bool {
        piece.cells.allSatisfy { c in
            (0..<Self.width).contains(c.x) && (0..<Self.height).contains(c.y) && board[c.y][c.x] == nil
        }
    }

    func dropped(_ piece: Piece) -> Piece {
        var p = piece
        while true {
            var next = p
            next.origin.y -= 1
            guard fits(next) else { return p }
            p = next
        }
    }

    var ghost: Piece? {
        guard mode == .outrun, phase == .falling else { return nil }
        return current.map(dropped)
    }

    /// Height of the tallest column.
    var stackHeight: Int { (board.lastIndex { $0.contains { $0 != nil } } ?? -1) + 1 }

    /// Seconds for the piece to fall one row at the current level.
    var gravityInterval: Double {
        let base: Double
        if mode == .classic {
            let frames: [Double] = [48, 43, 38, 33, 28, 23, 18, 13, 8, 6, 5, 5, 5, 4, 4, 4, 3, 3, 3]
            base = (level <= frames.count ? frames[level - 1] : 2) / 60
        } else {
            // The usual guideline curve, stretched a little to suit touch.
            let l = Double(min(level, 25) - 1) * 0.75
            base = pow(0.8 - l * 0.007, l)
        }
        return isOverdrive ? base / Self.overdriveGravityScale : base
    }

    // MARK: Actions

    @discardableResult
    mutating func move(_ dx: Int) -> Bool {
        guard phase == .falling, var p = current else { return false }
        p.origin.x += dx
        guard fits(p) else { return false }
        current = p
        lastSpin = .none
        touchLock()
        events.append(.moved)
        return true
    }

    @discardableResult
    mutating func rotate(clockwise: Bool) -> Bool {
        guard phase == .falling, let p = current else { return false }
        let to = (p.rotation + (clockwise ? 1 : 3)) % 4
        let kicks = mode == .classic ? [Cell(x: 0, y: 0)] : p.kind.kicks(from: p.rotation, to: to)
        for (index, kick) in kicks.enumerated() {
            let q = Piece(kind: p.kind, origin: p.origin + kick, rotation: to)
            guard fits(q) else { continue }
            current = q
            lastSpin = mode == .classic ? .none : spinKind(q, kickIndex: index)
            touchLock()
            events.append(.rotated(spin: lastSpin))
            return true
        }
        return false
    }

    mutating func hardDrop(onBeat: Bool = false) {
        guard phase == .falling, let p = current else { return }
        let target = dropped(p)
        let distance = p.origin.y - target.origin.y
        if distance > 0 { lastSpin = .none }
        current = target
        let beat = onBeat && mode == .outrun
        score += distance * (beat ? 4 : 2)
        if beat { addCharge(Self.onBeatCharge) }
        events.append(.hardDropped(from: p, to: target, onBeat: beat))
        lock()
    }

    @discardableResult
    mutating func hold() -> Bool {
        guard mode == .outrun, phase == .falling, canHold, let p = current else { return false }
        let swap = held
        held = p.kind
        events.append(.held)
        spawn(swap)
        canHold = false
        return true
    }

    @discardableResult
    mutating func triggerOverdrive() -> Bool {
        guard overdriveReady, !isOver else { return false }
        charge = 0
        overdriveRemaining = Self.overdriveDuration
        events.append(.overdriveStarted)
        return true
    }

    // MARK: Time

    mutating func update(_ dt: Double) {
        switch phase {
        case .over:
            return
        case .clearing(let remaining):
            if remaining - dt > 0 {
                phase = .clearing(remaining: remaining - dt)
            } else {
                collapse()
            }
            return
        case .falling:
            break
        }

        if isOverdrive {
            overdriveRemaining = max(0, overdriveRemaining - dt)
            if !isOverdrive { events.append(.overdriveEnded) }
        }

        guard var p = current else { return }
        let interval = softDropping ? min(gravityInterval, 0.04) : gravityInterval
        fallTimer += dt
        var fell = false
        while fallTimer >= interval {
            var next = p
            next.origin.y -= 1
            guard fits(next) else { break }
            fallTimer -= interval
            p = next
            current = p
            fell = true
            lastSpin = .none
            if softDropping { score += 1 }
            if p.origin.y < lowestY {
                lowestY = p.origin.y
                lockResets = 0
                lockTimer = 0
            }
        }

        var below = p
        below.origin.y -= 1
        if fits(below) {
            lockTimer = 0
        } else {
            fallTimer = min(fallTimer, interval)
            if !fell { lockTimer += dt } // the landing frame is spent falling
            let delay = mode == .classic ? min(Self.lockDelay, max(gravityInterval, 0.1)) : Self.lockDelay
            if lockTimer >= delay { lock() }
        }
    }

    // MARK: Internals

    /// Moving or rotating postpones locking, a limited number of times.
    private mutating func touchLock() {
        guard mode == .outrun, lockTimer > 0, lockResets < Self.maxLockResets else { return }
        lockTimer = 0
        lockResets += 1
    }

    private mutating func addCharge(_ amount: Double) {
        guard mode == .outrun, !isOverdrive, charge < 1 else { return }
        charge = min(1, charge + amount)
        if charge >= 1 { events.append(.overdriveReady) }
    }

    private func spinKind(_ p: Piece, kickIndex: Int) -> SpinKind {
        guard p.kind == .t else { return .none }
        func filled(_ dx: Int, _ dy: Int) -> Bool {
            let x = p.origin.x + dx, y = p.origin.y + dy
            guard (0..<Self.width).contains(x), (0..<Self.height).contains(y) else { return true }
            return board[y][x] != nil
        }
        // Corners clockwise from top-left; the first two face where the T points.
        let corners = [(-1, 1), (1, 1), (1, -1), (-1, -1)]
        let f = (0..<4).map { filled(corners[($0 + p.rotation) % 4].0, corners[($0 + p.rotation) % 4].1) }
        guard f.filter({ $0 }).count >= 3 else { return .none }
        return (f[0] && f[1]) || kickIndex == 4 ? .full : .mini
    }

    private mutating func refillQueue() {
        while queue.count < 6 {
            if mode == .classic {
                // Pure chance with one reroll on repeats, like the 8-bit days.
                var k = PieceKind.allCases.randomElement(using: &rng)!
                if k == queue.last { k = PieceKind.allCases.randomElement(using: &rng)! }
                queue.append(k)
            } else {
                queue += PieceKind.allCases.shuffled(using: &rng)
            }
        }
    }

    private mutating func spawn(_ kind: PieceKind? = nil) {
        refillQueue()
        let k = kind ?? queue.removeFirst()
        refillQueue()
        var p = Piece(kind: k, origin: Cell(x: 4, y: Self.visibleHeight))
        phase = .falling
        canHold = true
        fallTimer = 0
        lockTimer = 0
        lockResets = 0
        lastSpin = .none
        guard fits(p) else {
            current = p
            finish()
            return
        }
        var lower = p
        lower.origin.y -= 1
        if fits(lower) { p = lower }
        lowestY = p.origin.y
        current = p
        events.append(.spawned)
    }

    private mutating func finish() {
        phase = .over
        softDropping = false
        events.append(.gameOver)
    }

    private mutating func lock() {
        guard let p = current else { return }
        for c in p.cells { board[c.y][c.x] = p.kind }
        current = nil
        events.append(.locked(p))

        let full = (0..<Self.height).filter { y in board[y].allSatisfy { $0 != nil } }
        if full.isEmpty {
            combo = -1
            if lastSpin != .none {
                let points = (lastSpin == .full ? 400 : 100) * level
                award(points)
                addCharge(0.08)
                events.append(.spinNoLines(points: scored(points)))
            }
            if p.cells.allSatisfy({ $0.y >= Self.visibleHeight }) { finish() } else { spawn() }
            return
        }
        scoreClear(full)
        phase = .clearing(remaining: Self.clearDuration)
    }

    private func scored(_ points: Int) -> Int { isOverdrive ? points * 2 : points }
    private mutating func award(_ points: Int) { score += scored(points) }

    private mutating func scoreClear(_ full: [Int]) {
        let n = full.count
        combo += 1
        var points: Int
        var b2b = false
        if mode == .classic {
            points = [40, 100, 300, 1200][n - 1] * level
        } else {
            switch lastSpin {
            case .none: points = [100, 300, 500, 800][n - 1]
            case .mini: points = [200, 400, 800, 800][n - 1]
            case .full: points = [800, 1200, 1600, 1600][n - 1]
            }
            let difficult = n == 4 || lastSpin != .none
            if difficult && backToBack {
                b2b = true
                points = points * 3 / 2
            }
            backToBack = difficult
            points = (points + 50 * combo) * level
        }

        var bonus: [Int] = []
        if isOverdrive, let low = (0..<Self.height).first(where: { y in
            !full.contains(y) && board[y].contains { $0 != nil }
        }) {
            bonus = [low]
            points += 100 * level
        }

        award(points)
        addCharge([0.08, 0.2, 0.34, 0.55][n - 1] + (lastSpin == .none ? 0 : 0.2) + 0.02 * Double(min(combo, 5)))
        clearingRows = (full + bonus).sorted()
        events.append(.cleared(ClearInfo(rows: full, bonusRows: bonus, spin: lastSpin, combo: combo,
                                         backToBack: b2b, points: scored(points))))
        lines += clearingRows.count
        let newLevel = 1 + lines / 10
        if newLevel > level {
            level = newLevel
            events.append(.levelUp(level))
        }
    }

    private mutating func collapse() {
        let removed = clearingRows
        clearingRows = []
        for y in removed.reversed() { board.remove(at: y) }
        for _ in removed { board.append(Array(repeating: nil, count: Self.width)) }
        events.append(.collapsed(removed: removed))
        if mode == .outrun && stackHeight == 0 {
            let points = 2000 * level
            award(points)
            addCharge(0.5)
            events.append(.allClear(points: scored(points)))
        }
        spawn()
    }
}
