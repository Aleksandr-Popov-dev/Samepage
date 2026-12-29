import Foundation

nonisolated struct Book: Equatable, Sendable {
    let id: UUID
    let title: String
    let author: String
    let language: String
    let formatVersion: Int
    let chapters: [Chapter]

    func matches(_ other: Book) -> Bool {
        func normalized(_ value: String) -> String {
            value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        return normalized(title) == normalized(other.title) && normalized(author) == normalized(other.author)
    }
}
