import NaturalLanguage
import UIKit

@MainActor
struct DictionaryService: DictionaryServiceProtocol {
    func hasDefinition(_ term: String) -> Bool {
        UIReferenceLibraryViewController.dictionaryHasDefinition(forTerm: term)
    }

    func lemma(_ term: String) -> String? {
        guard term.isEmpty == false else { return nil }
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = term
        if term.range(of: "[А-Яа-яЁё]", options: .regularExpression) != nil {
            tagger.setLanguage(.russian, range: term.startIndex..<term.endIndex)
        }
        let (tag, range) = tagger.tag(at: term.startIndex, unit: .word, scheme: .lemma)
        guard range == term.startIndex..<term.endIndex else { return nil }
        return tag?.rawValue
    }
}
