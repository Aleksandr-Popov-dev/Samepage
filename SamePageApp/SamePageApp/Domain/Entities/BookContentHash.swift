import CryptoKit
import Foundation

nonisolated enum BookContentHash {
    static func calculate(_ chapters: [Chapter]) -> String {
        var hash = SHA256()
        hash.update(data: Data("[".utf8))
        for (index, chapter) in chapters.enumerated() {
            var pair = Data((index == 0 ? "[" : ",[").utf8)
            append(chapter.title, to: &pair)
            pair.append(44)
            append(chapter.text, to: &pair)
            pair.append(93)
            hash.update(data: pair)
        }
        hash.update(data: Data("]".utf8))
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // Contract 1.7 fixes the JSON escapes independently of platform encoder defaults.
    private static func append(_ value: String, to data: inout Data) {
        let normalized = value.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n").precomposedStringWithCanonicalMapping
        data.append(34)
        for byte in normalized.utf8 {
            switch byte {
            case 34, 92:
                data.append(92)
                data.append(byte)
            case 8, 9, 10, 12, 13:
                data.append(92)
                switch byte {
                case 8: data.append(98)
                case 9: data.append(116)
                case 10: data.append(110)
                case 12: data.append(102)
                default: data.append(114)
                }
            case 0...31: data.append(contentsOf: String(format: "\\u%04x", byte).utf8)
            default: data.append(byte)
            }
        }
        data.append(34)
    }
}
