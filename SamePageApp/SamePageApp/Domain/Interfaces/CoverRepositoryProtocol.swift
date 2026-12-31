import Foundation
import CoreGraphics

protocol CoverRepositoryProtocol {
    func image(id: UUID, thumbnail: Bool) async -> CGImage?
}
