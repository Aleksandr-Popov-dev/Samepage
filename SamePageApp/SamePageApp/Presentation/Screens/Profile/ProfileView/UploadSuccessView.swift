import SwiftUI

struct UploadSuccessView: View {
    let reduced: Bool
    @State private var revealed = false

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().fill(Theme.success.opacity(0.16))
                Image("v2Check").resizable().frame(width: 38, height: 38).foregroundStyle(Theme.success)
            }
            .frame(width: 76, height: 76)
            .scaleEffect(reduced || revealed ? 1 : 0.6)
            .opacity(reduced || revealed ? 1 : 0)
            .accessibilityHidden(true)
            Text("Все книги выгружены").font(.system(size: 19, weight: .semibold)).foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 8/255, green: 6/255, blue: 4/255).opacity(166/255).ignoresSafeArea())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isModal)
        .onAppear {
            withAnimation(reduced ? nil : .spring(duration: 0.4, bounce: 0.28)) { revealed = true }
        }
    }
}

#Preview("Успех") { UploadSuccessView(reduced: false) }
#Preview("Без движения") { UploadSuccessView(reduced: true) }
