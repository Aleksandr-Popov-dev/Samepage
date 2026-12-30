import SwiftUI

struct SheetHeader: View {
    let title: String
    let close: () -> Void

    var body: some View {
        HStack {
            Text(title).font(.system(size: 21, weight: .bold))
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Spacer()
            Button("Закрыть", systemImage: "xmark", action: close)
                .labelStyle(.iconOnly).foregroundStyle(Theme.text)
                .frame(width: 32, height: 32).background(.white.opacity(0.08), in: Circle())
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
    }
}

#Preview { SheetHeader(title: "Выберите книгу") {}.sheetSurface() }
