import CoreText
import SwiftUI

struct BookPageView: View {
    let page: BookPage
    var settings = ReaderSettings()
    var selection: ReaderSelection?

    var body: some View {
        Canvas { context, size in
            for frame in selection?.frames ?? [] {
                context.fill(Path(roundedRect: frame, cornerRadius: 3), with: .color(Theme.accent.opacity(0.38)))
            }
            context.withCGContext { graphics in
                graphics.translateBy(x: 0, y: size.height)
                graphics.scaleBy(x: 1, y: -1)
                graphics.textMatrix = .identity
                graphics.setFillColor(settings.inkColor.resolve(in: context.environment).cgColor)
                for line in page.lines {
                    let text = page.style.attributedText(line.text, kind: line.kind)
                    graphics.textPosition = CGPoint(x: line.baseline.x, y: size.height - line.baseline.y)
                    CTLineDraw(CTLineCreateWithAttributedString(text), graphics)
                }
            }
        }
        .id(settings.light)
        .transition(.opacity)
        .frame(width: page.style.size.width, height: page.style.size.height)
        .background(settings.paperColor)
        .accessibilityLabel(Text(verbatim: page.lines.map(\.text).joined()))
    }
}

#if DEBUG
#Preview("Название и начало главы") {
    if let page = BookPagePreview.pages.first { BookPageView(page: page) }
}

#Preview("Светлая страница") {
    if let page = BookPagePreview.pages.first { BookPageView(page: page, settings: ReaderSettings(light: true)) }
}

#Preview("Продолжение главы") {
    if let page = BookPagePreview.pages.dropFirst().first { BookPageView(page: page) }
}
#endif
