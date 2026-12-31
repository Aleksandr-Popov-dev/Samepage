import SwiftUI

struct OtherProfileView: View {
    @EnvironmentObject private var model: OtherProfileViewModel
    @EnvironmentObject private var friends: FriendsViewModel
    @EnvironmentObject private var reader: BookViewModel
    @EnvironmentObject private var main: MainViewModel
    @EnvironmentObject private var library: LibraryViewModel
    @ObservedObject var navigation: TabNavigationViewModel
    let viewer: UUID
    let target: UUID

    @State private var origin: CoverOrigin?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let profile = model.profile, profile.id == target {
                HStack(spacing: 16) {
                    AvatarView(url: profile.user.avatarUrl, initials: profile.user.initials, size: 74)
                    VStack(alignment: .leading, spacing: 6) {
                        if !profile.user.fullName.isEmpty {
                            Text(profile.user.fullName).font(.system(size: 21, weight: .bold))
                        }
                        Text("@" + profile.user.username).font(.system(size: 15)).foregroundStyle(Theme.peach)
                    }
                }
                action(profile.relationship)
                    .buttonStyle(ActionButtonStyle(wide: true))
                    .fontWeight(.bold)
                    .padding(.bottom, 12)
                    .disabled(model.loading || friends.busy || model.performing != nil)
                Text("Библиотека").font(Theme.section)
                if let feedback = model.feedback { StatusMessage(text: feedback, success: true) }
                LibraryShelfView(
                    selected: navigation.section(for: .person(target)), sections: model.sections,
                    loading: model.loading, error: model.error, actionError: model.actionError, performing: model.performing,
                    select: { navigation.select($0, for: .person(target)) },
                    retry: { Task { await refresh() } },
                    present: model.present, origin: $origin
                )
            } else if let error = model.error {
                StatusMessage(text: error)
                Button("Повторить") { Task { await refresh() } }.buttonStyle(ActionButtonStyle(primary: false))
            } else {
                ProgressView("Загрузка…")
            }
        }
        .bookPresentation(item: Binding(get: { model.menu }, set: model.present), origin: $origin) { item in
            SharedBookMenuView(item: item) { status in
                Task { await model.take(status, reader: reader, main: main, library: library) }
            }
        }
    }

    @ViewBuilder private func action(_ relationship: FriendProfile.Relationship) -> some View {
        switch relationship {
        case .friend:
            Button { navigation.present(.chooseBook) } label: {
                Label("Порекомендовать", systemImage: "paperplane").frame(maxWidth: .infinity)
            }
        case .outgoing:
            Button {} label: {
                Label("Запрос отправлен", systemImage: "checkmark").frame(maxWidth: .infinity)
            }.disabled(true)
        case .incoming, .none:
            Button {
                Task { await model.invite(viewer: viewer, friends: friends) }
            } label: {
                Label { Text("Добавить в друзья") } icon: { Image("v2AddUser").resizable().frame(width: 21, height: 21) }.frame(maxWidth: .infinity)
            }
        }
    }

    private func refresh() async {
        await model.refresh(viewer: viewer, target: target)
    }

    #if DEBUG
    static func preview(_ relationship: FriendProfile.Relationship?, error: String? = nil) -> some View {
        let dependencies = AppDependencies()
        let model = dependencies.makeOtherProfileViewModel()
        let user = PublicUser(id: UUID(), username: "reader", fullName: "Иван", avatarUrl: nil)
        model.preview(relationship.map {
            FriendProfile(user: user, relationship: $0, currentBook: $0 == .friend
                ? .init(title: "Война и мир", author: "Лев Толстой", progress: 0.42) : nil)
        }, error: error)
        return OtherProfileView(navigation: TabNavigationViewModel(), viewer: UUID(), target: user.id)
            .environmentObject(model)
            .environmentObject(dependencies.makeFriendsViewModel())
    }
    #endif
}

#if DEBUG
#Preview("Друг") { OtherProfileView.preview(.friend) }
#Preview("Профиль") { OtherProfileView.preview(FriendProfile.Relationship.none) }
#Preview("Исходящее") { OtherProfileView.preview(.outgoing) }
#Preview("Входящее") { OtherProfileView.preview(.incoming) }
#Preview("Загрузка") { OtherProfileView.preview(nil) }
#Preview("Ошибка") { OtherProfileView.preview(nil, error: "Нет подключения к интернету.") }
#endif
