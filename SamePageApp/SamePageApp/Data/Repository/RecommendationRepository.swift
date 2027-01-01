import Foundation

struct RecommendationRepository: RecommendationRepositoryProtocol {
    let client: APIClient

    func send(owner: UUID, receiver: UUID, id: UUID, file: Book?) async throws {
        let body = RecommendationUploadDTO(
            receiverId: receiver, bookId: file == nil ? id : nil,
            book: file.map {
                .init(id: id, title: $0.title, author: $0.author, language: $0.language,
                      formatVersion: $0.formatVersion, chapters: $0.chapters,
                      description: $0.description, translator: $0.translator, publicationYear: $0.publicationYear)
            }
        )
        let request = APIRequest(
            method: .post, path: "recommendations", body: body, expectedStatuses: [201], userID: owner
        )
        let response = try await client.data(for: request)
        guard let data = file?.embeddedCover else { return }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        if let summary = try? decoder.decode(SentRecommendationDTO.self, from: response).book,
           let bookID = summary.bookId, summary.isPublished == false, summary.cover == nil {
            try? await CoverRepository.upload(data, id: bookID, user: owner, client: client)
        }
    }

    func incoming(owner: UUID) async throws -> [IncomingRecommendation] {
        var result: [IncomingRecommendation] = []
        var seen = Set<UUID>()
        var offset = 0
        while true {
            let request = APIRequest(
                method: .get, path: "recommendations/incoming",
                query: [URLQueryItem(name: "limit", value: "100"),
                        URLQueryItem(name: "offset", value: String(offset))],
                userID: owner
            )
            let page = try await client.send(request, as: RecommendationPageDTO.self)
            result += page.items.filter { seen.insert($0.id).inserted }
            offset += page.items.count
            if page.items.isEmpty || offset >= page.total { return result }
        }
    }

    func answer(owner: UUID, id: UUID, action: RecommendationAction) async throws -> LibraryItem? {
        let request = APIRequest(method: .post, path: "recommendations/\(id)/\(action.rawValue)", userID: owner)
        if action == .reject {
            try await client.send(request)
            return nil
        }
        let dto = try await client.send(request, as: RecommendationResultDTO.self).libraryItem
        guard let status = LibraryBookStatus(rawValue: dto.status), action != .start || status == .reading,
              (0...1).contains(dto.progress), let date = try? Date(dto.updatedAt, strategy: .iso8601) else {
            throw APIError.invalidResponse
        }
        return LibraryItem(
            cover: dto.cover, id: dto.bookId, title: dto.title, author: dto.author, language: dto.language,
            status: status, progress: dto.progress, updatedAt: date,
            description: dto.description, translator: dto.translator, publicationYear: dto.publicationYear,
            createdAt: dto.createdAt.flatMap { try? Date($0, strategy: .iso8601) }
        )
    }
}
