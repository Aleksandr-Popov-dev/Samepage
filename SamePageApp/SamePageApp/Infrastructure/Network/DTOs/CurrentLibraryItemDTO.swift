import Foundation

struct CurrentLibraryItemDTO: Decodable {
    var isPublished: Bool?
    var ownBookId: UUID?
    var sourceUrl: String?
    var attribution: String?
    var cover: BookCover?
    let bookId: UUID
    let title: String
    let author: String
    let language: String
    let status: String
    let progress: Double
    let updatedAt: String
    var description: String?
    let translator: String?
    let publicationYear: Int?
    let createdAt: String?
}
