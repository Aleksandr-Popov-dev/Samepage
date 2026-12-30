import SwiftUI

struct MainTabBarView: View {
    @ObservedObject var viewModel: MainViewModel

    var body: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases, id: \.self) { tab in
                let selected = viewModel.selected == tab
                Button {
                    viewModel.select(tab)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 22, weight: selected ? .semibold : .regular))
                        Text(tab.rawValue).font(.system(size: 11, weight: .medium))
                    }
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .foregroundStyle(selected ? Color.black : Color(white: 0.76))
                    .background(selected ? Theme.accent : Color.clear, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(5)
        .frame(maxWidth: 332)
        .background(Color(white: 0.11).opacity(0.9), in: Capsule())
        .background(.ultraThinMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.42), radius: 13, y: 6)
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }
}

#Preview("Вкладки") {
    MainTabBarView(viewModel: MainViewModel()).preferredColorScheme(.dark)
}
