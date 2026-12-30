import SwiftUI

struct StatusMessage: View {
    let text: String
    var success = false

    var body: some View {
        Label(text, systemImage: success ? "checkmark.circle" : "exclamationmark.circle")
            .font(.system(size: 14))
            .foregroundStyle(success ? Theme.success : Theme.error)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(text)
    }
}

#Preview("Ошибка") { StatusMessage(text: "Нет подключения к интернету.") }
#Preview("Успех") { StatusMessage(text: "Добавлена", success: true) }
