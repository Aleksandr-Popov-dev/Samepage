nonisolated enum BookImportError: Error, Equatable {
    case unsupportedFormat
    case accessDenied
    case damagedArchive
    case tooLarge
    case invalidStructure
    case protectedContent
    case noText
}
