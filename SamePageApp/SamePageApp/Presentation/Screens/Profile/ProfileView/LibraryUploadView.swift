import SwiftUI
import UniformTypeIdentifiers

struct LibraryUploadView: View {
    @EnvironmentObject private var uploads: LibraryUploadViewModel
    @EnvironmentObject private var folder: FolderUploadViewModel
    @State private var choosing = false
    let showsResult: Bool

    var body: some View {
        if showsResult {
            if uploads.busy {
                ProgressView("Загрузка…")
            } else if let message = uploads.message {
                StatusMessage(text: message, success: uploads.succeeded)
            }
        } else {
            Button { choosing = true } label: { Image("v2Upload").resizable().frame(width: 21, height: 21) }
                .accessibilityLabel("Выгрузить книгу")
                .labelStyle(.iconOnly)
                .foregroundStyle(Theme.accent).font(.system(size: 21, weight: .medium))
                .frame(width: 44, height: 44)
                .disabled(uploads.busy || folder.running)
                .fileImporter(isPresented: $choosing, allowedContentTypes: [.epub]) { result in
                    Task { await uploads.select(result) }
                }
        }
    }

    #if DEBUG
    static func preview(busy: Bool = false, message: String? = nil) -> some View {
        let model = AppDependencies().makeLibraryUploadViewModel()
        model.configurePreview(busy: busy, message: message)
        return VStack {
            LibraryUploadView(showsResult: false)
            LibraryUploadView(showsResult: true)
        }
        .environmentObject(model)
        .environmentObject(AppDependencies().makeFolderUploadViewModel())
    }
    #endif
}

#if DEBUG
#Preview("Выбор") { LibraryUploadView.preview() }
#Preview("Загрузка") { LibraryUploadView.preview(busy: true) }
#Preview("Результат") { LibraryUploadView.preview(message: "Добавлена") }
#Preview("Ошибка") { LibraryUploadView.preview(message: "Нет подключения к интернету.") }
#endif
