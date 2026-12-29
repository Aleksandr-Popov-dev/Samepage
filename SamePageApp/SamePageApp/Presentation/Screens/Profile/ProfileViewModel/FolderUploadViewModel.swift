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
    private var work: Task<Void, Never>?

    // MARK: - Init

    init(select: SelectFolderUseCase, find: FindBooksUseCase, queue: UploadFolderUseCase) {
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
        let task = Task { await run(folder, session: session) }
        work = task
        await task.value
        work = nil
        running = false
        busy = false
    }

    func cancel() {
        work?.cancel()
    }

    func resetSession() {
        cancel()
        clearResult()
        addedCount = 0
    }

    // MARK: - Private Methods

    private func clearResult() {
        files = []
        states = []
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
            if found.isEmpty { message = "Книги не найдены"; return }
            try await queue.execute(files: found, folder: folder, session: session) { [weak self] index, state in
                guard let self, self.states.indices.contains(index) else { return }
                self.states[index] = state
                self.summary?.record(state)
                if state == .added { self.addedCount += 1 }
            }
        } catch is CancellationError {
            if summary == nil && queue.sessionID == session { summary = UploadSummary(found: 0) }
        } catch {
            if queue.sessionID == session { message = "Не удалось получить доступ к файлу." }
        }
    }

    #if DEBUG
    func configurePreview(busy: Bool, message: String?) {
        self.busy = busy
        self.message = message
        folder = UploadFolder(url: URL.documentsDirectory.appending(path: "Книги"), location: "iCloud Drive")
    }
    #endif
}
