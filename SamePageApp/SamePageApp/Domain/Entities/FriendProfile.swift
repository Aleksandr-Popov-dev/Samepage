import Foundation

struct FriendProfile: Identifiable, Equatable {
    let user: PublicUser
    let relationship: Relationship
    let currentBook: Reading?

    var id: UUID { user.id }

    enum Relationship: String, Decodable {
        case friend, incoming, outgoing, none
    }

    struct Reading: Decodable, Equatable {
        let title: String
        let author: String
        let progress: Double

        var caption: String { author.isEmpty ? title : "\(title) — \(author)" }
        var percent: Int { Int((progress * 100).rounded()) }
    }
}
