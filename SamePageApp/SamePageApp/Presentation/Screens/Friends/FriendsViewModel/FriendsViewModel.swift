import Combine
import Foundation

@MainActor
final class FriendsViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var query = ""
    @Published private(set) var searching = false
    @Published private(set) var searchError: String?
    @Published private(set) var matches: [FriendProfile] = []
    @Published private(set) var accepted: [FriendProfile] = []
    @Published private(set) var incoming: [FriendInvitation] = []
    @Published private(set) var outgoing: [FriendInvitation] = []
    var friends: Set<UUID> { Set(accepted.map(\.id)) }
    @Published private(set) var loading = false
    @Published private(set) var loaded = false
    @Published private(set) var busy = false
    @Published private(set) var error: String?
    var hasQuery: Bool { SearchUsersUseCase.hasQuery(query) }
    var users: [FriendProfile] { hasQuery ? matches : accepted }

    @Published private(set) var recommendations: [IncomingRecommendation] = []
    @Published private(set) var recommendationError: String?
    var hasNotifications: Bool { !incoming.isEmpty || !recommendations.isEmpty }

    // MARK: - Dependencies

    private let loadRecommendations: LoadRecommendationsUseCase
    private let respondToRecommendation: RespondToRecommendationUseCase
    private let open: OpenLibraryBookUseCase
    private let load: LoadInvitationsUseCase
    private let send: SendInvitationUseCase
    private let respond: RespondToInvitationUseCase
    private var owner: UUID?
    private var generation = UUID()
    private let search: SearchUsersUseCase
    private(set) var searchTask: Task<Void, Never>?

    // MARK: - Init

    init(
        search: SearchUsersUseCase, load: LoadInvitationsUseCase,
        send: SendInvitationUseCase, respond: RespondToInvitationUseCase,
        recommendations: LoadRecommendationsUseCase, answer: RespondToRecommendationUseCase,
        open: OpenLibraryBookUseCase
    ) {
        self.loadRecommendations = recommendations
        self.respondToRecommendation = answer
        self.open = open
        self.search = search
        self.load = load
        self.send = send
        self.respond = respond
    }

    // MARK: - Public Methods

    func reset(owner: UUID?) {
        self.owner = owner
        generation = UUID()
        setQuery("")
        recommendations = []
        recommendationError = nil
        accepted = []
        incoming = []
        outgoing = []
        loading = false
        loaded = false
        busy = false
        error = nil
    }

    func sent(to user: PublicUser) -> Bool {
        outgoing.contains { $0.receiver.id == user.id }
    }

    func setQuery(_ text: String) {
        query = text
        matches = []
        startSearch()
    }

    func observe(interval: Duration = .seconds(5)) async {
        guard let owner else { return }
        await refresh()
        while self.owner == owner && Task.isCancelled == false {
            do {
                try await Task.sleep(for: interval)
            } catch { return }
            guard self.owner == owner else { return }
            if loading == false { await refresh(silently: true) }
        }
    }

    func refresh(silently: Bool = false) async {
        guard let owner, busy == false, Task.isCancelled == false else { return }
        let current = UUID()
        generation = current
        if !silently {
            loading = true
            recommendationError = nil
        }
        defer { if current == generation { loading = false } }
        do {
            let result = try await load.execute(owner: owner)
            guard current == generation, Task.isCancelled == false else { return }
            let changed = accepted != result.friends ||
                outgoing.map(\.id) != result.outgoing.map(\.id) ||
                incoming.map(\.id) != result.incoming.map(\.id)
            incoming = result.incoming
            outgoing = result.outgoing
            accepted = result.friends
            loaded = true
            error = nil
            if hasQuery && (!silently || changed) && !searching {
                startSearch()
                await searchTask?.value
            }
        } catch {
            guard current == generation, Task.isCancelled == false else { return }
            self.error = message(error)
        }
        guard current == generation, !Task.isCancelled else { return }
        do {
            let items = try await loadRecommendations.execute(owner: owner)
            guard current == generation, !Task.isCancelled else { return }
            recommendations = items
        } catch {
            guard current == generation, !Task.isCancelled else { return }
            self.error = message(error)
        }
    }

    func answer(
        _ recommendation: IncomingRecommendation, action: RecommendationAction,
        reader: BookViewModel, main: MainViewModel, library: LibraryViewModel
    ) async {
        guard let owner, !busy, !loading,
              recommendations.contains(where: { $0.id == recommendation.id }) else { return }
        generation = UUID()
        let current = generation
        busy = true
        recommendationError = nil
        defer { if generation == current { busy = false } }
        if action == .start { await reader.prepareLibraryAction() }
        guard current == generation else { return }
        do {
            let item = try await respondToRecommendation.execute(owner: owner, id: recommendation.id, action: action)
            guard current == generation else { return }
            recommendations.removeAll { $0.id == recommendation.id }
            guard let item else { return }
            library.invalidate()
            guard action == .start else { return }
            do {
                guard let style = reader.readingStyle else { throw APIError.unavailable }
                let result = try await open.execute(item, style: style, local: reader.book, layout: reader.pagination)
                guard current == generation else { return }
                if let result { reader.displayLibraryBook(result.book, layout: result.layout) }
                else { reader.showReader() }
                main.select(.book)
            } catch {
                if current == generation && !(error is CancellationError) {
                    recommendationError = "Не удалось загрузить книгу с сервера"
                }
            }
        } catch APIError.server(409, "recommendation_already_handled", _) {
            guard current == generation else { return }
            recommendations.removeAll { $0.id == recommendation.id }
            busy = false
            library.invalidate()
            await refresh()
        } catch {
            if current == generation { recommendationError = message(error) }
        }
    }

    func invite(_ user: PublicUser) async {
        await perform(peer: user) { owner in
            try await send.execute(owner: owner, user: user)
        }
    }

    func answer(_ invitation: FriendInvitation, accept: Bool) async {
        await perform(peer: invitation.sender) { owner in
            try await respond.execute(owner: owner, id: invitation.id, accept: accept)
        }
    }

    // MARK: - Private Methods

    private func startSearch() {
        searchTask?.cancel()
        searchTask = nil
        searchError = nil
        searching = false
        guard let owner, hasQuery else { return }
        searching = true
        searchTask = Task { [weak self, search, query] in
            do {
                let result = try await search.execute(owner: owner, query: query)
                guard let self, Task.isCancelled == false else { return }
                self.matches = result
                self.searching = false
            } catch {
                guard let self, Task.isCancelled == false else { return }
                self.searchError = self.message(error)
                self.searching = false
            }
        }
    }

    private func markFriend(_ peer: PublicUser) {
        guard friends.contains(peer.id) == false else { return }
        accepted.append(FriendProfile(user: peer, relationship: .friend, currentBook: nil))
    }

    private func perform(peer: PublicUser, action: (UUID) async throws -> FriendInvitation) async {
        guard let owner, busy == false, loading == false else { return }
        generation = UUID()
        let current = generation
        busy = true
        error = nil
        var conflict: String?
        do {
            let result = try await action(owner)
            guard current == generation else { return }
            incoming.removeAll { $0.sender.id == peer.id }
            outgoing.removeAll { $0.receiver.id == peer.id }
            if result.status == .accepted { markFriend(peer) }
            if result.status == .pending { outgoing.insert(result, at: 0) }
        } catch APIError.server(409, let code, let message) {
            guard current == generation else { return }
            if code == "already_friends" { markFriend(peer) }
            if code != "friend_request_already_handled" { conflict = message }
        } catch {
            guard current == generation else { return }
            self.error = message(error)
            busy = false
            return
        }
        busy = false
        await refresh()
        if self.owner == owner, error == nil { error = conflict }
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
    func preview(loading: Bool, empty: Bool, error: String?, query: String) {
        self.query = query
        self.loading = loading
        self.error = error
        loaded = loading == false && error == nil
        guard loaded, empty == false else { return }
        let a = PublicUser(id: UUID(), username: "reader", fullName: "Иван", avatarUrl: nil)
        let b = PublicUser(id: UUID(), username: "book", fullName: "Анна", avatarUrl: nil)
        let me = PublicUser(id: UUID(), username: "me", fullName: "", avatarUrl: nil)
        accepted = [
            FriendProfile(user: a, relationship: .friend, currentBook: .init(
                title: "Война и мир", author: "Лев Толстой", progress: 0.42
            )),
            FriendProfile(user: b, relationship: .friend, currentBook: nil)
        ]
        if hasQuery {
            matches = [
                FriendProfile(user: a, relationship: .none, currentBook: nil),
                FriendProfile(user: b, relationship: .outgoing, currentBook: nil)
            ]
        }
        recommendations = [IncomingRecommendation(
            id: UUID(), sender: b, book: .init(title: "Война и мир", author: "Лев Толстой")
        )]
        incoming = [FriendInvitation(id: UUID(), sender: a, receiver: me, status: .pending)]
        outgoing = [FriendInvitation(id: UUID(), sender: me, receiver: b, status: .pending)]
    }
    #endif
}
