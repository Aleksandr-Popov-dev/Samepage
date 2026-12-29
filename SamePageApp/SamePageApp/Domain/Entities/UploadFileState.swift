nonisolated enum UploadFileState: Equatable, Sendable {
    case waiting
    case unpacking
    case uploading
    case added
    case duplicate
    case failed(String)
}
