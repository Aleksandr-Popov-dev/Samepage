import Foundation

struct APIRequest {
    let method: HTTPMethod
    let path: String
    var query: [URLQueryItem] = []
    var headers: [String: String] = [:]
    var body: (any Encodable)?
    var expectedStatus = 200
}
