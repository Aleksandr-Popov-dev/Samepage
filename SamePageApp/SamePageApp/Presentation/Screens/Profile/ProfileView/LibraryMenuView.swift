import SwiftUI

struct LibraryMenuView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var recommending = false
    @State private var confirmsRemoval = false
    let item: LibraryItem
    let perform: (LibraryAction) -> Void

    var body: some View {
        BookDetailsView(book: BookDetails(item), back: { dismiss() }) {
            Button("Читать", systemImage: "book") { perform(.status(.reading)) }
            Button("Порекомендовать", systemImage: "paperplane") { recommending = true }
            if item.status != .finished {
                Button("Прочитано", systemImage: "checkmark.circle") { perform(.status(.finished)) }
                    .accessibilityIdentifier("mark-finished")
            }
            if item.status != .postponed {
                Button("В отложенное", systemImage: "clock") { perform(.status(.postponed)) }
                    .accessibilityIdentifier("mark-postponed")
            }
            Button("Удалить", systemImage: "trash", role: .destructive) {
                confirmsRemoval = true
            }
            .labelStyle(BookActionStyle(destructive: true))
        }
        .labelStyle(BookActionStyle())
        .buttonStyle(.plain)
        .sheet(isPresented: $recommending) {
            RecommendationView(choice: .friendFor(item)) { recommending = false }
                .presentationDetents([.fraction(0.83)])
        }
        .confirmRemoval("Удалить книгу из библиотеки?", message: "Прогресс чтения сбросится.",
                        presented: $confirmsRemoval) { perform(.delete) }
    }

    #if DEBUG
    static func preview(_ status: LibraryBookStatus) -> some View {
        let item = LibraryItem(id: UUID(), title: "Книга", author: "", language: "ru",
                               status: status, progress: 0, updatedAt: .now)
        return LibraryMenuView(item: item) { _ in }
    }
    #endif
}

#if DEBUG
#Preview("Сейчас читаю") { LibraryMenuView.preview(.reading) }
#Preview("Прочитано") { LibraryMenuView.preview(.finished) }
#Preview("Отложенное") { LibraryMenuView.preview(.postponed) }
#endif
