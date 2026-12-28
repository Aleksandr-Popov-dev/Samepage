import Foundation

nonisolated struct Book: Equatable, Sendable {
    let id: UUID
    let title: String
    let author: String
    let language: String
    let formatVersion: Int
    let chapters: [Chapter]
}
