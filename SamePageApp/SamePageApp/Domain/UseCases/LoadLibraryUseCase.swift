import Foundation

struct LoadLibraryUseCase {
    let repository: any LibraryListRepositoryProtocol

    func execute() async throws -> [LibraryBookStatus: [LibraryItem]] {
        let session = repository.sessionID
        var sections: [LibraryBookStatus: [LibraryItem]] = [:]
        for status in LibraryBookStatus.allCases {
            var items: [LibraryItem] = []
            var seen = Set<UUID>()
            var offset = 0
            while true {
                try Task.checkCancellation()
                let page = try await repository.page(status: status, offset: offset, limit: 100)
                guard session == repository.sessionID else { throw CancellationError() }
                items += page.items.filter { seen.insert($0.id).inserted }
                offset += page.items.count
                if offset >= page.total { break }
                guard page.items.isEmpty == false else { throw APIError.invalidResponse }
            }
            sections[status] = items
        }
        return sections
    }
}
