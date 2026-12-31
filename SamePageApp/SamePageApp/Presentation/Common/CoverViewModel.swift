import Combine
import Foundation
import CoreGraphics

@MainActor
final class CoverViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var image: CGImage?
    @Published private(set) var loading = false

    // MARK: - Init

    init(image: CGImage? = nil, loading: Bool = false) {
        self.image = image
        self.loading = loading
    }

    // MARK: - Public Methods

    func load(id: UUID, cover: BookCover?, thumbnail: Bool, using loader: LoadCoverUseCase) async {
        image = nil
        loading = cover != nil
        let result = await loader.execute(id: id, cover: cover, thumbnail: thumbnail)
        guard !Task.isCancelled else { return }
        image = result
        loading = false
    }
}
