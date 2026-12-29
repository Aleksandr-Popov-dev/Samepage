import BackgroundTasks
import Foundation

@MainActor
final class BackgroundUploadService: BackgroundUploadServiceProtocol {
    private let storage: UploadCheckpointStorage
    private var scheduler: BGTaskScheduler { .shared }
    private let prefix: String
    private var identifier: String?
    private var active: BGContinuedProcessingTask?
    private var ready: CheckedContinuation<Void, Never>?
    private var stop: (@MainActor () -> Void)?

    init(storage: UploadCheckpointStorage, bundleID: String) {
        self.storage = storage
        prefix = bundleID + ".uploads."
    }

    func begin(cancel: @escaping @MainActor () -> Void) async {
        let id = prefix + UUID().uuidString
        guard scheduler.register(forTaskWithIdentifier: id, using: .main, launchHandler: { [weak self] task in
            MainActor.assumeIsolated {
                guard let self, self.identifier == id, let job = task as? BGContinuedProcessingTask else {
                    task.setTaskCompleted(success: false)
                    return
                }
                self.accept(job)
            }
        }) else { return }
        identifier = id
        stop = cancel
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                ready = continuation
                Task { [weak self] in
                    do {
                        try await Self.submit(id)
                    } catch {
                        // При отказе системы продолжаем обычную выгрузку.
                        guard let self, self.identifier == id else { return }
                        self.releaseWaiter()
                    }
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                guard let self, self.identifier == id else { return }
                self.finish(success: false)
            }
        }
    }

    func report(_ summary: UploadSummary) {
        guard let active else { return }
        active.progress.totalUnitCount = Int64(max(1, summary.found))
        active.progress.completedUnitCount = Int64(summary.processed)
        active.updateTitle("Выгрузка из папки", subtitle: "Обработано \(summary.processed) из \(summary.found)")
    }

    func finish(success: Bool) {
        let job = active
        active = nil
        stop = nil
        if let identifier, job == nil {
            scheduler.cancel(taskRequestWithIdentifier: identifier)
        }
        identifier = nil
        releaseWaiter()
        job?.expirationHandler = nil
        if success, let job { job.progress.completedUnitCount = job.progress.totalUnitCount }
        job?.setTaskCompleted(success: success)
    }

    func load(userID: UUID) -> UploadCheckpoint? {
        storage.load(userID: userID)
    }

    func save(_ checkpoint: UploadCheckpoint?, userID: UUID) {
        storage.save(checkpoint, userID: userID)
    }

    @concurrent
    private static func submit(_ id: String) async throws {
        let request = BGContinuedProcessingTaskRequest(
            identifier: id, title: "Выгрузка из папки", subtitle: "Загрузка…"
        )
        request.strategy = .fail
        try await BGTaskScheduler.shared.submitTaskRequest(request)
    }

    private func accept(_ job: BGContinuedProcessingTask) {
        active = job
        job.progress.totalUnitCount = 1
        let id = job.identifier
        job.expirationHandler = { [weak self] in
            Task { @MainActor in
                guard let self, self.identifier == id else { return }
                self.stop?()
                self.finish(success: false)
            }
        }
        releaseWaiter()
    }

    private func releaseWaiter() {
        ready?.resume()
        ready = nil
    }
}
