import SwiftUI
import XCTest
@testable import Synthfall

final class LayoutTests: XCTestCase {
    func testEverythingFitsOnEveryScreen() {
        let screens: [(String, CGSize, EdgeInsets)] = [
            ("iPhone SE", CGSize(width: 375, height: 667), EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0)),
            ("iPhone 17", CGSize(width: 402, height: 874), EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)),
            ("iPhone Pro Max", CGSize(width: 440, height: 956), EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)),
            ("iPad mini", CGSize(width: 744, height: 1133), EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0)),
            ("iPad mini landscape", CGSize(width: 1133, height: 744), EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0)),
            ("iPad 13 landscape", CGSize(width: 1376, height: 1032), EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0)),
            ("iPad narrow window", CGSize(width: 420, height: 1000), EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0)),
        ]
        for (name, size, safe) in screens {
            for classic in [false, true] {
                let l = GameLayout(size: size, safe: safe, classic: classic)
                let bounds = CGRect(origin: .zero, size: size)
                for r in [l.board, l.hold, l.next, l.stats, l.meter, l.footer] {
                    XCTAssertTrue(bounds.contains(r), "\(name): \(r) leaves the screen")
                }
                XCTAssertGreaterThanOrEqual(l.cell, 18, name)
                XCTAssertGreaterThanOrEqual(l.board.minY, safe.top + l.cell * 0.9, "\(name): no room above the board")
                XCTAssertFalse(l.next.intersects(l.board), name)
                XCTAssertFalse(l.stats.intersects(l.board), name)
                XCTAssertFalse(l.stats.intersects(l.next), name)
                XCTAssertTrue(bounds.insetBy(dx: 20, dy: 20).contains(l.pause), name)
            }
        }
    }
}
