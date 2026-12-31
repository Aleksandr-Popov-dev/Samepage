import SwiftUI
import UniformTypeIdentifiers

struct FolderUploadView: View {
    @EnvironmentObject private var model: FolderUploadViewModel
    @EnvironmentObject private var single: LibraryUploadViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                SheetHeader(title: "Выгрузка из папки") { dismiss() }
                if let folder = model.folder {
                    HStack(spacing: 15) {
                        Image(systemName: "folder").font(.system(size: 27)).foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(folder.location).font(.footnote).foregroundStyle(Theme.muted)
                            Text(folder.url.lastPathComponent).font(.headline)
                        }
                        Spacer()
                    }
                    .padding(16).background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 18))
                }
                if model.running {
                    Button("Отменить", role: .cancel) { model.cancel() }
                        .buttonStyle(ActionButtonStyle(primary: false))
                } else if model.busy {
                    ProgressView("Загрузка…")
                } else {
                    HStack(spacing: 10) {
                        if model.folder != nil {
                            Button("Выгрузить") { Task { await model.start() } }
                                .buttonStyle(ActionButtonStyle()).disabled(single.busy)
                        }
                        Button("Сменить папку") { model.choose(true) }
                            .buttonStyle(ActionButtonStyle(primary: false))
                    }
                }
                if let message = model.message { Text(message).font(.subheadline).foregroundStyle(Theme.muted) }
                if let summary = model.summary {
                    UploadQueueView(summary: summary, running: model.running, files: model.files, states: model.states)
                } else if model.running {
                    ProgressView("Загрузка…")
                }
            }
            .padding(22)
        }
        .sheetSurface()
        .presentationDetents([.fraction(0.83)])
        .fileImporter(
            isPresented: Binding(get: { model.choosing }, set: model.choose),
            allowedContentTypes: [.folder], allowsMultipleSelection: false
        ) { result in
            Task { await model.selected(result) }
        } onCancellation: {
            if model.folder == nil { dismiss() }
        }
    }

    #if DEBUG
    static func preview(busy: Bool = false, message: String? = nil) -> some View {
        let model = AppDependencies().makeFolderUploadViewModel()
        model.configurePreview(busy: busy, message: message)
        return FolderUploadView().environmentObject(model)
            .environmentObject(AppDependencies().makeLibraryUploadViewModel())
    }
    #endif
}

#if DEBUG
#Preview("Папка") { FolderUploadView.preview() }
#Preview("Поиск") { FolderUploadView.preview(busy: true) }
#Preview("Пусто") { FolderUploadView.preview(message: "Книги не найдены") }
#Preview("Ошибка") { FolderUploadView.preview(message: "Не удалось получить доступ к файлу.") }
#endif
