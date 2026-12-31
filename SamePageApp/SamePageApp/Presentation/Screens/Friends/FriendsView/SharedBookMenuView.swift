import SwiftUI

struct SharedBookMenuView: View {
    @Environment(\.dismiss) private var dismiss
    let item: LibraryItem
    let perform: (LibraryBookStatus) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    BookCoverView(id: item.id, cover: item.cover, detail: true)
                        .frame(width: 64, height: 96).clipShape(.rect(cornerRadius: 8))
                    SheetHeader(title: item.title) { dismiss() }
                }.padding(.bottom, 12)
                Button("Читать", systemImage: "book") { perform(.reading) }
                Button("Отложенное", systemImage: "bookmark") { perform(.postponed) }
                    .accessibilityIdentifier("postpone-shared")
            }
            .labelStyle(BookActionStyle())
            .buttonStyle(.plain)
            .padding(22)
        }
        .sheetSurface()
        .presentationDetents([.height(300), .large])
    }
}

#Preview("Меню книги") {
    SharedBookMenuView(item: LibraryItem(
        id: UUID(), title: "Книга", author: "Автор", language: "ru",
        status: .reading, progress: 0.43, updatedAt: .now
    )) { _ in }
}
