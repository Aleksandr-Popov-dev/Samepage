import Foundation

struct CatalogItemDTO: Decodable {
    let bookId: UUID
    let title: String
    let author: String
    let isPublished: Bool
    var description: String?
    let translator: String?
    let publicationYear: Int?
    let cover: BookCover?
    let sourceUrl: String?
    let attribution: String?
    let libraryItem: CurrentLibraryItemDTO?
}
