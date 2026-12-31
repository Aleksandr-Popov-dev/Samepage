import SwiftUI

struct LibraryMenuView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsRemoval = false
    let item: LibraryItem
    let perform: (LibraryAction) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        BookCoverView(id: item.id, cover: item.cover, detail: true)
                            .frame(width: 64, height: 96).clipShape(.rect(cornerRadius: 8))
                        SheetHeader(title: item.title) { dismiss() }
                    }.padding(.bottom, 12)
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
                    .labelStyle(BookActionStyle(destructive: true))
                }
                .labelStyle(BookActionStyle())
                .buttonStyle(.plain)
                .padding(22)
            }
            .sheetSurface()
            .toolbar(.hidden, for: .navigationBar)
        }
        .presentationBackground(Theme.sheet)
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
