import Foundation

struct UploadFolderUseCase {
    let repository: any FolderRepositoryProtocol
    let upload: UploadLibraryBookUseCase

    var sessionID: UUID { upload.sessionID }

    func execute(
        files: [URL], folder: UploadFolder, session: UUID,
        update: @escaping @MainActor (Int, UploadFileState) -> Void
    ) async throws {
        @MainActor func check() throws {
            try Task.checkCancellation()
            guard upload.sessionID == session else { throw CancellationError() }
        }

        @MainActor @Sendable func prepare(_ index: Int) async throws -> Result<Book, BookImportError>? {
            guard files.indices.contains(index) else { return nil }
            try check()
            update(index, .unpacking)
            do {
                return .success(try await repository.prepare(files[index], in: folder))
            } catch {
                try check()
                return .failure(error as? BookImportError ?? .invalidStructure)
            }
        }

        // Отложить ошибку опережающей распаковки до завершения текущей отправки.
        var current = try await prepare(0)
        for index in files.indices {
            try check()
            guard let currentBook = current else { return }
            let book: Book
            switch currentBook {
            case .success(let value): book = value
            case .failure(let error):
                update(index, .failed(reason(error)))
                return
            }
            update(index, .uploading)
            async let next = prepare(index + 1)
            do {
                let result = try await upload.execute(book, sessionID: session)
                update(index, result.duplicate ? .duplicate : .added)
            } catch {
                try check()
                let message: String
                switch error as? APIError {
                case .server(413, _, _): message = "Книга больше 20 МБ."
                case .offline: message = "Нет подключения к интернету."
                case .server(_, _, let text): message = text
                case .invalidResponse: message = "Не удалось обработать ответ сервера."
                default: message = "Сервер недоступен, попробуйте позже."
                }
                update(index, .failed(message))
                return
            }
            current = try await next
        }
    }

    private func reason(_ error: BookImportError) -> String {
        switch error {
        case .accessDenied: "Файл недоступен. Проверьте подключение к iCloud."
        case .protectedContent: "Файл защищён DRM."
        case .tooLarge: "Книга больше 20 МБ."
        case .noText: "В книге нет текста."
        default: "Файл повреждён или не поддерживается."
        }
    }
}
