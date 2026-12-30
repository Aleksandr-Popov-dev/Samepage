import SwiftUI

struct OtherProfileView: View {
    @EnvironmentObject private var model: OtherProfileViewModel
    @EnvironmentObject private var friends: FriendsViewModel
    @ObservedObject var navigation: TabNavigationViewModel
    let viewer: UUID
    let target: UUID

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let profile = model.profile, profile.id == target {
                HStack(spacing: 16) {
                    AvatarView(url: profile.user.avatarUrl, initials: profile.user.initials)
                    VStack(alignment: .leading, spacing: 6) {
                        if !profile.user.fullName.isEmpty {
                            Text(profile.user.fullName).font(.title2.bold())
                        }
                        Text("@" + profile.user.username).foregroundStyle(.orange)
                    }
                }
                action(profile.relationship)
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .foregroundStyle(.black)
                    .disabled(model.loading || friends.busy)
                Text("Библиотека").font(.title2.bold())
                LibraryShelfView(
                    selected: navigation.section(for: .person(target)), sections: model.sections,
                    loading: model.loading, error: model.error, actionError: nil, performing: nil,
                    select: { navigation.select($0, for: .person(target)) },
                    retry: { Task { await refresh() } },
                    present: { _ in navigation.present(.otherBook) }
                )
            } else if let error = model.error {
                Text(error)
                Button("Повторить") { Task { await refresh() } }
            } else {
                ProgressView("Загрузка…")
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
                Label("Добавить в друзья", systemImage: "person.badge.plus").frame(maxWidth: .infinity)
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
