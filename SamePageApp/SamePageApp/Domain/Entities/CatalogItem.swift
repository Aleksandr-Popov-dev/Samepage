import Foundation

nonisolated struct CatalogItem: Identifiable, Equatable, Sendable {
    let id: UUID
    let title: String
    let author: String
    var description: String?
    var translator: String?
    var publicationYear: Int?
    var cover: BookCover?
    var source: URL?
    var attribution: String?
    var libraryItem: LibraryItem?

    var subtitle: String {
        [author, translator, publicationYear.map(String.init)]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
