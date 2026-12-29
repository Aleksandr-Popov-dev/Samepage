import Combine
import SwiftUI

@MainActor
final class TabNavigationViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var path: [AccountRoute] = []
    @Published private(set) var sheet: AccountSheet?
    @Published private(set) var confirmsFriendRemoval = false
    @Published private(set) var confirmsBookRemoval = false
    @Published private(set) var choosesFriend = false
    @Published private var sections: [AccountRoute: LibrarySection] = [:]
    @Published private var positions: [AccountRoute: ScrollPosition] = [:]

    private var offsets: [AccountRoute: CGFloat] = [:]

    // MARK: - Public Methods

    func setPath(_ routes: [AccountRoute]) {
        path = routes
    }

    func present(_ window: AccountSheet?) {
        choosesFriend = false
        confirmsBookRemoval = false
        sheet = window
    }

    func chooseFriend(_ presented: Bool) {
        choosesFriend = presented
    }

    func confirmFriendRemoval(_ presented: Bool) {
        confirmsFriendRemoval = presented
    }

    func confirmBookRemoval(_ presented: Bool) {
        confirmsBookRemoval = presented
    }

    func section(for route: AccountRoute) -> LibrarySection {
        sections[route] ?? .reading
    }

    func select(_ section: LibrarySection, for route: AccountRoute) {
        sections[route] = section
    }

    func position(for route: AccountRoute) -> ScrollPosition {
        positions[route] ?? ScrollPosition(edge: .top)
    }

    func rememberOffset(_ offset: CGFloat, for route: AccountRoute) {
        offsets[route] = max(0, offset)
    }

    func restorePosition(for route: AccountRoute) {
        guard let offset = offsets[route] else { return }
        positions[route] = ScrollPosition(y: offset)
    }

    func setPosition(_ position: ScrollPosition, for route: AccountRoute) {
        positions[route] = position
    }
}
