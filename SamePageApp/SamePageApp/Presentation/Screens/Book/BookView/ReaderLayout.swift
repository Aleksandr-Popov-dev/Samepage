import Foundation

struct ReaderLayout {
    let size: CGSize
    let compact: Bool

    var top: CGFloat { compact ? 60 : 0 }
    var scale: CGFloat {
        guard compact, size.height > 0 else { return 1 }
        return max(0, (size.height - top - 109) / size.height)
    }
}
