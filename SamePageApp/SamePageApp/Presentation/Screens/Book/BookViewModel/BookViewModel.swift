import Combine
import Foundation

@MainActor
final class BookViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var book: Book?
    @Published private(set) var isImporting = false
    @Published private(set) var errorMessage: String?

    // MARK: - Dependencies

    private let importBook: ImportBookUseCase

    // MARK: - Init

    init(importBook: ImportBookUseCase) {
        self.importBook = importBook
    }

    // MARK: - Public Methods

    func openFile(_ url: URL) async {
        guard isImporting == false else { return }
        isImporting = true
        defer { isImporting = false }
        do {
            let imported = try await importBook.execute(from: url)
            try Task.checkCancellation()
            book = imported
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled == false {
                errorMessage = message(for: error as? BookImportError ?? .accessDenied)
            }
        }
    }

    // MARK: - Private Methods

    private func message(for error: BookImportError) -> String {
        switch error {
        case .unsupportedFormat: "Неподдерживаемый формат файла. Выберите книгу в формате EPUB."
        case .accessDenied: "Не удалось получить доступ к файлу."
        case .damagedArchive: "Файл книги повреждён и не может быть распакован."
        case .tooLarge: "Файл книги слишком большой."
        case .invalidStructure: "Некорректная структура EPUB: не удалось найти содержимое книги."
        case .protectedContent: "Книга защищена от копирования (DRM) и не может быть открыта."
        case .noText: "В книге не найдено текста для чтения."
        }
    }
}
