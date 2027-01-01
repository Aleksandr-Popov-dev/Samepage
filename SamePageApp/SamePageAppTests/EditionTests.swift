import Foundation
import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct EditionTests {
    @Test
    func annotation() {
        var item = CatalogItem(id: UUID(), title: "Книга", author: "")
        #expect(BookDetails(item).description == nil)
        item.description = "  \n"
        #expect(BookDetails(item).description == nil)
        item.description = String(repeating: "Глава. ", count: 1000)
        #expect(BookDetails(item).description?.count == 6999)
    }

    @Test
    func pythonVector() {
        let chapters = [
            Chapter(id: 5, title: "И\u{0306}/я", text: "\"Текст\"\r\nстрока\r\\\t"),
            Chapter(id: 4, title: "Б", text: "ё")
        ]
        let hash = BookContentHash.calculate(chapters)
        #expect(hash == "237b69116429c24a0af847d3e2a7078f007514f30051434877fd87ec64e8eabb")
        #expect(hash != BookContentHash.calculate(chapters.reversed()))
        let equivalent = Chapter(id: 1, title: "Й/я", text: "\"Текст\"\nстрока\n\\\t")
        #expect(hash == BookContentHash.calculate([equivalent, chapters[1]]))
    }

    @Test(arguments: ["matched", "removed", "missing", "account"])
    func importEdition(_ scenario: String) async throws {
        let user = SessionStorageStub.sample()
        let sessions = SessionService(storage: SessionStorageStub(user), refresh: AuthRepository.refresh)
        let id = UUID()
        var fixture = EpubFixture()
        fixture.files["OPS/package.opf"] = fixture.files["OPS/package.opf"]?.replacingOccurrences(
            of: "</metadata>", with: """
            <dc:contributor id="t">Переводчик</dc:contributor><meta refines="#t" property="role">trl</meta>
            <dc:description> Аннотация </dc:description><dc:date>1998-01-01</dc:date></metadata>
            """
        )
        let url = try fixture.write()
        defer { try? FileManager.default.removeItem(at: url) }
        let book = try await EpubParserService().parse(url)
        #expect(book.description == "Аннотация")
        #expect(book.publicationYear == 1998 && book.translator == "Переводчик")
        var requests = 0
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            requests += 1
            let url = try #require(request.url)
            let data = try #require(request.httpBody)
            let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            func result(_ code: Int, _ json: String) throws -> (Data, URLResponse) {
                let http = try #require(HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: nil))
                return (Data(json.utf8), http)
            }
            if requests == 1 {
                #expect(url.path == "/me/library/match")
                #expect(Set(body.keys) == ["title", "author", "content_hash"])
                #expect(body["content_hash"] as? String == book.contentHash)
                if scenario == "account" { try await sessions.signIn(SessionStorageStub.sample()) }
                if scenario == "missing" { return try result(200, #"{"book_id":null}"#) }
                return try result(200, #"{"book_id":"\#(id)"}"#)
            }
            #expect(url.path == "/me/library" && body["status"] as? String == "postponed")
            if scenario != "missing" && requests == 2 {
                #expect(body["matched_book_id"] as? String == id.uuidString)
                #expect(body["chapters"] == nil && body["id"] == nil)
                if scenario == "removed" {
                    return try result(404, #"{"error":{"code":"book_not_found","message":"Книга не найдена"}}"#)
                }
            } else {
                #expect(body["chapters"] != nil && body["matched_book_id"] == nil)
                #expect(body["publication_year"] as? Int == 1998)
                #expect(body["description"] as? String == "Аннотация")
                #expect(body["translator"] as? String == book.translator)
            }
            return try result(201, """
            {"book_id":"\(id)","status":"postponed","progress":0,"duplicate":false,"updated_at":"2026-01-01T10:00:00Z"}
            """)
        }
        let repo = LibraryRepository(client: client, sessions: sessions, storage: BookTestStorage.repository().storage)
        let useCase = UploadLibraryBookUseCase(repository: repo)
        do {
            let response = try await useCase.execute(book, sessionID: sessions.sessionID)
            #expect(response.bookID == id && scenario != "account")
            #expect(requests == (scenario == "removed" ? 3 : 2))
        } catch is CancellationError {
            #expect(scenario == "account" && requests == 1)
        }
    }

    @Test
    func labels() async throws {
        let sections = try await LoadLibraryUseCase.sections { status, _ in
            let item = LibraryItem(
                id: UUID(), title: status == .finished ? "Другая" : "Роман", author: "Автор",
                language: "ru", status: status, progress: 0.6, updatedAt: .now,
                translator: status == .reading ? "Иванов" : nil,
                publicationYear: status == .reading ? 1920 : nil, createdAt: .now
            )
            return ([item], 1)
        }
        #expect(sections[.reading]?.first?.editionLabel == "Иванов, 1920")
        #expect(sections[.postponed]?.first?.editionLabel != nil)
        #expect(sections[.finished]?.first?.editionLabel == nil)
        let shelf = LibraryShelfView(
            selected: .reading, sections: sections, loading: false, error: nil, actionError: nil,
            performing: nil, select: { _ in }, retry: {}, present: { _ in }
        )
        #expect(ImageRenderer(content: shelf.frame(width: 350, height: 300)).cgImage != nil)
    }
}
