import Combine
import Foundation

@MainActor
final class CatalogViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var selection: CatalogItem?
    @Published private(set) var busy = false
    @Published private(set) var actionError: String?
    @Published private(set) var feeds = CatalogFeeds()
    @Published private(set) var query = ""
    @Published private(set) var matches: [CatalogItem] = []
    @Published private(set) var loadingFeeds = false
    @Published private(set) var searching = false
    @Published private(set) var feedError: String?
    @Published private(set) var searchError: String?
    @Published private(set) var hasMore = false

    var showsFeeds: Bool { query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var error: String? { showsFeeds ? feedError : searchError }

    // MARK: - Dependencies

    private let add: AddCatalogBookUseCase
    private let open: OpenLibraryBookUseCase
    private var generation = UUID()
    private var retryItem: CatalogItem?
    private var retryReading = false
    private let load: LoadCatalogFeedsUseCase
    private let search: SearchCatalogUseCase
    private var owner: UUID?
    private var offset = 0
    private var failedPage = false
    private(set) var feedTask: Task<Void, Never>?
    private(set) var searchTask: Task<Void, Never>?

    // MARK: - Init

    init(
        load: LoadCatalogFeedsUseCase, search: SearchCatalogUseCase,
        add: AddCatalogBookUseCase, open: OpenLibraryBookUseCase
    ) {
        self.add = add
        self.open = open
        self.load = load
        self.search = search
    }

    // MARK: - Public Methods

    func reset() {
        generation = UUID()
        selection = nil
        busy = false
        actionError = nil
        retryItem = nil
        feedTask?.cancel()
        searchTask?.cancel()
        owner = nil
        feeds = CatalogFeeds()
        query = ""
        matches = []
        loadingFeeds = false
        searching = false
        feedError = nil
        searchError = nil
        hasMore = false
        offset = 0
    }

    func refresh(user: UUID) {
        if owner != user { reset() }
        owner = user
        loadFeeds(user)
        if !showsFeeds { find(user, append: false) }
    }

    func setQuery(_ value: String) {
        guard query != value else { return }
        searchTask?.cancel()
        query = value
        matches = []
        searchError = nil
        searching = false
        hasMore = false
        offset = 0
        if let owner, !showsFeeds { find(owner, append: false) }
    }

    func nextPage() {
        guard let owner, hasMore, !searching, searchError == nil else { return }
        find(owner, append: true)
    }

    func retry() {
        guard let owner else { return }
        if showsFeeds { loadFeeds(owner) }
        else { find(owner, append: failedPage) }
    }

    func select(_ item: CatalogItem?) {
        guard !busy else { return }
        selection = item
        actionError = nil
        retryItem = nil
    }

    func perform(
        _ item: CatalogItem?, read: Bool, reader: BookViewModel,
        library: LibraryViewModel, main: MainViewModel
    ) async {
        guard let owner, !busy, let target = item ?? retryItem else { return }
        let reading = item == nil ? retryReading : read
        let known = matches.first { $0.id == target.id }
            ?? feeds.favoriteAuthors.first { $0.id == target.id }
            ?? feeds.friendsReading.first { $0.id == target.id }
        guard reading || (target.libraryItem == nil && known?.libraryItem == nil) else { return }
        let token = generation
        busy = true
        actionError = nil
        retryItem = target
        retryReading = reading
        defer { if token == generation { busy = false } }
        if reading { await reader.prepareLibraryAction() }
        guard token == generation else { return }
        let saved: LibraryItem
        do {
            saved = try await add.execute(user: owner, item: target, read: reading)
        } catch {
            guard token == generation else { return }
            if case APIError.server(404, "book_not_found", _) = error {
                selection = nil
                actionError = "Книга больше недоступна"
                retryItem = nil
                refresh(user: owner)
            } else {
                actionError = error as? APIError == .offline
                    ? "Нет подключения к интернету." : "Сервер недоступен, попробуйте позже."
            }
            return
        }
        guard token == generation else { return }
        update(target.id, saved: saved)
        library.receivedFromCatalog(saved)
        guard reading else {
            retryItem = nil
            return
        }
        do {
            guard let style = reader.readingStyle else { throw APIError.unavailable }
            let result = try await open.execute(saved, style: style, local: reader.book, layout: reader.pagination)
            guard token == generation else { return }
            if let result { reader.displayLibraryBook(result.book, layout: result.layout) }
            else { reader.showReader() }
            selection = nil
            retryItem = nil
            main.select(.book)
        } catch {
            if token == generation { actionError = "Не удалось загрузить книгу с сервера" }
        }
    }

    var canRetry: Bool { retryItem != nil }

    // MARK: - Private Methods

    private func update(_ id: UUID, saved: LibraryItem) {
        func updated(_ value: CatalogItem) -> CatalogItem {
            var copy = value
            if value.id == id { copy.libraryItem = saved }
            return copy
        }
        selection = selection.map(updated)
        matches = matches.map(updated)
        feeds.favoriteAuthors = feeds.favoriteAuthors.map(updated)
        feeds.friendsReading = feeds.friendsReading.map(updated)
    }

    private func loadFeeds(_ user: UUID) {
        feedTask?.cancel()
        loadingFeeds = true
        feedError = nil
        feedTask = Task {
            do {
                let snapshot = try await load.execute(user: user)
                guard !Task.isCancelled else { return }
                feeds = snapshot
            } catch {
                guard !Task.isCancelled else { return }
                feedError = message(error)
            }
            loadingFeeds = false
        }
    }

    private func find(_ user: UUID, append: Bool) {
        searchTask?.cancel()
        searching = true
        searchError = nil
        let target = offset
        searchTask = Task { [query] in
            do {
                var items = append ? matches : []
                var seen = Set(items.map(\.id))
                var start = append ? target : 0
                var more = false
                repeat {
                    let page = try await search.execute(user: user, query: query, offset: start)
                    guard !Task.isCancelled else { return }
                    items.append(contentsOf: page.items.filter { seen.insert($0.id).inserted })
                    start += page.items.count
                    more = !page.items.isEmpty && start < page.total
                } while more && start < target
                matches = items
                offset = start
                hasMore = more
            } catch {
                guard !Task.isCancelled else { return }
                failedPage = append
                searchError = message(error)
            }
            searching = false
        }
    }

    private func message(_ error: Error) -> String {
        if error as? APIError == .offline { return "Нет подключения к интернету." }
        return "Не удалось загрузить каталог"
    }

    #if DEBUG
    func previewSelection(_ item: CatalogItem, busy: Bool, error: String?) {
        selection = item
        self.busy = busy
        actionError = error
        retryItem = item
    }

    func preview(items: [CatalogItem], query: String, loading: Bool, error: String?) {
        self.query = query
        if showsFeeds {
            feeds = CatalogFeeds(favoriteAuthors: items, friendsReading: items)
            loadingFeeds = loading
            feedError = error
        } else {
            matches = items
            searching = loading
            searchError = error
        }
    }
    #endif
}
