enum APIError: Error, Equatable {
    case offline
    case unavailable
    case invalidResponse
    case server(status: Int, code: String, message: String)
}
