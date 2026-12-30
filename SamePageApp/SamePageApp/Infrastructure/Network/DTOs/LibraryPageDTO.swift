struct LibraryPageDTO: Decodable {
    let items: [CurrentLibraryItemDTO]
    let total: Int
    let limit: Int
    let offset: Int
}
