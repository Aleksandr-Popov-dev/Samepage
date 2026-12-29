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
                        Text(tab.rawValue).font(.caption)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(selected ? Color.black : Color.white)
                    .background(selected ? Color.orange : Color.clear, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .frame(maxWidth: 320)
        .background(.regularMaterial, in: Capsule())
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }
}

#Preview("Вкладки") {
    MainTabBarView(viewModel: MainViewModel()).preferredColorScheme(.dark)
}
