import Combine

@MainActor
final class MainViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var selected: MainTab = .book

    // MARK: - Public Methods

    func select(_ tab: MainTab) {
        selected = tab
    }

    func showsPanel(for book: BookViewModel) -> Bool {
        guard selected == .book, case .reading = book.state else { return true }
        return book.isPanelVisible
    }
}
