import SwiftUI

extension EnvironmentValues {
    @Entry var leavingBookDetails: Binding<Bool> = .constant(false)
}

struct ReadBookButton: View {
    @Environment(\.leavingBookDetails) private var leaving
    @Environment(\.accessibilityReduceMotion) private var reduced
    let action: () -> Void

    var body: some View {
        Button {
            guard !reduced else { action(); return }
            withAnimation(.easeOut(duration: 0.36)) {
                leaving.wrappedValue = true
            } completion: {
                action()
                leaving.wrappedValue = false
            }
        } label: {
            Label { Text("Читать") } icon: { Image("v2Book").resizable().frame(width: 21, height: 21) }
        }
        .labelStyle(BookActionStyle(primary: true))
    }
}

#Preview { ReadBookButton {}.buttonStyle(DetailButtonStyle()) }
