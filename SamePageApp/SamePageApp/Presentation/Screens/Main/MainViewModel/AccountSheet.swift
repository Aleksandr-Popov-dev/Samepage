enum AccountSheet: String, Identifiable, CaseIterable {
    case ownBook
    case chooseBook
    case chooseFriend

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ownBook: "Меню книги"
        case .chooseBook: "Выберите книгу"
        case .chooseFriend: "Выберите друга"
        }
    }
}
