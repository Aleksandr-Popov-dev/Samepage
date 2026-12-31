import SwiftUI

struct StatusMessage: View {
    let text: String
    var success = false

    var body: some View {
        HStack(spacing: 9) {
            Image(success ? "v2Success" : "v2Alert").resizable().frame(width: 18, height: 18)
            Text(text).lineSpacing(2)
        }
            .padding(.vertical, 12)
            .font(.system(size: 14))
            .foregroundStyle(success ? Theme.success : Theme.error)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(text)
    }
}

#Preview("Ошибка") { StatusMessage(text: "Нет подключения к интернету.") }
#Preview("Успех") { StatusMessage(text: "Добавлена", success: true) }
