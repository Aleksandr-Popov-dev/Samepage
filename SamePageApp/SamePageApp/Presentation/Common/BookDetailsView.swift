import SwiftUI

struct BookDetailsView<Actions: View>: View {
    @Environment(\.coverLoader) private var loader
    @StateObject private var cover: CoverViewModel
    @State private var leaving = false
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

    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.coverOrigin) private var source
    @State private var revealed = false
    @State private var backgroundExpanded = false

    var body: some View {
        let origin = source?.id == book.id && !reduced ? source : nil
        ZStack {
            BookBackdrop(image: cover.image, origin: origin, expanded: backgroundExpanded || origin == nil, leaving: leaving)
            ScrollView {
                VStack(spacing: 0) {
                    toolbar.padding(.bottom, 54)
                    Text(book.title).font(.system(size: 37, weight: .bold)).tracking(-1.15)
                        .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    if !book.subtitle.isEmpty {
                        Text(book.subtitle).font(.system(size: 21, weight: .medium))
                            .foregroundStyle(.white.opacity(218/255)).multilineTextAlignment(.center)
                            .padding(.top, 12)
                    }
                    progress.padding(.horizontal, 6).padding(.top, 42).padding(.bottom, 26)
                    if let text = book.description {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Описание").font(.system(size: 18, weight: .semibold))
                                .accessibilityAddTraits(.isHeader)
                            Text(text).font(.system(size: 15)).lineSpacing(4.3)
                                .foregroundStyle(.white.opacity(224/255))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6).padding(.bottom, 24)
                    }
                    VStack(spacing: 12) { actions() }
                        .environment(\.leavingBookDetails, $leaving)
                        .buttonStyle(DetailButtonStyle()).labelStyle(BookActionStyle())
                    if let source = book.source {
                        Link(source.absoluteString, destination: source).font(.footnote).padding(.top, 22)
                    }
                    if let text = book.attribution, !text.isEmpty {
                        Text(text).font(.footnote).foregroundStyle(Theme.muted).padding(.top, 12)
                    }
                }
                .padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 40)
                .frame(maxWidth: 600).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .opacity(leaving ? 0 : revealed || reduced ? 1 : 0)
            .offset(y: revealed || reduced ? 0 : origin == nil ? 26 : 14)
            .accessibilityHidden(expanded)
            if expanded, let image = cover.image {
                FullCoverView(image: image) {
                    withAnimation(reduced ? nil : .easeIn(duration: 0.19)) { expanded = false }
                    coverFocused = true
                }
                .transition(reduced ? .identity : .opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .allowsHitTesting(!leaving)
        .presentationBackground(.clear)
        .onAppear {
            withAnimation(reduced ? nil : .timingCurve(0.36, 0, 0.14, 1, duration: 0.58)) {
                backgroundExpanded = true
            }
            let animation = origin == nil
                ? Animation.timingCurve(0.2, 0.72, 0.24, 1, duration: 0.32)
                : Animation.easeOut(duration: 0.36).delay(0.22)
            withAnimation(reduced ? nil : animation) { revealed = true }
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
        .accessibilityAction(.escape) {
            if expanded { expanded = false; coverFocused = true } else { back() }
        }
    }

    private var toolbar: some View {
        HStack {
            Button(action: back) {
                Image("v2Next").resizable().frame(width: 21, height: 21).rotationEffect(.degrees(180))
            }
            .roundIcon().accessibilityLabel("Назад")
            Spacer()
            if cover.image != nil {
                Button {
                    withAnimation(reduced ? nil : .easeOut(duration: 0.3)) { expanded = true }
                } label: {
                    Image("v2ExpandCover").resizable().frame(width: 21, height: 21)
                }
                .roundIcon().accessibilityLabel("Посмотреть обложку").accessibilityFocused($coverFocused)
            } else if cover.loading {
                ProgressView().accessibilityLabel("Загрузка…")
            }
        }
    }

    private var progress: some View {
        let finished = book.progress >= 1
        return VStack(spacing: 10) {
            HStack {
                Text("Прогресс чтения").font(.system(size: 15, weight: .medium))
                Spacer()
                Text("\(book.percent)%").font(.system(size: 18, weight: .bold)).monospacedDigit()
                    .foregroundStyle(finished ? Theme.success : Theme.text)
                    .accessibilityIdentifier("details-progress")
            }
            GeometryReader { proxy in
                Capsule().fill(.white.opacity(50/255))
                    .overlay(alignment: .leading) {
                        Capsule().fill(finished ? Theme.success : Theme.accent)
                            .frame(width: proxy.size.width * book.progress)
                    }
            }
            .frame(height: 7).accessibilityHidden(true)
        }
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
