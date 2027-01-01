import SwiftUI
import UniformTypeIdentifiers

struct FolderUploadView: View {
    @EnvironmentObject private var model: FolderUploadViewModel
    @EnvironmentObject private var single: LibraryUploadViewModel
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    let close: () -> Void

    var body: some View {
        ZStack {
            if let id = model.successID {
                UploadSuccessView(reduced: reduced)
                    .task(id: phase) {
                        guard phase == .active, await model.shouldClose(after: id) else { return }
                        dismiss()
                    }
            } else {
                form
            }
        }
        .task { await model.open() }
        .onDisappear { model.closed() }
    }

    private func dismiss() {
        model.closed()
        close()
    }

    private var form: some View {
        ProfileOverlayView(title: "Выгрузка из папки", close: dismiss) {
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
                    .buttonStyle(ActionButtonStyle(primary: false, overlay: true)).padding(.top, 20)
            } else if model.busy {
                ProgressView("Загрузка…").padding(.top, 20)
            } else if let pause = model.pause, model.folder != nil {
                recovery(pause)
            } else {
                if let message = model.message {
                    Text(message).font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.error).padding(.top, 22)
                    Text("Нажмите на папку, чтобы выбрать другую.").padding(.top, 5)
                }
                if model.folder != nil {
                    Button("Выгрузить") { Task { await model.start() } }
                        .buttonStyle(ActionButtonStyle(overlay: true)).disabled(single.busy).padding(.top, 20)
                } else {
                    Button("Сменить папку") { model.choose(true) }.buttonStyle(ActionButtonStyle(overlay: true))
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

    @ViewBuilder private func recovery(_ pause: UploadPause) -> some View {
        VStack(spacing: 0) {
            switch pause {
            case .file(let uploading):
                notice(uploading ? "Не удалось выгрузить файл" : "Не удалось открыть файл", model.failureText)
                Button("Повторить попытку") { Task { await model.resume() } }
                Button("Продолжить без этого файла") { Task { await model.resume(skip: true) } }
                    .buttonStyle(ActionButtonStyle(primary: false, overlay: true)).padding(.top, 12)
            case .stopped, .interrupted:
                notice(pause == .stopped ? "Выгрузка остановлена" : "Система прервала выгрузку",
                       "Уже добавленные книги остались в библиотеке.")
                Button("Продолжить выгрузку") { Task { await model.resume() } }
            case .skipped:
                let singleFile = model.skippedNames.count == 1
                let names = model.skippedNames.joined(separator: ", ")
                notice("Выгрузка завершена", singleFile ? "Пропущен файл \(names)." : "Пропущены файлы \(names).")
                Button(singleFile ? "Выгрузить пропущенный файл" : "Выгрузить пропущенные файлы") {
                    Task { await model.resume() }
                }
                Button("Готово") { model.done(); dismiss() }
                    .buttonStyle(ActionButtonStyle(primary: false, overlay: true)).padding(.top, 12)
            }
        }
        .buttonStyle(ActionButtonStyle(overlay: true)).disabled(single.busy).padding(.top, 22)
    }

    private func notice(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 5) {
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.error)
            Text(detail).font(.system(size: 15))
        }.multilineTextAlignment(.center).padding(.bottom, 20)
    }

    #if DEBUG
    static func preview(busy: Bool = false, message: String? = nil, pause: UploadPause? = nil) -> some View {
        let model = AppDependencies().makeFolderUploadViewModel()
        model.configurePreview(busy: busy, message: message, pause: pause)
        return FolderUploadView {}.environmentObject(model)
            .environmentObject(AppDependencies().makeLibraryUploadViewModel())
    }
    #endif
}

#if DEBUG
#Preview("Пропуск") { FolderUploadView.preview(pause: .skipped) }
#Preview("Остановлено") { FolderUploadView.preview(pause: .stopped) }
#Preview("Прервано") { FolderUploadView.preview(pause: .interrupted) }
#Preview("Ошибка файла") { FolderUploadView.preview(pause: .file(uploading: false)) }
#Preview("Ошибка сети") { FolderUploadView.preview(pause: .file(uploading: true)) }
#Preview("Папка") { FolderUploadView.preview() }
#Preview("Поиск") { FolderUploadView.preview(busy: true) }
#Preview("Пусто") { FolderUploadView.preview(message: "В папке нет книг EPUB") }
#Preview("Ошибка") { FolderUploadView.preview(message: "Не удалось получить доступ к файлу.") }
#endif
