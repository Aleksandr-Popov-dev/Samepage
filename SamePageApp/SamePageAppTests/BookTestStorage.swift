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

    static func dependencies() -> AppDependencies {
        AppDependencies(
            bookDirectory: URL.temporaryDirectory.appending(path: UUID().uuidString),
            bookConfiguration: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }
}
