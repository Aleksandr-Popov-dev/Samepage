enum MainTab: String, CaseIterable {
    case book = "Книга"
    case catalog = "Каталог"
    case friends = "Друзья"
    case profile = "Профиль"

    var icon: String {
        switch self {
        case .book: "book"
        case .catalog: "books.vertical"
        case .friends: "person.2"
        case .profile: "person"
        }
    }
}
