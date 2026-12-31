import SwiftUI

struct TabNavigationView: View {
    @EnvironmentObject private var library: LibraryViewModel
    @EnvironmentObject private var auth: AuthViewModel
    @EnvironmentObject private var folder: FolderUploadViewModel
    @EnvironmentObject private var invitations: FriendsViewModel
    @EnvironmentObject private var other: OtherProfileViewModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var width: CGFloat = 0
    let root: AccountRoute
    @ObservedObject var viewModel: TabNavigationViewModel

    var body: some View {
        let route = viewModel.path.last ?? root
        ZStack {
            screen(route)
                .id(route)
                .modifier(ScreenEntrance(value: route,
                                         distance: width * (viewModel.entering ? 0.65 : -0.22),
                                         duration: 0.33))
                .accessibilityAction(.escape) { if route != root { viewModel.goBack() } }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .sheet(item: Binding(get: { viewModel.sheet }, set: viewModel.present)) { window in
            if window == .edit, let user = auth.session?.user {
                EditProfileView(user: user, save: auth.saveProfile)
            } else if window == .folder {
                FolderUploadView().task { await folder.open() }
            } else {
                if window == .chooseBook, let user = other.profile?.user {
                    NavigationStack {
                        RecommendationView(choice: .bookFor(user)) { viewModel.present(nil) }
                    }
                    .presentationDetents([.fraction(0.83)])
                } else {
                    AccountSheetView(window: window, viewModel: viewModel)
                }
            }
        }
        .confirmRemoval("Удалить из друзей?", presented: Binding(
            get: { viewModel.confirmsFriendRemoval }, set: viewModel.confirmFriendRemoval
        )) {
            guard case .person(let target) = viewModel.path.last,
                  let viewer = auth.session?.user.id else { return }
            Task { await other.removeFriend(viewer: viewer, target: target, friends: invitations) }
        }
    }

    // MARK: - Screens

    @ViewBuilder
    private func screen(_ route: AccountRoute) -> some View {
        if route == .friends || route == .notifications {
            let active = scenePhase == .active && (viewModel.path.last ?? root) == route
            scrollContent(route)
                .scrollBounceBehavior(.always, axes: .vertical)
                .refreshable {
                    await invitations.refresh()
                }
                .task(id: active) {
                    if active { await invitations.observe() }
                }
        } else {
            scrollContent(route)
        }
    }

    private func scrollContent(_ route: AccountRoute) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header(route)
                    switch route {
                    case .friends:
                        FriendsView(notifications: false, open: viewModel.open)
                    case .notifications:
                        FriendsView(notifications: true)
                    case .person(let target):
                        if let viewer = auth.session?.user.id {
                            OtherProfileView(navigation: viewModel, viewer: viewer, target: target)
                                .task(id: target) { await other.refresh(viewer: viewer, target: target) }
                        }
                    case .profile:
                        profile
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22).padding(.vertical, 16)
                .padding(.bottom, Theme.panelClearance + 2)
                .frame(maxWidth: 600).frame(maxWidth: .infinity)
            }
            .modifier(ListFade())
            .scrollDismissesKeyboard(.interactively)
            .background(AccountBackground())
            .toolbarBackground(.hidden, for: .navigationBar)
            .scrollPosition(Binding(
                get: { viewModel.position(for: route) },
                set: { viewModel.setPosition($0, for: route) }
            ))
            .onAppear { viewModel.restorePosition(for: route) }
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top
            } action: { _, offset in
                viewModel.rememberOffset(offset, for: route)
            }
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: library.returnTo) { _, target in
                if route == .profile, let target { proxy.scrollTo(target) }
            }
        }
    }

    private func header(_ route: AccountRoute) -> some View {
        HStack(spacing: 14) {
            if route != root {
                Button {
                    viewModel.goBack()
                } label: {
                    Image("v2Next").resizable().frame(width: 21, height: 21).rotationEffect(.degrees(180))
                }.roundIcon().accessibilityLabel("Назад")
            }
            Text(isFriend(route) ? "Профиль друга" : route.title)
                .font(.system(size: route == root ? 34 : 28, weight: .bold)).tracking(-1.15)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            switch route {
            case .friends:
                Button { viewModel.open(.notifications) } label: {
                    Image("v2Bell").resizable().frame(width: 21, height: 21).roundIcon()
                        .overlay(alignment: .topTrailing) {
                            if invitations.hasNotifications {
                                Circle().fill(Theme.accent).frame(width: 8, height: 8).padding(5)
                            }
                        }
                }
                .accessibilityLabel("Уведомления")
                .accessibilityValue(invitations.hasNotifications ? "Есть новые уведомления" : "")
            case .profile:
                Button {
                    Task { await auth.signOut() }
                } label: {
                    Image("v2Exit").resizable().frame(width: 21, height: 21)
                }.roundIcon().accessibilityLabel("Выйти")
            case .person:
                if isFriend(route) {
                    Button("Удалить из друзей", systemImage: "trash") {
                        viewModel.confirmFriendRemoval(true)
                    }
                    .labelStyle(.iconOnly).foregroundStyle(Theme.error)
                    .font(.system(size: 21)).frame(width: 44, height: 44)
                    .disabled(other.loading || other.performing != nil || invitations.busy)
                }
            case .notifications:
                EmptyView()
            }
        }
    }

    private func isFriend(_ route: AccountRoute) -> Bool {
        guard case .person(let id) = route else { return false }
        return other.profile?.id == id && other.profile?.relationship == .friend
    }

    @ViewBuilder private var profile: some View {
        if let user = auth.session?.user {
            ProfileHeaderView(user: user) { viewModel.present(.edit) }
        }
        HStack {
            Text("Моя библиотека").font(Theme.section)
            Spacer()
            LibraryUploadView(showsResult: false)
            Button { viewModel.present(.folder) } label: {
                Image("v2Folders").resizable().frame(width: 23, height: 23)
                    .foregroundStyle(Theme.accent).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Выгрузить книги из папки")
        }
        LibraryView().padding(.top, -5)
        LibraryUploadView(showsResult: true)
    }
}

#if DEBUG
#Preview("Друзья") { MainView.preview(.friends, auth: .signedIn) }
#Preview("Уведомления") { FriendsView.preview(true) }
#Preview("Профиль") { MainView.preview(.profile, auth: .signedIn) }
#endif
