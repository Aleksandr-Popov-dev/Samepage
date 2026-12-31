import SwiftUI

struct ListFade: ViewModifier {
    @State private var scrolled = false

    func body(content: Content) -> some View {
        content.scrollIndicators(.hidden)
            .onScrollGeometryChange(for: Bool.self) { scroll in
                scroll.contentOffset.y + scroll.contentInsets.top > 1
            } action: { _, value in scrolled = value }
            .mask {
                GeometryReader { proxy in
                    let height = max(1, proxy.size.height)
                    LinearGradient(stops: [
                        .init(color: scrolled ? .clear : .black, location: 0),
                        .init(color: .black, location: min(0.15, 16 / height)),
                        .init(color: .black, location: max(0.3, 1 - 112 / height)),
                        .init(color: .clear, location: max(0.8, 1 - 32 / height))
                    ], startPoint: .top, endPoint: .bottom)
                }
            }
    }
}
