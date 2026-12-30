import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var library: LibraryViewModel

    @EnvironmentObject private var reader: BookViewModel
    @EnvironmentObject private var main: MainViewModel

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ForEach(LibrarySection.allCases, id: \.self) { section in
                    Button {
                        library.select(section)
                    } label: {
                        Text("\(section.rawValue) \(library.sections[section.status]?.count ?? 0)")
                            .font(.subheadline).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .tint(library.section == section ? .orange : .secondary)
                    .accessibilityLabel(section.rawValue)
                    .accessibilityValue(String(library.sections[section.status]?.count ?? 0))
                    .accessibilityAddTraits(library.section == section ? .isSelected : [])
                }
            }
            if library.loading {
                ProgressView(library.hasLoaded ? "Обновление…" : "Загрузка библиотеки…")
            }
            if let error = library.error {
                Text(error).foregroundStyle(.red)
                Button("Повторить") { library.invalidate() }
            }
            if library.hasLoaded && library.items.isEmpty { Text("Пусто") }
            if let error = library.actionError { Text(error).foregroundStyle(.red) }
            LazyVStack(spacing: 12) {
                ForEach(library.items) { item in
                    Button { library.present(item) } label: {
                        HStack {
                            Text("\(item.percent)%").monospacedDigit()
                            VStack(alignment: .leading) {
                                Text(item.title).bold()
                                if item.author.isEmpty == false { Text(item.author).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            if library.performing == item.id {
                                ProgressView("Выполняется…")
                            }
                        }
                        .padding()
                        .background(.secondary.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(library.performing != nil || library.loading)
                    .accessibilityIdentifier("library-" + item.id.uuidString)
                }
            }
        }
        .sheet(item: Binding(get: { library.menu }, set: library.present)) { item in
            LibraryMenuView(item: item) { status in
                Task { await library.perform(status, reader: reader, main: main) }
            }
        }
        .onAppear { library.setVisible(true) }
        .onDisappear { library.setVisible(false) }
    }

    #if DEBUG
    static func preview(loaded: Bool = false, empty: Bool = false, loading: Bool = false, error: String? = nil) -> some View {
        let model = AppDependencies().makeLibraryViewModel()
        let item = LibraryItem(id: UUID(), title: "Книга", author: "Автор", language: "ru",
                               status: .reading, progress: 0.25, updatedAt: .now)
        model.configurePreview(items: loaded ? (empty ? [] : [item]) : nil, loading: loading, error: error)
        return LibraryView().environmentObject(model)
    }
    #endif
}

#if DEBUG
#Preview("Первая загрузка") { LibraryView.preview(loading: true) }
#Preview("Пусто") { LibraryView.preview(loaded: true, empty: true) }
#Preview("Библиотека") { LibraryView.preview(loaded: true) }
#Preview("Обновление") { LibraryView.preview(loaded: true, loading: true) }
#Preview("Ошибка") { LibraryView.preview(error: "Нет подключения к интернету.") }
#endif
