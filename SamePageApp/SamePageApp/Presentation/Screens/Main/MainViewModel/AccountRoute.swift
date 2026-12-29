enum AccountRoute: Hashable, CaseIterable {
    case friends
    case notifications
    case friendProfile
    case otherProfile
    case profile

    var title: String {
        switch self {
        case .friends: "Друзья"
        case .notifications: "Уведомления"
        case .friendProfile: "Профиль друга"
        case .otherProfile, .profile: "Профиль"
        }
    }
}
