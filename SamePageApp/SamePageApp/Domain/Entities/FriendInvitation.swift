import Foundation

struct FriendInvitation: Identifiable, Decodable {
    let id: UUID
    let sender: PublicUser
    let receiver: PublicUser
    let status: Status

    enum Status: String, Decodable {
        case pending, accepted, rejected
    }
}
