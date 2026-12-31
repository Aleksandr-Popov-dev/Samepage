import CoreText
import Foundation
import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct ReaderSelectionTests {
    @Test func punctuationAndSpaces() {
        let style = PageStyle(size: CGSize(width: 402, height: 780))
        let lines = ["«Кто-нибудь»,  дом ", "кое-", "что."]
        let page = BookPage(style: style, lines: lines.enumerated().map { i, text in
            PageLine(text: text, kind: .body, baseline: CGPoint(x: 24, y: 40 + i * 30))
        })
        func select(_ i: Int, _ index: Int) -> ReaderSelection? {
            let line = CTLineCreateWithAttributedString(style.attributedText(lines[i], kind: .body))
            let x = CTLineGetOffsetForStringIndex(line, index, nil)
            return SelectReaderWordUseCase().execute(page: page, point: CGPoint(x: 25 + x, y: CGFloat(35 + i * 30)))
        }
        #expect(select(0, 0) == nil)
        #expect(select(0, 4)?.word == "Кто-нибудь")
        #expect(select(0, 11) == nil)
        #expect(select(0, 13) == nil)
        #expect(select(0, 15)?.word == "дом")
        #expect(select(1, 0)?.word == "кое-что")
        #expect(select(2, 1)?.frames.count == 2)
    }

    @Test func longPressDoesNotTurnPage() async throws {
        let reader = BookPreview.reading.makeViewModel()
        let position = reader.pagination?.position
        let line = try #require(reader.pagination?.currentPage.lines.first)
        let point = CGPoint(x: line.baseline.x + 5, y: line.baseline.y - 5)
        reader.beginTouch(point, time: 0)
        reader.moveTouch(.zero)
        try await Task.sleep(for: .milliseconds(450))
        #expect(reader.selection == nil)
        reader.cancelTouch()
        reader.beginTouch(point, time: 1)
        try await Task.sleep(for: .milliseconds(500))
        reader.endTouch(point, time: 1.5)
        #expect(reader.selection?.word == "Тихая")
        reader.dismissDefinition()
        #expect(reader.selection == nil)
        #expect(reader.pagination?.position == position)
    }
}
