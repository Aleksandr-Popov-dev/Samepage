import Foundation
import Testing
@testable import SamePageApp

struct EpubParserServiceTests {
    private func parse(_ fixture: EpubFixture, data: Data? = nil) async throws -> Book {
        let file = try fixture.write(data)
        defer { try? FileManager.default.removeItem(at: file) }
        return try await EpubParserService().parse(file)
    }

    @Test
    func usesSpineAndPreservesParagraphs() async throws {
        let fixture = EpubFixture()
        let book = try await parse(fixture)
        #expect(book.title == "Книга & мир")
        #expect(book.author == "А. Автор, Б. Автор")
        #expect(book.language == "ru")
        #expect(book.formatVersion == 1)
        #expect(book.chapters == [
            Chapter(id: 1, title: "Первая глава", text: "Один и два.\nТри\nЧетыре & пять.\nДальше\nШесть."),
            Chapter(id: 2, title: "Глава 2", text: "Финал.")
        ])
        let repeated = try await parse(fixture)
        #expect(book.id != repeated.id)
    }

    @Test
    func skipsStandaloneSvgCoverAndReadsXhtmlSpaces() async throws {
        var fixture = EpubFixture()
        let package = try #require(fixture.files["OPS/package.opf"])
        fixture.files["OPS/package.opf"] = package.replacingOccurrences(
            of: "cover.xhtml\" media-type=\"application/xhtml+xml", with: "cover.svg\" media-type=\"image/svg+xml"
        )
        fixture.files["OPS/cover.svg"] = "<svg xmlns='http://www.w3.org/2000/svg'><path/></svg>"
        fixture.files["OPS/b.xhtml"] = "<html><body><p>Два&nbsp;слова</p></body></html>"
        let book = try await parse(fixture)
        #expect(book.chapters.count == 2)
        #expect(book.chapters.last?.text == "Два слова")
    }

    @Test
    func decodesNamedEntitiesWithoutRewritingLiteralText() async throws {
        var fixture = EpubFixture()
        fixture.files["mimetype"] = "application/epub+zip\r\n"
        fixture.files["OPS/b.xhtml"] = """
        <HTML><HEAD><TITLE>&laquo;Река&raquo;</TITLE></HEAD><BODY>
        <P>«Река»</P><P>Утро &mdash; туман&hellip; &amp; &#x2116; &frac12;</P>
        <P><![CDATA[&laquo;]]> &amp;mdash;</P></BODY></HTML>
        """
        let book = try await parse(fixture)
        #expect(book.chapters.last == Chapter(
            id: 2, title: "«Река»", text: "Утро — туман… & № ½\n&laquo; &mdash;"
        ))
    }

    @Test
    func keepsFirstSentenceAndSkipsNonTextResources() async throws {
        var fixture = EpubFixture()
        let package = try #require(fixture.files["OPS/package.opf"])
        fixture.files["OPS/package.opf"] = package.replacingOccurrences(
            of: "cover.xhtml\" media-type=\"application/xhtml+xml", with: "cover.xhtml\" media-type=\"audio/mpeg"
        )
        fixture.files["OPS/cover.xhtml"] = "audio"
        fixture.files["OPS/b.xhtml"] = "<html><head><title>Река</title></head><body><p>Река течёт.</p></body></html>"
        let book = try await parse(fixture)
        #expect(book.chapters.count == 2)
        #expect(book.chapters.last?.text == "Река течёт.")
    }

    @Test
    func suppliesFallbacksAndHandlesLongMetadata() async throws {
        var fixture = EpubFixture()
        let opf = try #require(fixture.files["OPS/package.opf"])
        let metadata = try #require(opf.range(of: #"<metadata[\s\S]+?</metadata>"#, options: .regularExpression))
        fixture.files["OPS/package.opf"] = opf.replacingCharacters(in: metadata, with: "<metadata/>")
        fixture.files["Text/часть 1.xhtml"] = "<html><head><title>Начало</title></head><body>Текст</body></html>"
        let book = try await parse(fixture)
        #expect(book.title == "Без названия")
        #expect(book.author.isEmpty)
        #expect(book.language.isEmpty)
        #expect(book.chapters.first?.title == "Начало")

        let value = String(repeating: "Я", count: 501)
        fixture.files["OPS/package.opf"] = opf.replacingCharacters(in: metadata, with: """
        <metadata><title>\(value)</title><creator>\(value)</creator><language>\(value)</language></metadata>
        """)
        let long = try await parse(fixture)
        #expect(long.title.count == 500)
        #expect(long.author.count == 300)
        #expect(long.language.count == 16)
    }

    @Test
    func distinguishesInvalidStructureFromEmptyBook() async throws {
        for path in ["META-INF/container.xml", "OPS/package.opf", "OPS/b.xhtml"] {
            var fixture = EpubFixture()
            fixture.files[path] = nil
            await #expect(throws: BookImportError.invalidStructure) { try await parse(fixture) }
        }
        var fixture = EpubFixture()
        fixture.files["OPS/b.xhtml"] = "<html><body></html>"
        await #expect(throws: BookImportError.invalidStructure) { try await parse(fixture) }
        fixture.files["OPS/b.xhtml"] = "<html><body>  <script>code</script> </body></html>"
        fixture.files["Text/часть 1.xhtml"] = "<html><body><img src='photo.jpg'/></body></html>"
        await #expect(throws: BookImportError.noText) { try await parse(fixture) }
        fixture.files["mimetype"] = "text/plain"
        await #expect(throws: BookImportError.unsupportedFormat) { try await parse(fixture) }
    }

    @Test
    func rejectsUnresolvedSpineAndExternalReferences() async throws {
        var fixture = EpubFixture()
        let opf = try #require(fixture.files["OPS/package.opf"])
        for href in ["../../outside.xhtml", "https://example.com/book.xhtml", "%2E%2E/../text"] {
            fixture.files["OPS/package.opf"] = opf.replacingOccurrences(of: "b.xhtml", with: href)
            await #expect(throws: BookImportError.invalidStructure) { try await parse(fixture) }
        }
        fixture.files["OPS/package.opf"] = opf.replacingOccurrences(of: "idref=\"first\"", with: "idref=\"missing\"")
        await #expect(throws: BookImportError.invalidStructure) { try await parse(fixture) }
    }

    @Test
    func checksArchiveAndContentProtection() async throws {
        var fixture = EpubFixture()
        let encrypted = try fixture.archive(encrypted: true)
        await #expect(throws: BookImportError.protectedContent) { try await parse(fixture, data: encrypted) }
        let path = "META-INF/encryption.xml"
        fixture.files[path] = """
        <encryption><EncryptedData><EncryptionMethod Algorithm="aes"/></EncryptedData></encryption>
        """
        await #expect(throws: BookImportError.protectedContent) { try await parse(fixture) }
        fixture.files[path] = """
        <encryption><EncryptedData><EncryptionMethod Algorithm="http://www.idpf.org/2008/embedding"/></EncryptedData></encryption>
        """
        let book = try await parse(fixture)
        #expect(book.chapters.count == 2)
    }

    @Test
    func rejectsTruncationAndCorruptPayloads() async throws {
        let fixture = EpubFixture()
        let data = try fixture.archive()
        for length in [0, 20, data.count - 1] {
            await #expect(throws: BookImportError.damagedArchive) {
                try await parse(fixture, data: Data(data.prefix(length)))
            }
        }
        for name in ["mimetype", "OPS/b.xhtml", "OPS/extra.xhtml"] {
            var damaged = data
            let range = try #require(data.range(of: Data(name.utf8)))
            damaged[range.upperBound] ^= 0xff
            await #expect(throws: BookImportError.damagedArchive) { try await parse(fixture, data: damaged) }
        }
    }

    @Test
    func rejectsUnderreportedDeflateSizeEvenWhenBothHeadersAgree() async throws {
        let fixture = EpubFixture()
        var archive = try fixture.archive()
        let name = Data("OPS/b.xhtml".utf8)
        let local = try #require(archive.range(of: name))
        let central = try #require(archive.range(of: name, options: .backwards))
        for offset in [local.lowerBound - 30 + 22, central.lowerBound - 46 + 24] {
            archive.replaceSubrange(offset..<(offset + 4), with: [1, 0, 0, 0])
        }
        await #expect(throws: BookImportError.damagedArchive) { try await parse(fixture, data: archive) }
    }

    @Test
    func includesAllAssetsInUncompressedLimit() async throws {
        let fixture = EpubFixture()
        let padding = 200 * 1024 * 1024 - fixture.files.values.reduce(0) { $0 + $1.utf8.count }
        let book = try await parse(fixture, data: fixture.archive(padding: padding))
        #expect(book.chapters.count == 2)
        await #expect(throws: BookImportError.tooLarge) {
            try await parse(fixture, data: fixture.archive(padding: padding + 1))
        }
    }
}
