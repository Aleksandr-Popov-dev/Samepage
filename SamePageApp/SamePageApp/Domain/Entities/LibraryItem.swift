import Foundation

nonisolated struct LibraryItem: Identifiable, Equatable, Sendable {
    let id: UUID
    let title: String
    let author: String
    let language: String
    let status: LibraryBookStatus
    let progress: Double
    let updatedAt: Date

    var percent: Int { Int((progress * 100).rounded()) }
}
