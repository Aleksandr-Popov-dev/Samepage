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

        @MainActor @Sendable func prepare(_ index: Int) async throws -> Book? {
            guard files.indices.contains(index) else { return nil }
            try check()
            update(index, .unpacking)
            do {
                return try await repository.prepare(files[index], in: folder)
            } catch {
                try check()
                let reason = error as? BookImportError == .accessDenied
                    ? "нет доступа к файлу" : "файл повреждён или не поддерживается"
                update(index, .failed(reason))
                return nil
            }
        }

        var current = try await prepare(0)
        for index in files.indices {
            try check()
            async let next = prepare(index + 1)
            if let book = current {
                update(index, .uploading)
                do {
                    let result = try await upload.execute(book, sessionID: session)
                    update(index, result.duplicate ? .duplicate : .added)
                } catch {
                    try check()
                    if case APIError.server(413, _, _) = error {
                        update(index, .failed("книга больше 20 МБ"))
                    } else {
                        update(index, .failed("сеть или сервер"))
                    }
                }
            }
            current = try await next
        }
    }
}
