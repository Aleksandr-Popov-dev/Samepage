import Foundation

struct ReaderGesture {
    private var start: CGPoint?
    private var moved = false
    private var lastTap: (point: CGPoint, time: TimeInterval)?
    private var began: TimeInterval = 0

    var canHold: Bool { start != nil && moved == false }

    mutating func begin(_ point: CGPoint, time: TimeInterval) {
        start = point
        began = time
        moved = false
    }

    mutating func move(_ point: CGPoint) {
        guard let start else { return }
        if hypot(point.x - start.x, point.y - start.y) > 10 { moved = true }
    }

    mutating func cancel() {
        self = ReaderGesture()
    }

    mutating func end(_ point: CGPoint, time: TimeInterval, width: CGFloat, compact: Bool) -> ReaderAction? {
        guard let start else { return nil }
        move(point)
        let previous = lastTap
        lastTap = nil
        self.start = nil
        let dx = point.x - start.x
        let dy = point.y - start.y
        if abs(dx) >= 40 && abs(dx) > abs(dy) * 1.3 {
            return dx < 0 ? .next : .previous
        }
        guard moved == false, (0...width).contains(start.x) else { return nil }
        if compact { return .panel }
        guard time < began + 0.4 else { return nil }
        if start.x < width / 3 { return .previous }
        if start.x > 2 * width / 3 { return .next }
        if let previous, time <= previous.time + 0.32,
           hypot(previous.point.x - start.x, previous.point.y - start.y) < 48 {
            return .panel
        }
        lastTap = (start, time)
        return nil
    }
}
