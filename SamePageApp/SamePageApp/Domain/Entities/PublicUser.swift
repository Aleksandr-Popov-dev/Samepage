import Foundation

struct PublicUser: Decodable, Identifiable, Equatable {
    let id: UUID
    let username: String
    let fullName: String
    let avatarUrl: URL?

    var name: String { fullName.isEmpty ? username : fullName }
    var initials: String {
        name.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first)
            .map { String($0) }.joined().uppercased()
    }
}
