import Combine
import Foundation

@MainActor
final class LibraryUploadViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var busy = false
    @Published private(set) var message: String?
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
            if result.duplicate == false { addedCount += 1 }
            message = result.duplicate ? "Уже в библиотеке" : "Добавлена"
        } catch is CancellationError {
            return
        } catch CocoaError.userCancelled {
            return
        } catch {
            if upload.sessionID == session { message = reason(error) }
        }
    }

    func clear() {
        message = nil
        addedCount = 0
    }

    // MARK: - Private Methods

    private func reason(_ error: Error) -> String {
        if let api = error as? APIError {
            return switch api {
            case .offline: "Нет подключения к интернету."
            case .unavailable: "Сервер недоступен, попробуйте позже."
            case .invalidResponse: "Не удалось обработать ответ сервера."
            case .server(_, _, let message): message
            }
        }
        return switch error as? BookImportError {
        case .accessDenied, nil: "Не удалось получить доступ к файлу."
        case .unsupportedFormat: "Неподдерживаемый формат файла. Выберите книгу в формате EPUB."
        case .damagedArchive: "Файл книги повреждён и не может быть распакован."
        case .tooLarge: "Файл книги слишком большой."
        case .invalidStructure: "Некорректная структура EPUB: не удалось найти содержимое книги."
        case .protectedContent: "Книга защищена от копирования (DRM) и не может быть открыта."
        case .noText: "В книге не найдено текста для чтения."
        }
    }

    #if DEBUG
    func configurePreview(busy: Bool, message: String?) {
        self.busy = busy
        self.message = message
    }
    #endif
}
