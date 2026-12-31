import Foundation
import Testing
@testable import SamePageApp

extension BookViewModel {
    func tapPage(at x: CGFloat) {
        let point = CGPoint(x: x, y: 100)
        let now = ProcessInfo.processInfo.systemUptime
        beginTouch(point, time: now)
        endTouch(point, time: now)
    }
}

@MainActor
struct ReaderGestureTests {
    @Test func thresholds() {
        var g = ReaderGesture()
        func touch(_ x: CGFloat, _ dx: CGFloat, _ dy: CGFloat, _ time: Double = 0) -> ReaderAction? {
            g.begin(CGPoint(x: x, y: 20), time: time)
            return g.end(CGPoint(x: x + dx, y: 20 + dy), time: time, width: 402, compact: false)
        }
        #expect(touch(134, 0, 0) == nil)
        #expect(touch(182, 0, 0, 0.2) == nil)
        #expect(touch(182, 0, 0, 0.521) == nil)
        #expect(touch(200, 0, 0, 0.841) == .panel)
        #expect(touch(268, 0, 0) == nil)
        #expect(touch(100, 6, 8) == .previous)
        #expect(touch(300, 11, 0) == nil)
        #expect(touch(300, -39, 0) == nil)
        #expect(touch(300, -40, 0) == .next)
        #expect(touch(300, 52, 40) == nil)
        #expect(touch(300, 53, 40) == .previous)
        #expect(touch(300, 45, 80) == nil)
    }

    @Test func interruptions() {
        var g = ReaderGesture()
        g.begin(.zero, time: 0)
        g.move(CGPoint(x: 11, y: 0))
        #expect(g.canHold == false)
        #expect(g.end(.zero, time: 0.1, width: 400, compact: false) == nil)
        g.begin(.zero, time: 0)
        g.cancel()
        #expect(g.end(.zero, time: 0.1, width: 400, compact: false) == nil)
        g.begin(.zero, time: 0)
        #expect(g.end(.zero, time: 0.4, width: 400, compact: false) == nil)
    }
}
