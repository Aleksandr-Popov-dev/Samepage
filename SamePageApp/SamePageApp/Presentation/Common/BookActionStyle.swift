import SwiftUI

struct BookActionStyle: LabelStyle {
    var destructive = false
    var primary = false
    var choice = false

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: choice ? 15 : 6) {
            configuration.icon.font(.system(size: 21)).frame(width: choice ? 35 : 19)
                .foregroundStyle(choice ? Theme.accent : .primary)
            configuration.title.font(.system(size: choice ? 16 : primary ? 15 : 14, weight: choice ? .regular : .semibold))
                .tracking(-0.25).minimumScaleFactor(0.82)
        }
        .padding(.horizontal, choice ? 6 : 8)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: choice ? 53 : 44, alignment: choice ? .leading : .center)
        .foregroundStyle(destructive ? Theme.error : primary ? .black : Theme.text)
        .background(fill, in: Capsule())
        .contentShape(Capsule())
        .padding(.top, destructive ? 8 : 0)
    }

    private var fill: Color {
        if choice { return .clear }
        if primary { return Theme.accent }
        if destructive { return Color(red: 1, green: 98/255, blue: 90/255).opacity(33/255) }
        return .white.opacity(32/255)
    }
}

#Preview {
    VStack(spacing: 12) {
        Label("Читать", systemImage: "book").labelStyle(BookActionStyle(primary: true))
        Label("Удалить", systemImage: "trash").labelStyle(BookActionStyle(destructive: true))
    }.background(Color.black)
}
