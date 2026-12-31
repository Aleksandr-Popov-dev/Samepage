import Foundation

nonisolated final class EpubArchive {
    private static let sizeLimit = 200 * 1024 * 1024
    private let data: Data
    private var entries: [String: ZipEntry] = [:]

    // MARK: - Central directory

    init(data: Data) throws {
        self.data = data
        let end = try data.directoryEnd()
        let count = data.uint16(end + 10)
        let directory = data.uint32(end + 16)
        guard data.uint32(end + 4) == 0, count == data.uint16(end + 8),
              directory + data.uint32(end + 12) == end else {
            throw BookImportError.damagedArchive
        }

        var offset = directory
        var total = 0
        for _ in 0..<count {
            try Task.checkCancellation()
            guard offset + 46 <= end, data.uint32(offset) == 0x02014b50 else {
                throw BookImportError.damagedArchive
            }
            let flags = data.uint16(offset + 8)
            let method = data.uint16(offset + 10)
            let checksum = data.uint32(offset + 16)
            let compressed = data.uint32(offset + 20)
            let size = data.uint32(offset + 24)
            let nameSize = data.uint16(offset + 28)
            let local = data.uint32(offset + 42)
            let nameStart = offset + 46
            offset = nameStart + nameSize + data.uint16(offset + 30) + data.uint16(offset + 32)
            total += size
            guard total <= Self.sizeLimit else { throw BookImportError.tooLarge }
            guard flags & 1 == 0 else { throw BookImportError.protectedContent }
            guard offset <= end, method == 0 || method == 8,
                  let name = String(data: data[nameStart..<(nameStart + nameSize)], encoding: .utf8),
                  name.isEmpty == false, entries[name] == nil,
                  local + 30 <= directory, data.uint32(local) == 0x04034b50,
                  data.uint16(local + 6) == flags, data.uint16(local + 8) == method,
                  data.uint16(local + 26) == nameSize else {
                throw BookImportError.damagedArchive
            }
            let start = local + 30 + nameSize + data.uint16(local + 28)
            guard start + compressed <= directory,
                  data[(local + 30)..<(local + 30 + nameSize)] == data[nameStart..<(nameStart + nameSize)] else {
                throw BookImportError.damagedArchive
            }
            // При наличии дескриптора размеры и CRC берём из центрального каталога.
            if flags & 8 == 0 {
                guard data.uint32(local + 14) == checksum,
                      data.uint32(local + 18) == compressed,
                      data.uint32(local + 22) == size else {
                    throw BookImportError.damagedArchive
                }
            }
            entries[name] = ZipEntry(
                range: start..<(start + compressed), method: method, size: size, checksum: UInt32(checksum)
            )
        }
        guard offset == end else { throw BookImportError.damagedArchive }
    }

    // MARK: - Reading

    func contains(_ path: String) -> Bool {
        entries[path] != nil
    }

    func readCover(_ path: String) -> Data? {
        guard let entry = entries[path], entry.size <= CoverImage.maximumBytes,
              let data = try? read(path), CoverImage.decode(data, pixels: 32) != nil else { return nil }
        return data
    }

    func read(_ path: String) throws -> Data {
        guard let entry = entries.removeValue(forKey: path) else { throw BookImportError.invalidStructure }
        return try entry.extract(from: data, retainContent: true)
    }

    func verifyRemainingEntries() throws {
        for entry in entries.values {
            _ = try entry.extract(from: data, retainContent: false)
        }
    }
}

private extension Data {
    nonisolated func directoryEnd() throws -> Int {
        guard startIndex == 0, count >= 22 else { throw BookImportError.damagedArchive }
        let last = count - 22
        for offset in stride(from: last, through: Swift.max(0, last - 65535), by: -1) {
            if uint32(offset) == 0x06054b50, offset + uint16(offset + 20) == last { return offset }
        }
        throw BookImportError.damagedArchive
    }

    nonisolated func uint16(_ offset: Int) -> Int {
        Int(self[offset]) | Int(self[offset + 1]) << 8
    }

    nonisolated func uint32(_ offset: Int) -> Int {
        uint16(offset) | uint16(offset + 2) << 16
    }
}
