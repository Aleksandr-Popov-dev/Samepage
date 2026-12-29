import Foundation
import SwiftData
@testable import SamePageApp

@MainActor
enum BookTestStorage {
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
