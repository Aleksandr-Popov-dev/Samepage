import SwiftUI

struct MainTabBarView: View {
    @ObservedObject var viewModel: MainViewModel
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var indicator

    var body: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases, id: \.self) { tab in
                let selected = viewModel.selected == tab
                let animateIcon = selected && !reduced
                Button { viewModel.select(tab) } label: {
                    VStack(spacing: 3) {
                        Image(tab.icon + (selected ? "Selected" : ""))
                            .resizable().frame(width: 25, height: 25)
                            .keyframeAnimator(initialValue: 1.0, trigger: selected) { icon, value in
                                icon.scaleEffect(animateIcon ? value : 1)
                            } keyframes: { _ in
                                LinearKeyframe(0.85, duration: 0)
                                CubicKeyframe(1.13, duration: 0.15)
                                CubicKeyframe(1, duration: 0.15)
                            }
                        Text(tab.rawValue).font(.system(size: 11, weight: .medium)).tracking(-0.14)
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .foregroundStyle(selected ? .black : Color(red: 193/255, green: 192/255, blue: 196/255))
                    .background {
                        if selected {
                            Capsule().fill(Theme.accent).matchedGeometryEffect(id: "selection", in: indicator)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(reduced ? nil : .timingCurve(0.22, 0.75, 0.22, 1, duration: 0.3), value: viewModel.selected)
        .padding(5).frame(maxWidth: 332)
        .background(Color(red: 28/255, green: 28/255, blue: 30/255).opacity(232/255), in: Capsule())
        .background(.ultraThinMaterial, in: Capsule())
        .shadow(color: .black.opacity(119/255), radius: 13, y: 6)
        .padding(.horizontal, 12)
    }
}

#Preview("Вкладки") {
    MainTabBarView(viewModel: MainViewModel()).preferredColorScheme(.dark)
}
