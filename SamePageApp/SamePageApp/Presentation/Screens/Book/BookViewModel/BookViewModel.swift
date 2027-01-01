import Combine
import Foundation
import OSLog

@MainActor
final class BookViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var selection: ReaderSelection?
    @Published private(set) var definition: String?
    @Published private(set) var settings: ReaderSettings
    @Published private(set) var isPanelVisible = false
    @Published private(set) var book: Book?
    @Published private(set) var isImporting = false
    @Published private(set) var pagination: BookPagination?
    @Published private(set) var isPaginating = false
    @Published private(set) var syncCount = 0
    @Published private(set) var errorMessage: String?
    @Published private(set) var status: BookStatus?

    @Published private(set) var isDownloading = false
    @Published private(set) var downloadFailed = false

    var state: BookScreenState {
        if isImporting || isPaginating || isDownloading { return .loading }
        if let errorMessage { return .error(message: errorMessage, canReturn: pagination != nil) }
        guard let pagination else { return book == nil ? .empty : .loading }
        let position = pagination.position
        return .reading(
            page: pagination.currentPage,
            counter: "\(position.currentPage + 1) / \(position.totalPages)"
        )
    }

    // MARK: - Dependencies

    private var hold: Task<Void, Never>?
    private let selectWord = SelectReaderWordUseCase()
    private let findDefinition: FindDefinitionUseCase?
    private let preferences: ReaderSettingsUseCase?
    private let importBook: ImportBookUseCase
    private let paginateBook: PaginateBookUseCase
    private let restoreBook: RestoreCurrentBookUseCase
    private let saveBook: SaveCurrentBookUseCase
    private let savePosition: SaveReadingPositionUseCase
    private let uploadBook: UploadCurrentBookUseCase
    private let connectivity: ObserveConnectivityUseCase?
    private var gesture = ReaderGesture()
    private var syncAfterLayout = false
    private var syncPending = false
    private(set) var delayTask: Task<Void, Never>?
    private(set) var uploadTask: Task<Void, Never>?
    private var checkedLocalBook = false
    private var restoreTask: Task<StoredBook?, Error>?
    private var downloadTask: Task<(StoredBook, BookPagination)?, Error>?
    private var savedPosition: ReadingPosition?
    private var pageStyle: PageStyle?
    private var paginationTask: Task<(BookPagination?, Date?), Error>?

    // MARK: - Init

    init(
        importBook: ImportBookUseCase,
        paginateBook: PaginateBookUseCase,
        restoreBook: RestoreCurrentBookUseCase,
        saveBook: SaveCurrentBookUseCase,
        savePosition: SaveReadingPositionUseCase,
        uploadBook: UploadCurrentBookUseCase,
        findDefinition: FindDefinitionUseCase? = nil,
        preferences: ReaderSettingsUseCase? = nil,
        connectivity: ObserveConnectivityUseCase? = nil
    ) {
        self.findDefinition = findDefinition
        self.preferences = preferences
        settings = preferences?.load() ?? ReaderSettings()
        self.connectivity = connectivity
        self.uploadBook = uploadBook
        self.restoreBook = restoreBook
        self.saveBook = saveBook
        self.savePosition = savePosition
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

    func toggleTheme() {
        settings.light.toggle()
        preferences?.save(settings)
    }

    func setBrightness(_ value: Double) {
        settings.setBrightness(value)
        preferences?.save(settings)
    }

    var readingSettings: ReaderSettings {
        guard case .reading = state else { return ReaderSettings() }
        return settings
    }

    func beginTouch(_ point: CGPoint, time: TimeInterval) {
        hold?.cancel()
        guard selection == nil, case .reading(let page, _) = state else { return }
        gesture.begin(point, time: time)
        guard isPanelVisible == false else { return }
        hold = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            guard let self, gesture.canHold, pagination?.currentPage == page else { return }
            gesture.cancel()
            guard let selected = selectWord.execute(page: page, point: point) else { return }
            definition = findDefinition?.execute(selected.word)
            selection = selected
        }
    }

    func moveTouch(_ point: CGPoint) {
        gesture.move(point)
        if gesture.canHold == false { hold?.cancel() }
    }

    func dismissDefinition() {
        selection = nil
        definition = nil
        cancelTouch()
    }

    func cancelTouch() {
        hold?.cancel()
        hold = nil
        gesture.cancel()
    }

    func endTouch(_ point: CGPoint, time: TimeInterval) {
        hold?.cancel()
        hold = nil
        guard case .reading(let page, _) = state, var layout = pagination,
              let action = gesture.end(point, time: time, width: page.style.size.width, compact: isPanelVisible)
        else { return }
        if action == .panel {
            isPanelVisible.toggle()
            return
        }
        layout.turnPage(forward: action == .next)
        guard layout.position != pagination?.position else { return }
        guard let status else { return }
        let nextStatus: BookStatus = layout.isLastPage ? .finished : status
        do {
            try savePosition.execute(layout, status: nextStatus)
        } catch {
            Logger().error("Не удалось сохранить позицию чтения")
        }
        pagination = layout
        self.status = nextStatus
        scheduleSync()
    }

    func observeConnectivity() async {
        await connectivity?.execute { scheduleSync() }
    }

    func didSignIn() async {
        if book != nil {
            if isPaginating {
                syncAfterLayout = true
            } else {
                requestSync()
            }
            return
        }
        guard isImporting == false, let pageStyle else { return }
        errorMessage = nil
        checkedLocalBook = false
        await paginate(for: pageStyle.size)
    }

    func openFile(_ url: URL) async {
        guard isImporting == false else { return }
        let previousBook = book
        let previousLayout = pagination
        let previousStatus = status
        isImporting = true
        do {
            defer { isImporting = false }
            let imported = try await importBook.execute(from: url)
            try Task.checkCancellation()
            if let book, book.matches(imported), status != nil {
                errorMessage = nil
                return
            }
            var local: StoredBook?
            if book == nil, !checkedLocalBook {
                local = try await restoreBook.execute()
                try Task.checkCancellation()
            }
            cancelDownload()
            delayTask?.cancel()
            delayTask = nil
            syncAfterLayout = false
            syncPending = false
            uploadTask?.cancel()
            uploadTask = nil
            restoreTask?.cancel()
            restoreTask = nil
            isPaginating = false
            checkedLocalBook = true
            paginationTask?.cancel()
            pagination = nil
            isPanelVisible = false
            if let local, local.book.matches(imported) {
                status = local.status
                savedPosition = local.openingPosition
                book = local.book
            } else {
                status = nil
                savedPosition = nil
                book = imported
            }
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled == false {
                errorMessage = message(for: error as? BookImportError ?? .accessDenied, file: url.lastPathComponent)
            }
            return
        }
        if let pageStyle {
            let importedID = book?.id
            await paginate(for: pageStyle.size)
            if book?.id == importedID, errorMessage != nil, let previousLayout {
                book = previousBook
                pagination = previousLayout
                status = previousStatus
            }
        }
    }

    func paginate(for size: CGSize, position: ReadingPosition? = nil) async {
        let style = PageStyle(size: size)
        guard style.canFitText else { return }
        pageStyle = style
        if book == nil, !checkedLocalBook || downloadTask != nil {
            cancelDownload()
            restoreTask?.cancel()
            let task = Task { try await restoreBook.execute() }
            restoreTask = task
            isPaginating = true
            let result = await withTaskCancellationHandler {
                await task.result
            } onCancel: {
                task.cancel()
            }
            guard restoreTask == task else { return }
            restoreTask = nil
            isPaginating = false
            guard !Task.isCancelled else { return }
            checkedLocalBook = true
            if case .success(nil) = result {
                await download(for: style)
                return
            }
            if case .success(let stored?) = result {
                syncAfterLayout = true
                book = stored.book
                status = stored.status
                savedPosition = stored.openingPosition
            }
        }
        guard let book else { return }
        paginationTask?.cancel()
        isPaginating = true
        let previous = position ?? pagination?.position ?? savedPosition
        let isNewBook = status == nil
        let task = Task<(BookPagination?, Date?), Error> { [paginateBook, saveBook] in
            let layout = try await paginateBook.execute(book, style: style, previous: previous)
            if isNewBook, let layout {
                try Task.checkCancellation()
                let importedAt = try await saveBook.execute(
                    book, layout: layout, status: layout.isLastPage ? .finished : .reading
                )
                return (layout, importedAt)
            }
            return (layout, nil)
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
        case .success(let (resultLayout, importedAt)):
            var layout = resultLayout
            // Ответ о дубликате мог изменить позицию во время разбиения после поворота.
            if let current = pagination?.position, current != previous, position == nil, let resultLayout {
                layout = BookPagination(bookID: book.id, pages: resultLayout.pages, progress: current.progress)
            }
            if !isNewBook, let layout, layout.position != (pagination?.position ?? previous) {
                do {
                    try savePosition.resize(layout)
                } catch {
                    Logger().error("Не удалось сохранить позицию после пересчёта страниц")
                }
            }
            pagination = layout
            savedPosition = nil
            if let layout, importedAt != nil {
                status = layout.isLastPage ? .finished : .reading
            }
            if layout != nil, importedAt != nil || syncAfterLayout {
                syncAfterLayout = false
                requestSync(importedAt: importedAt)
            }
        case .failure(is CancellationError): break
        case .failure:
            pagination = nil
            errorMessage = message(for: .accessDenied)
        }
    }

    // MARK: - Private Methods

    private func scheduleSync() {
        guard pagination != nil, book != nil else { return }
        delayTask?.cancel()
        syncPending = false
        delayTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(2))
                try Task.checkCancellation()
                self?.requestSync()
            } catch {
                return
            }
        }
    }

    private func requestSync(importedAt: Date? = nil) {
        delayTask?.cancel()
        delayTask = nil
        guard let book, let layout = pagination, let status else { return }
        guard uploadTask == nil else {
            syncPending = true
            return
        }
        uploadTask = Task { [weak self, uploadBook, position = layout.position] in
            do {
                try await uploadBook.execute(
                    book, position: position, status: status, updatedAt: importedAt
                ) { applied in
                    self?.resolveDuplicate(applied)
                }
                if Task.isCancelled == false { self?.syncCount += 1 }
            } catch is CancellationError {
                // Смена пользователя или книги отменяет только текущую отправку.
            } catch {
                Logger().error("Не удалось синхронизировать книгу")
            }
            guard Task.isCancelled == false, let self else { return }
            self.uploadTask = nil
            if self.syncPending {
                self.syncPending = false
                self.requestSync()
            }
        }
    }

    private func resolveDuplicate(_ applied: ReadingProgress?) {
        delayTask?.cancel()
        delayTask = nil
        syncPending = false
        guard let applied, let layout = pagination else { return }
        status = applied.status
        pagination = BookPagination(bookID: layout.bookID, pages: layout.pages, progress: applied.progress)
    }

    private func cancelDownload() {
        downloadTask?.cancel()
        downloadTask = nil
        isDownloading = false
        downloadFailed = false
    }

    private func download(for style: PageStyle) async {
        let task = Task {
            try await restoreBook.download(style: style, paginate: paginateBook) {
                isDownloading = true
            }
        }
        downloadTask = task
        let result = await withTaskCancellationHandler {
            await task.result
        } onCancel: {
            task.cancel()
        }
        guard downloadTask == task else { return }
        downloadTask = nil
        isDownloading = false
        guard Task.isCancelled == false else {
            checkedLocalBook = false
            return
        }
        switch result {
        case .success(let (stored, layout)?):
            book = stored.book
            status = stored.status
            pagination = layout
        case .success(nil), .failure(is CancellationError):
            break
        case .failure:
            downloadFailed = true
        }
    }

    private func message(for error: BookImportError, file: String = "Книга.epub") -> String {
        switch error {
        case .unsupportedFormat: "Не удалось распознать формат книги."
        case .accessDenied: "Не удалось получить доступ к файлу."
        case .damagedArchive: "Не удалось распаковать „\(file)“. Архив повреждён или защищён паролем."
        case .tooLarge: "Файл книги слишком большой."
        case .invalidStructure: "Некорректная структура EPUB: не удалось найти содержимое книги."
        case .protectedContent: "Книга защищена от копирования (DRM) и не может быть открыта."
        case .noText: "В книге не найдено текста для чтения."
        }
    }
}

#if DEBUG
extension BookViewModel {
    func configurePreview(loading: Bool, failed: Bool, downloading: Bool, downloadError: Bool, layout: BookPagination?) {
        checkedLocalBook = true
        isDownloading = downloading
        downloadFailed = downloadError
        isImporting = loading
        errorMessage = failed ? message(for: .damagedArchive) : nil
        pagination = layout
    }
}
#endif

// MARK: - Library

extension BookViewModel {
    var readingStyle: PageStyle? { pageStyle }

    func prepareLibraryAction() async {
        if delayTask != nil { requestSync() }
        while let uploadTask { await uploadTask.value }
    }

    func displayLibraryBook(_ opened: Book, layout: BookPagination) {
        cancelDownload()
        restoreTask?.cancel()
        restoreTask = nil
        paginationTask?.cancel()
        paginationTask = nil
        isPaginating = false
        checkedLocalBook = true
        savedPosition = nil
        syncAfterLayout = false
        book = opened
        pagination = layout
        status = .reading
        showReader()
    }

    func showReader() {
        errorMessage = nil
        isPanelVisible = false
    }

    func applyLibraryStatus(_ value: LibraryBookStatus, localID: UUID) {
        guard book?.id == localID else { return }
        delayTask?.cancel()
        delayTask = nil
        syncPending = false
        if value == .finished {
            status = .finished
            if let layout = pagination {
                pagination = BookPagination(bookID: localID, pages: layout.pages, progress: 1)
            }
        } else if value == .postponed {
            closeLibraryBook(localID)
        }
    }

    func closeLibraryBook(_ localID: UUID) {
        guard book?.id == localID else { return }
        delayTask?.cancel()
        delayTask = nil
        syncPending = false
        cancelDownload()
        paginationTask?.cancel()
        paginationTask = nil
        isPaginating = false
        savedPosition = nil
        pagination = nil
        book = nil
        status = nil
        errorMessage = nil
        isPanelVisible = false
        checkedLocalBook = true
    }
}
