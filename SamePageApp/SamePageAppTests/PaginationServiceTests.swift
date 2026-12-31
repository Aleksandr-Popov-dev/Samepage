import CoreText
import Foundation
import ImageIO
import SwiftUI
import Testing
@testable import SamePageApp

struct PaginationServiceTests {
    private let style = PageStyle(size: CGSize(width: 402, height: 780))
    private let service = PaginationService()

    private func book(_ text: String) -> Book {
        Book(
            id: UUID(), title: "Книга", author: "", language: "ru", formatVersion: 1,
            chapters: [Chapter(id: 1, title: "Первая глава", text: text)]
        )
    }

    @Test
    func placesTitlesAndParagraphsWithSharedMetrics() async throws {
        let pages = try await service.paginate(book("Один.\nДва."), style: style)
        #expect(pages.count == 1)
        let page = try #require(pages.first)
        #expect(page.style == style)
        #expect(page.lines.map(\.kind) == [.bookTitle, .chapterTitle, .body, .body])
        #expect(page.lines.map(\.text) == ["Книга", "Первая глава", "Один.\n", "Два."])
        #expect(style.textBounds == CGRect(x: 24, y: 12, width: 354, height: 710))
        #expect(style.textBounds.maxY + style.footerHeight + style.bottomInset == style.size.height)
        for line in page.lines {
            let text = style.attributedText(line.text, kind: line.kind)
            let name = line.kind == .body ? "Georgia" : "Georgia-Bold"
            let size: CGFloat = line.kind == .bookTitle ? 28 : line.kind == .chapterTitle ? 22 : 18
            let expectedFont = CTFontCreateWithName(name as CFString, size, nil)
            #expect(CTFontCopyPostScriptName(expectedFont) as String == name)
            let key = NSAttributedString.Key(kCTFontAttributeName as String)
            let font = try #require(text.attribute(key, at: 0, effectiveRange: nil))
            #expect(CFEqual(font as CFTypeRef, expectedFont))
            let measured = CTLineCreateWithAttributedString(text)
            let width = CTLineGetTypographicBounds(measured, nil, nil, nil)
            if line.kind == .body {
                let indent = line.text == "Два." ? style.paragraphIndent : 0
                #expect(line.baseline.x == 24 + indent)
            } else {
                #expect(abs(line.baseline.x + width / 2 - style.textBounds.midX) < 0.01)
            }
        }
        let tiny = try await service.paginate(book("Текст"), style: PageStyle(size: .zero))
        #expect(tiny.isEmpty)
    }

    @Test
    func referenceViewport() {
        let page = PageStyle(size: CGSize(width: 393, height: 794))
        #expect(page.textBounds == CGRect(x: 24, y: 12, width: 345, height: 724))
        #expect(page.lineHeight(for: .body) == 25.92)
        #expect(page.bottomInset == 20 && page.footerHeight == 38)
    }

    @Test
    func wrapsLongChapterTitleWithinMargins() async throws {
        let title = "Глава первая, в которой путешественники отправляются в путь"
        let book = Book(
            id: UUID(), title: "Книга", author: "", language: "ru", formatVersion: 1,
            chapters: [Chapter(id: 1, title: title, text: "Утро.")]
        )
        let pages = try await service.paginate(book, style: style)
        let lines = pages.flatMap(\.lines).filter { $0.kind == .chapterTitle }
        #expect(lines.count > 1)
        #expect(lines.map(\.text).joined() == title)
        #expect(lines.allSatisfy { $0.baseline.x >= style.textBounds.minX })
    }

    @Test
    func preservesChaptersGraphemesAndParagraphsAcrossPages() async throws {
        let paragraph = String(repeating: "слово е\u{301} 👩🏽‍🚀 ", count: 800)
        let first = paragraph + "\r\n\n" + String(repeating: "Ж", count: 9000)
        let second = "Начало.\n" + paragraph
        let book = Book(
            id: UUID(), title: "Рассказ", author: "", language: "", formatVersion: 1,
            chapters: [
                Chapter(id: 1, title: "Утро", text: first),
                Chapter(id: 2, title: "Вечер", text: second)
            ]
        )
        let pages = try await service.paginate(book, style: style)
        #expect(pages.count > 2)
        let lines = pages.flatMap(\.lines)
        let titles = lines.filter { $0.kind != .body }.map(\.text)
        #expect(titles == ["Рассказ", "Утро", "Вечер"])
        #expect(pages.contains { $0.lines.first?.text == "Вечер" })
        #expect(pages.allSatisfy { $0.lines.isEmpty == false })
        let body = lines.filter { $0.kind == .body }.map(\.text)
        #expect(body.joined().utf8.elementsEqual((first + second).utf8))
        #expect(body.reduce(0) { $0 + $1.count } == first.count + second.count)
        #expect(pages[1].lines.first?.baseline.x == style.textBounds.minX)
        for page in pages {
            let last = try #require(page.lines.last)
            let text = style.attributedText(last.text, kind: last.kind)
            var descent: CGFloat = 0
            _ = CTLineGetTypographicBounds(CTLineCreateWithAttributedString(text), nil, &descent, nil)
            #expect(last.baseline.y + descent <= style.textBounds.maxY)
        }
    }

    @Test
    func paginate650000Characters() async throws {
        let text = String(repeating: "Текст книги. ", count: 50_000)
        let source = book(text)
        let clock = ContinuousClock()
        let start = clock.now
        let pages = try await service.paginate(source, style: style)
        let duration = start.duration(to: clock.now)
        Attachment.record("\(duration), \(pages.count) pages", named: "pagination-time.txt")
        let body = pages.flatMap(\.lines).filter { $0.kind == .body }.map(\.text).joined()
        #expect(body.count == 650_000)
        #expect(body == text)
    }

    #if DEBUG
    @MainActor
    @Test
    func rendersBothPagePreviews() throws {
        let pages = BookPagePreview.pages
        try #require(pages.count >= 2)
        let first = try #require(pages.first)
        let light = BookPageView(page: first, settings: ReaderSettings(light: true))
        #expect(ImageRenderer(content: light).cgImage != nil)
        for (index, page) in pages.prefix(2).enumerated() {
            let renderer = ImageRenderer(content: BookPageView(page: page))
            let image = try #require(renderer.cgImage)
            #expect(image.width == 402)
            #expect(image.height == 780)
            let data = NSMutableData()
            let output = try #require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(output, image, nil)
            try #require(CGImageDestinationFinalize(output))
            Attachment.record(data as Data, named: "page-\(index).png")
        }
    }
    #endif
}
