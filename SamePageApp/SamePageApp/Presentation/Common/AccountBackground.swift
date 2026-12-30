import SwiftUI

struct AccountBackground: View {
    var body: some View {
        Color.black.overlay(alignment: .topTrailing) {
            Circle().fill(RadialGradient(
                colors: [Color(red: 0.73, green: 0.32, blue: 0.06),
                         Color(red: 0.51, green: 0.19, blue: 0.03),
                         Color(red: 0.28, green: 0.085, blue: 0.02), .clear],
                center: .center, startRadius: 16, endRadius: 226
            ))
            .frame(width: 460, height: 460)
            .scaleEffect(y: 1.4)
            .rotationEffect(.degrees(-24))
            .blur(radius: 36)
            .offset(x: 224, y: -186)
        }
        .overlay(alignment: .topTrailing) {
            EllipticalGradient(colors: [Theme.accent.opacity(0.23), .clear], center: .center, endRadiusFraction: 0.5)
                .frame(width: 284, height: 850).offset(x: 152, y: -405)
        }
        .clipped().ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

#Preview { AccountBackground() }
