import GameController
import UIKit

enum Control: CaseIterable { case left, right, down, drop, clockwise, counterclockwise, hold, overdrive, pause }

/// Hardware keyboards and game controllers, polled once per frame.
struct HardwareInput {
    private static let repeatDelay = 0.16
    private static let repeatInterval = 0.035

    private(set) var held: Set<Control> = []
    private var repeatTimer = 0.0
    private var direction: Control?

    private static let keys: [(GCKeyCode, Control)] = [
        (.leftArrow, .left), (.keyA, .left), (.rightArrow, .right), (.keyD, .right),
        (.downArrow, .down), (.keyS, .down), (.spacebar, .drop),
        (.upArrow, .clockwise), (.keyW, .clockwise), (.keyX, .clockwise), (.keyZ, .counterclockwise),
        (.keyC, .hold), (.leftShift, .hold), (.keyV, .overdrive), (.returnOrEnter, .overdrive),
        (.escape, .pause), (.keyP, .pause),
    ]

    private func pressed() -> Set<Control> {
        var s: Set<Control> = []
        if let k = GCKeyboard.coalesced?.keyboardInput {
            for (code, control) in Self.keys where k.button(forKeyCode: code)?.isPressed == true { s.insert(control) }
        }
        for g in GCController.controllers().compactMap(\.extendedGamepad) {
            if g.dpad.left.isPressed || g.leftThumbstick.xAxis.value < -0.5 { s.insert(.left) }
            if g.dpad.right.isPressed || g.leftThumbstick.xAxis.value > 0.5 { s.insert(.right) }
            if g.dpad.down.isPressed || g.leftThumbstick.yAxis.value < -0.6 { s.insert(.down) }
            if g.dpad.up.isPressed { s.insert(.drop) }
            if g.buttonA.isPressed { s.insert(.clockwise) }
            if g.buttonB.isPressed { s.insert(.counterclockwise) }
            if g.buttonX.isPressed || g.leftShoulder.isPressed || g.rightShoulder.isPressed { s.insert(.hold) }
            if g.buttonY.isPressed || g.rightTrigger.isPressed { s.insert(.overdrive) }
            if g.buttonMenu.isPressed { s.insert(.pause) }
        }
        return s
    }

    /// Returns the controls that fire this frame, including auto-repeated moves.
    mutating func poll(_ dt: Double) -> [Control] {
        let now = pressed()
        var fired = Control.allCases.filter { now.contains($0) && !held.contains($0) }
        if let d = fired.last(where: { $0 == .left || $0 == .right }) {
            direction = d
            repeatTimer = -Self.repeatDelay
        } else if let d = direction, now.contains(d) {
            repeatTimer += dt
            while repeatTimer >= 0 {
                fired.append(d)
                repeatTimer -= Self.repeatInterval
            }
        } else {
            direction = now.contains(.left) ? .left : now.contains(.right) ? .right : nil
            repeatTimer = -Self.repeatDelay
        }
        held = now
        return fired
    }
}

/// Turns one finger into moves, turns and drops.
struct TouchInput {
    enum Action { case move(Int), rotate(clockwise: Bool), drop, hold }

    private(set) var softDrop = false
    private var anchor = CGPoint.zero
    private var samples: [(t: Double, p: CGPoint)] = []
    private var began = 0.0
    private var moved = false
    private var verticalSince: Double?
    private var active = false

    mutating func begin(_ p: CGPoint, at t: Double) {
        self = TouchInput()
        active = true
        anchor = p
        began = t
        samples = [(t, p)]
    }

    mutating func move(_ p: CGPoint, at t: Double, cell: CGFloat) -> [Action] {
        guard active else { return [] }
        samples.append((t, p))
        samples.removeAll { t - $0.t > 0.09 }
        var out: [Action] = []
        let step = max(cell * 0.9, 22) * (softDrop ? 1.4 : 1)
        while abs(p.x - anchor.x) >= step, abs(p.x - anchor.x) > abs(p.y - anchor.y) * 0.8 || softDrop {
            let dir: CGFloat = p.x > anchor.x ? 1 : -1
            out.append(.move(Int(dir)))
            anchor.x += dir * step
            if !softDrop { anchor.y = p.y }
            moved = true
        }
        let dy = p.y - anchor.y
        if dy > 26 {
            moved = true
            verticalSince = verticalSince ?? t
        } else if softDrop && dy < 8 {
            softDrop = false
            verticalSince = nil
        }
        return out
    }

    /// A downward drag becomes a soft drop once it is clearly not a flick.
    mutating func tick(at t: Double) {
        if active, let v = verticalSince, t - v > 0.13 { softDrop = true }
    }

    mutating func end(_ p: CGPoint, at t: Double, width: CGFloat) -> Action? {
        guard active else { return nil }
        defer { self = TouchInput() }
        let first = samples.first { t - $0.t <= 0.1 } ?? (t: t, p: p)
        let dt = max(t - first.t, 0.008)
        let v = CGVector(dx: (p.x - first.p.x) / dt, dy: (p.y - first.p.y) / dt)
        let dy = p.y - anchor.y
        if abs(v.dy) > abs(v.dx) * 1.3 {
            if v.dy > 650, dy > 24 { return .drop }
            if v.dy < -450, dy < -24 { return .hold }
        }
        if !moved, t - began < 0.35, hypot(p.x - anchor.x, dy) < 16 { return .rotate(clockwise: p.x > width / 2) }
        return nil
    }

    /// Stops a drag from carrying over to the next piece.
    mutating func pieceLocked() {
        if softDrop || verticalSince != nil { self = TouchInput() }
    }

    mutating func cancel() { self = TouchInput() }
}

final class Haptics {
    var enabled = true
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let notice = UINotificationFeedbackGenerator()

    func tap() { if enabled { light.impactOccurred(intensity: 0.45) } }
    func turn() { if enabled { light.impactOccurred(intensity: 0.7) } }
    func drop() { if enabled { rigid.impactOccurred() } }
    func boom() { if enabled { heavy.impactOccurred() } }
    func success() { if enabled { notice.notificationOccurred(.success) } }
    func failure() { if enabled { notice.notificationOccurred(.error) } }
}
