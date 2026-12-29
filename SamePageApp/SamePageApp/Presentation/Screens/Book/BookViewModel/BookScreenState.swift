enum BookScreenState {
    case empty
    case loading
    case error(message: String, canReturn: Bool)
    case reading(page: BookPage, counter: String)

    var allowsSelection: Bool {
        switch self {
        case .empty, .error: true
        case .loading, .reading: false
        }
    }
}
