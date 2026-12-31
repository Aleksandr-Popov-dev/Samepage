import SwiftUI

struct BookDetailsView<Actions: View>: View {
    @Environment(\.coverLoader) private var loader
    @StateObject private var cover: CoverViewModel
    @State private var expanded = false
    @AccessibilityFocusState private var coverFocused: Bool
    let book: BookDetails
    let back: () -> Void
    @ViewBuilder let actions: () -> Actions

    init(book: BookDetails, back: @escaping () -> Void,
         cover: CoverViewModel? = nil, @ViewBuilder actions: @escaping () -> Actions) {
        self.book = book
        self.back = back
        self.actions = actions
        _cover = StateObject(wrappedValue: cover ?? CoverViewModel())
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Button("Назад", systemImage: "chevron.left", action: back).roundIcon()
                    Spacer()
                    if let image = cover.image {
                        Button("Посмотреть обложку", systemImage: "arrow.up.left.and.arrow.down.right") {
                            expanded = true
                        }
                        .roundIcon()
                        .accessibilityFocused($coverFocused)
                        .fullScreenCover(isPresented: $expanded, onDismiss: { coverFocused = true }) {
                            FullCoverView(image: image)
                        }
                    } else if cover.loading {
                        ProgressView().accessibilityLabel("Загрузка…")
                    }
                }
                .padding(.bottom, 40)
                Text(book.title).font(.largeTitle.bold()).multilineTextAlignment(.center)
                if !book.subtitle.isEmpty {
                    Text(book.subtitle).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                }
                HStack {
                    Text("Прогресс чтения")
                    Spacer()
                    Text("\(book.percent)%").monospacedDigit().accessibilityIdentifier("details-progress")
                }
                ProgressView(value: book.progress).accessibilityHidden(true)
                actions()
                if let source = book.source { Link(source.absoluteString, destination: source) }
                if let text = book.attribution, !text.isEmpty { Text(text).font(.footnote) }
            }
            .padding(22)
        }
        .background {
            Color.black.overlay {
                if let image = cover.image {
                    Image(decorative: image, scale: 1)
                        .resizable().scaledToFill().padding(-36)
                        .blur(radius: 22).saturation(1.3).opacity(0.58)
                        .overlay {
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0),
                                    .init(color: .black.opacity(0.2), location: 0.29),
                                    .init(color: .black.opacity(0.6), location: 0.65),
                                    .init(color: .black.opacity(0.867), location: 1)
                                ], startPoint: .top, endPoint: .bottom
                            )
                        }
                }
            }
            .clipped().ignoresSafeArea()
        }
        .task(id: book.id) {
            if let loader, cover.image == nil {
                await cover.load(id: book.id, cover: book.cover, thumbnail: false, using: loader)
            }
        }
        .foregroundStyle(Theme.text)
        .tint(Theme.accent)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, back)
    }
}

#Preview("Без обложки и автора") {
    BookDetailsView(book: BookDetails(CatalogItem(id: UUID(), title: "Метель", author: "")), back: {}) {
        Text("Книга доступна только по личной рекомендации")
    }
}

#if DEBUG
extension BookDetailsView where Actions == Text {
    static func preview(loading: Bool) -> some View {
        let image = ImageRenderer(content: LinearGradient(
            colors: [.orange, .brown], startPoint: .top, endPoint: .bottom
        ).frame(width: 200, height: 300)).cgImage
        let book = CatalogItem(id: UUID(), title: "Метель", author: "А. С. Пушкин")
        return BookDetailsView(
            book: BookDetails(book), back: {},
            cover: CoverViewModel(image: loading ? nil : image, loading: loading)
        ) { Text("В библиотеке") }
    }
}

#Preview("Загрузка обложки") { BookDetailsView.preview(loading: true) }
#Preview("Обложка загружена") { BookDetailsView.preview(loading: false) }
#endif
