import Foundation

struct BookDetails {
    let id: UUID
    let cover: BookCover?
    let title: String
    let description: String?
    let subtitle: String
    let progress: Double
    let source: URL?
    let attribution: String?

    var percent: Int { Int((progress * 100).rounded()) }

    init(_ item: LibraryItem) {
        id = item.id
        cover = item.cover
        title = item.title
        let text = item.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        description = text.isEmpty ? nil : text
        subtitle = [item.author, item.translator, item.publicationYear.map(String.init)]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        progress = item.progress
        source = item.source
        attribution = item.attribution
    }

    init(_ item: CatalogItem) {
        id = item.id
        cover = item.cover
        title = item.title
        let text = item.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        description = text.isEmpty ? nil : text
        subtitle = item.subtitle
        progress = item.libraryItem?.progress ?? 0
        source = item.source
        attribution = item.attribution
    }
}
