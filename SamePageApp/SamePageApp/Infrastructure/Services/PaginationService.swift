import CoreText
import Foundation

nonisolated struct PaginationService: PaginationServiceProtocol {
    @concurrent
    func paginate(_ book: Book, style: PageStyle) async throws -> [BookPage] {
        try pages(for: book, style: style)
    }

    // MARK: - Pages

    func pages(for book: Book, style: PageStyle) throws -> [BookPage] {
        guard style.canFitText else { return [] }
        let bounds = style.textBounds
        var pages: [BookPage] = []
        var lines: [PageLine] = []
        var y = bounds.minY

        func finishPage() {
            if lines.isEmpty == false { pages.append(BookPage(style: style, lines: lines)) }
            lines = []
            y = bounds.minY
        }

        func append(_ text: String, kind: PageTextKind) throws {
            let spacing = style.spacing(for: kind)
            y += spacing.before
            try enumerateLines(text, kind: kind, style: style) { string, line, indent in
                var ascent: CGFloat = 0
                var descent: CGFloat = 0
                let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
                let height = max(style.lineHeight(for: kind), ascent + descent)
                if y + height > bounds.maxY { finishPage() }
                let x = kind == .body ? bounds.minX + indent : bounds.midX - width / 2
                let baseline = CGPoint(x: x, y: y + ascent + (height - ascent - descent) / 2)
                lines.append(PageLine(text: string, kind: kind, baseline: baseline))
                y += height
            }
            y += spacing.after
        }

        try append(book.title, kind: .bookTitle)
        for (index, chapter) in book.chapters.enumerated() {
            if index > 0 { finishPage() }
            try append(chapter.title, kind: .chapterTitle)
            try append(chapter.text, kind: .body)
        }
        finishPage()
        return pages
    }

    // MARK: - Line breaking

    private func enumerateLines(
        _ text: String,
        kind: PageTextKind,
        style: PageStyle,
        emit: (String, CTLine, CGFloat) -> Void
    ) throws {
        let source = text as NSString
        var start = 0
        var paragraphStart = false
        while start < source.length {
            try Task.checkCancellation()
            let last = min(source.length, start + 8192) - 1
            let end = NSMaxRange(source.rangeOfComposedCharacterSequence(at: last))
            let chunk = source.substring(with: NSRange(location: start, length: end - start)) as NSString
            let attributed = style.attributedText(chunk as String, kind: kind)
            let typesetter = CTTypesetterCreateWithAttributedString(attributed)
            var offset = 0
            while offset < attributed.length {
                try Task.checkCancellation()
                let indent = kind == .body && paragraphStart ? style.paragraphIndent : 0
                let width = style.textBounds.width - indent
                let suggested = CTTypesetterSuggestLineBreak(typesetter, offset, width)
                let count = suggested > 0 ? suggested : chunk.rangeOfComposedCharacterSequence(at: offset).length
                // Конец окна может разрезать слово. Перемеряем эту строку с продолжением.
                if offset > 0, offset + count == attributed.length, end < source.length { break }
                let range = CFRange(location: offset, length: count)
                let line = CTTypesetterCreateLine(typesetter, range)
                let string = chunk.substring(with: NSRange(location: offset, length: count))
                emit(string, line, indent)
                paragraphStart = string.last?.isNewline == true
                offset += count
            }
            start += offset
        }
    }
}
