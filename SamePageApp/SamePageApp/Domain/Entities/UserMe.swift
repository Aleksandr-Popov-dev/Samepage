import Foundation

struct UserMe: Equatable {
    let id: UUID
    let username: String
    let email: String
    let fullName: String
    let avatarURL: URL?
}
