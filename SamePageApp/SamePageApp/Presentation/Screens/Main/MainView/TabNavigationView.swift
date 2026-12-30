import SwiftUI

struct TabNavigationView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @EnvironmentObject private var folder: FolderUploadViewModel
    @EnvironmentObject private var invitations: FriendsViewModel
    @EnvironmentObject private var other: OtherProfileViewModel
    @Environment(\.scenePhase) private var scenePhase
    let root: AccountRoute
    @ObservedObject var viewModel: TabNavigationViewModel

    var body: some View {
        NavigationStack(path: Binding(get: { viewModel.path }, set: viewModel.setPath)) {
            screen(root)
                .navigationDestination(for: AccountRoute.self) { route in
                    screen(route)
                }
        }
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
                    .presentationDetents([.medium, .large])
                } else {
                    AccountSheetView(window: window, viewModel: viewModel)
                }
            }
        }
        .alert("Удалить из друзей?", isPresented: Binding(
            get: { viewModel.confirmsFriendRemoval }, set: viewModel.confirmFriendRemoval
        )) {
            Button("Удалить", role: .destructive) {
                guard case .person(let target) = viewModel.path.last,
                      let viewer = auth.session?.user.id else { return }
                Task { await other.removeFriend(viewer: viewer, target: target, friends: invitations) }
            }
            Button("Отмена", role: .cancel) { viewModel.confirmFriendRemoval(false) }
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
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                switch route {
                case .friends:
                    FriendsView(notifications: false)
                case .notifications:
                    FriendsView(notifications: true)
                case .person(let target):
                    if let viewer = auth.session?.user.id {
                        OtherProfileView(navigation: viewModel, viewer: viewer, target: target)
                            .task(id: target) { await other.refresh(viewer: viewer, target: target) }
                    }
                case .profile:
                    HStack {
                        Text("Профиль").font(.largeTitle.bold()).tracking(-1.15).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button("Выйти", systemImage: "rectangle.portrait.and.arrow.right") {
                            Task { await auth.signOut() }
                        }.roundIcon()
                    }
                    profile
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22).padding(.vertical, 16)
            .padding(.bottom, Theme.panelClearance)
        }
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
        .navigationTitle(isFriend(route) ? "Профиль друга" : route.title)
        .toolbar(route == .profile ? .hidden : .visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                switch route {
                case .friends:
                    NavigationLink(value: AccountRoute.notifications) {
                        Label("Уведомления", systemImage: "bell")
                            .overlay(alignment: .topTrailing) {
                                if invitations.hasNotifications {
                                    Circle().fill(Theme.accent).frame(width: 9, height: 9)
                                }
                            }
                    }
                case .profile:
                    EmptyView()
                case .person:
                    if isFriend(route) {
                        Button("Удалить из друзей", systemImage: "trash") {
                            viewModel.confirmFriendRemoval(true)
                        }
                        .disabled(other.loading || other.performing != nil || invitations.busy)
                    }
                case .notifications:
                    EmptyView()
                }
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
            Text("Библиотека").font(Theme.section)
            Spacer()
            LibraryUploadView(showsResult: false)
            Button("Выгрузить книги из папки", systemImage: "folder") {
                viewModel.present(.folder)
            }
            .labelStyle(.iconOnly)
            .overlay {
                Image(systemName: "arrow.up").font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.accent).offset(y: 2).allowsHitTesting(false).accessibilityHidden(true)
            }
            .foregroundStyle(Theme.accent).font(.system(size: 21, weight: .medium))
            .frame(width: 44, height: 44)
        }
        LibraryView().padding(.top, -16)
        LibraryUploadView(showsResult: true)
    }
}

#if DEBUG
#Preview("Друзья") { MainView.preview(.friends, auth: .signedIn) }
#Preview("Уведомления") { FriendsView.preview(true) }
#Preview("Профиль") { MainView.preview(.profile, auth: .signedIn) }
#endif
