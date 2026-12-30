import SwiftUI

struct InputFieldStyle: TextFieldStyle {
    let icon: String
    var fill: Color = Theme.sheet.opacity(0.93)
    @FocusState private var focused: Bool

    func _body(configuration: TextField<Self._Label>) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon).foregroundStyle(focused ? Theme.accent : Theme.muted)
                .frame(width: 19).accessibilityHidden(true)
            configuration.focused($focused).font(.system(size: 16)).foregroundStyle(Theme.text)
        }
        .padding(.horizontal, 15).frame(minHeight: 50)
        .background(focused ? Color(red: 0.19, green: 0.14, blue: 0.12) : fill,
                    in: RoundedRectangle(cornerRadius: 15))
    }
}

#Preview { TextField("Email", text: .constant("")).textFieldStyle(InputFieldStyle(icon: "envelope")) }
