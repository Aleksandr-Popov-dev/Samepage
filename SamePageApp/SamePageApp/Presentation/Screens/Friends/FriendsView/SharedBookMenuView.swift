import SwiftUI

struct SharedBookMenuView: View {
    @Environment(\.dismiss) private var dismiss
    let item: LibraryItem
    let perform: (LibraryBookStatus) -> Void

    var body: some View {
        BookDetailsView(book: BookDetails(item), back: { dismiss() }) {
            Button("Читать", systemImage: "book") { perform(.reading) }
            Button("Отложенное", systemImage: "bookmark") { perform(.postponed) }
                .accessibilityIdentifier("postpone-shared")
        }
        .labelStyle(BookActionStyle())
        .buttonStyle(.plain)
    }

}

#Preview("Меню книги") {
    SharedBookMenuView(item: LibraryItem(
        id: UUID(), title: "Книга", author: "Автор", language: "ru",
        status: .reading, progress: 0.43, updatedAt: .now
    )) { _ in }
}
