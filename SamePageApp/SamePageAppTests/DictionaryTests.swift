import Testing
@testable import SamePageApp

@MainActor
struct DictionaryTests {
    @Test func lookupOrder() {
        let service = DictionaryServiceStub()
        let find = FindDefinitionUseCase(service: service)
        service.base = "книга"
        service.definitions = ["книга", "книги"]
        #expect(find.execute("книги") == "книги")
        #expect(service.requests == ["книги"])
        service.definitions.remove("книги")
        #expect(find.execute("книги") == "книга")
        #expect(service.requests.suffix(2) == ["книги", "книга"])
        service.definitions = []
        #expect(find.execute("книги") == nil)
        #expect(find.execute("") == nil)
    }

    @Test func installedDictionaries() {
        let service = DictionaryService()
        let find = FindDefinitionUseCase(service: service)
        for word in ["слово", "книги", "ключ", "несуществующеесловоабв"] {
            if let term = find.execute(word) {
                #expect(service.hasDefinition(term))
            } else {
                #expect(service.hasDefinition(word) == false)
            }
        }
    }
}
