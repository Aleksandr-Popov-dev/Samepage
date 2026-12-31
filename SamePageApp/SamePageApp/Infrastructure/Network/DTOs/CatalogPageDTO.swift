struct CatalogPageDTO: Decodable {
    let items: [CatalogItemDTO]
    let total: Int
    let offset: Int
    let limit: Int
}
