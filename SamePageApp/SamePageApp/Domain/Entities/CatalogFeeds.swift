struct CatalogFeeds: Equatable {
    var favoriteAuthors: [CatalogItem] = []
    var friendsReading: [CatalogItem] = []

    var isEmpty: Bool { favoriteAuthors.isEmpty && friendsReading.isEmpty }
}
