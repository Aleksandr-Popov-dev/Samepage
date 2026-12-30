import SwiftUI

struct LibraryMenuView: View {
    @Environment(\.dismiss) private var dismiss
    let item: LibraryItem
    let perform: (LibraryBookStatus) -> Void

    var body: some View {
        NavigationStack {
            List {
                Text(item.title).font(.title2.bold())
                Button("Читать", systemImage: "book") { perform(.reading) }
                NavigationLink {
                    Text("Выберите друга")
                } label: {
                    Label("Порекомендовать", systemImage: "paperplane")
                }
                if item.status != .finished {
                    Button("Прочитано", systemImage: "checkmark.circle") { perform(.finished) }
                        .accessibilityIdentifier("mark-finished")
                }
                if item.status != .postponed {
                    Button("Отложенное", systemImage: "bookmark") { perform(.postponed) }
                        .accessibilityIdentifier("mark-postponed")
                }
                Button("Удалить", systemImage: "trash", role: .destructive) {}.disabled(true)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Закрыть", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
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
