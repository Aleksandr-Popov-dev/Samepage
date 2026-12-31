import Foundation

struct IncomingRecommendation: Decodable, Identifiable {
    struct Summary: Decodable {
        var bookId: UUID?
        var isPublished: Bool?
        var cover: BookCover?
        let title: String
        let author: String
    }

    let id: UUID
    let sender: PublicUser
    let book: Summary
}
