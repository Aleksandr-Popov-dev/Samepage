import SwiftUI

struct ReaderControls: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject var model: BookViewModel

    var body: some View {
        let rotate = !reduced
        HStack(spacing: 12) {
            GeometryReader { proxy in
                let travel = max(1, proxy.size.width - 30)
                let offset = travel * model.settings.brightness / 100
                ZStack(alignment: .leading) {
                    Capsule().frame(height: 4)
                    Capsule().fill(Theme.accent).frame(width: offset + 15, height: 4)
                    Image("v2Sun").resizable().frame(width: 26, height: 26)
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
            Button {
                withAnimation(reduced ? nil : .easeInOut(duration: 0.22)) { model.toggleTheme() }
            } label: {
                Image("v2Moon").resizable().frame(width: 25, height: 25)
                    .keyframeAnimator(initialValue: 0.0, trigger: model.settings.light) { moon, angle in
                        moon.rotationEffect(.degrees(rotate ? angle : 0))
                    } keyframes: { _ in
                        LinearKeyframe(-45, duration: 0)
                        LinearKeyframe(0, duration: 0.26, timingCurve: .easeOut)
                    }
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
