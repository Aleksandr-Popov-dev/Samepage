import SwiftUI

struct LibraryMenuView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var recommending = false
    @State private var confirmsRemoval = false
    let item: LibraryItem
    let perform: (LibraryAction) -> Void

    var body: some View {
        BookDetailsView(book: BookDetails(item), back: { dismiss() }) {
            Button { perform(.status(.reading)) } label: {
                Label { Text("Читать") } icon: { Image("v2Book").resizable().frame(width: 21, height: 21) }
            }
            .labelStyle(BookActionStyle(primary: true))
            Button { recommending = true } label: {
                Label { Text("Порекомендовать") } icon: { Image("v2Send").resizable().frame(width: 21, height: 21) }
            }
            if item.status != .finished {
                Button { perform(.status(.finished)) } label: {
                    Label { Text("Прочитано") } icon: { Image("v2Success").resizable().frame(width: 21, height: 21) }
                }
                .accessibilityIdentifier("mark-finished")
            }
            if item.status != .postponed {
                Button { perform(.status(.postponed)) } label: {
                    Label { Text("В отложенное") } icon: { Image("v2Later").resizable().frame(width: 21, height: 21) }
                }
                .accessibilityIdentifier("mark-postponed")
            }
            Button(role: .destructive) { confirmsRemoval = true } label: {
                Label { Text("Удалить") } icon: { Image("v2Trash").resizable().frame(width: 21, height: 21) }
            }
            .labelStyle(BookActionStyle(destructive: true))
        }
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
