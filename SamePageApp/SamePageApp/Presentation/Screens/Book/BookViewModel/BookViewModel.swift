import Combine
import Foundation

@MainActor
final class BookViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var book: Book?
    @Published private(set) var isImporting = false
    @Published private(set) var pagination: BookPagination?
    @Published private(set) var isPaginating = false
    @Published private(set) var errorMessage: String?

    // MARK: - Dependencies

    private let importBook: ImportBookUseCase
    private let paginateBook: PaginateBookUseCase
    private var pageStyle: PageStyle?
    private var paginationTask: Task<BookPagination?, Error>?

    // MARK: - Init

    init(importBook: ImportBookUseCase, paginateBook: PaginateBookUseCase) {
        self.importBook = importBook
        self.paginateBook = paginateBook
    }

    // MARK: - Public Methods

    func openFile(_ url: URL) async {
        guard isImporting == false else { return }
        isImporting = true
        do {
            defer { isImporting = false }
            let imported = try await importBook.execute(from: url)
            try Task.checkCancellation()
            paginationTask?.cancel()
            pagination = nil
            book = imported
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled == false {
                errorMessage = message(for: error as? BookImportError ?? .accessDenied)
            }
            return
        }
        if let pageStyle { await paginate(for: pageStyle.size) }
    }

    func paginate(for size: CGSize, position: ReadingPosition? = nil) async {
        let style = PageStyle(size: size)
        guard style.canFitText else { return }
        pageStyle = style
        guard let book else { return }
        paginationTask?.cancel()
        isPaginating = true
        let previous = position ?? pagination?.position
        let task = Task { [paginateBook] in
            try await paginateBook.execute(book, style: style, previous: previous)
        }
        paginationTask = task
        let result = await withTaskCancellationHandler {
            await task.result
        } onCancel: {
            task.cancel()
        }
        guard paginationTask == task else { return }
        paginationTask = nil
        isPaginating = false
        guard Task.isCancelled == false else { return }
        switch result {
        case .success(let layout): pagination = layout
        case .failure(is CancellationError): break
        case .failure: pagination = nil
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
