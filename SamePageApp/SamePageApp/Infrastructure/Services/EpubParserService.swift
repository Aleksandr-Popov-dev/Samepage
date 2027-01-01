import Foundation

nonisolated struct EpubParserService: Sendable {
    @concurrent
    func parse(_ url: URL) async throws -> Book {
        try Task.checkCancellation()
        guard url.isFileURL else { throw BookImportError.accessDenied }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        var error: NSError?
        var result: Result<Book, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &error) { file in
            result = Result {
                try Task.checkCancellation()
                guard let data = try? Data(contentsOf: file, options: .alwaysMapped) else {
                    throw BookImportError.accessDenied
                }
                return try book(from: EpubArchive(data: data))
            }
        }
        try Task.checkCancellation()
        guard error == nil, let result else { throw BookImportError.accessDenied }
        return try result.get()
    }

    // MARK: - EPUB

    private func book(from archive: EpubArchive) throws -> Book {
        let mimeType = try archive.read("mimetype")
        guard String(data: mimeType, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                == "application/epub+zip" else {
            throw BookImportError.unsupportedFormat
        }
        try checkProtection(in: archive)
        let package = try EpubPackage(archive: archive)
        var chapters: [Chapter] = []
        for path in package.documents {
            let data = try archive.read(path)
            if let chapter = try EpubChapter.parse(data, number: chapters.count + 1) {
                chapters.append(chapter)
            }
        }
        let cover = package.coverPath.flatMap(archive.readCover)
        try archive.verifyRemainingEntries()
        guard chapters.isEmpty == false else { throw BookImportError.noText }
        var book = Book(
            id: UUID(), title: package.title, author: package.author,
            language: package.language, formatVersion: 1, chapters: chapters,
            description: package.description, translator: package.translator, publicationYear: package.publicationYear
        )
        book.embeddedCover = cover
        return book
    }

    private func checkProtection(in archive: EpubArchive) throws {
        if archive.contains("META-INF/license.lcpl") { throw BookImportError.protectedContent }
        let path = "META-INF/encryption.xml"
        guard archive.contains(path) else { return }

        // Обфускация встроенных шрифтов не шифрует текст книги.
        let fontMethods = ["http://www.idpf.org/2008/embedding", "http://ns.adobe.com/pdf/enc#RC"]
        let reader = EpubXMLReader()
        var encrypted = 0
        var fonts = 0
        reader.onStart = { tags, attributes in
            if tags.last == "EncryptedData" { encrypted += 1 }
            if tags.last == "EncryptionMethod", let method = attributes["Algorithm"], fontMethods.contains(method) {
                fonts += 1
            }
        }
        try reader.read(archive.read(path), root: "encryption")
        guard encrypted == fonts else { throw BookImportError.protectedContent }
    }
}
