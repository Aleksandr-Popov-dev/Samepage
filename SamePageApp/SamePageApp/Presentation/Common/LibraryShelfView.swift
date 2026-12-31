import SwiftUI

struct LibraryShelfView: View {
    let selected: LibrarySection
    let sections: [LibraryBookStatus: [LibraryItem]]
    let loading: Bool
    let error: String?
    let actionError: String?
    let performing: UUID?
    let select: (LibrarySection) -> Void
    let retry: () -> Void
    let present: (LibraryItem) -> Void

    private var hasLoaded: Bool { !sections.isEmpty }
    private var items: [LibraryItem] { sections[selected.status] ?? [] }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 6) {
                ForEach(LibrarySection.allCases, id: \.self) { section in
                    let active = selected == section
                    if section != LibrarySection.allCases.first { Spacer(minLength: 0) }
                    Button {
                        select(section)
                    } label: {
                        HStack(spacing: 4) {
                            Text(section.rawValue).font(.system(size: 13, weight: active ? .semibold : .medium))
                                .tracking(-0.25).lineLimit(1).minimumScaleFactor(0.7)
                            Text(String(sections[section.status]?.count ?? 0))
                                .font(.system(size: 11)).monospacedDigit()
                                .padding(.vertical, 2).padding(.horizontal, 5)
                                .background((active ? Theme.accent : Color.white).opacity(0.1),
                                            in: RoundedRectangle(cornerRadius: 6))
                                .fixedSize()
                        }
                        .frame(minHeight: 36).contentShape(Rectangle())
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
            if hasLoaded && items.isEmpty { Text("Пусто").foregroundStyle(Theme.muted).padding(.vertical, 32) }
            if let error = actionError { StatusMessage(text: error) }
            LazyVStack(spacing: 12) {
                ForEach(items) { item in
                    Button { present(item) } label: {
                        HStack(spacing: 12) {
                            BookCoverView(id: item.id, cover: item.cover)
                                .frame(width: 74, height: 74).clipShape(Circle())
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title).font(.system(size: 17, weight: .semibold))
                                if !item.author.isEmpty {
                                    Text(item.author).font(.system(size: 14)).foregroundStyle(Theme.muted)
                                }
                                if let edition = item.editionLabel {
                                    Text(edition).font(.footnote).foregroundStyle(Theme.muted)
                                }
                                if performing == item.id {
                                    HStack {
                                        ProgressView().controlSize(.small)
                                        Text("Выполняется…").font(.footnote)
                                    }
                                }
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            ReadingRing(progress: item.progress)
                        }
                        .padding(.trailing, 12)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 37))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(performing != nil || loading)
                    .id(item.id)
                    .accessibilityIdentifier("library-" + item.id.uuidString)
                }
            }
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
