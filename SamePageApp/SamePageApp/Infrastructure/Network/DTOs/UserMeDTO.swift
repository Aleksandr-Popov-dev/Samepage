import Foundation

struct UserMeDTO: Decodable {
    let id: UUID
    let username: String
    let email: String
    let fullName: String
    let avatarUrl: URL?
}
