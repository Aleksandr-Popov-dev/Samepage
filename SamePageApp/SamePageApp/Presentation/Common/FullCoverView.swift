import SwiftUI

struct FullCoverView: View {
    @Environment(\.dismiss) private var dismiss
    let image: CGImage

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.opacity(238/255).ignoresSafeArea()
            Image(decorative: image, scale: 1)
                .resizable().scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 60).padding(.bottom, 64).padding(.horizontal, 22)
            Button { dismiss() } label: {
                Image(systemName: "xmark").frame(width: 44, height: 44)
                    .foregroundStyle(.white).background(.white.opacity(0.15), in: Circle())
            }
            .accessibilityLabel("Закрыть обложку")
            .padding(.top, 12).padding(.trailing, 22)
        }
        .contentShape(Rectangle())
        .onTapGesture { dismiss() }
        .accessibilityAction(.escape) { dismiss() }
        .presentationBackground(.clear)
    }
}

#Preview("Полный просмотр") {
    if let image = ImageRenderer(content: LinearGradient(colors: [.orange, .brown],
        startPoint: .top, endPoint: .bottom).frame(width: 200, height: 300)).cgImage {
        FullCoverView(image: image)
    }
}
