import SwiftUI

struct BookBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let image: CGImage?
    let origin: CoverOrigin?
    let expanded: Bool
    var leaving = false

    var body: some View {
        GeometryReader { proxy in
            let screen = proxy.frame(in: .global)
            let final = screen.insetBy(dx: -36, dy: -36)
            let initial = origin?.frame ?? final
            let rect = expanded ? final : initial
            Color.black.opacity(expanded || origin == nil ? 1 : 0)
                .animation(reduced ? nil : .easeIn(duration: 0.26), value: expanded)
            if let artwork = image ?? origin?.image {
                Image(decorative: artwork, scale: 1)
                    .resizable().scaledToFill()
                    .frame(width: rect.width, height: rect.height,
                           alignment: Alignment(horizontal: .center, vertical: expanded ? .center : .coverQuarter))
                    .clipShape(.rect(cornerRadius: expanded ? 0 : 37))
                    .blur(radius: expanded ? 22 : 0)
                    .saturation(expanded ? 1.3 : 1)
                    .scaleEffect(leaving ? 1.12 : 1)
                    .opacity(leaving ? 0 : expanded ? 0.58 : 1)
                    .position(x: rect.midX - screen.minX, y: rect.midY - screen.minY)
            }
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .black.opacity(0.2), location: 0.29),
                .init(color: .black.opacity(0.6), location: 0.65),
                .init(color: .black.opacity(0.867), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            .opacity(expanded ? 1 : 0)
        }
        .clipped().ignoresSafeArea().accessibilityHidden(true)
    }
}

#Preview("Чёрный фон") { BookBackdrop(image: nil, origin: nil, expanded: true) }
