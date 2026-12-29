nonisolated struct UploadCheckpoint: Codable, Equatable, Sendable {
    var summary: UploadSummary
    var failures: [String: String] = [:]
}
