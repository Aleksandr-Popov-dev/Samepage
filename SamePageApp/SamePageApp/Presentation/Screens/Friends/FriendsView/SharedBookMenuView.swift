import SwiftUI

struct SharedBookMenuView: View {
    @Environment(\.dismiss) private var dismiss
    let item: LibraryItem
    let perform: (LibraryBookStatus) -> Void

    var body: some View {
        BookDetailsView(book: BookDetails(item), back: { dismiss() }) {
            if item.canTakeFromProfile {
                HStack(spacing: 9) {
                    ReadBookButton { perform(.reading) }
                    Button { perform(.postponed) } label: {
                        Label { Text("В отложенное") } icon: { Image("v2Later").resizable().frame(width: 19, height: 19) }
                    }
                    .accessibilityIdentifier("postpone-shared")
                }
            } else {
                Text("Книга доступна только по личной рекомендации")
                    .multilineTextAlignment(.center).foregroundStyle(Theme.muted)
            }
        }
    }
}

#Preview("Личная загрузка") {
    SharedBookMenuView(item: LibraryItem(
        id: UUID(), title: "Книга", author: "Автор", language: "ru",
        status: .reading, progress: 0.43, updatedAt: .now
    )) { _ in }
}

#Preview("Опубликованная книга") {
    SharedBookMenuView(item: LibraryItem(
        id: UUID(), title: "Книга", author: "Автор", language: "ru",
        status: .reading, progress: 0.43, updatedAt: .now, isPublished: true
    )) { _ in }
}
