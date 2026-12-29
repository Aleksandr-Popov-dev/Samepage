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

    // MARK: - Dependencies

    private let select: SelectFolderUseCase
    private let find: FindBooksUseCase

    // MARK: - Init

    init(select: SelectFolderUseCase, find: FindBooksUseCase) {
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
            files = []
        } catch CocoaError.userCancelled {
            return
        } catch {
            message = "Не удалось получить доступ к файлу."
        }
    }

    func start() async {
        guard let folder, busy == false else { return }
        busy = true
        files = []
        message = nil
        defer { busy = false }
        do {
            files = try await find.execute(in: folder)
            if files.isEmpty { message = "Книги не найдены" }
        } catch {
            message = "Не удалось получить доступ к файлу."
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
