import Foundation

struct IncomingRecommendation: Decodable, Identifiable {
    struct Summary: Decodable {
        let title: String
        let author: String
    }

    let id: UUID
    let sender: PublicUser
    let book: Summary
}
