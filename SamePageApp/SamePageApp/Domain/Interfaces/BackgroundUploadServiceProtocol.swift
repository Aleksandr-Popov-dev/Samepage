import Foundation

@MainActor
protocol BackgroundUploadServiceProtocol: AnyObject {
    func begin(cancel: @escaping @MainActor () -> Void) async
    func report(_ summary: UploadSummary)
    func finish(success: Bool)
    func load(userID: UUID) -> UploadCheckpoint?
    func save(_ checkpoint: UploadCheckpoint?, userID: UUID)
}
