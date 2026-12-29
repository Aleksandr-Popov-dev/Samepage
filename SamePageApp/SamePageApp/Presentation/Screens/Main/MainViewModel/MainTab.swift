enum MainTab: String, CaseIterable {
    case book = "Книга"
    case friends = "Друзья"
    case profile = "Профиль"

    var icon: String {
        switch self {
        case .book: "book.fill"
        case .friends: "person.2.fill"
        case .profile: "person.fill"
        }
    }
}
