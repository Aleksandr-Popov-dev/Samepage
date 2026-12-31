import Combine
import Foundation

@MainActor
final class LibraryViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var revision = UUID()
    @Published private(set) var section = LibrarySection.reading
    @Published private(set) var sections: [LibraryBookStatus: [LibraryItem]] = [:]
    @Published private(set) var loading = false
    @Published private(set) var error: String?

    @Published private(set) var menu: LibraryItem?
    @Published private(set) var performing: UUID?
    @Published private(set) var returnTo: UUID?
    @Published private(set) var actionError: String?

    var items: [LibraryItem] { sections[section.status] ?? [] }
    var hasLoaded: Bool { sections.isEmpty == false }

    // MARK: - Dependencies

    private let open: OpenLibraryBookUseCase
    private let remove: DeleteLibraryBookUseCase
    private let change: ChangeLibraryStatusUseCase
    private let load: LoadLibraryUseCase
    private var visible = false
    private var dirty = true
    private var generation = UUID()
    private(set) var task: Task<Void, Never>?

    // MARK: - Init

    init(
        load: LoadLibraryUseCase, open: OpenLibraryBookUseCase,
        change: ChangeLibraryStatusUseCase, remove: DeleteLibraryBookUseCase
    ) {
        self.remove = remove
        self.open = open
        self.change = change
        self.load = load
    }

    // MARK: - Public Methods

    func select(_ value: LibrarySection) { section = value }

    func setVisible(_ value: Bool) {
        visible = value
        refreshIfNeeded()
    }

    func invalidate() {
        revision = UUID()
        dirty = true
        refreshIfNeeded()
    }

    func receivedFromCatalog(_ item: LibraryItem) {
        if hasLoaded { apply(item) }
        invalidate()
    }

    func reset() {
        returnTo = nil
        menu = nil
        performing = nil
        actionError = nil
        generation = UUID()
        task?.cancel()
        task = nil
        sections = [:]
        loading = false
        error = nil
        section = .reading
        dirty = true
        refreshIfNeeded()
    }

    func present(_ item: LibraryItem?) {
        guard performing == nil, loading == false || item == nil else { return }
        menu = item
    }

    func perform(_ action: LibraryAction, reader: BookViewModel, main: MainViewModel) async {
        guard performing == nil, let item = menu else { return }
        let current = generation
        returnTo = nil
        let index = items.firstIndex { $0.id == item.id }
        performing = item.id
        actionError = nil
        menu = nil
        defer {
            if current == generation {
                performing = nil
                refreshIfNeeded()
            }
        }
        do {
            await reader.prepareLibraryAction()
            guard current == generation else { return }
            switch action {
            case .delete:
                let localID = try await remove.execute(item)
                guard current == generation else { return }
                if let localID { reader.closeLibraryBook(localID) }
                removeItem(item.id)
                sections = LoadLibraryUseCase.distinguishingEditions(sections)
            case .status(.reading):
                guard let style = reader.readingStyle else { throw APIError.unavailable }
                let result = try await open.execute(item, style: style, local: reader.book, layout: reader.pagination)
                if let result {
                    reader.displayLibraryBook(result.book, layout: result.layout)
                    if current == generation { apply(result.item) }
                } else {
                    reader.showReader()
                }
                main.select(.book)
            case .status(let status):
                let (updated, localID) = try await change.execute(item, status: status)
                guard current == generation else { return }
                if let localID { reader.applyLibraryStatus(status, localID: localID) }
                apply(updated)
            }
            if let index, !items.isEmpty, !items.contains(where: { $0.id == item.id }) {
                returnTo = items[min(index, items.count - 1)].id
            }
        } catch {
            if current == generation && (error is CancellationError) == false { actionError = message(error) }
        }
    }

    // MARK: - Private Methods

    private func removeItem(_ id: UUID) {
        for status in LibraryBookStatus.allCases {
            sections[status]?.removeAll { $0.id == id }
        }
    }

    private func apply(_ updated: LibraryItem) {
        removeItem(updated.id)
        sections[updated.status, default: []].insert(updated, at: 0)
        sections = LoadLibraryUseCase.distinguishingEditions(sections)
    }

    private func refreshIfNeeded() {
        guard visible, dirty, loading == false, performing == nil else { return }
        dirty = false
        loading = true
        error = nil
        task = Task { [generation] in
            do {
                let snapshot = try await load.execute()
                guard generation == self.generation else { return }
                if performing == nil { sections = snapshot } else { dirty = true }
            } catch {
                guard generation == self.generation else { return }
                if error is CancellationError == false { self.error = message(error) }
            }
            loading = false
            refreshIfNeeded()
        }
    }

    private func message(_ error: Error) -> String {
        switch error as? APIError {
        case .offline: "Нет подключения к интернету."
        case .invalidResponse: "Не удалось обработать ответ сервера."
        case .server(_, _, let message): message
        default: "Сервер недоступен, попробуйте позже."
        }
    }

    #if DEBUG
    func configurePreview(items: [LibraryItem]?, loading: Bool, error: String?) {
        if let items { sections = [.reading: items] }
        self.loading = loading
        self.error = error
        dirty = false
    }
    #endif
}
