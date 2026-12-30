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
            HStack {
                ForEach(LibrarySection.allCases, id: \.self) { section in
                    Button {
                        select(section)
                    } label: {
                        Text("\(section.rawValue) \(sections[section.status]?.count ?? 0)")
                            .font(.subheadline).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .tint(selected == section ? .orange : .secondary)
                    .accessibilityLabel(section.rawValue)
                    .accessibilityValue(String(sections[section.status]?.count ?? 0))
                    .accessibilityAddTraits(selected == section ? .isSelected : [])
                }
            }
            if loading {
                ProgressView(hasLoaded ? "Обновление…" : "Загрузка библиотеки…")
            }
            if let error = error {
                Text(error).foregroundStyle(.red)
                Button("Повторить") { retry() }
            }
            if hasLoaded && items.isEmpty { Text("Пусто") }
            if let error = actionError { Text(error).foregroundStyle(.red) }
            LazyVStack(spacing: 12) {
                ForEach(items) { item in
                    Button { present(item) } label: {
                        HStack {
                            Text("\(item.percent)%").monospacedDigit()
                            VStack(alignment: .leading) {
                                Text(item.title).bold()
                                if item.author.isEmpty == false { Text(item.author).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            if performing == item.id {
                                ProgressView("Выполняется…")
                            }
                        }
                        .padding()
                        .background(.secondary.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(performing != nil || loading)
                    .accessibilityIdentifier("library-" + item.id.uuidString)
                }
            }
        }
    }
}

#if DEBUG
#Preview("Загрузка") { LibraryView.preview(loading: true) }
#Preview("Библиотека") { LibraryView.preview(loaded: true) }
#Preview("Пусто") { LibraryView.preview(loaded: true, empty: true) }
#Preview("Ошибка") { LibraryView.preview(error: "Нет подключения к интернету.") }
#endif
