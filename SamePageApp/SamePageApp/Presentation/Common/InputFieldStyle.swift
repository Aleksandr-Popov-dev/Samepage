import SwiftUI

struct InputFieldStyle: TextFieldStyle {
    let icon: String
    var fill: Color = Theme.sheet.opacity(0.93)
    var capsule = false

    func _body(configuration: TextField<Self._Label>) -> some View {
        FocusedField(icon: icon, fill: fill, capsule: capsule, content: configuration)
    }
}

#Preview { TextField("Email", text: .constant("")).textFieldStyle(InputFieldStyle(icon: "v2Mail")) }
