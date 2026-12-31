struct CatalogFeedsDTO: Decodable {
    let favoriteAuthors: [CatalogItemDTO]
    let friendsReading: [CatalogItemDTO]
}
