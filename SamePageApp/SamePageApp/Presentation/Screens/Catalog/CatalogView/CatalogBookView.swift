import SwiftUI

struct CatalogBookView: View {
    @ObservedObject var model: CatalogViewModel
    let perform: (CatalogItem?, Bool) -> Void

    var body: some View {
        ScrollView {
            if let item = model.selection {
                VStack(spacing: 16) {
                    Button("Назад", systemImage: "chevron.left") { model.select(nil) }
                        .roundIcon().frame(maxWidth: .infinity, alignment: .leading)
                    if item.cover != nil {
                        BookCoverView(id: item.id, cover: item.cover, detail: true)
                            .frame(width: 132, height: 198)
                    }
                    Text(item.title).font(.largeTitle.bold()).multilineTextAlignment(.center)
                    if !item.subtitle.isEmpty { Text(item.subtitle).foregroundStyle(Theme.muted) }
                    HStack {
                        Text("Прогресс чтения")
                        Spacer()
                        Text("\(item.libraryItem?.percent ?? 0)%").monospacedDigit()
                    }
                    ProgressView(value: item.libraryItem?.progress ?? 0)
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
                    if let source = item.source { Link(source.absoluteString, destination: source) }
                    if let text = item.attribution { Text(text).font(.footnote) }
                }
                .disabled(model.busy)
                .padding(22)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .tint(Theme.accent)
    }
}

#if DEBUG
#Preview("Издание") { CatalogBookView.preview(saved: false) }
#Preview("В библиотеке") { CatalogBookView.preview(saved: true) }
#Preview("Загрузка") { CatalogBookView.preview(saved: true, busy: true) }
#Preview("Ошибка") { CatalogBookView.preview(saved: true, error: "Не удалось загрузить книгу с сервера") }
#endif
