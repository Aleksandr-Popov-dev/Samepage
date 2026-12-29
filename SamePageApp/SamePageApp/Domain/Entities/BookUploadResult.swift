import Foundation

struct BookUploadResult {
    let bookID: UUID
    let duplicate: Bool
    let status: LibraryBookStatus
    let progress: Double
    let updatedAt: Date
}
