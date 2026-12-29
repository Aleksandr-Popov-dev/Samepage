enum AccountSheet: String, Identifiable, CaseIterable {
    case edit
    case folder
    case ownBook
    case otherBook
    case chooseBook
    case chooseFriend

    var id: String { rawValue }

    var title: String {
        switch self {
        case .edit: "Редактировать профиль"
        case .folder: "Выгрузка из папки"
        case .ownBook, .otherBook: "Меню книги"
        case .chooseBook: "Выберите книгу"
        case .chooseFriend: "Выберите друга"
        }
    }
}
