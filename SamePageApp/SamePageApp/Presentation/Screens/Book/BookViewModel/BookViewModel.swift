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
    @Published private(set) var status: BookStatus?

    var state: BookScreenState {
        if isImporting || isPaginating { return .loading }
        if let errorMessage { return .error(message: errorMessage, canReturn: pagination != nil) }
        guard let pagination else { return book == nil ? .empty : .loading }
        let position = pagination.position
        return .reading(
            page: pagination.currentPage,
            counter: "\(position.currentPage + 1) / \(position.totalPages)"
        )
    }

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

    func handleSelection(_ result: Result<URL, Error>) async {
        guard state.allowsSelection else { return }
        switch result {
        case .success(let url):
            await openFile(url)
        case .failure(let error):
            guard (error is CancellationError) == false,
                  (error as? CocoaError)?.code != .userCancelled else { return }
            errorMessage = message(for: .accessDenied)
        }
    }

    func returnToBook() {
        guard case .error(_, true) = state else { return }
        errorMessage = nil
    }

    func tapPage(at x: CGFloat) {
        guard case .reading(let page, _) = state, var layout = pagination else { return }
        let width = page.style.size.width
        guard (0...width).contains(x) else { return }
        if x < width / 3 {
            layout.turnPage(forward: false)
        } else if x >= 2 * width / 3 {
            layout.turnPage(forward: true)
        } else {
            return
        }
        guard layout.position != pagination?.position else { return }
        pagination = layout
        if layout.isLastPage { status = .finished }
    }

    func openFile(_ url: URL) async {
        guard isImporting == false else { return }
        isImporting = true
        do {
            defer { isImporting = false }
            let imported = try await importBook.execute(from: url)
            try Task.checkCancellation()
            paginationTask?.cancel()
            pagination = nil
            status = nil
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
        case .success(let layout):
            pagination = layout
            if status == nil, let layout {
                status = layout.isLastPage ? .finished : .reading
            }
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

#if DEBUG
extension BookViewModel {
    func configurePreview(loading: Bool, failed: Bool, layout: BookPagination?) {
        isImporting = loading
        errorMessage = failed ? message(for: .damagedArchive) : nil
        pagination = layout
    }
}
#endif
