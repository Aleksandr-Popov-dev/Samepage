import SwiftUI

struct BookPresentation<Item: Identifiable, Details: View>: ViewModifier {
    @Binding var item: Item?
    @Binding var origin: CoverOrigin?
    @ViewBuilder let details: (Item) -> Details
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var returning = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(returning && !reduced ? 0.97 : 1)
            .opacity(returning && !reduced ? 0 : 1)
            .background {
                Color.clear
                    .fullScreenCover(item: $item, onDismiss: restore) { selection in
                        details(selection)
                            .environment(\.coverOrigin, origin)
                            .transaction { $0.disablesAnimations = false }
                    }
                    .transaction { $0.disablesAnimations = true }
            }
    }

    private func restore() {
        origin = nil
        guard !reduced else { return }
        returning = true
        Task { @MainActor in
            await Task.yield()
            withAnimation(.timingCurve(0.2, 0.72, 0.24, 1, duration: 0.24)) { returning = false }
        }
    }
}

extension View {
    func bookPresentation<Item: Identifiable, Details: View>(
        item: Binding<Item?>, origin: Binding<CoverOrigin?> = .constant(nil),
        @ViewBuilder details: @escaping (Item) -> Details
    ) -> some View {
        modifier(BookPresentation(item: item, origin: origin, details: details))
    }
}
