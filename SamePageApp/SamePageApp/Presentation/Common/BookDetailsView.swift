import SwiftUI

struct BookDetailsView<Actions: View>: View {
    let book: BookDetails
    let back: () -> Void
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Button("Назад", systemImage: "chevron.left", action: back)
                    .roundIcon().frame(maxWidth: .infinity, alignment: .leading)
                if book.cover != nil {
                    BookCoverView(id: book.id, cover: book.cover, detail: true)
                        .frame(width: 132, height: 198)
                }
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
        .background(Color.black.ignoresSafeArea())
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
