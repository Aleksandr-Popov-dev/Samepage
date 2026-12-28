import Foundation
import zlib

nonisolated struct ZipEntry {
    let range: Range<Int>
    let method: Int
    let size: Int
    let checksum: UInt32

    func extract(from data: Data, retainContent: Bool) throws -> Data {
        try Task.checkCancellation()
        return try data.withUnsafeBytes { bytes in
            let compressed = UnsafeRawBufferPointer(rebasing: bytes[range]).bindMemory(to: UInt8.self)
            if method == 0 {
                guard compressed.count == size,
                      crc32(0, compressed.baseAddress, uInt(size)) == checksum else {
                    throw BookImportError.damagedArchive
                }
                return retainContent ? Data(compressed) : Data()
            }
            return try inflateContent(compressed, retainContent: retainContent)
        }
    }

    // MARK: - Deflate

    private func inflateContent(_ input: UnsafeBufferPointer<UInt8>, retainContent: Bool) throws -> Data {
        var stream = z_stream()
        // В ZIP поток Deflate не содержит заголовка zlib.
        guard inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            throw BookImportError.damagedArchive
        }
        defer { inflateEnd(&stream) }
        stream.next_in = UnsafeMutablePointer(mutating: input.baseAddress)
        stream.avail_in = uInt(input.count)

        var output = Data()
        var crc: uLong = 0
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        try buffer.withUnsafeMutableBufferPointer { chunk in
            guard let start = chunk.baseAddress else { throw BookImportError.damagedArchive }
            while true {
                try Task.checkCancellation()
                stream.next_out = start
                stream.avail_out = uInt(chunk.count)
                let status = inflate(&stream, Z_NO_FLUSH)
                let count = chunk.count - Int(stream.avail_out)
                guard stream.total_out <= size, status == Z_STREAM_END || (status == Z_OK && count > 0) else {
                    throw BookImportError.damagedArchive
                }
                crc = crc32(crc, start, uInt(count))
                if retainContent { output.append(start, count: count) }
                if status == Z_STREAM_END { break }
            }
        }
        guard stream.avail_in == 0, stream.total_out == size, crc == checksum else {
            throw BookImportError.damagedArchive
        }
        return output
    }
}
