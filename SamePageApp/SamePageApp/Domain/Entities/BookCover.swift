import Foundation

nonisolated struct BookCover: Decodable, Equatable, Sendable {
    let thumbnailUrl: String
    let fullUrl: String
}
