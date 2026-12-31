import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct BookDetailsTests {
    @Test
    func sourceAndProgress() {
        let own = LibraryItem(id: UUID(), title: "Текст", author: "", language: "ru",
                              status: .postponed, progress: 0.426, updatedAt: .now)
        var catalog = CatalogItem(id: UUID(), title: "Текст", author: "Автор",
                                  source: URL(string: "https://example.org"), attribution: "Издание")
        #expect(BookDetails(catalog).percent == 0)
        catalog.libraryItem = own
        #expect(BookDetails(catalog).percent == 43)
        #expect(BookDetails(catalog).id == catalog.id)
        #expect(BookDetails(catalog).attribution == "Издание")
        var other = LibraryItem(id: catalog.id, title: catalog.title, author: "", language: "ru",
                                status: .reading, progress: 0.672, updatedAt: .now)
        other.source = catalog.source
        #expect(BookDetails(other).percent == 67)
        #expect(BookDetails(other).source == catalog.source)
        #expect(BookDetails(other).subtitle.isEmpty)
        let view = SharedBookMenuView(item: other) { _ in }
        #expect(ImageRenderer(content: view.frame(width: 393, height: 852)).cgImage != nil)
    }

    #if DEBUG
    @Test(arguments: LibraryBookStatus.allCases)
    func rendersLibrary(_ status: LibraryBookStatus) {
        let view = LibraryMenuView.preview(status).frame(width: 393, height: 852)
        #expect(ImageRenderer(content: view).cgImage != nil)
    }
    #endif
}

extension BookDetailsTests {
    @Test
    func accessDependsOnPublicationOrPersonalEntry() {
        var item = LibraryItem(id: UUID(), title: "Текст", author: "", language: "ru",
                               status: .reading, progress: 0.67, updatedAt: .now)
        #expect(!item.canTakeFromProfile)
        item.isPublished = true
        #expect(item.canTakeFromProfile)
        item.isPublished = false
        item.ownBookID = UUID()
        #expect(item.canTakeFromProfile)
        #expect(BookDetails(item).percent == 67)
        let view = SharedBookMenuView(item: item) { _ in }
        #expect(ImageRenderer(content: view.frame(width: 393, height: 852)).cgImage != nil)
    }
}

#if DEBUG
extension BookDetailsTests {
    @Test(arguments: [true, false])
    func rendersCover(_ loading: Bool) {
        let view = BookDetailsView.preview(loading: loading).frame(width: 393, height: 852)
        #expect(ImageRenderer(content: view).cgImage != nil)
    }
}
#endif
