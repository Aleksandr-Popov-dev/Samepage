import SwiftUI

struct SharedBookMenuView: View {
    @Environment(\.dismiss) private var dismiss
    let item: LibraryItem
    let perform: (LibraryBookStatus) -> Void

    var body: some View {
        NavigationStack {
            List {
                Text(item.title).font(.title2.bold())
                Button("Читать", systemImage: "book") { perform(.reading) }
                Button("Отложенное", systemImage: "bookmark") { perform(.postponed) }
                    .accessibilityIdentifier("postpone-shared")
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Закрыть", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview("Меню книги") {
    SharedBookMenuView(item: LibraryItem(
        id: UUID(), title: "Книга", author: "Автор", language: "ru",
        status: .reading, progress: 0.43, updatedAt: .now
    )) { _ in }
}
