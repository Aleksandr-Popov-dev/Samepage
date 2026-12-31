enum MainTab: String, CaseIterable {
    case book = "Книга"
    case catalog = "Каталог"
    case friends = "Друзья"
    case profile = "Профиль"

    var icon: String {
        switch self {
        case .book: "v2Book"
        case .catalog: "v2Catalog"
        case .friends: "v2Users"
        case .profile: "v2User"
        }
    }
}
