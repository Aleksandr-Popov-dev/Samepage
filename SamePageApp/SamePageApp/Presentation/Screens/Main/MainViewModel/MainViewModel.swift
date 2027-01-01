import Combine
import Foundation

@MainActor
final class MainViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var selected: MainTab = .book

    @Published private(set) var overlay: ProfileOverlay?

    private(set) var direction: CGFloat = 1

    // MARK: - Public Methods

    func present(_ window: ProfileOverlay?) {
        overlay = window
    }

    func select(_ tab: MainTab) {
        guard tab != selected else { return }
        let order = MainTab.allCases
        direction = (order.firstIndex(of: tab) ?? 0) > (order.firstIndex(of: selected) ?? 0) ? 1 : -1
        selected = tab
    }

    func showsPanel(for book: BookViewModel) -> Bool {
        guard selected == .book, case .reading = book.state else { return true }
        return book.isPanelVisible
    }
}
