import Combine
import Foundation

@MainActor
final class OtherProfileViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var profile: FriendProfile?
    @Published private(set) var sections: [LibraryBookStatus: [LibraryItem]] = [:]
    @Published private(set) var loading = false
    @Published private(set) var error: String?

    @Published private(set) var menu: LibraryItem?
    @Published private(set) var performing: UUID?
    @Published private(set) var feedback: String?
    @Published private(set) var actionError: String?

    // MARK: - Dependencies

    private let remove: RemoveFriendUseCase
    private let open: OpenLibraryBookUseCase
    private let add: AddSharedBookUseCase
    private let load: LoadOtherProfileUseCase
    private var viewerID: UUID?
    private var generation = UUID()

    // MARK: - Init

    init(
        remove: RemoveFriendUseCase, load: LoadOtherProfileUseCase,
        add: AddSharedBookUseCase, open: OpenLibraryBookUseCase
    ) {
        self.remove = remove
        self.add = add
        self.open = open
        self.load = load
    }

    // MARK: - Public Methods

    func reset() {
        generation = UUID()
        menu = nil
        performing = nil
        feedback = nil
        actionError = nil
        viewerID = nil
        profile = nil
        sections = [:]
        loading = false
        error = nil
    }

    func refresh(viewer: UUID, target: UUID) async {
        if profile?.id != target { reset() }
        guard performing == nil else { return }
        viewerID = viewer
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

    func present(_ item: LibraryItem?) {
        guard performing == nil else { return }
        menu = item
    }

    func take(
        _ status: LibraryBookStatus, reader: BookViewModel, main: MainViewModel, library: LibraryViewModel
    ) async {
        guard let item = menu, item.canTakeFromProfile, let owner = profile?.id, performing == nil else { return }
        let current = generation
        menu = nil
        feedback = nil
        actionError = nil
        performing = item.id
        defer { if current == generation { performing = nil } }
        await reader.prepareLibraryAction()
        guard current == generation else { return }
        do {
            let (own, closed) = try await add.execute(owner: owner, book: item, status: status)
            library.invalidate()
            guard current == generation else { return }
            if status == .postponed {
                if let closed { reader.closeLibraryBook(closed) }
                feedback = "„\(item.title)“ в разделе „Отложенное“"
                return
            }
            do {
                guard let style = reader.readingStyle else { throw APIError.unavailable }
                let result = try await open.execute(own, style: style, local: reader.book, layout: reader.pagination)
                guard current == generation else { return }
                if let result { reader.displayLibraryBook(result.book, layout: result.layout) }
                else { reader.showReader() }
                main.select(.book)
            } catch {
                if current == generation && !(error is CancellationError) {
                    actionError = "Не удалось загрузить книгу с сервера"
                }
            }
        } catch {
            guard current == generation, !(error is CancellationError) else { return }
            if case APIError.server(404, "book_not_found", _) = error {
                performing = nil
                actionError = "Книга больше недоступна"
                if let viewerID { await refresh(viewer: viewerID, target: owner) }
                return
            }
            actionError = switch error as? APIError {
            case .offline: "Нет подключения к интернету."
            case .server(_, _, let message): message
            default: "Сервер недоступен, попробуйте позже."
            }
        }
    }

    func removeFriend(viewer: UUID, target: UUID, friends: FriendsViewModel) async {
        guard let profile, profile.id == target, profile.relationship == .friend,
              !loading, performing == nil else { return }
        let current = generation
        loading = true
        error = nil
        defer { if generation == current { loading = false } }
        do {
            try await remove.execute(viewer: viewer, target: target)
            guard current == generation else { return }
            self.profile = FriendProfile(user: profile.user, relationship: .none, currentBook: nil)
            await friends.refresh()
            guard current == generation else { return }
            await refresh(viewer: viewer, target: target)
        } catch {
            guard current == generation, !(error is CancellationError) else { return }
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
                             status: .reading, progress: $0.progress, updatedAt: .now, isPublished: true)]
            } ?? []]
        }
    }
    #endif
}
