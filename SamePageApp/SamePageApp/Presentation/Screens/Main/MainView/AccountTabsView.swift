import SwiftUI

struct AccountTabsView: View {
    @EnvironmentObject private var catalog: CatalogViewModel
    let selected: MainTab
    @StateObject private var friends = TabNavigationViewModel()
    @StateObject private var profile = TabNavigationViewModel()

    var body: some View {
        ZStack {
            CatalogView(model: catalog, active: selected == .catalog)
                .opacity(selected == .catalog ? 1 : 0)
                .allowsHitTesting(selected == .catalog)
                .accessibilityHidden(selected != .catalog)
            switch selected {
            case .book, .catalog:
                EmptyView()
            case .friends:
                TabNavigationView(root: .friends, viewModel: friends)
            case .profile:
                TabNavigationView(root: .profile, viewModel: profile)
            }
        }
    }
}

#if DEBUG
#Preview("Друзья") { MainView.preview(.friends, auth: .signedIn) }
#Preview("Профиль") {
    AccountTabsView(selected: .profile)
        .environmentObject(MainViewModel())
        .environmentObject(AppDependencies().makeCatalogViewModel())
        .environmentObject(AuthPreview.signedIn.makeViewModel())
        .environmentObject(AppDependencies().makeLibraryUploadViewModel())
        .environmentObject(AppDependencies().makeFolderUploadViewModel())
        .environmentObject(AppDependencies().makeOtherProfileViewModel())
        .environmentObject(AppDependencies().makeFriendsViewModel())
        .environmentObject(AppDependencies().makeLibraryViewModel())
}
#endif
