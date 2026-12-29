import Foundation

struct ContinueUploadUseCase {
    let service: any BackgroundUploadServiceProtocol

    func begin(userID: UUID?, cancel: @escaping @MainActor () -> Void) async {
        if let userID { service.save(nil, userID: userID) }
        await service.begin(cancel: cancel)
    }

    func report(_ checkpoint: UploadCheckpoint, userID: UUID?) {
        if let userID { service.save(checkpoint, userID: userID) }
        service.report(checkpoint.summary)
    }

    func restore(userID: UUID) -> UploadCheckpoint? {
        service.load(userID: userID)
    }

    func finish(success: Bool) {
        service.finish(success: success)
    }
}
