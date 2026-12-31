import Foundation

nonisolated struct BookMatchDTO: Encodable, Sendable {
    let title: String
    let author: String
    let contentHash: String
    var matchedBookId: UUID?
    var status: String?
    var progress: Double?
    var updatedAt: String?
}
