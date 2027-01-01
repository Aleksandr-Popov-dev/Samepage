import SwiftUI

struct ProfileOverlayView<Content: View>: View {
    let title: String
    let close: () -> Void
    @ViewBuilder let content: () -> Content
    @ScaledMetric private var heading = 26.0

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Text(title)
                    .font(.system(size: heading, weight: .bold))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                content()
            }
            .frame(maxWidth: 360)
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.hidden)
        .padding(.vertical, 54)
        .overlay(alignment: .topTrailing) {
            Button(action: close) {
                Image("v2Close").resizable().frame(width: 21, height: 21)
            }
            .roundIcon()
            .accessibilityLabel("Закрыть")
            .padding(.top, 10)
            .padding(.trailing, 22)
        }
        .background(Color(red: 8/255, green: 6/255, blue: 4/255).opacity(166/255).ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }
}

#Preview {
    ProfileOverlayView(title: "Редактировать профиль", close: {}) {
        TextField("Полное имя", text: .constant(""))
    }
}
