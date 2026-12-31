import SwiftUI

struct InputFieldStyle: TextFieldStyle {
    let icon: String
    var fill: Color = Theme.sheet.opacity(0.93)

    func _body(configuration: TextField<Self._Label>) -> some View {
        FocusedField(icon: icon, fill: fill, content: configuration)
    }
}

#Preview { TextField("Email", text: .constant("")).textFieldStyle(InputFieldStyle(icon: "v2Mail")) }
