import SwiftUI
import UniformTypeIdentifiers

struct FolderUploadView: View {
    @EnvironmentObject private var model: FolderUploadViewModel
    @EnvironmentObject private var single: LibraryUploadViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if let folder = model.folder {
                        Label(folder.location, systemImage: "folder").foregroundStyle(.secondary)
                        Text(folder.url.lastPathComponent).font(.headline)
                    }
                    if model.running {
                        Button("Отменить", role: .cancel) { model.cancel() }
                    } else if model.busy {
                        ProgressView("Загрузка…")
                    } else {
                        HStack {
                            if model.folder != nil {
                                Button("Выгрузить") { Task { await model.start() } }
                                    .buttonStyle(.borderedProminent).tint(.orange).disabled(single.busy)
                            }
                            Button("Сменить папку") { model.choose(true) }.buttonStyle(.bordered)
                        }
                    }
                    if let message = model.message { Text(message) }
                    if let summary = model.summary {
                        UploadQueueView(summary: summary, running: model.running, files: model.files, states: model.states)
                    } else if model.running {
                        ProgressView("Загрузка…")
                    }
                }
                .padding()
            }
            .navigationTitle("Выгрузка из папки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Закрыть", systemImage: "xmark") { dismiss() }
                }
            }
        }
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
