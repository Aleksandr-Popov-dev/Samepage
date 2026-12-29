import CoreText
import Foundation

nonisolated struct PageStyle: Equatable, Sendable {
    let size: CGSize
    let footerHeight: CGFloat = 24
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
            height: max(0, size.height - 12 - footerHeight)
        )
    }

    // MARK: - Typography

    func attributedText(_ text: String, kind: PageTextKind) -> NSAttributedString {
        let size = fontSize(for: kind)
        let isChapter = kind == .chapterTitle
        let font = CTFontCreateUIFontForLanguage(isChapter ? .emphasizedSystem : .system, size, nil)
            ?? CTFontCreateWithName((isChapter ? "Helvetica-Bold" : "Helvetica") as CFString, size, nil)
        return NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true
        ])
    }

    func fontSize(for kind: PageTextKind) -> CGFloat {
        switch kind {
        case .bookTitle: 28
        case .chapterTitle: 26
        case .body: 18
        }
    }

    func spacing(for kind: PageTextKind) -> (before: CGFloat, between: CGFloat, after: CGFloat) {
        switch kind {
        case .bookTitle: (22, 0, 32)
        case .chapterTitle: (16, 2, 25)
        case .body: (0, 4, 0)
        }
    }
}
