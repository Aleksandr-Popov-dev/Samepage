import SwiftUI

struct LibraryShelfView: View {
    @State private var direction: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduced
    let selected: LibrarySection
    let sections: [LibraryBookStatus: [LibraryItem]]
    let loading: Bool
    let error: String?
    let actionError: String?
    let performing: UUID?
    let select: (LibrarySection) -> Void
    let retry: () -> Void
    let present: (LibraryItem) -> Void

    var origin: Binding<CoverOrigin?> = .constant(nil)

    private var hasLoaded: Bool { !sections.isEmpty }
    private var items: [LibraryItem] { sections[selected.status] ?? [] }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 6) {
                ForEach(LibrarySection.allCases, id: \.self) { section in
                    let active = selected == section
                    if section != LibrarySection.allCases.first { Spacer(minLength: 0) }
                    Button {
                        let order = LibrarySection.allCases
                        direction = (order.firstIndex(of: section) ?? 0) > (order.firstIndex(of: selected) ?? 0) ? 1 : -1
                        select(section)
                    } label: {
                        HStack(spacing: 4) {
                            Text(section.rawValue).font(.system(size: 13, weight: active ? .semibold : .medium))
                                .tracking(-0.25).lineLimit(1).minimumScaleFactor(0.7)
                            Text(String(sections[section.status]?.count ?? 0))
                                .font(.system(size: 11)).monospacedDigit()
                                .padding(.vertical, 2).padding(.horizontal, 5)
                                .background((active ? Theme.accent : Color.white).opacity(active ? 32/255 : 18/255),
                                            in: RoundedRectangle(cornerRadius: 6))
                                .fixedSize()
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                        .foregroundStyle(active ? Theme.accent : Theme.muted)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(section.rawValue)
                    .accessibilityValue(String(sections[section.status]?.count ?? 0))
                    .accessibilityAddTraits(selected == section ? .isSelected : [])
                }
            }
            if loading {
                ProgressView(hasLoaded ? "Обновление…" : "Загрузка библиотеки…")
            }
            if let error = error {
                StatusMessage(text: error)
                Button("Повторить") { retry() }.buttonStyle(ActionButtonStyle(primary: false))
            }
            LazyVStack(spacing: 12) {
                if hasLoaded && items.isEmpty { Text("Пусто").foregroundStyle(Theme.muted).padding(.vertical, 48) }
                if let error = actionError { StatusMessage(text: error) }
                ForEach(items) { item in
                    LibraryBookRow(item: item, busy: performing == item.id, hidden: origin.wrappedValue?.id == item.id) { source in
                        origin.wrappedValue = reduced ? nil : source
                        present(item)
                    }
                    .disabled(performing != nil || loading)
                    .id(item.id)
                }
            }
            .modifier(ScreenEntrance(value: selected, distance: 32 * direction, duration: 0.24))
        }
    }
}

#if DEBUG
#Preview("Переводы") {
    let editions = ["Иванов", "Петров"].map {
        LibraryItem(id: UUID(), title: "Роман", author: "Автор", language: "ru",
                    status: .reading, progress: 0.3, updatedAt: .now,
                    translator: $0, publicationYear: 1920, showEdition: true)
    }
    LibraryShelfView(
        selected: .reading, sections: [.reading: editions], loading: false, error: nil,
        actionError: nil, performing: nil, select: { _ in }, retry: {}, present: { _ in }
    )
}
#Preview("Загрузка") { LibraryView.preview(loading: true) }
#Preview("Библиотека") { LibraryView.preview(loaded: true) }
#Preview("Пусто") { LibraryView.preview(loaded: true, empty: true) }
#Preview("Ошибка") { LibraryView.preview(error: "Нет подключения к интернету.") }
#endif
