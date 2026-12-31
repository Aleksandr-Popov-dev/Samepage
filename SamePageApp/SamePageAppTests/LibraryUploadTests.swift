import Foundation
import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct LibraryUploadTests {
    private let sessions = SessionService(
        storage: SessionStorageStub(SessionStorageStub.sample()), refresh: AuthRepository.refresh
    )
    private let local = BookTestStorage.repository()

    private func model(
        _ transport: @escaping (URLRequest) async throws -> (Data, URLResponse)
    ) -> LibraryUploadViewModel {
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            if let result = try BookTestStorage.unmatched(request) { return result }
            return try await transport(request)
        }
        let repo = LibraryRepository(client: client, sessions: sessions, storage: local.storage)
        return LibraryUploadViewModel(
            importer: ImportBookUseCase(repository: BookRepository(parser: EpubParserService())),
            upload: UploadLibraryBookUseCase(repository: repo)
        )
    }

    @Test
    func conflictThenDuplicate() async throws {
        let file = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: file) }
        var ids: [String] = []
        let model = model { request in
            let url = try #require(request.url)
            #expect(url.path == "/me/library" && request.httpMethod == "POST")
            let data = try #require(request.httpBody)
            let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(body["status"] as? String == "postponed")
            #expect(body["progress"] as? Double == 0)
            ids.append(try #require(body["id"] as? String))
            let status = ids.count == 1 ? 409 : ids.count == 2 ? 201 : 200
            let http = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
            let json = status == 409 ? #"{"error":{"code":"book_id_conflict","message":"Конфликт"}}"# : """
            {"book_id":"\(ids[1])","duplicate":\(status == 200),"status":"\(status == 200 ? "reading" : "postponed")",
            "progress":\(status == 200 ? 0.8 : 0),"updated_at":"2026-01-01T10:00:00Z"}
            """
            return (Data(json.utf8), http)
        }
        let first = Task { await model.select(.success(file)) }
        await Task.yield()
        if model.busy { await model.select(.success(file)) }
        await first.value
        #expect(model.message == "Добавлена" && model.succeeded)
        await model.select(.success(file))
        #expect(model.message == "Уже в библиотеке" && model.succeeded && model.addedCount == 1)
        #expect(ids.count == 3 && Set(ids).count == 3)
        #expect(try local.storage.localSource() == nil)
    }

    @Test
    func errorsAndCancellation() async throws {
        let file = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: file) }
        let model = model { _ in throw URLError(.notConnectedToInternet) }
        await model.select(.success(file))
        #expect(model.message == "Нет подключения к интернету." && !model.succeeded)
        await model.select(.failure(CocoaError(.userCancelled)))
        #expect(model.message == "Нет подключения к интернету." && !model.succeeded)
        try Data().write(to: file)
        await model.select(.success(file))
        #expect(model.message == "Файл книги повреждён и не может быть распакован.")
        #expect(model.busy == false && model.addedCount == 0)
    }

    @Test
    func switchedAccount() async throws {
        let file = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: file) }
        let model = model { _ in
            try await sessions.signIn(SessionStorageStub.sample())
            throw APIError.unavailable
        }
        await model.select(.success(file))
        #expect(model.message == nil)
    }

    @Test
    func previews() {
        for text in [nil, "Добавлена", "Уже в библиотеке", "Нет подключения к интернету."] {
            let view = LibraryUploadView.preview(message: text).frame(width: 350, height: 100)
            #expect(ImageRenderer(content: view).cgImage != nil)
        }
        #expect(ImageRenderer(content: LibraryUploadView.preview(busy: true)).cgImage != nil)
    }
}
