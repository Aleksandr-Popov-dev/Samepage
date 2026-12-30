import SwiftUI

struct LibraryMenuView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsRemoval = false
    let item: LibraryItem
    let perform: (LibraryAction) -> Void

    var body: some View {
        NavigationStack {
            List {
                Text(item.title).font(.title2.bold())
                Button("Читать", systemImage: "book") { perform(.status(.reading)) }
                NavigationLink {
                    RecommendationView(choice: .friendFor(item)) { dismiss() }
                } label: {
                    Label("Порекомендовать", systemImage: "paperplane")
                }
                if item.status != .finished {
                    Button("Прочитано", systemImage: "checkmark.circle") { perform(.status(.finished)) }
                        .accessibilityIdentifier("mark-finished")
                }
                if item.status != .postponed {
                    Button("Отложенное", systemImage: "bookmark") { perform(.status(.postponed)) }
                        .accessibilityIdentifier("mark-postponed")
                }
                Button("Удалить", systemImage: "trash", role: .destructive) {
                    confirmsRemoval = true
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Закрыть", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .alert("Удалить книгу из библиотеки?", isPresented: $confirmsRemoval) {
            Button("Отмена", role: .cancel) {}
            Button("Удалить", role: .destructive) { perform(.delete) }
        } message: {
            Text("Прогресс чтения сбросится.")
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
