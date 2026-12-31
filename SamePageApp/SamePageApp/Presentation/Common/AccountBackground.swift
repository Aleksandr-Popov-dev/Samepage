import SwiftUI

struct AccountBackground: View {
    var body: some View {
        Color.black.overlay(alignment: .topTrailing) {
            EllipticalGradient(stops: [
                .init(color: Color(red: 187/255, green: 81/255, blue: 15/255), location: 0.05),
                .init(color: Color(red: 135/255, green: 51/255, blue: 7/255), location: 0.29),
                .init(color: Color(red: 79/255, green: 24/255, blue: 6/255), location: 0.48),
                .init(color: Color(red: 37/255, green: 16/255, blue: 4/255), location: 0.58),
                .init(color: .clear, location: 0.72)
            ], center: UnitPoint(x: 0.63, y: 0.49), endRadiusFraction: 0.8)
            .frame(width: 445, height: 565).clipShape(Ellipse())
            .blur(radius: 36).rotationEffect(.degrees(-24)).offset(x: 172, y: -225)
        }
        .overlay {
            GeometryReader { proxy in
                EllipticalGradient(stops: [
                    .init(color: Color(red: 246/255, green: 113/255, blue: 22/255).opacity(61/255), location: 0),
                    .init(color: Color(red: 167/255, green: 53/255, blue: 5/255).opacity(26/255), location: 0.62),
                    .init(color: .clear, location: 1)
                ], center: .center, endRadiusFraction: 0.5)
                .frame(width: 284, height: 850)
                .position(x: proxy.size.width * 1.03, y: proxy.size.height * 0.02)
            }
        }
        .clipped().ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

#Preview { AccountBackground() }
