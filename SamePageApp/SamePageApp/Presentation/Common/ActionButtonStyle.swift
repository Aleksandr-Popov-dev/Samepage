import SwiftUI

struct ActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    var primary = true
    var wide = false
    var compact = false
    var overlay = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(overlay ? .callout.weight(.semibold) : .system(size: compact ? 14 : wide ? 17 : 15, weight: .semibold))
            .tracking(-0.25)
            .multilineTextAlignment(.center)
            .foregroundStyle(primary ? Color.black : Theme.text)
            .padding(.horizontal, compact ? 10 : 18)
            .padding(.vertical, 8)
            .frame(maxWidth: wide || overlay ? .infinity : nil, minHeight: overlay ? 48 : compact ? 44 : wide ? 54 : 46)
            .background(primary ? Theme.accent : Color.white.opacity(16/255), in: Capsule())
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduced ? 0.97 : 1)
            .animation(reduced ? nil : .easeInOut(duration: 0.14), value: configuration.isPressed)
            .opacity(enabled ? (configuration.isPressed ? 0.68 : 1) : 0.55)
            .animation(reduced ? nil : .easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

#Preview {
    VStack {
        Button("Войти") {}.buttonStyle(ActionButtonStyle(wide: true))
        Button("Повторить") {}.buttonStyle(ActionButtonStyle(primary: false))
    }.padding().background(.black)
}
