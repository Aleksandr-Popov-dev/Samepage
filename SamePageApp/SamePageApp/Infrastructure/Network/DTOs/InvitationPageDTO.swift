struct InvitationPageDTO: Decodable {
    let items: [FriendInvitation]
    let total: Int
}
