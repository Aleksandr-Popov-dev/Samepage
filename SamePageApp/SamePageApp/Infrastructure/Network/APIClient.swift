import Foundation

final class APIClient {
    private let baseURL: URL?
    private let transport: (URLRequest) async throws -> (Data, URLResponse)

    // MARK: - Init

    init(baseURL: String, transport: @escaping (URLRequest) async throws -> (Data, URLResponse)) {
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
        let request = try makeRequest(input)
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
        guard http.statusCode == input.expectedStatus else {
            if let error = try? JSONDecoder().decode(ErrorResponseDTO.self, from: data).error,
               let code = error["code"], let message = error["message"], message.isEmpty == false {
                throw APIError.server(status: http.statusCode, code: code, message: message)
            }
            if http.statusCode >= 500 { throw APIError.unavailable }
            throw APIError.invalidResponse
        }
        return data
    }
}
