import SwiftUI

struct TabNavigationView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @EnvironmentObject private var folder: FolderUploadViewModel
    @EnvironmentObject private var invitations: FriendsViewModel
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
                AccountSheetView(window: window, viewModel: viewModel)
            }
        }
        .alert("Удалить из друзей?", isPresented: Binding(
            get: { viewModel.confirmsFriendRemoval }, set: viewModel.confirmFriendRemoval
        )) {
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
                case .profile, .friendProfile, .otherProfile:
                    profile(route)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .padding(.bottom, 76)
        }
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
        .navigationTitle(route.title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                switch route {
                case .friends:
                    NavigationLink(value: AccountRoute.notifications) {
                        Label("Уведомления", systemImage: "bell")
                            .overlay(alignment: .topTrailing) {
                                if invitations.hasNotifications {
                                    Circle().fill(.orange).frame(width: 9, height: 9)
                                }
                            }
                    }
                case .profile:
                    Button("Выйти", systemImage: "rectangle.portrait.and.arrow.right") {
                        Task { await auth.signOut() }
                    }
                case .friendProfile:
                    Button("Удалить из друзей", systemImage: "trash") {
                        viewModel.confirmFriendRemoval(true)
                    }
                case .notifications, .otherProfile:
                    EmptyView()
                }
            }
        }
    }

    private func profile(_ route: AccountRoute) -> some View {
        Group {
            if route == .profile, let user = auth.session?.user {
                ProfileHeaderView(user: user) { viewModel.present(.edit) }
            }
            if route == .friendProfile {
                Button("Порекомендовать", systemImage: "paperplane") {
                    viewModel.present(.chooseBook)
                }
            }
            HStack {
                Text("Библиотека").font(.title2.bold())
                Spacer()
                if route == .profile {
                    LibraryUploadView(showsResult: false)
                    Button("Выгрузить книги из папки", systemImage: "folder") {
                        viewModel.present(.folder)
                    }
                    .labelStyle(.iconOnly)
                    .tint(.orange)
                }
            }
            if route == .profile {
                LibraryView()
                LibraryUploadView(showsResult: true)
            } else {
                Picker("Библиотека", selection: Binding(
                    get: { viewModel.section(for: route) },
                    set: { viewModel.select($0, for: route) }
                )) {
                    ForEach(LibrarySection.allCases, id: \.self) { section in
                        Text(section.rawValue).tag(section)
                    }
                }
                .pickerStyle(.segmented)
                Button("Меню книги", systemImage: "book") { viewModel.present(.otherBook) }
            }
        }
    }
}

#if DEBUG
#Preview("Друзья") { MainView.preview(.friends, auth: .signedIn) }
#Preview("Уведомления") { FriendsView.preview(true) }
#Preview("Профиль друга") { TabNavigationView(root: .friendProfile, viewModel: TabNavigationViewModel()) }
#Preview("Чужой профиль") { TabNavigationView(root: .otherProfile, viewModel: TabNavigationViewModel()) }
#Preview("Профиль") { MainView.preview(.profile, auth: .signedIn) }
#endif
