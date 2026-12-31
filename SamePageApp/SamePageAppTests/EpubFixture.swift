import Foundation
import zlib

struct EpubFixture {
    var images: [String: Data] = [:]
    var files: [String: String] = [
        "mimetype": "application/epub+zip",
        "META-INF/container.xml": """
        <container xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles>
        <rootfile full-path="OPS/package.opf" media-type="application/oebps-package+xml"/>
        </rootfiles></container>
        """,
        "OPS/package.opf": """
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0">
          <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:title> Книга &amp; мир </dc:title><dc:language> ru </dc:language>
            <dc:creator> А. Автор </dc:creator><dc:creator>Б. Автор</dc:creator>
          </metadata>
          <manifest>
            <item id="second" href="b.xhtml" media-type="application/xhtml+xml"/>
            <item id="first" href="../Text/часть%201.xhtml#one" media-type="application/xhtml+xml"/>
            <item id="cover" href="cover.xhtml" media-type="application/xhtml+xml"/>
            <item id="extra" href="extra.xhtml" media-type="application/xhtml+xml"/>
          </manifest>
          <spine>
            <itemref idref="cover"/><itemref idref="first"/>
            <itemref idref="extra" linear="no"/><itemref idref="second"/>
          </spine>
        </package>
        """,
        "OPS/cover.xhtml": "<html><body><img src='photo.jpg'/></body></html>",
        "OPS/extra.xhtml": "<html><body>Дополнение</body></html>",
        "OPS/b.xhtml": "<html><body><p>Финал.</p></body></html>",
        "Text/часть 1.xhtml": """
        <html xmlns="http://www.w3.org/1999/xhtml"><head><title>Страница</title></head>
        <body><h1> Первая <em>глава</em></h1><p>Один <i>и</i> два.</p>
        <style>.a {}</style><script>void(0)</script><div hidden="hidden">Скрыто</div>
        <p>Три<br/>Четыре &amp; пять.</p><h2>Дальше</h2><p><![CDATA[Шесть.]]></p></body></html>
        """
    ]

    func write(_ data: Data? = nil, extension suffix: String = "epub") throws -> URL {
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString).appendingPathExtension(suffix)
        try (data ?? archive()).write(to: url)
        return url
    }

    // MARK: - ZIP

    func archive(encrypted: Bool = false, padding: Int = 0) throws -> Data {
        var data = Data()
        var directory = Data()
        var count = 0

        func add(_ name: String, raw: Data, compressed: Data?) {
            let path = Data(name.utf8)
            let payload = compressed ?? raw
            let offset = data.count
            let checksum = raw.withUnsafeBytes { bytes in
                crc32(0, bytes.bindMemory(to: UInt8.self).baseAddress, uInt(raw.count))
            }
            var fields = Data()
            fields.append16(20)
            fields.append16(encrypted ? 0x801 : 0x800)
            fields.append16(compressed == nil ? 0 : 8)
            fields.append32(0)
            fields.append32(Int(checksum))
            fields.append32(payload.count)
            fields.append32(raw.count)
            fields.append16(path.count)
            fields.append16(0)
            data.append32(0x04034b50)
            data.append(fields)
            data.append(path)
            data.append(payload)
            directory.append32(0x02014b50)
            directory.append16(20)
            directory.append(fields)
            directory.append(Data(count: 10))
            directory.append32(offset)
            directory.append(path)
            count += 1
        }

        for (name, image) in images { add(name, raw: image, compressed: nil) }
        for name in ["mimetype"] + files.keys.filter({ $0 != "mimetype" }).sorted() {
            guard let text = files[name] else { continue }
            let raw = Data(text.utf8)
            try add(name, raw: raw, compressed: name == "mimetype" ? nil : deflated(raw))
        }
        if padding > 0 {
            let block = Data(count: 1024 * 1024)
            let compressed = try deflated(block)
            for index in 0..<(padding / block.count) {
                add("assets/\(index)", raw: block, compressed: compressed)
            }
            let remainder = Data(count: padding % block.count)
            if remainder.isEmpty == false { try add("last", raw: remainder, compressed: deflated(remainder)) }
        }

        let start = data.count
        data.append(directory)
        data.append32(0x06054b50)
        data.append32(0)
        data.append16(count)
        data.append16(count)
        data.append32(directory.count)
        data.append32(start)
        data.append16(0)
        return data
    }

    private func deflated(_ data: Data) throws -> Data {
        var length = compressBound(uLong(data.count))
        var bytes = [UInt8](repeating: 0, count: Int(length))
        let status = data.withUnsafeBytes { source in
            compress2(&bytes, &length, source.bindMemory(to: UInt8.self).baseAddress, uLong(data.count), Z_BEST_SPEED)
        }
        guard status == Z_OK else { throw CocoaError(.fileWriteUnknown) }
        return Data(bytes[2..<(Int(length) - 4)])
    }
}

private extension Data {
    mutating func append16(_ value: Int) {
        append(UInt8(truncatingIfNeeded: value))
        append(UInt8(truncatingIfNeeded: value >> 8))
    }

    mutating func append32(_ value: Int) {
        append16(value)
        append16(value >> 16)
    }
}
