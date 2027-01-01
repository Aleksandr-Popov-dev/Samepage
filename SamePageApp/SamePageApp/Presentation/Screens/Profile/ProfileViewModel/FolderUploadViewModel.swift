import Combine
import Foundation

@MainActor
final class FolderUploadViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var folder: UploadFolder?
    @Published private(set) var choosing = false
    @Published private(set) var busy = false
    @Published private(set) var files: [URL] = []
    @Published private(set) var message: String?

    @Published private(set) var states: [UploadFileState] = []
    @Published private(set) var summary: UploadSummary?
    @Published private(set) var running = false
    @Published private(set) var addedCount = 0

    // MARK: - Dependencies

    private let select: SelectFolderUseCase
    private let find: FindBooksUseCase

    private let queue: UploadFolderUseCase
    private let background: ContinueUploadUseCase?
    private var userID: UUID?
    private var failures: [String: String] = [:]
    private var work: Task<Void, Never>?

    // MARK: - Init

    init(
        select: SelectFolderUseCase, find: FindBooksUseCase,
        queue: UploadFolderUseCase, background: ContinueUploadUseCase? = nil
    ) {
        self.background = background
        self.queue = queue
        self.select = select
        self.find = find
    }

    // MARK: - Public Methods

    func open() async {
        guard busy == false else { return }
        busy = true
        defer { busy = false }
        do {
            folder = try await select.execute()
        } catch {
            folder = nil
        }
        choosing = folder == nil
    }

    func choose(_ value: Bool) {
        if busy == false { choosing = value }
    }

    func selected(_ result: Result<[URL], Error>) async {
        guard busy == false else { return }
        choosing = false
        busy = true
        defer { busy = false }
        do {
            guard let url = try result.get().first else { return }
            folder = try await select.execute(url)
            message = nil
        } catch CocoaError.userCancelled {
            return
        } catch {
            message = "Не удалось получить доступ к файлу."
        }
    }

    func start() async {
        guard let folder, busy == false else { return }
        busy = true
        running = true
        clearResult()
        let session = queue.sessionID
        let cancelWork: @MainActor () -> Void = { [weak self] in self?.cancel() }
        let task = Task {
            guard Task.isCancelled == false, session == queue.sessionID else { return }
            await background?.begin(userID: userID, cancel: cancelWork)
            if Task.isCancelled == false && session == queue.sessionID {
                await run(folder, session: session)
            }
            let complete = summary?.remaining == 0 && session == queue.sessionID
            background?.finish(success: complete && Task.isCancelled == false)
        }
        work = task
        await task.value
        work = nil
        running = false
        busy = false
    }

    func cancel() {
        work?.cancel()
    }

    func resetSession(userID: UUID?) {
        cancel()
        clearResult()
        self.userID = userID
        addedCount = 0
        guard let userID, let saved = background?.restore(userID: userID) else { return }
        failures = saved.failures
        let paths = failures.keys.sorted()
        files = paths.map { URL(filePath: $0) }
        states = paths.compactMap { failures[$0].map(UploadFileState.failed) }
        summary = saved.summary
        if saved.summary.found == 0 { message = "В папке нет книг EPUB" }
    }

    // MARK: - Private Methods

    private func clearResult() {
        files = []
        states = []
        failures = [:]
        summary = nil
        message = nil
    }

    private func run(_ folder: UploadFolder, session: UUID) async {
        do {
            let found = try await find.execute(in: folder)
            guard queue.sessionID == session else { return }
            files = found
            states = Array(repeating: .waiting, count: found.count)
            summary = UploadSummary(found: found.count)
            report()
            if found.isEmpty {
                message = "В папке нет книг EPUB"
                return
            }
            try await queue.execute(files: found, folder: folder, session: session) { [weak self] index, state in
                guard let self, self.queue.sessionID == session, self.states.indices.contains(index) else { return }
                self.states[index] = state
                self.summary?.record(state)
                if state == .added { self.addedCount += 1 }
                if case .failed(let reason) = state {
                    let relative = found[index].pathComponents.dropFirst(folder.url.pathComponents.count)
                    self.failures[relative.joined(separator: "/")] = reason
                }
                if state != .unpacking && state != .uploading { self.report() }
            }
        } catch is CancellationError {
            if summary == nil && queue.sessionID == session { summary = UploadSummary(found: 0) }
        } catch {
            if queue.sessionID == session { message = "Не удалось получить доступ к файлу." }
        }
    }

    private func report() {
        guard let summary else { return }
        background?.report(UploadCheckpoint(summary: summary, failures: failures), userID: userID)
    }

    #if DEBUG
    func configurePreview(busy: Bool, message: String?) {
        self.busy = busy
        self.message = message
        folder = UploadFolder(url: URL.documentsDirectory.appending(path: "Книги"), location: "iCloud Drive")
    }
    #endif
}
