import Foundation

struct BookContentDTO: Decodable {
    let bookId: UUID
    let formatVersion: Int
    let chapters: [Chapter]
}
