import CoreText
import Foundation

nonisolated struct PageStyle: Equatable, Sendable {
    let size: CGSize
    let footerHeight: CGFloat = 38
    let bottomInset: CGFloat = 20
    var paragraphIndent: CGFloat { fontSize(for: .body) * 1.4 }

    var canFitText: Bool {
        size.width.isFinite && size.height.isFinite &&
            textBounds.width >= paragraphIndent + fontSize(for: .body) &&
            textBounds.height >= fontSize(for: .bookTitle) * 1.2
    }

    var textBounds: CGRect {
        let width = min(620, max(0, size.width - 2 * 24))
        return CGRect(
            x: (size.width - width) / 2, y: 12, width: width,
            height: max(0, size.height - 12 - footerHeight - bottomInset)
        )
    }

    // MARK: - Typography

    func attributedText(_ text: String, kind: PageTextKind) -> NSAttributedString {
        let size = fontSize(for: kind)
        let font = CTFontCreateWithName((kind == .body ? "Georgia" : "Georgia-Bold") as CFString, size, nil)
        return NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTKernAttributeName as String): kind == .bookTitle ? -0.6 : 0,
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true
        ])
    }

    func fontSize(for kind: PageTextKind) -> CGFloat {
        switch kind {
        case .bookTitle: 28
        case .chapterTitle: 22
        case .body: 18
        }
    }

    func lineHeight(for kind: PageTextKind) -> CGFloat {
        switch kind {
        case .body: 25.92
        case .chapterTitle: 22 * 1.3
        case .bookTitle: 28 * 1.2
        }
    }

    func spacing(for kind: PageTextKind) -> (before: CGFloat, after: CGFloat) {
        switch kind {
        case .bookTitle: (22, 32)
        case .chapterTitle: (16, 25)
        case .body: (0, 0)
        }
    }
}
