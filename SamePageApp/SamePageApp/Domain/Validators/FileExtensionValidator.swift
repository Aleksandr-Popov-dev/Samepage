import Foundation

struct FileExtensionValidator {
    let allowed: Set<String>

    func accepts(_ url: URL) -> Bool {
        allowed.contains(url.pathExtension.lowercased())
    }
}
