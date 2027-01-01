enum AccountSheet: String, Identifiable, CaseIterable {
    case folder
    case ownBook
    case chooseBook
    case chooseFriend

    var id: String { rawValue }

    var title: String {
        switch self {
        case .folder: "Выгрузка из папки"
        case .ownBook: "Меню книги"
        case .chooseBook: "Выберите книгу"
        case .chooseFriend: "Выберите друга"
        }
    }
}
