import Foundation
import Testing
@testable import SamePageApp

@MainActor
struct ProfileEditTests {
    private let png = Data(base64Encoded:
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk" +
        "+A8AAQUBAScY42YAAAAASUVORK5CYII="
    )

    @Test
    func invalidPhotoAndCancelledDraft() async throws {
        let repo = AuthRepositoryStub()
        var sent = false
        repo.onRequest = { sent = true }
        let user = SessionStorageStub.sample().user
        let model = EditProfileViewModel(user: user, save: SaveProfileUseCase(repository: repo))
        model.setName("Черновик")
        await model.choosePhoto { Data([0, 1]) }
        #expect(model.error == "Поддерживаются JPEG, PNG и HEIC")
        await model.choosePhoto { Data(count: 5242881) }
        #expect(model.error == "Файл больше 5 МБ")
        #expect(model.preview == nil)
        await model.choosePhoto { throw CancellationError() }
        #expect(model.user == user && sent == false)
        model.setName(String(repeating: "я", count: 101))
        #expect(await model.save() == false)
        #expect(sent == false)
    }

    @Test(arguments: [false, true])
    func multipartAndNameRollback(failure: Bool) async throws {
        let original = SessionStorageStub.sample()
        let storage = KeychainSessionStorage(service: UUID().uuidString)
        try await storage.save(original)
        let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
        var published: AuthSession?
        _ = try await sessions.restore { published = $0 }
        let photo = try #require(png)
        var methods: [String] = []
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            let url = try #require(request.url)
            let data = try #require(request.httpBody)
            methods.append(try #require(request.httpMethod))
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer " + original.accessToken)
            let http = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            if request.httpMethod == "PUT" {
                #expect(url.path == "/users/me/avatar")
                let type = try #require(request.value(forHTTPHeaderField: "Content-Type"))
                #expect(type.hasPrefix("multipart/form-data; boundary="))
                #expect(data.range(of: photo) != nil)
                #expect(data.range(of: Data("name=\"file\"".utf8)) != nil)
                if failure { throw URLError(.notConnectedToInternet) }
            } else {
                #expect(url.path == "/users/me")
                let json = try JSONDecoder().decode([String: String].self, from: data)
                #expect(json == ["full_name": methods.count == 1 ? "" : original.user.fullName])
            }
            let json = """
            {"id":"\(original.user.id)","username":"reader","email":"reader@example.com",
            "full_name":"","avatar_url":"https://example.com/avatar.png?v=2"}
            """
            return (Data(json.utf8), http)
        }
        let repo = AuthRepository(client: client, sessions: sessions)
        let model = EditProfileViewModel(user: original.user, save: SaveProfileUseCase(repository: repo))
        model.setName("   ")
        await model.choosePhoto { photo }
        #expect(model.preview != nil && methods.isEmpty)
        let saved = await model.save()
        #expect(saved != failure)
        let stored = try await storage.load()
        try await storage.delete()
        if failure {
            #expect(methods == ["PATCH", "PUT", "PATCH"])
            #expect(stored == original && published == nil)
            #expect(model.error == "Нет подключения к интернету.")
        } else {
            #expect(methods == ["PATCH", "PUT"])
            #expect(stored == published && published?.user.fullName == "")
            #expect(stored?.user.avatarURL?.query == "v=2")
            #expect(stored?.refreshToken == original.refreshToken)
        }
    }

    @Test
    func delayedReadCannotOverwriteSavedName() async throws {
        let session = SessionStorageStub.sample()
        let storage = SessionStorageStub(session)
        let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
        func response(_ request: URLRequest, name: String) throws -> (Data, URLResponse) {
            let url = try #require(request.url)
            let http = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            let json = """
            {"id":"\(session.user.id)","username":"reader","email":"reader@example.com",
            "full_name":"\(name)","avatar_url":null}
            """
            return (Data(json.utf8), http)
        }
        let write = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            try response(request, name: "Анна")
        }
        let editor = AuthRepository(client: write, sessions: sessions)
        let read = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            try await editor.saveProfile(user: session.user, name: "Анна", avatar: nil)
            return try response(request, name: "Иван")
        }
        try await AuthRepository(client: read, sessions: sessions).refreshProfile()
        #expect(await storage.load()?.user.fullName == "Анна")
    }
}
