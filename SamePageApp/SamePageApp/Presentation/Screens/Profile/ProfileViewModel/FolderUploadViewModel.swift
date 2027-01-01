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
    @Published private(set) var successID: UUID?
    @Published private(set) var pause: UploadPause?
    @Published private(set) var addedCount = 0

    // MARK: - Dependencies

    private let select: SelectFolderUseCase
    private let find: FindBooksUseCase

    private let queue: UploadFolderUseCase
    private let background: ContinueUploadUseCase?
    private var userID: UUID?
    private var restored: UploadCheckpoint?
    private var visible = false
    private var systemStop = false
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

    func closed() {
        visible = false
        successID = nil
    }

    func shouldClose(after id: UUID) async -> Bool {
        guard successID == id else { return false }
        do {
            try await Task.sleep(for: .milliseconds(1400))
            return !Task.isCancelled && successID == id
        } catch {
            return false
        }
    }

    func open() async {
        visible = true
        guard busy == false else { return }
        busy = true
        defer { busy = false }
        do {
            folder = try await select.execute()
            if let folder { restore(in: folder) }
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
            guard let selected = try await select.execute(url) else { throw BookImportError.accessDenied }
            if folder?.url != selected.url && restored == nil {
                clearResult()
                background?.clear(userID: userID)
            }
            folder = selected
            restore(in: selected)
            message = nil
        } catch CocoaError.userCancelled {
            return
        } catch {
            message = "Не удалось получить доступ к файлу."
        }
    }

    var failureText: String {
        guard let index = states.firstIndex(where: { if case .failed = $0 { true } else { false } }),
              case .failed(let reason) = states[index] else { return "" }
        return "„\(files[index].lastPathComponent)“. \(reason)"
    }

    var skippedNames: [String] {
        states.indices.filter { states[$0] == .skipped }.map { "„\(files[$0].lastPathComponent)“" }
    }

    func start() async {
        guard !busy, folder != nil, pause == nil else { return }
        done()
        await launch()
    }

    func resume(skip: Bool = false) async {
        guard !busy, folder != nil, let pause else { return }
        if pause == .skipped {
            files = states.indices.filter { states[$0] == .skipped }.map { files[$0] }
            states = Array(repeating: .waiting, count: files.count)
            summary = UploadSummary(found: files.count)
        } else {
            for index in states.indices {
                if case .failed = states[index] {
                    states[index] = skip ? .skipped : .waiting
                    if skip { summary?.record(.skipped) }
                }
            }
        }
        await launch()
    }

    func cancel() {
        work?.cancel()
    }

    func done() {
        guard !busy else { return }
        clearResult()
        background?.clear(userID: userID)
    }

    func resetSession(userID: UUID?) {
        cancel()
        closed()
        clearResult()
        folder = nil
        choosing = false
        self.userID = userID
        addedCount = 0
        if let userID { restored = background?.restore(userID: userID) }
    }

    // MARK: - Private Methods

    private func restore(in folder: UploadFolder) {
        guard let saved = restored else { return }
        restored = nil
        guard let urls = saved.files(in: folder) else {
            background?.clear(userID: userID)
            return
        }
        files = urls
        states = saved.states
        summary = saved.summary
        pause = saved.pause
    }

    private func clearResult() {
        successID = nil
        files = []
        states = []
        restored = nil
        summary = nil
        pause = nil
        message = nil
    }

    private func launch() async {
        guard let folder else { return }
        busy = true
        running = true
        pause = nil
        message = nil
        systemStop = false
        let session = queue.sessionID
        let owner = userID
        let task = Task { [self] in
            guard owner == userID, session == queue.sessionID else { return }
            if Task.isCancelled {
                pause = .stopped
                report(folder)
                return
            }
            report(folder)
            await background?.begin { [weak self] in
                self?.systemStop = true
                self?.cancel()
            }
            if !Task.isCancelled && session == queue.sessionID && owner == userID {
                await run(folder, session: session)
            }
            guard owner == userID && session == queue.sessionID else {
                background?.finish(success: false)
                return
            }
            if Task.isCancelled && (summary == nil || summary?.remaining != 0) {
                pause = systemStop ? .interrupted : .stopped
            } else if summary?.remaining == 0 && states.contains(.skipped) {
                pause = .skipped
            }
            for index in states.indices where states[index] == .unpacking || states[index] == .uploading {
                states[index] = .waiting
            }
            let success = !files.isEmpty && pause == nil && summary?.remaining == 0
            if success || message != nil {
                background?.clear(userID: userID)
            } else {
                report(folder)
            }
            background?.finish(success: success)
            if success && visible { successID = UUID() }
        }
        work = task
        await task.value
        work = nil
        running = false
        busy = false
    }

    private func run(_ folder: UploadFolder, session: UUID) async {
        do {
            if files.isEmpty {
                let found = try await find.execute(in: folder)
                try Task.checkCancellation()
                guard queue.sessionID == session else { return }
                files = found
                states = Array(repeating: .waiting, count: found.count)
                summary = UploadSummary(found: found.count)
                if found.isEmpty {
                    message = "В папке нет книг EPUB"
                    return
                }
                report(folder)
            }
            let pending = states.indices.filter { states[$0] == .waiting }
            try await queue.execute(files: pending.map { files[$0] }, folder: folder, session: session) {
                [weak self] offset, state in
                let index = pending[offset]
                guard let self, self.queue.sessionID == session, self.states.indices.contains(index) else { return }
                if case .failed = state { self.pause = .file(uploading: self.states[index] == .uploading) }
                self.states[index] = state
                self.summary?.record(state)
                if state == .added { self.addedCount += 1 }
                if state != .unpacking && state != .uploading { self.report(folder) }
            }
        } catch is CancellationError {
            if queue.sessionID == session { pause = .interrupted }
        } catch {
            if queue.sessionID == session { message = "Не удалось получить доступ к файлу." }
        }
    }

    private func report(_ folder: UploadFolder) {
        let paths = files.map { $0.pathComponents.dropFirst(folder.url.pathComponents.count).joined(separator: "/") }
        let saved = states.map { state in
            state == .uploading || state == .unpacking ? UploadFileState.waiting : state
        }
        let checkpoint = UploadCheckpoint(
            root: folder.url.standardizedFileURL.path, paths: paths, states: saved,
            pause: pause ?? .interrupted, summary: summary ?? UploadSummary(found: 0)
        )
        background?.report(checkpoint, userID: userID)
    }

    #if DEBUG
    func configurePreview(busy: Bool, message: String?, pause: UploadPause?) {
        self.pause = pause
        files = [URL(filePath: "Обратный билет.epub")]
        states = pause == .skipped ? [.skipped] : [.failed("Файл повреждён или не поддерживается.")]
        self.busy = busy
        self.message = message
        folder = UploadFolder(url: URL.documentsDirectory.appending(path: "Книги"), location: "iCloud Drive")
    }
    #endif
}
