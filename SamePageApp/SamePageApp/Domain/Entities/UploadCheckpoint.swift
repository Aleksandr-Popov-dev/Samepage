import Foundation

nonisolated struct UploadCheckpoint: Codable, Equatable, Sendable {
    let root: String
    let paths: [String]
    let states: [UploadFileState]
    let pause: UploadPause
    let summary: UploadSummary

    func files(in folder: UploadFolder) -> [URL]? {
        guard folder.url.standardizedFileURL.path == root, paths.count == states.count,
              paths.count == summary.found, paths.allSatisfy({ path in
                  path.lowercased().hasSuffix(".epub") &&
                  path.split(separator: "/", omittingEmptySubsequences: false)
                      .allSatisfy { !$0.isEmpty && $0 != ".." && $0 != "." }
              }) else { return nil }
        return paths.map { folder.url.appending(path: $0) }
    }
}
