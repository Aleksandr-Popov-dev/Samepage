import SwiftUI

struct ReaderControls: View {
    @ObservedObject var model: BookViewModel

    var body: some View {
        HStack(spacing: 12) {
            GeometryReader { proxy in
                let travel = max(1, proxy.size.width - 30)
                let offset = travel * model.settings.brightness / 100
                ZStack(alignment: .leading) {
                    Capsule().frame(height: 4)
                    Capsule().fill(Theme.accent).frame(width: offset + 15, height: 4)
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 30, height: 30)
                        .background(model.settings.paperColor, in: Circle())
                        .offset(x: offset)
                }
                .frame(height: 44)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    model.setBrightness((value.location.x - 15) / travel * 100)
                })
            }
            .frame(height: 44)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Яркость")
            .accessibilityValue("\(Int(model.settings.brightness.rounded()))%")
            .accessibilityAdjustableAction { direction in
                model.setBrightness(model.settings.brightness + (direction == .increment ? 5 : -5))
            }
            Button(action: model.toggleTheme) {
                Image(systemName: "moon").font(.system(size: 25))
                    .frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.settings.light ? "Включить тёмную тему" : "Включить светлую тему")
        }
        .foregroundStyle(model.settings.inkColor)
        .padding(.leading, 24).padding(.trailing, 12).padding(.top, 4)
    }
}

#Preview("Тёмная тема") { ReaderControls(model: BookPreview.reading.makeViewModel()).background(.black) }
#Preview("Светлая тема") {
    let model = BookPreview.reading.makeViewModel()
    model.toggleTheme()
    model.setBrightness(0)
    return ReaderControls(model: model).background(model.settings.paperColor)
}
