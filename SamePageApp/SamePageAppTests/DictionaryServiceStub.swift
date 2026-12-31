@testable import SamePageApp

@MainActor
final class DictionaryServiceStub: DictionaryServiceProtocol {
    var definitions: Set<String> = []
    var base: String?
    var requests: [String] = []

    func hasDefinition(_ term: String) -> Bool {
        requests.append(term)
        return definitions.contains(term)
    }

    func lemma(_ term: String) -> String? { base }
}
