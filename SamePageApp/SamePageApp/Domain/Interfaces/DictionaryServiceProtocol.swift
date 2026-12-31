@MainActor
protocol DictionaryServiceProtocol {
    func hasDefinition(_ term: String) -> Bool
    func lemma(_ term: String) -> String?
}
