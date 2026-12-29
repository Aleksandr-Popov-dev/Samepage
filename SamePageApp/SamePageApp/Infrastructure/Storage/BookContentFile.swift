import Foundation

nonisolated struct BookContentFile: Codable {
    let formatVersion: Int
    let bookID: UUID
    let chapters: [Chapter]

    @concurrent
    static func read(from directory: URL, bookID: UUID) async throws -> BookContentFile? {
        let url = directory.appending(path: "content.json")
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              let file = try? JSONDecoder().decode(Self.self, from: data),
              file.bookID == bookID, try file.isSupported() else { return nil }
        return file
    }

    func isSupported() throws -> Bool {
        guard formatVersion == 1, chapters.isEmpty == false else { return false }
        var ids = Set<Int>()
        for chapter in chapters {
            try Task.checkCancellation()
            guard ids.insert(chapter.id).inserted,
                  chapter.text.rangeOfCharacter(from: .whitespacesAndNewlines.inverted) != nil else { return false }
        }
        return true
    }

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
