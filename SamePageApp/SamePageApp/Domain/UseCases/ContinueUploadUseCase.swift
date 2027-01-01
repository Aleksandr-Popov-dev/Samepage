import Foundation

struct ContinueUploadUseCase {
    let service: any BackgroundUploadServiceProtocol

    func begin(cancel: @escaping @MainActor () -> Void) async {
        await service.begin(cancel: cancel)
    }

    func report(_ checkpoint: UploadCheckpoint, userID: UUID?) {
        if let userID { service.save(checkpoint, userID: userID) }
        service.report(checkpoint.summary)
    }

    func clear(userID: UUID?) {
        if let userID { service.save(nil, userID: userID) }
    }

    func restore(userID: UUID) -> UploadCheckpoint? {
        service.load(userID: userID)
    }

    func finish(success: Bool) {
        service.finish(success: success)
    }
}
