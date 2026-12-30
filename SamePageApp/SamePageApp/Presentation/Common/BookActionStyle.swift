import SwiftUI

struct BookActionStyle: LabelStyle {
    var destructive = false

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 15) {
            configuration.icon.font(.system(size: 20)).frame(width: 23)
                .foregroundStyle(destructive ? Theme.error : Theme.accent)
            configuration.title.font(.system(size: 16))
                .foregroundStyle(destructive ? Theme.error : Theme.text)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 53, alignment: .leading)
        .contentShape(Rectangle())
    }
}

#Preview {
    VStack {
        Label("Читать", systemImage: "book").labelStyle(BookActionStyle())
        Label("Удалить", systemImage: "trash").labelStyle(BookActionStyle(destructive: true))
    }.sheetSurface()
}
