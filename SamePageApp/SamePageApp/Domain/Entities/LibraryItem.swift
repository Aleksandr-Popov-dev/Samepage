import Foundation

nonisolated struct LibraryItem: Identifiable, Equatable, Sendable {
    var cover: BookCover?
    let id: UUID
    let title: String
    let author: String
    let language: String
    let status: LibraryBookStatus
    let progress: Double
    let updatedAt: Date

    var description: String?
    var translator: String?
    var publicationYear: Int?
    var createdAt: Date?
    var isPublished = false
    var ownBookID: UUID?
    var canTakeFromProfile: Bool { isPublished || ownBookID != nil }
    var source: URL?
    var attribution: String?
    var showEdition = false

    var editionLabel: String? {
        guard showEdition else { return nil }
        let details = [translator, publicationYear.map(String.init)].compactMap { $0 }.filter { !$0.isEmpty }
        if !details.isEmpty { return details.joined(separator: ", ") }
        return createdAt?.formatted(.dateTime.locale(Locale(identifier: "ru_RU"))
            .day().month(.abbreviated).year().hour().minute().second())
    }

    var authorAndEdition: String {
        [author, editionLabel].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var percent: Int { Int((progress * 100).rounded()) }
}
