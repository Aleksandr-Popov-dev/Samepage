nonisolated enum UploadFileState: Codable, Equatable, Sendable {
    case waiting
    case unpacking
    case uploading
    case added
    case duplicate
    case skipped
    case failed(String)
}
