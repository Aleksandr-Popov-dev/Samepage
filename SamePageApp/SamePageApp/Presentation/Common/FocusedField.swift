import SwiftUI

struct FocusedField<Content: View>: View {
    let icon: String
    let fill: Color
    var capsule = false
    let content: Content
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 11) {
            Image(icon).resizable().frame(width: 19, height: 19)
                .foregroundStyle(focused ? Theme.accent : Theme.muted)
                .accessibilityHidden(true)
            content.focused($focused).font(.system(size: 16)).foregroundStyle(Theme.text)
        }
        .padding(.horizontal, capsule ? 18 : 15).frame(minHeight: 50)
        .background(focused ? Color(red: 48/255, green: 36/255, blue: 30/255) : fill,
                    in: capsule ? AnyShape(Capsule()) : AnyShape(RoundedRectangle(cornerRadius: 15)))
    }
}

#Preview { FocusedField(icon: "v2Mail", fill: Theme.sheet, content: TextField("Email", text: .constant(""))) }
