import SwiftUI
import UniformTypeIdentifiers

struct RecommendationView: View {
    @EnvironmentObject private var model: RecommendationViewModel
    @State private var importing = false
    let choice: RecommendationViewModel.Choice
    let close: () -> Void

    var body: some View {
        List {
            switch choice {
            case .bookFor(let user):
                Text(user.name).font(.headline)
            case .friendFor(let book):
                Text(book.title).font(.headline)
            }
            if model.busy { ProgressView("Загрузка…") }
            if model.sent { Text("Рекомендация отправлена").foregroundStyle(.orange) }
            if let error = model.error {
                Text(error).foregroundStyle(.red)
                Button("Повторить") { Task { await model.retry() } }
            }
            Group {
                switch choice {
                case .bookFor:
                    Button { importing = true } label: {
                        HStack {
                            Label("Выбрать файл", systemImage: "folder")
                            if let title = model.fileTitle {
                                Text(title)
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    ForEach(model.books) { book in
                        Button { Task { await model.select(book.id) } } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(book.title)
                                    if !book.author.isEmpty { Text(book.author).foregroundStyle(.secondary) }
                                }
                                check(book.id)
                            }
                        }
                    }
                case .friendFor:
                    if model.loaded && model.recipients.isEmpty { Text("Пока нет друзей") }
                    ForEach(model.recipients) { user in
                        Button { Task { await model.select(user.id) } } label: {
                            HStack {
                                AvatarView(url: user.avatarUrl, initials: user.initials)
                                VStack(alignment: .leading) {
                                    Text(user.name)
                                    Text("@" + user.username).foregroundStyle(.secondary)
                                }
                                check(user.id)
                            }
                        }
                    }
                }
            }
            .disabled(model.busy || model.sent)
        }
        .navigationTitle(choice.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Закрыть", systemImage: "xmark", action: close)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.epub]) { result in
            Task { await model.selectFile(result) }
        }
        .task { await model.load(choice) }
        .onDisappear { if !importing { model.close() } }
    }

    @ViewBuilder private func check(_ id: UUID) -> some View {
        if model.selected == id {
            Spacer()
            Image(systemName: "checkmark").foregroundStyle(.orange)
        }
    }

    #if DEBUG
    static func preview(file: Bool = false, loaded: Bool = true, sent: Bool = false, error: String? = nil) -> some View {
        let model = AppDependencies().makeRecommendationViewModel()
        model.preview(loaded: loaded, sent: sent, error: error)
        let user = PublicUser(id: UUID(), username: "reader", fullName: "Иван", avatarUrl: nil)
        let book = LibraryItem(id: UUID(), title: "Книга", author: "", language: "ru",
                               status: .reading, progress: 0, updatedAt: .now)
        return RecommendationView(choice: file ? .bookFor(user) : .friendFor(book)) {}.environmentObject(model)
    }
    #endif
}

#if DEBUG
#Preview("Выбор книги") { RecommendationView.preview(file: true) }
#Preview("Нет друзей") { RecommendationView.preview() }
#Preview("Загрузка") { RecommendationView.preview(loaded: false) }
#Preview("Отправлено") { RecommendationView.preview(sent: true) }
#Preview("Ошибка") { RecommendationView.preview(error: "Нет подключения к интернету.") }
#endif
