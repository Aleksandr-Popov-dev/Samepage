import SwiftUI

struct CatalogBookView: View {
    @ObservedObject var model: CatalogViewModel
    let perform: (CatalogItem?, Bool) -> Void

    var body: some View {
        if let item = model.selection {
            BookDetailsView(book: BookDetails(item), back: { model.select(nil) }) {
                Button { perform(item, true) } label: {
                    Label { Text("Читать") } icon: { Image("v2Book").resizable().frame(width: 21, height: 21) }
                }
                .labelStyle(BookActionStyle(primary: true))
                if item.libraryItem == nil {
                    Button { perform(item, false) } label: {
                        Label { Text("В отложенное") } icon: { Image("v2Bookmark").resizable().frame(width: 21, height: 21) }
                    }
                } else {
                    Label { Text("В библиотеке") } icon: { Image("v2Check").resizable().frame(width: 21, height: 21) }
                        .opacity(0.55).accessibilityAddTraits(.isStaticText)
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
