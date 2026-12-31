import Foundation

struct BookMatchResponseDTO: Decodable {
    let bookId: UUID?

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        bookId = try fields.decode(UUID?.self, forKey: .bookId)
    }

    private enum CodingKeys: String, CodingKey {
        case bookId
    }
}
