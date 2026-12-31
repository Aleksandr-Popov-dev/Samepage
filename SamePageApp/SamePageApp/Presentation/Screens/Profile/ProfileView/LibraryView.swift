import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var library: LibraryViewModel

    @EnvironmentObject private var reader: BookViewModel
    @EnvironmentObject private var main: MainViewModel

    @State private var origin: CoverOrigin?

    var body: some View {
        LibraryShelfView(
            selected: library.section, sections: library.sections, loading: library.loading,
            error: library.error, actionError: library.actionError, performing: library.performing,
            select: library.select, retry: library.invalidate, present: library.present, origin: $origin
        )
        .bookPresentation(item: Binding(get: { library.menu }, set: library.present), origin: $origin) { item in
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
