import Foundation

struct BookUploadResponseDTO: Decodable {
    let bookId: UUID
    let duplicate: Bool
}
