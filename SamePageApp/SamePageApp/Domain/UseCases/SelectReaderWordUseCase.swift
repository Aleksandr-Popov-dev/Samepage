import CoreText
import Foundation

struct SelectReaderWordUseCase {
    func execute(page: BookPage, point: CGPoint) -> ReaderSelection? {
        let lines = page.lines
        guard let index = lines.firstIndex(where: { line in
            let size = page.style.fontSize(for: line.kind)
            return point.y >= line.baseline.y - size && point.y <= line.baseline.y + size * 0.25
        }) else { return nil }

        // CoreText сохраняет пробелы на границах строк. Дефис может оказаться в конце строки.
        var start = index
        var end = index
        while start > 0 && continues(lines[start - 1], lines[start]) { start -= 1 }
        while end + 1 < lines.count && continues(lines[end], lines[end + 1]) { end += 1 }
        let text = lines[start...end].map(\.text).joined()
        let words = text.matches(of: #/[\p{L}][\p{L}\p{M}]*(?:[-‐‑][\p{L}][\p{L}\p{M}]*)*/#)
        var offset = 0
        var ranges: [NSRange] = []
        for line in lines[start...end] {
            ranges.append(NSRange(location: offset, length: line.text.utf16.count))
            offset += line.text.utf16.count
        }
        let touched = ranges[index - start]
        for word in words {
            let range = NSRange(word.range, in: text)
            guard NSIntersectionRange(touched, range).length > 0 else { continue }
            let frames = ranges.enumerated().compactMap { i, part -> CGRect? in
                let intersection = NSIntersectionRange(range, part)
                guard intersection.length > 0 else { return nil }
                let line = lines[start + i]
                let run = CTLineCreateWithAttributedString(page.style.attributedText(line.text, kind: line.kind))
                let local = intersection.location - part.location
                let left = CTLineGetOffsetForStringIndex(run, local, nil)
                let right = CTLineGetOffsetForStringIndex(run, local + intersection.length, nil)
                var ascent: CGFloat = 0
                var descent: CGFloat = 0
                CTLineGetTypographicBounds(run, &ascent, &descent, nil)
                return CGRect(x: line.baseline.x + min(left, right), y: line.baseline.y - ascent,
                              width: abs(right - left), height: ascent + descent)
            }
            if frames.contains(where: { $0.contains(point) }) {
                return ReaderSelection(word: String(text[word.range]), frames: frames)
            }
        }
        return nil
    }

    private func continues(_ left: PageLine, _ right: PageLine) -> Bool {
        guard left.kind == right.kind, let last = left.text.last, let first = right.text.first else { return false }
        return (last.isLetter || "-‐‑".contains(last)) && first.isLetter
    }
}
