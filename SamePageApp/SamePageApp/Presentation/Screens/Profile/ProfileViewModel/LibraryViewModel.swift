import Combine
import Foundation

@MainActor
final class LibraryViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var section = LibrarySection.reading
    @Published private(set) var sections: [LibraryBookStatus: [LibraryItem]] = [:]
    @Published private(set) var loading = false
    @Published private(set) var error: String?

    var items: [LibraryItem] { sections[section.status] ?? [] }
    var hasLoaded: Bool { sections.isEmpty == false }

    // MARK: - Dependencies

    private let load: LoadLibraryUseCase
    private var visible = false
    private var dirty = true
    private var generation = UUID()
    private(set) var task: Task<Void, Never>?

    // MARK: - Init

    init(load: LoadLibraryUseCase) {
        self.load = load
    }

    // MARK: - Public Methods

    func select(_ value: LibrarySection) { section = value }

    func setVisible(_ value: Bool) {
        visible = value
        refreshIfNeeded()
    }

    func invalidate() {
        dirty = true
        refreshIfNeeded()
    }

    func reset() {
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

    // MARK: - Private Methods

    private func refreshIfNeeded() {
        guard visible, dirty, loading == false else { return }
        dirty = false
        loading = true
        error = nil
        task = Task { [generation] in
            do {
                let snapshot = try await load.execute()
                guard generation == self.generation else { return }
                sections = snapshot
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
