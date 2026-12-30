enum LibrarySection: String, CaseIterable {
    case reading = "Сейчас читаю"
    case finished = "Прочитано"
    case postponed = "Отложенное"
}

extension LibrarySection {
    var status: LibraryBookStatus {
        switch self {
        case .reading: .reading
        case .finished: .finished
        case .postponed: .postponed
        }
    }
}
