import Foundation

struct BookUploadResponseDTO: Decodable {
    var cover: BookCover?
    let bookId: UUID
    let isPublished: Bool?
    let duplicate: Bool
    let status: LibraryBookStatus
    let progress: Double
    let updatedAt: String
}
