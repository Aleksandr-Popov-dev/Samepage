nonisolated enum UploadPause: Codable, Equatable, Sendable {
    case file(uploading: Bool)
    case stopped
    case interrupted
    case skipped
}
