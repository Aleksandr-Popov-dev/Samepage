struct RecommendationPageDTO: Decodable {
    let items: [IncomingRecommendation]
    let total: Int
}
