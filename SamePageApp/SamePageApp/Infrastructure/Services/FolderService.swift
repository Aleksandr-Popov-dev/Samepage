import Foundation

actor FolderService {
    private let bookmark: URL

    init(bookmark: URL) {
        self.bookmark = bookmark
    }

    func restore() throws -> UploadFolder? {
        guard FileManager.default.fileExists(atPath: bookmark.path) else { return nil }
        var stale = false
        let url = try URL(
            resolvingBookmarkData: Data(contentsOf: bookmark), options: [.withoutUI],
            relativeTo: nil, bookmarkDataIsStale: &stale
        )
        guard stale == false else { return nil }
        return try access(url) { $0 }
    }

    func select(_ url: URL) throws -> UploadFolder {
        try access(url) { folder in
            let data = try url.bookmarkData(options: .minimalBookmark)
            try FileManager.default.createDirectory(
                at: bookmark.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try data.write(to: bookmark, options: .atomic)
            return folder
        }
    }

    func files(in root: URL) throws -> [URL] {
        try access(root) { _ in
            let keys: Set<URLResourceKey> = [
                .isRegularFileKey, .isSymbolicLinkKey, .ubiquitousItemDownloadingStatusKey
            ]
            var failure: Error?
            guard let entries = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles],
                errorHandler: { _, error in failure = error; return false }
            ) else { throw BookImportError.accessDenied }
            var result: [URL] = []
            for case let file as URL in entries {
                try Task.checkCancellation()
                let values = try file.resourceValues(forKeys: keys)
                guard values.isSymbolicLink != true else { continue }
                if values.isRegularFile == true || values.ubiquitousItemDownloadingStatus == .notDownloaded {
                    result.append(file)
                }
            }
            if let failure { throw failure }
            return result
        }
    }

    nonisolated static func location(cloud: Bool, volume: String?) -> String {
        cloud ? "iCloud Drive" : volume ?? "На iPhone"
    }

    private func access<T>(_ url: URL, action: (UploadFolder) throws -> T) throws -> T {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let info = try url.resourceValues(forKeys: [.isDirectoryKey, .isReadableKey, .isUbiquitousItemKey, .volumeNameKey])
        guard info.isDirectory == true, info.isReadable != false else { throw BookImportError.accessDenied }
        let location = Self.location(cloud: info.isUbiquitousItem == true, volume: info.volumeName)
        return try action(UploadFolder(url: url, location: location))
    }
}
