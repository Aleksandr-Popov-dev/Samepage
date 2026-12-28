import Foundation

nonisolated struct ReadingPosition: Equatable, Sendable {
    let currentPage: Int
    let totalPages: Int

    var progress: Double {
        Double(currentPage + 1) / Double(totalPages)
    }

    init(currentPage: Int, totalPages: Int) {
        self.totalPages = max(1, totalPages)
        self.currentPage = min(max(0, currentPage), self.totalPages - 1)
    }

    init(progress: Double, totalPages: Int) {
        let count = max(1, totalPages)
        let fraction = progress.isFinite ? min(1, max(0, progress)) : 0
        let page = (fraction * Double(count)).rounded()
        self.init(currentPage: page >= Double(count) ? count - 1 : Int(page) - 1, totalPages: count)
    }
}
