import Foundation

actor CoverCache {
    private let directory: URL
    private let limit: Int
    private let files = FileManager.default

    init(directory: URL = URL.cachesDirectory.appending(path: "BookCovers"), limit: Int = 50 * 1024 * 1024) {
        self.directory = directory
        self.limit = limit
    }

    private func folder(_ user: UUID) -> URL {
        directory.appending(path: user.uuidString)
    }

    func read(user: UUID, key: String) -> Data? {
        let url = folder(user).appending(path: key)
        guard let data = try? Data(contentsOf: url) else { return nil }
        try? files.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return data
    }

    func write(_ data: Data, user: UUID, key: String) throws {
        guard data.count <= limit else { return }
        let root = folder(user)
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        try data.write(to: root.appending(path: key), options: .atomic)
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        var entries: [(url: URL, date: Date, size: Int)] = []
        var total = 0
        for account in try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil,
                                                     options: .skipsHiddenFiles) {
            for url in try files.contentsOfDirectory(at: account, includingPropertiesForKeys: Array(keys)) {
                let info = try url.resourceValues(forKeys: keys)
                let size = info.fileSize ?? 0
                total += size
                entries.append((url, info.contentModificationDate ?? .distantPast, size))
            }
        }
        for entry in entries.sorted(by: { $0.date < $1.date }) {
            if total <= limit { break }
            try files.removeItem(at: entry.url)
            total -= entry.size
        }
    }

    func clear(user: UUID) {
        try? files.removeItem(at: folder(user))
    }
}
