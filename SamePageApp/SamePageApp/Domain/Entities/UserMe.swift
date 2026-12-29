import Foundation

nonisolated struct UserMe: Codable, Equatable, Sendable {
    let id: UUID
    let username: String
    let email: String
    let fullName: String
    let avatarURL: URL?
}

extension UserMe {
    var initials: String {
        let words = fullName.split(whereSeparator: \.isWhitespace)
        let letters = words.prefix(2).compactMap(\.first)
        return letters.isEmpty ? username.prefix(1).uppercased() : String(letters).uppercased()
    }
}
