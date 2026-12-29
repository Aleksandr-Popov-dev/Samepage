import Foundation
@testable import SamePageApp

@MainActor
final class BackgroundUploadStub: BackgroundUploadServiceProtocol {
    let storage: UploadCheckpointStorage
    var stop: (@MainActor () -> Void)?
    var completed: Bool?
    var progress: [Int] = []

    init(defaults: UserDefaults) {
        storage = UploadCheckpointStorage(defaults: defaults)
    }

    func begin(cancel: @escaping @MainActor () -> Void) async {
        stop = cancel
    }

    func report(_ summary: UploadSummary) {
        progress.append(summary.processed)
    }

    func finish(success: Bool) {
        completed = success
        stop = nil
    }

    func load(userID: UUID) -> UploadCheckpoint? { storage.load(userID: userID) }

    func save(_ checkpoint: UploadCheckpoint?, userID: UUID) {
        storage.save(checkpoint, userID: userID)
    }
}
