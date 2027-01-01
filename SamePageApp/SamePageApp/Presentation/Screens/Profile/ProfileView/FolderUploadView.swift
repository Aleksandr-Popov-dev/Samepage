import SwiftUI
import UniformTypeIdentifiers

struct FolderUploadView: View {
    @EnvironmentObject private var model: FolderUploadViewModel
    @EnvironmentObject private var single: LibraryUploadViewModel
    let close: () -> Void

    var body: some View {
        ProfileOverlayView(title: "Выгрузка из папки", close: close) {
            if let folder = model.folder {
                Button { model.choose(true) } label: {
                    HStack(spacing: 15) {
                        Image("v2Folders").resizable().frame(width: 30, height: 30).foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(folder.location).font(.footnote).foregroundStyle(Theme.muted)
                            Text(folder.url.lastPathComponent).font(.system(size: 17, weight: .medium))
                        }
                        Spacer()
                        if !model.running { Image("v2Next").resizable().frame(width: 19, height: 19) }
                    }
                    .padding(.vertical, 16).padding(.horizontal, 18)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(model.busy)
                .accessibilityLabel("Сменить папку, выбрана \(folder.url.lastPathComponent)")
                .padding(.top, 24)
            }
            if model.running {
                UploadQueueView(summary: model.summary, files: model.files, states: model.states)
                    .padding(.top, 24)
                Button("Остановить") { model.cancel() }
                    .buttonStyle(ActionButtonStyle(primary: false)).padding(.top, 20)
            } else if model.busy {
                ProgressView("Загрузка…").padding(.top, 20)
            } else {
                if let message = model.message {
                    Text(message).font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.error).padding(.top, 22)
                    Text("Нажмите на папку, чтобы выбрать другую.").padding(.top, 5)
                }
                if model.folder != nil {
                    Button("Выгрузить") { Task { await model.start() } }
                        .buttonStyle(ActionButtonStyle()).disabled(single.busy).padding(.top, 20)
                } else {
                    Button("Сменить папку") { model.choose(true) }.buttonStyle(ActionButtonStyle())
                }
            }
        }
        .task { await model.open() }
        .fileImporter(
            isPresented: Binding(get: { model.choosing }, set: model.choose),
            allowedContentTypes: [.folder], allowsMultipleSelection: false
        ) { result in
            Task { await model.selected(result) }
        } onCancellation: {
            if model.folder == nil { close() }
        }
    }

    #if DEBUG
    static func preview(busy: Bool = false, message: String? = nil) -> some View {
        let model = AppDependencies().makeFolderUploadViewModel()
        model.configurePreview(busy: busy, message: message)
        return FolderUploadView {}.environmentObject(model)
            .environmentObject(AppDependencies().makeLibraryUploadViewModel())
    }
    #endif
}

#if DEBUG
#Preview("Папка") { FolderUploadView.preview() }
#Preview("Поиск") { FolderUploadView.preview(busy: true) }
#Preview("Пусто") { FolderUploadView.preview(message: "В папке нет книг EPUB") }
#Preview("Ошибка") { FolderUploadView.preview(message: "Не удалось получить доступ к файлу.") }
#endif
