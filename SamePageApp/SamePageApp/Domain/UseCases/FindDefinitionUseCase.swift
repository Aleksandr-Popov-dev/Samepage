@MainActor
struct FindDefinitionUseCase {
    let service: any DictionaryServiceProtocol

    func execute(_ word: String) -> String? {
        guard word.isEmpty == false else { return nil }
        if service.hasDefinition(word) { return word }
        guard let base = service.lemma(word), base.isEmpty == false,
              base != word, service.hasDefinition(base) else { return nil }
        return base
    }
}
