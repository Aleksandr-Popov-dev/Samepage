import SwiftUI

struct AccountTabsView: View {
    let selected: MainTab
    @StateObject private var friends = TabNavigationViewModel()
    @StateObject private var profile = TabNavigationViewModel()

    var body: some View {
        switch selected {
        case .book:
            EmptyView()
        case .catalog:
            Text("Каталог").font(.largeTitle.bold())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AccountBackground())
        case .friends:
            TabNavigationView(root: .friends, viewModel: friends)
        case .profile:
            TabNavigationView(root: .profile, viewModel: profile)
        }
    }
}

#if DEBUG
#Preview("Друзья") { MainView.preview(.friends, auth: .signedIn) }
#Preview("Профиль") {
    AccountTabsView(selected: .profile)
        .environmentObject(AuthPreview.signedIn.makeViewModel())
        .environmentObject(AppDependencies().makeLibraryUploadViewModel())
        .environmentObject(AppDependencies().makeFolderUploadViewModel())
        .environmentObject(AppDependencies().makeOtherProfileViewModel())
        .environmentObject(AppDependencies().makeFriendsViewModel())
        .environmentObject(AppDependencies().makeLibraryViewModel())
}
#endif
