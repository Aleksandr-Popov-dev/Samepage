import SwiftUI

extension EnvironmentValues {
    @Entry var coverLoader: LoadCoverUseCase?
}

struct BookCoverView: View {
    @Environment(\.coverLoader) private var loader
    @StateObject private var model: CoverViewModel
    @State private var expanded = false
    @AccessibilityFocusState private var focused: Bool
    let id: UUID
    let cover: BookCover?
    let detail: Bool

    init(id: UUID, cover: BookCover?, detail: Bool = false,
         model: CoverViewModel? = nil) {
        self.id = id
        self.cover = cover
        self.detail = detail
        _model = StateObject(wrappedValue: model ?? CoverViewModel())
    }

    var body: some View {
        ZStack {
            if detail, let image = model.image {
                Button { expanded = true } label: {
                    artwork.overlay(alignment: .topTrailing) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .foregroundStyle(.white).frame(width: 40, height: 40)
                            .background(.black.opacity(0.65), in: Circle()).padding(4)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Посмотреть обложку")
                .accessibilityFocused($focused)
                .fullScreenCover(isPresented: $expanded, onDismiss: { focused = true }) {
                    FullCoverView(image: image)
                }
            } else {
                artwork.accessibilityHidden(true)
            }
        }
        .task(id: [id.uuidString, cover?.fullUrl ?? "", detail.description]) {
            if let loader {
                await model.load(id: id, cover: cover, thumbnail: !detail, using: loader)
            }
        }
    }

    private var artwork: some View {
        Color(red: 24/255, green: 24/255, blue: 25/255)
            .overlay {
                if let image = model.image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                } else if model.loading {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "book").foregroundStyle(Theme.muted)
                }
            }
            .clipped()
    }
}

#Preview("Список, выдача и сведения без картинки") {
    HStack {
        BookCoverView(id: UUID(), cover: nil).frame(width: 74, height: 74).clipShape(Circle())
        BookCoverView(id: UUID(), cover: nil).frame(width: 137, height: 205.5).clipShape(.rect(cornerRadius: 10))
        BookCoverView(id: UUID(), cover: nil, detail: true).frame(width: 96, height: 144)
    }
}

#Preview("Загрузка и доступная обложка") {
    let image = ImageRenderer(content: LinearGradient(colors: [.orange, .brown],
        startPoint: .top, endPoint: .bottom).frame(width: 200, height: 300)).cgImage
    HStack {
        BookCoverView(id: UUID(), cover: nil, model: CoverViewModel(loading: true))
            .frame(width: 74, height: 74).clipShape(Circle())
        BookCoverView(id: UUID(), cover: nil, model: CoverViewModel(image: image))
            .frame(width: 137, height: 205.5).clipShape(.rect(cornerRadius: 10))
        BookCoverView(id: UUID(), cover: nil, detail: true, model: CoverViewModel(image: image))
            .frame(width: 96, height: 144)
    }
}
