import SwiftUI

struct FullCoverView: View {
    @Environment(\.dismiss) private var dismiss
    let image: CGImage
    var close: (() -> Void)?

    private func finish() {
        if let close { close() } else { dismiss() }
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.opacity(238/255).ignoresSafeArea()
            Image(decorative: image, scale: 1)
                .resizable().scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 60).padding(.bottom, 64).padding(.horizontal, 22)
            Button(action: finish) {
                Image("v2Close").resizable().frame(width: 21, height: 21)
            }
            .roundIcon().accessibilityLabel("Закрыть обложку")
            .padding(.top, 10).padding(.trailing, 22)
        }
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .accessibilityAction(.escape) { finish() }
        .accessibilityAddTraits(.isModal)
    }
}

#Preview("Полный просмотр") {
    if let image = ImageRenderer(content: LinearGradient(colors: [.orange, .brown],
        startPoint: .top, endPoint: .bottom).frame(width: 200, height: 300)).cgImage {
        FullCoverView(image: image)
    }
}
