nonisolated struct UploadSummary: Codable, Equatable, Sendable {
    let found: Int
    var added = 0
    var duplicates = 0
    var failed = 0

    var processed: Int { added + duplicates + failed }
    var remaining: Int { found - processed }

    mutating func record(_ state: UploadFileState) {
        switch state {
        case .added: added += 1
        case .duplicate: duplicates += 1
        case .skipped: failed += 1
        default: break
        }
    }
}
