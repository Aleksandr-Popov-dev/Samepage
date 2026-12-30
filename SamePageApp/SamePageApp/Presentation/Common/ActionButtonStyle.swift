import SwiftUI

struct ActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var primary = true
    var wide = false
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 14 : wide ? 17 : 15, weight: .semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(primary ? Color.black : Theme.text)
            .padding(.horizontal, compact ? 10 : 18)
            .padding(.vertical, 8)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: compact ? 44 : wide ? 54 : 46)
            .background(primary ? Theme.accent : Color.white.opacity(0.07), in: Capsule())
            .contentShape(Capsule())
            .opacity(enabled ? (configuration.isPressed ? 0.68 : 1) : 0.55)
    }
}

#Preview {
    VStack {
        Button("Войти") {}.buttonStyle(ActionButtonStyle(wide: true))
        Button("Повторить") {}.buttonStyle(ActionButtonStyle(primary: false))
    }.padding().background(.black)
}
