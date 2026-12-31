import Foundation
import Testing
@testable import SamePageApp

@MainActor
struct ReaderLayoutTests {
    @Test func spaceAndScale() {
        for size in [CGSize(width: 393, height: 794), CGSize(width: 794, height: 393)] {
            let layout = ReaderLayout(size: size, compact: true)
            #expect(abs(layout.top + size.height * layout.scale + 109 - size.height) < 0.01)
            #expect(ReaderLayout(size: size, compact: false).scale == 1)
        }
    }

    @Test func compactPageTaps() {
        for x: CGFloat in [20, 150, 280] {
            var gesture = ReaderGesture()
            let point = CGPoint(x: x, y: 120)
            gesture.begin(point, time: 0)
            #expect(gesture.end(point, time: 0.2, width: 300, compact: true) == .panel)
        }
    }
}
