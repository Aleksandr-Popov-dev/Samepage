import Foundation

struct APIRequest {
    let method: HTTPMethod
    let path: String
    var query: [URLQueryItem] = []
    var headers: [String: String] = [:]
    var multipart: Data?
    var body: (any Encodable & Sendable)?
    var expectedStatuses: Set<Int> = [200]
    var userID: UUID?
    #if DEBUG
    var localDirectory = false
    #endif
}
