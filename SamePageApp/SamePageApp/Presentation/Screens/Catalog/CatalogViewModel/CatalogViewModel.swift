import Combine
import Foundation

@MainActor
final class CatalogViewModel: ObservableObject {
    // MARK: - Published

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

    private let load: LoadCatalogFeedsUseCase
    private let search: SearchCatalogUseCase
    private var owner: UUID?
    private var offset = 0
    private var failedPage = false
    private(set) var feedTask: Task<Void, Never>?
    private(set) var searchTask: Task<Void, Never>?

    // MARK: - Init

    init(load: LoadCatalogFeedsUseCase, search: SearchCatalogUseCase) {
        self.load = load
        self.search = search
    }

    // MARK: - Public Methods

    func reset() {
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

    // MARK: - Private Methods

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
