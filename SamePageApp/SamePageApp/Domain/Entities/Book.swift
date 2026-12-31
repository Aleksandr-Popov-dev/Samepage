import Foundation

nonisolated struct Book: Equatable, Sendable {
    let id: UUID
    let title: String
    let author: String
    let language: String
    let formatVersion: Int
    let chapters: [Chapter]

    let translator: String?
    let publicationYear: Int?
    var embeddedCover: Data?
    let contentHash: String

    init(
        id: UUID, title: String, author: String, language: String, formatVersion: Int,
        chapters: [Chapter], translator: String? = nil, publicationYear: Int? = nil
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.language = language
        self.formatVersion = formatVersion
        self.chapters = chapters
        self.translator = translator
        self.publicationYear = publicationYear
        contentHash = BookContentHash.calculate(chapters)
    }

    @concurrent
    static func assemble(
        id: UUID, title: String, author: String, language: String, chapters: [Chapter],
        translator: String?, publicationYear: Int?
    ) async -> Book {
        Book(id: id, title: title, author: author, language: language, formatVersion: 1,
             chapters: chapters, translator: translator, publicationYear: publicationYear)
    }

    func matches(_ other: Book) -> Bool {
        func normalized(_ value: String) -> String {
            value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        return contentHash == other.contentHash && normalized(title) == normalized(other.title) && normalized(author) == normalized(other.author)
    }
}
