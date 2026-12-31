import Combine
import Foundation

@MainActor
final class LibraryUploadViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var busy = false
    @Published private(set) var message: String?
    @Published private(set) var succeeded = false
    @Published private(set) var uploadRevision = UUID()
    @Published private(set) var addedCount = 0

    // MARK: - Dependencies

    private let importer: ImportBookUseCase
    private let upload: UploadLibraryBookUseCase

    // MARK: - Init

    init(importer: ImportBookUseCase, upload: UploadLibraryBookUseCase) {
        self.importer = importer
        self.upload = upload
    }

    // MARK: - Public Methods

    func select(_ selection: Result<URL, Error>) async {
        guard busy == false else { return }
        busy = true
        defer { busy = false }
        let session = upload.sessionID
        do {
            let url = try selection.get()
            let book = try await importer.execute(from: url)
            let result = try await upload.execute(book, sessionID: session)
            uploadRevision = UUID()
            if result.duplicate == false { addedCount += 1 }
            succeeded = true
            message = result.duplicate ? "Уже в библиотеке" : "Добавлена"
        } catch is CancellationError {
            return
        } catch CocoaError.userCancelled {
            return
        } catch {
            if upload.sessionID == session {
                succeeded = false
                message = BookTransferMessage.reason(error)
            }
        }
    }

    func clear() {
        succeeded = false
        message = nil
        addedCount = 0
    }

    #if DEBUG
    func configurePreview(busy: Bool, message: String?) {
        self.busy = busy
        self.message = message
        succeeded = message == "Добавлена" || message == "Уже в библиотеке"
    }
    #endif
}
