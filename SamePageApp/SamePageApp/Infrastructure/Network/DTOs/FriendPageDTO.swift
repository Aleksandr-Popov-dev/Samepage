struct FriendPageDTO: Decodable {
    let items: [Item]
    let total: Int

    struct Item: Decodable {
        let user: PublicUser
        let relationship: FriendProfile.Relationship?
        let currentBook: FriendProfile.Reading?
    }
}
