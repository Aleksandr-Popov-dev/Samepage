#if DEBUG
import Foundation

enum BookPreview: CaseIterable {
    case empty, loading, downloading, downloadError, error, returnToBook, reading

    func makeViewModel() -> BookViewModel {
        let model = AppDependencies().makeBookViewModel(defaults: nil)
        let hasBook = self == .reading || self == .returnToBook
        let layout = hasBook ? BookPagination(bookID: UUID(), pages: BookPagePreview.pages, progress: 0) : nil
        model.configurePreview(
            loading: self == .loading, failed: self == .error || self == .returnToBook,
            downloading: self == .downloading, downloadError: self == .downloadError, layout: layout
        )
        return model
    }
}
#endif
