import Foundation

enum AccountRoute: Hashable {
    case friends
    case notifications
    case person(UUID)
    case profile

    var title: String {
        switch self {
        case .friends: "Друзья"
        case .notifications: "Уведомления"
        case .person, .profile: "Профиль"
        }
    }
}
