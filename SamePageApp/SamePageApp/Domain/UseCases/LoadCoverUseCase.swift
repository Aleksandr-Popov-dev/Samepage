import Foundation
import CoreGraphics

struct LoadCoverUseCase {
    let repository: any CoverRepositoryProtocol

    func execute(id: UUID, cover: BookCover?, thumbnail: Bool) async -> CGImage? {
        guard cover != nil else { return nil }
        return await repository.image(id: id, thumbnail: thumbnail)
    }
}
