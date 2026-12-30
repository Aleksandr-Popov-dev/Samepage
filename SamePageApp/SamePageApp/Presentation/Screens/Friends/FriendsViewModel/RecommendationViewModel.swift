import Combine
import Foundation

@MainActor
final class RecommendationViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var books: [LibraryItem] = []
    @Published private(set) var recipients: [PublicUser] = []
    @Published private(set) var selected: UUID?
    @Published private(set) var fileTitle: String?
    @Published private(set) var busy = false
    @Published private(set) var sent = false
    @Published private(set) var error: String?
    @Published private(set) var loaded = false

    enum Choice {
        case bookFor(PublicUser)
        case friendFor(LibraryItem)

        var title: String {
            switch self {
            case .bookFor: "Выберите книгу"
            case .friendFor: "Выберите друга"
            }
        }
    }

    // MARK: - Dependencies

    private let library: LoadLibraryUseCase
    private let friends: LoadRecipientsUseCase
    private let importer: ImportBookUseCase
    private let send: SendRecommendationUseCase
    private var owner: UUID?
    private var generation = UUID()
    private var choice: Choice?
    private var file: Book?

    // MARK: - Init

    init(
        library: LoadLibraryUseCase, friends: LoadRecipientsUseCase,
        importer: ImportBookUseCase, send: SendRecommendationUseCase
    ) {
        self.library = library
        self.friends = friends
        self.importer = importer
        self.send = send
    }

    // MARK: - Public Methods

    func close() { reset(owner: owner) }

    func reset(owner: UUID?) {
        self.owner = owner
        generation = UUID()
        books = []
        recipients = []
        selected = nil
        file = nil
        fileTitle = nil
        choice = nil
        busy = false
        sent = false
        loaded = false
        error = nil
    }

    func load(_ choice: Choice) async {
        guard let owner else { return }
        reset(owner: owner)
        self.choice = choice
        let current = generation
        busy = true
        defer { if current == generation { busy = false } }
        do {
            switch choice {
            case .bookFor:
                let sections = try await library.execute()
                guard generation == current else { return }
                books = LibraryBookStatus.allCases.flatMap { sections[$0] ?? [] }
            case .friendFor:
                let users = try await friends.execute(owner: owner)
                guard generation == current else { return }
                recipients = users
            }
            loaded = true
        } catch {
            if current == generation { self.error = BookTransferMessage.reason(error) }
        }
    }

    func select(_ id: UUID) async {
        guard !busy, !sent else { return }
        file = nil
        fileTitle = nil
        selected = id
        await submit()
    }

    func selectFile(_ result: Result<URL, Error>) async {
        guard !busy, !sent, case .bookFor = choice else { return }
        let current = generation
        busy = true
        error = nil
        do {
            let book = try await importer.execute(from: result.get())
            guard generation == current else { return }
            selected = book.id
            file = book
            fileTitle = book.title
            busy = false
            await submit()
        } catch {
            guard generation == current else { return }
            busy = false
            guard !(error is CancellationError), (error as? CocoaError)?.code != .userCancelled else { return }
            selected = nil
            file = nil
            fileTitle = nil
            self.error = BookTransferMessage.reason(error)
        }
    }

    func retry() async {
        guard let choice, !busy else { return }
        if selected != nil { await submit() }
        else { await load(choice) }
    }

    // MARK: - Private Methods

    private func submit() async {
        guard let owner, let choice, let selected else { return }
        let current = generation
        busy = true
        error = nil
        defer { if generation == current { busy = false } }
        do {
            switch choice {
            case .bookFor(let receiver):
                try await send.execute(owner: owner, receiver: receiver.id, id: selected, file: file)
            case .friendFor(let book):
                try await send.execute(owner: owner, receiver: selected, id: book.id, file: nil)
            }
            guard current == generation else { return }
            sent = true
            file = nil
        } catch {
            if current == generation { self.error = BookTransferMessage.reason(error) }
        }
    }

    #if DEBUG
    func preview(
        loaded: Bool, sent: Bool, error: String?, recipient: PublicUser, book: LibraryItem, empty: Bool
    ) {
        if loaded && !empty {
            recipients = [recipient]
            books = [book]
            if sent || error != nil { selected = recipient.id }
        }
        self.loaded = loaded
        self.sent = sent
        self.error = error
        busy = !loaded && error == nil
    }
    #endif
}
