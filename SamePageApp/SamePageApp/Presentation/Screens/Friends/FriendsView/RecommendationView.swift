import SwiftUI
import UniformTypeIdentifiers

struct RecommendationView: View {
    @EnvironmentObject private var model: RecommendationViewModel
    @State private var importing = false
    let choice: RecommendationViewModel.Choice
    let close: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SheetHeader(title: choice.title, close: close)
                Group {
                    switch choice {
                    case .bookFor(let user): Text(user.name)
                    case .friendFor(let book): Text(book.title)
                    }
                }
                .foregroundStyle(Theme.muted).font(.system(size: 15))
                if model.busy { ProgressView("Загрузка…") }
                if model.sent { StatusMessage(text: "Рекомендация отправлена", success: true) }
                if let error = model.error {
                    StatusMessage(text: error)
                    Button("Повторить") { Task { await model.retry() } }
                        .buttonStyle(ActionButtonStyle(primary: false))
                }
                LazyVStack(alignment: .leading, spacing: 0) {
                    switch choice {
                    case .bookFor:
                        Button { importing = true } label: {
                            HStack {
                                Label { Text("Выбрать файл") } icon: { Image("v2Folder").resizable().frame(width: 21, height: 21) }
                                    .labelStyle(BookActionStyle(choice: true))
                                if let title = model.fileTitle {
                                    Text(title).foregroundStyle(Theme.peach)
                                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                }
                            }.contentShape(Rectangle())
                        }
                        if model.loaded && model.books.isEmpty { empty("Пусто") }
                        ForEach(model.books) { book in
                            row(book.id, name: book.title, detail: book.authorAndEdition) {
                                BookCoverView(id: book.id, cover: book.cover).frame(width: 36, height: 54)
                            }
                        }
                    case .friendFor:
                        if model.loaded && model.recipients.isEmpty { empty("Пока нет друзей") }
                        ForEach(model.recipients) { user in
                            row(user.id, name: user.name, detail: "@" + user.username) {
                                AvatarView(url: user.avatarUrl, initials: user.initials, size: 35)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(model.busy || model.sent)
            }
            .padding(22)
        }
        .sheetSurface()
        .toolbar(.hidden, for: .navigationBar)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.epub]) { result in
            Task { await model.selectFile(result) }
        }
        .task { await model.load(choice) }
        .onDisappear { if !importing { model.close() } }
    }

    private func empty(_ message: String) -> some View {
        Text(message).foregroundStyle(Theme.muted).frame(maxWidth: .infinity).padding(.vertical, 48)
    }

    private func row(_ id: UUID, name: String, detail: String, @ViewBuilder icon: () -> some View) -> some View {
        Button { Task { await model.select(id) } } label: {
            HStack(spacing: 15) {
                icon()
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.system(size: 16)).foregroundStyle(model.selected == id ? Theme.peach : Theme.text)
                    if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(Theme.muted) }
                }
                Spacer(minLength: 0)
                if model.selected == id { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
            }
            .multilineTextAlignment(.leading).padding(.vertical, 12).contentShape(Rectangle())
        }
        .accessibilityAddTraits(model.selected == id ? .isSelected : [])
    }

    #if DEBUG
    static func preview(
        file: Bool = false, loaded: Bool = true, sent: Bool = false, error: String? = nil, empty: Bool = false
    ) -> some View {
        let model = AppDependencies().makeRecommendationViewModel()
        let user = PublicUser(id: UUID(), username: "reader", fullName: "Иван", avatarUrl: nil)
        let book = LibraryItem(id: UUID(), title: "Книга", author: "", language: "ru",
                               status: .reading, progress: 0, updatedAt: .now)
        model.preview(loaded: loaded, sent: sent, error: error, recipient: user, book: book, empty: empty)
        return RecommendationView(choice: file ? .bookFor(user) : .friendFor(book)) {}.environmentObject(model)
    }
    #endif
}

#if DEBUG
#Preview("Выбор книги") { RecommendationView.preview(file: true) }
#Preview("Выбор друга") { RecommendationView.preview() }
#Preview("Нет друзей") { RecommendationView.preview(empty: true) }
#Preview("Нет книг") { RecommendationView.preview(file: true, empty: true) }
#Preview("Загрузка") { RecommendationView.preview(loaded: false) }
#Preview("Отправлено") { RecommendationView.preview(sent: true) }
#Preview("Ошибка") { RecommendationView.preview(error: "Нет подключения к интернету.") }
#endif
