import SwiftUI

struct RemovalConfirmation: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var visible = false
    @State private var closing = false
    let title: String
    let message: String?
    let finish: (Bool) -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(visible ? 0.6 : 0).ignoresSafeArea()
                .animation(reduced ? nil : .linear(duration: visible ? 0.175 : 0.19), value: visible)
                .onTapGesture { close(false) }
            ScrollView {
                VStack(spacing: 10) {
                    Text(title).font(.system(size: 20, weight: .bold)).accessibilityAddTraits(.isHeader)
                    if let message { Text(message).foregroundStyle(Theme.muted) }
                    HStack(spacing: 10) {
                        Button("Отмена") { close(false) }
                            .frame(maxWidth: .infinity, minHeight: 46).background(.white.opacity(0.07), in: Capsule())
                        Button("Удалить", role: .destructive) { close(true) }
                            .accessibilityIdentifier("confirm-removal")
                            .foregroundStyle(Theme.error)
                            .frame(maxWidth: .infinity, minHeight: 46).background(Theme.error.opacity(0.13), in: Capsule())
                    }
                    .buttonStyle(.plain).font(.system(size: 15, weight: .semibold)).padding(.top, 10)
                }
                .multilineTextAlignment(.center).foregroundStyle(Theme.text)
                .padding(20).padding(.top, 4)
                .background(Color(red: 34/255, green: 34/255, blue: 36/255), in: .rect(cornerRadius: 26))
                .frame(maxWidth: 308)
                .opacity(visible ? 1 : 0).scaleEffect(reduced || visible ? 1 : 0.9)
                .animation(reduced ? nil : .easeInOut(duration: visible ? 0.3 : 0.185), value: visible)
            }
            .fixedSize(horizontal: false, vertical: true).scrollBounceBehavior(.basedOnSize)
        }
        .onAppear { visible = true }
        .accessibilityAction(.escape) { close(false) }
        .presentationBackground(.clear)
    }

    private func close(_ remove: Bool) {
        guard !closing else { return }
        closing = true
        visible = false
        Task {
            if !reduced { try? await Task.sleep(for: .milliseconds(190)) }
            finish(remove)
        }
    }
}

extension View {
    func confirmRemoval(_ title: String, message: String? = nil, presented: Binding<Bool>,
                        remove: @escaping () -> Void) -> some View {
        background {
            Color.clear.fullScreenCover(isPresented: presented) {
                RemovalConfirmation(title: title, message: message) { confirmed in
                    presented.wrappedValue = false
                    if confirmed { remove() }
                }
            }
            .transaction { $0.disablesAnimations = true }
        }
    }
}

#Preview("Друг") { RemovalConfirmation(title: "Удалить из друзей?", message: nil) { _ in } }
#Preview("Книга") {
    RemovalConfirmation(title: "Удалить книгу из библиотеки?", message: "Прогресс чтения сбросится.") { _ in }
}
