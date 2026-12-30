import Combine
import Foundation

@MainActor
final class OtherProfileViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var profile: FriendProfile?
    @Published private(set) var sections: [LibraryBookStatus: [LibraryItem]] = [:]
    @Published private(set) var loading = false
    @Published private(set) var error: String?

    // MARK: - Dependencies

    private let load: LoadOtherProfileUseCase
    private var generation = UUID()

    // MARK: - Init

    init(load: LoadOtherProfileUseCase) {
        self.load = load
    }

    // MARK: - Public Methods

    func reset() {
        generation = UUID()
        profile = nil
        sections = [:]
        loading = false
        error = nil
    }

    func refresh(viewer: UUID, target: UUID) async {
        if profile?.id != target { reset() }
        let current = UUID()
        generation = current
        loading = true
        error = nil
        defer { if generation == current { loading = false } }
        do {
            let result = try await load.execute(viewer: viewer, target: target)
            guard current == generation, !Task.isCancelled else { return }
            profile = result.0
            sections = result.1
        } catch {
            guard current == generation, !Task.isCancelled else { return }
            if case APIError.server(404, _, _) = error { reset() }
            self.error = switch error as? APIError {
            case .offline: "Нет подключения к интернету."
            case .server(_, _, let message): message
            default: "Сервер недоступен, попробуйте позже."
            }
        }
    }

    func invite(viewer: UUID, friends: FriendsViewModel) async {
        guard let profile else { return }
        let current = generation
        await friends.invite(profile.user)
        guard generation == current else { return }
        if let message = friends.error { error = message }
        else { await refresh(viewer: viewer, target: profile.id) }
    }

    #if DEBUG
    func preview(_ value: FriendProfile?, error: String?) {
        profile = value
        self.error = error
        loading = value == nil && error == nil
        if let value {
            sections = [.reading: value.currentBook.map {
                [LibraryItem(id: UUID(), title: $0.title, author: $0.author, language: "ru",
                             status: .reading, progress: $0.progress, updatedAt: .now)]
            } ?? []]
        }
    }
    #endif
}
