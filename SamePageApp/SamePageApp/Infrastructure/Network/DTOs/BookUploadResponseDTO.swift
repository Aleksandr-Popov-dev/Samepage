import Foundation

struct BookUploadResponseDTO: Decodable {
    let bookId: UUID
    let duplicate: Bool
    let status: LibraryBookStatus
    let progress: Double
    let updatedAt: String
}
