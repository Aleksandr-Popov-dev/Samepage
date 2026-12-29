#if DEBUG
import Foundation

enum BookPreview: CaseIterable {
    case empty, loading, error, returnToBook, reading

    func makeViewModel() -> BookViewModel {
        let model = AppDependencies().makeBookViewModel()
        let hasBook = self == .reading || self == .returnToBook
        let layout = hasBook ? BookPagination(bookID: UUID(), pages: BookPagePreview.pages, progress: 0) : nil
        model.configurePreview(
            loading: self == .loading, failed: self == .error || self == .returnToBook, layout: layout
        )
        return model
    }
}
#endif
