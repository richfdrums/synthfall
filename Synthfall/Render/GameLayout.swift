import SwiftUI

/// Where everything sits, shared by the Metal scene and the SwiftUI overlay.
/// Coordinates are points from the top-left of the full screen.
struct GameLayout: Equatable {
    var size: CGSize
    var board: CGRect
    var cell: CGFloat
    /// Side panels when there is room beside the board, else a strip above it.
    var isWide: Bool
    var hold: CGRect
    var next: CGRect
    var nextCount: Int
    var nextIsVertical: Bool { isWide }
    var stats: CGRect
    var meter: CGRect
    var footer: CGRect
    var pause: CGPoint

    init(size: CGSize, safe: EdgeInsets, classic: Bool) {
        self.size = size
        let usable = CGRect(x: safe.leading, y: safe.top,
                            width: max(1, size.width - safe.leading - safe.trailing),
                            height: max(1, size.height - safe.top - safe.bottom))
        let footerHeight: CGFloat = 48
        // 21 rows: one spare above the board for pieces entering.
        let wideCell = floor(min((usable.height - footerHeight - 14) / 21, (usable.width - 340) / 10))
        let side = (usable.width - wideCell * 10) / 2
        isWide = usable.width > 500 && wideCell >= 14

        if isWide {
            cell = max(6, wideCell)
            let w = cell * 10, h = cell * 20
            board = CGRect(x: usable.midX - w / 2, y: usable.minY + cell + 6 + max(0, (usable.height - footerHeight - 14 - cell * 21) / 2), width: w, height: h)
            let panel = min(190, side - 44)
            let left = board.minX - 34 - panel, right = board.maxX + 22
            hold = CGRect(x: left, y: board.minY, width: panel, height: panel * 0.72)
            nextCount = classic ? 1 : 5
            next = CGRect(x: right, y: board.minY, width: panel,
                          height: classic ? panel * 0.72 : min(panel * 2.7, h * 0.7))
            let top = classic ? board.minY : hold.maxY + 28
            stats = CGRect(x: left, y: top, width: panel, height: max(1, board.maxY - top))
            pause = CGPoint(x: right + panel - 22, y: board.maxY - 22)
        } else {
            let header: CGFloat = 104
            cell = max(6, min(floor((usable.width - 44) / 10), floor((usable.height - header - footerHeight - 8) / 20)))
            let w = cell * 10, h = cell * 20
            let slack = usable.height - header - footerHeight - 8 - h
            board = CGRect(x: usable.midX - w / 2, y: usable.minY + header + max(0, slack / 2), width: w, height: h)
            let x0 = max(usable.minX + 14, board.minX - 8), x1 = min(usable.maxX - 14, board.maxX + 8)
            let top = usable.minY + 2 // leaves room for pieces entering above the board
            let panelH: CGFloat = 78
            hold = CGRect(x: x0, y: top, width: 84, height: panelH)
            nextCount = classic ? 1 : 3
            let nextW: CGFloat = classic ? 84 : 138
            next = CGRect(x: x1 - nextW, y: top, width: nextW, height: panelH)
            let sx = classic ? x0 : hold.maxX + 8
            stats = CGRect(x: sx, y: top, width: max(1, next.minX - 8 - sx), height: panelH)
            pause = CGPoint(x: x1 - 20, y: board.maxY + 8 + footerHeight / 2)
        }
        meter = CGRect(x: board.minX - 15, y: board.minY, width: 5, height: board.height)
        footer = CGRect(x: board.minX, y: board.maxY + 8, width: board.width, height: footerHeight)
    }

    func center(x: CGFloat, y: CGFloat) -> CGPoint {
        CGPoint(x: board.minX + (x + 0.5) * cell, y: board.maxY - (y + 0.5) * cell)
    }

    func nextSlot(_ i: Int) -> CGRect {
        let inner = next.inset(by: UIEdgeInsets(top: 22, left: 6, bottom: 6, right: 6))
        if nextIsVertical {
            let h = inner.height / CGFloat(nextCount)
            return CGRect(x: inner.minX, y: inner.minY + h * CGFloat(i), width: inner.width, height: h)
        }
        let w = inner.width / CGFloat(nextCount)
        return CGRect(x: inner.minX + w * CGFloat(i), y: inner.minY, width: w, height: inner.height)
    }

    var holdSlot: CGRect { hold.inset(by: UIEdgeInsets(top: 22, left: 6, bottom: 6, right: 6)) }
}
