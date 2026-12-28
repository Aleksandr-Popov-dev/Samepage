import CoreText
import SwiftUI

struct BookPageView: View {
    let page: BookPage

    var body: some View {
        Canvas { context, size in
            context.withCGContext { graphics in
                graphics.translateBy(x: 0, y: size.height)
                graphics.scaleBy(x: 1, y: -1)
                graphics.textMatrix = .identity
                graphics.setFillColor(red: 230 / 255, green: 225 / 255, blue: 217 / 255, alpha: 1)
                for line in page.lines {
                    let text = page.style.attributedText(line.text, kind: line.kind)
                    graphics.textPosition = CGPoint(x: line.baseline.x, y: size.height - line.baseline.y)
                    CTLineDraw(CTLineCreateWithAttributedString(text), graphics)
                }
            }
        }
        .frame(width: page.style.size.width, height: page.style.size.height)
        .background(.black)
        .accessibilityLabel(Text(verbatim: page.lines.map(\.text).joined()))
    }
}

#if DEBUG
#Preview("Название и начало главы") {
    if let page = BookPagePreview.pages.first { BookPageView(page: page) }
}

#Preview("Продолжение главы") {
    if let page = BookPagePreview.pages.dropFirst().first { BookPageView(page: page) }
}
#endif
