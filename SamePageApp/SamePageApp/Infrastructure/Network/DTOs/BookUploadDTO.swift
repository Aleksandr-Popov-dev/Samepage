import Foundation

nonisolated struct BookUploadDTO: Encodable, Sendable {
    let id: UUID
    let title: String
    let author: String
    let language: String
    let formatVersion: Int
    let chapters: [Chapter]
    let status: String
    let progress: Double
    let updatedAt: String
}
