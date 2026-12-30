import Combine
import Foundation

@MainActor
final class FriendsViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var users: [PublicUser] = []
    @Published private(set) var incoming: [FriendInvitation] = []
    @Published private(set) var outgoing: [FriendInvitation] = []
    @Published private(set) var friends: Set<UUID> = []
    @Published private(set) var loading = false
    @Published private(set) var loaded = false
    @Published private(set) var busy = false
    @Published private(set) var error: String?
    @Published private(set) var directoryError: String?

    var hasNotifications: Bool { incoming.isEmpty == false }

    // MARK: - Dependencies

    private let load: LoadInvitationsUseCase
    private let send: SendInvitationUseCase
    private let respond: RespondToInvitationUseCase
    private var owner: UUID?
    private var generation = UUID()
    private var directory: [PublicUser] = []
    private var accepted: [PublicUser] = []

    // MARK: - Init

    init(load: LoadInvitationsUseCase, send: SendInvitationUseCase, respond: RespondToInvitationUseCase) {
        self.load = load
        self.send = send
        self.respond = respond
    }

    // MARK: - Public Methods

    func reset(owner: UUID?) {
        self.owner = owner
        generation = UUID()
        directory = []
        accepted = []
        users = []
        incoming = []
        outgoing = []
        friends = []
        loading = false
        loaded = false
        busy = false
        error = nil
        directoryError = nil
    }

    func sent(to user: PublicUser) -> Bool {
        outgoing.contains { $0.receiver.id == user.id }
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
        if !silently { loading = true }
        defer { if current == generation { loading = false } }
        do {
            let result = try await load.execute(owner: owner)
            guard current == generation, Task.isCancelled == false else { return }
            incoming = result.incoming
            outgoing = result.outgoing
            accepted = result.friends
            friends = Set(accepted.map(\.id))
            loaded = true
            error = nil
            updateUsers()
        } catch {
            guard current == generation, Task.isCancelled == false else { return }
            self.error = message(error)
        }
        if silently && directoryError == nil && loaded { return }
        do {
            let result = try await load.users(owner: owner)
            guard current == generation, Task.isCancelled == false else { return }
            directory = result
            directoryError = nil
            updateUsers()
        } catch {
            if current == generation && Task.isCancelled == false { directoryError = message(error) }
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

    private func updateUsers() {
        var seen = Set<UUID>()
        users = (accepted + directory).filter { seen.insert($0.id).inserted }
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
            if result.status == .accepted { friends.insert(peer.id) }
            if result.status == .pending { outgoing.insert(result, at: 0) }
        } catch APIError.server(409, let code, let message) {
            guard current == generation else { return }
            if code == "already_friends" { friends.insert(peer.id) }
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
    func preview(loading: Bool, empty: Bool, error: String?) {
        self.loading = loading
        self.error = error
        loaded = loading == false && error == nil
        guard loaded, empty == false else { return }
        let a = PublicUser(id: UUID(), username: "reader", fullName: "Иван", avatarUrl: nil)
        let b = PublicUser(id: UUID(), username: "book", fullName: "Анна", avatarUrl: nil)
        let me = PublicUser(id: UUID(), username: "me", fullName: "", avatarUrl: nil)
        users = [a, b]
        incoming = [FriendInvitation(id: UUID(), sender: a, receiver: me, status: .pending)]
        outgoing = [FriendInvitation(id: UUID(), sender: me, receiver: b, status: .pending)]
    }
    #endif
}
