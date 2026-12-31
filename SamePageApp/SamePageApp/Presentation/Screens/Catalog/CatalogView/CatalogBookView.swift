import SwiftUI

struct CatalogBookView: View {
    @ObservedObject var model: CatalogViewModel
    let perform: (CatalogItem?, Bool) -> Void

    var body: some View {
        if let item = model.selection {
            BookDetailsView(book: BookDetails(item), back: { model.select(nil) }) {
                Button("Читать", systemImage: "book") { perform(item, true) }
                    .buttonStyle(ActionButtonStyle(wide: true))
                if item.libraryItem == nil {
                    Button("В отложенное", systemImage: "bookmark") { perform(item, false) }
                        .buttonStyle(.bordered)
                } else {
                    Label("В библиотеке", systemImage: "checkmark")
                }
                if model.busy { ProgressView("Выполняется…") }
                if let error = model.actionError {
                    Text(error).foregroundStyle(Theme.error)
                    if model.canRetry { Button("Повторить") { perform(nil, false) } }
                }
            }
            .disabled(model.busy)
        }
    }
}

#if DEBUG
#Preview("Издание") { CatalogBookView.preview(saved: false) }
#Preview("В библиотеке") { CatalogBookView.preview(saved: true) }
#Preview("Загрузка") { CatalogBookView.preview(saved: true, busy: true) }
#Preview("Ошибка") { CatalogBookView.preview(saved: true, error: "Не удалось загрузить книгу с сервера") }
#endif
