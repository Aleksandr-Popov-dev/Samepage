import Foundation
import SwiftData
@testable import SamePageApp

@MainActor
enum BookTestStorage {
    static func unmatched(_ request: URLRequest) throws -> (Data, URLResponse)? {
        guard let url = request.url, url.path.hasSuffix("/me/library/match") else { return nil }
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
        else { throw APIError.invalidResponse }
        return (Data(#"{"book_id":null}"#.utf8), response)
    }

    static func repository() -> CurrentBookRepository {
        CurrentBookRepository(storage: CurrentBookStorage(
            directory: URL.temporaryDirectory.appending(path: UUID().uuidString),
            configuration: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    static func guestUpload(_ repository: CurrentBookRepository) -> UploadCurrentBookUseCase {
        let sessions = SessionService(storage: SessionStorageStub(), refresh: AuthRepository.refresh)
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { _ in
            throw APIError.unavailable
        }
        return UploadCurrentBookUseCase(repository: LibraryRepository(
            client: client, sessions: sessions, storage: repository.storage
        ))
    }

    static func dependencies() -> AppDependencies {
        AppDependencies(
            sessionStorage: SessionStorageStub(),
            bookDirectory: URL.temporaryDirectory.appending(path: UUID().uuidString),
            bookConfiguration: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }
}
