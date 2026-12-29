import Foundation

nonisolated struct BookContentFile: Codable {
    let formatVersion: Int
    let bookID: UUID
    let chapters: [Chapter]

    @concurrent
    func stage(in directory: URL) async throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let temporary = directory.appending(path: UUID().uuidString)
        let data = try JSONEncoder().encode(self)
        try Task.checkCancellation()
        try data.write(to: temporary, options: .atomic)
        return temporary
    }
}
