import Foundation

final class APIClient {
    private let baseURL: URL?
    private let sessions: SessionService
    private let transport: (URLRequest) async throws -> (Data, URLResponse)

    // MARK: - Init

    init(
        baseURL: String,
        sessions: SessionService,
        transport: @escaping (URLRequest) async throws -> (Data, URLResponse)
    ) {
        self.sessions = sessions
        self.baseURL = URL(string: baseURL)
        self.transport = transport
    }

    // MARK: - Requests

    func send<Response: Decodable>(_ request: APIRequest, as type: Response.Type) async throws -> Response {
        let data = try await data(for: request)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw APIError.invalidResponse
        }
    }

    func send(_ request: APIRequest) async throws {
        _ = try await data(for: request)
    }

    // MARK: - Private Methods

    private func makeRequest(_ input: APIRequest) throws -> URLRequest {
        guard let baseURL else { throw APIError.unavailable }
        var url = baseURL.appending(path: input.path)
        if input.query.isEmpty == false {
            url.append(queryItems: input.query)
        }
        var request = URLRequest(url: url)
        request.httpMethod = input.method.rawValue
        request.allHTTPHeaderFields = input.headers
        if let body = input.body {
            let encoder = JSONEncoder()
            encoder.keyEncodingStrategy = .convertToSnakeCase
            request.httpBody = try encoder.encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func data(for input: APIRequest) async throws -> Data {
        var request = try makeRequest(input)
        let isPublic = input.path.split(separator: "/").first == "auth"
        let session = isPublic ? nil : try await sessions.authorize(using: self)
        request.setValue(session.map { "Bearer " + $0.accessToken }, forHTTPHeaderField: "Authorization")
        var (data, response) = try await perform(request)
        if response.statusCode == 401, let session {
            let renewed = try await sessions.authorize(using: self, rejected: session)
            request.setValue("Bearer " + renewed.accessToken, forHTTPHeaderField: "Authorization")
            (data, response) = try await perform(request)
        }
        guard response.statusCode == input.expectedStatus else {
            if let error = try? JSONDecoder().decode(ErrorResponseDTO.self, from: data).error,
               let code = error["code"], let message = error["message"], message.isEmpty == false {
                throw APIError.server(status: response.statusCode, code: code, message: message)
            }
            if response.statusCode >= 500 { throw APIError.unavailable }
            throw APIError.invalidResponse
        }
        return data
    }

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport(request)
        } catch let error as URLError where error.code == .notConnectedToInternet {
            throw APIError.offline
        } catch {
            throw APIError.unavailable
        }

        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        return (data, http)
    }
}
