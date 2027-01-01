import SwiftUI

struct LibraryMenuView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var recommending = false
    @State private var confirmsRemoval = false
    @State private var more = false
    @State private var pending: LibraryAction?
    @AccessibilityFocusState private var focused: Bool
    let item: LibraryItem
    let perform: (LibraryAction) -> Void

    var body: some View {
        BookDetailsView(book: BookDetails(item), back: { dismiss() }) {
            HStack(spacing: 9) {
                ReadBookButton { perform(.status(.reading)) }
                Button { recommending = true } label: {
                    Image("v2Send").resizable().frame(width: 19, height: 19)
                        .frame(width: 44, height: 44).background(.white.opacity(32/255), in: Circle())
                }.accessibilityLabel("Порекомендовать")
                Button { more = true } label: {
                    Image(systemName: "ellipsis").font(.system(size: 19, weight: .bold))
                        .frame(width: 44, height: 44).background(.white.opacity(32/255), in: Circle())
                }.accessibilityLabel("Ещё действия").accessibilityFocused($focused)
            }
        }
        .sheet(isPresented: $more, onDismiss: {
            focused = true
            guard let action = pending else { return }
            pending = nil
            if case .delete = action { confirmsRemoval = true } else { perform(action) }
        }) {
            VStack(spacing: 12) {
                SheetHeader(title: "Действия с книгой") { more = false }
                if item.status != .finished {
                    Button("Прочитано") { pending = .status(.finished); more = false }
                        .accessibilityIdentifier("mark-finished")
                }
                if item.status != .postponed {
                    Button("В отложенное") { pending = .status(.postponed); more = false }
                        .accessibilityIdentifier("mark-postponed")
                }
                Button("Удалить из библиотеки", role: .destructive) { pending = .delete; more = false }
                    .foregroundStyle(Theme.error)
            }
            .buttonStyle(.bordered).controlSize(.large).padding().sheetSurface()
            .presentationDetents([.height(item.status == .reading ? 300 : 240), .large])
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
