import Foundation

nonisolated struct UserMe: Codable, Equatable, Sendable {
    let id: UUID
    let username: String
    let email: String
    let fullName: String
    let avatarURL: URL?
}
