import XCTest
@testable import Synthfall

final class EngineTests: XCTestCase {
    /// Builds a board from rows listed top to bottom; "." is empty.
    private func board(_ rows: String...) -> [[PieceKind?]] {
        var b = GameEngine.emptyBoard
        for (y, row) in rows.reversed().enumerated() {
            for (x, ch) in row.enumerated() where ch != "." { b[y][x] = .j }
        }
        return b
    }

    private func finishClear(_ e: inout GameEngine) { e.update(GameEngine.clearDuration + 0.01) }

    func testRotationCyclesReturnHome() {
        for kind in PieceKind.allCases {
            var e = GameEngine(seed: 1, queue: [kind])
            for _ in 0..<3 { e.update(e.gravityInterval) }
            let start = e.current
            for _ in 0..<4 { XCTAssertTrue(e.rotate(clockwise: true)) }
            XCTAssertEqual(e.current, start)
            e.rotate(clockwise: true)
            e.rotate(clockwise: false)
            XCTAssertEqual(e.current, start)
        }
    }

    func testBagDealsEveryPieceOnce() {
        let e = GameEngine(seed: 42)
        let first = [e.current!.kind] + e.queue.prefix(6)
        XCTAssertEqual(Set(first).count, 7)
    }

    func testFourLineClearScoresAndCollapses() {
        var e = GameEngine(seed: 1, board: board(".#.......#", ".#########", ".#########", ".#########", ".#########"), queue: [.i])
        e.rotate(clockwise: false)
        while e.move(-1) {}
        let p = e.current!
        let distance = p.origin.y - e.dropped(p).origin.y
        e.hardDrop()
        XCTAssertEqual(e.score, 800 + distance * 2)
        XCTAssertEqual(e.lines, 4)
        finishClear(&e)
        XCTAssertEqual(e.stackHeight, 1)
        XCTAssertNotNil(e.board[0][1])
        XCTAssertNotNil(e.board[0][9])
    }

    func testWallKick() {
        var e = GameEngine(seed: 1, queue: [.t])
        e.update(e.gravityInterval)
        e.rotate(clockwise: true)
        while e.move(-1) {}
        XCTAssertEqual(e.current?.origin.x, 0)
        XCTAssertTrue(e.rotate(clockwise: true))
        XCTAssertEqual(e.current?.origin.x, 1)

        var c = GameEngine(mode: .classic, seed: 1, queue: [.t])
        c.update(c.gravityInterval)
        c.rotate(clockwise: true)
        while c.move(-1) {}
        XCTAssertFalse(c.rotate(clockwise: true), "Classic has no kicks")
    }

    func testTSpinDouble() {
        var e = GameEngine(seed: 1, board: board("####......", "###...####", "####.#####"), queue: [.t])
        e.rotate(clockwise: true)
        // Lower the upright T into the notch, then twist it under the overhang.
        while e.current!.origin.y > 1 { e.update(e.gravityInterval) }
        XCTAssertEqual(e.current?.origin, Cell(x: 4, y: 1))
        XCTAssertTrue(e.rotate(clockwise: true))
        let before = e.score
        e.hardDrop()
        XCTAssertEqual(e.lines, 2)
        XCTAssertEqual(e.score - before, 1200)
        XCTAssertTrue(e.backToBack)
    }

    func testHoldOncePerPiece() {
        var e = GameEngine(seed: 1, queue: [.t, .s])
        XCTAssertTrue(e.hold())
        XCTAssertEqual(e.held, .t)
        XCTAssertEqual(e.current?.kind, .s)
        XCTAssertFalse(e.hold())
        e.hardDrop()
        XCTAssertTrue(e.hold())
        XCTAssertEqual(e.current?.kind, .t)
    }

    func testLockDelayAndResetLimit() {
        var e = GameEngine(seed: 1, queue: [.o])
        while e.dropped(e.current!) != e.current! { e.update(e.gravityInterval) }
        let kind = e.current!.kind
        var presses = 0
        while e.stackHeight == 0 && presses < 100 {
            e.update(0.4)
            e.move(presses % 2 == 0 ? 1 : -1)
            presses += 1
        }
        XCTAssertEqual(kind, .o)
        XCTAssertGreaterThan(presses, 10)
        XCTAssertLessThan(presses, 20, "Moves cannot postpone locking forever")
    }

    func testOverdriveDoublesScoreAndVaporizesBottomRow() {
        var e = GameEngine(seed: 1, board: board("######....", "##.#######", "#.########"), queue: [.i], charge: 1)
        XCTAssertTrue(e.triggerOverdrive())
        XCTAssertFalse(e.triggerOverdrive())
        while e.move(1) {}
        let before = e.score
        let p = e.current!
        let distance = p.origin.y - e.dropped(p).origin.y
        e.hardDrop()
        XCTAssertEqual(e.score - before, distance * 2 + (100 + 100) * 2)
        XCTAssertEqual(e.clearingRows, [0, 2])
        finishClear(&e)
        XCTAssertEqual(e.stackHeight, 1)
        XCTAssertNil(e.board[0][2])
    }

    func testOverdriveExpires() {
        var e = GameEngine(seed: 1, charge: 1)
        e.triggerOverdrive()
        for _ in 0..<(Int(GameEngine.overdriveDuration * 10) + 5) { e.update(0.1) }
        XCTAssertFalse(e.isOverdrive)
    }

    func testOnBeatDropCharges() {
        var e = GameEngine(seed: 1)
        e.hardDrop(onBeat: true)
        XCTAssertEqual(e.charge, GameEngine.onBeatCharge, accuracy: 1e-9)
        var c = GameEngine(mode: .classic, seed: 1)
        c.hardDrop(onBeat: true)
        XCTAssertEqual(c.charge, 0)
    }

    func testStackingToTheTopEndsTheGame() {
        var e = GameEngine(seed: 3)
        for _ in 0..<60 { e.hardDrop() ; if e.isOver { break } }
        XCTAssertTrue(e.isOver)
        let score = e.score
        e.update(10)
        e.hardDrop()
        XCTAssertEqual(e.score, score)
    }

    func testRandomPlayKeepsBoardConsistent() {
        for mode in GameMode.allCases {
            for seed in 0..<40 as Range<UInt64> {
                var e = GameEngine(mode: mode, seed: seed)
                var rng = SeededRNG(seed: seed &+ 99)
                for _ in 0..<2500 where !e.isOver {
                    switch Int.random(in: 0..<9, using: &rng) {
                    case 0, 1: e.move(-1)
                    case 2, 3: e.move(1)
                    case 4: e.rotate(clockwise: true)
                    case 5: e.rotate(clockwise: false)
                    case 6: e.hold()
                    case 7: e.hardDrop(onBeat: Bool.random(using: &rng))
                    default: e.triggerOverdrive()
                    }
                    e.update(0.05)
                    XCTAssertEqual(e.board.count, GameEngine.height)
                    if let p = e.current, !e.isOver { XCTAssertTrue(e.fits(p)) }
                }
            }
        }
    }
}
