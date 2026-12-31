import SwiftUI

struct ScreenEntrance<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let value: Value
    let distance: CGFloat
    let duration: Double
    @State private var visible = true
    @State private var previous: Value?

    func body(content: Content) -> some View {
        content
            .opacity(visible || reduced ? 1 : 0)
            .offset(x: visible || reduced ? 0 : distance)
            .task(id: value) {
                let animate = previous != nil && previous != value && !reduced
                previous = value
                guard animate else { visible = true; return }
                visible = false
                await Task.yield()
                guard !Task.isCancelled else { return }
                withAnimation(.timingCurve(0.2, 0.72, 0.24, 1, duration: duration)) { visible = true }
            }
    }
}
