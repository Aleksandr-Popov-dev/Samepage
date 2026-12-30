import SwiftUI

struct FriendsView: View {
    @EnvironmentObject private var model: FriendsViewModel
    let notifications: Bool

    var body: some View {
        if model.loading {
            ProgressView(model.loaded ? "Обновление…" : "Загрузка…")
        }
        if let message = model.error ?? (notifications ? nil : model.directoryError) {
            Text(message)
            Button("Повторить") { Task { await model.refresh() } }
        }
        if notifications {
            invitations
        } else {
            directory
        }
    }

    private var directory: some View {
        LazyVStack(spacing: 16) {
            ForEach(model.users) { user in
                HStack {
                    NavigationLink(value: model.friends.contains(user.id) ? AccountRoute.friendProfile : .otherProfile) {
                        identity(user)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    if model.sent(to: user) {
                        Text("Запрос отправлен").foregroundStyle(.secondary)
                    } else if model.friends.contains(user.id) == false {
                        Button("Добавить в друзья", systemImage: "plus.circle.fill") {
                            Task { await model.invite(user) }
                        }
                        .labelStyle(.iconOnly)
                        .font(.title)
                        .tint(.orange)
                        .accessibilityIdentifier("invite-" + user.username)
                        .disabled(model.busy || model.loading)
                    }
                }
            }
            if model.loaded && model.users.isEmpty && model.directoryError == nil {
                ContentUnavailableView("Пока нет друзей", systemImage: "person.2",
                                       description: Text("Найдите друзей по имени или username."))
            }
        }
    }

    @ViewBuilder private var invitations: some View {
        if model.hasNotifications || model.outgoing.isEmpty == false {
            Text("Приглашения в друзья").font(.headline)
            ForEach(model.incoming) { item in
                HStack {
                    identity(item.sender)
                    Spacer()
                    Button("Принять", systemImage: "checkmark") {
                        Task { await model.answer(item, accept: true) }
                    }
                    .tint(.orange)
                    .frame(minWidth: 44, minHeight: 44)
                    Button("Отклонить", systemImage: "xmark") {
                        Task { await model.answer(item, accept: false) }
                    }
                    .tint(.gray)
                    .frame(minWidth: 44, minHeight: 44)
                }
                .labelStyle(.iconOnly)
                .disabled(model.busy || model.loading)
            }
            ForEach(model.outgoing) { item in
                HStack {
                    identity(item.receiver)
                    Spacer()
                    Text("Ждёт ответа").foregroundStyle(.secondary)
                }
            }
        } else if model.loaded && model.error == nil {
            Text("Нет уведомлений")
        }
    }

    private func identity(_ user: PublicUser) -> some View {
        HStack {
            AvatarView(url: user.avatarUrl, initials: user.initials)
                .scaleEffect(0.57)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading) {
                Text(user.name)
                if notifications { Text("@"+user.username).foregroundStyle(.secondary) }
            }
        }
    }
}

#if DEBUG
extension FriendsView {
    static func preview(
        _ notifications: Bool, loading: Bool = false, empty: Bool = false, error: String? = nil
    ) -> some View {
        let model = AppDependencies().makeFriendsViewModel()
        model.preview(loading: loading, empty: empty, error: error)
        return VStack { FriendsView(notifications: notifications) }.environmentObject(model)
    }
}

#Preview("Друзья") { FriendsView.preview(false) }
#Preview("Приглашения") { FriendsView.preview(true) }
#Preview("Нет уведомлений") { FriendsView.preview(true, empty: true) }
#Preview("Нет друзей") { FriendsView.preview(false, empty: true) }
#Preview("Загрузка") { FriendsView.preview(true, loading: true) }
#Preview("Ошибка") { FriendsView.preview(false, error: "Нет подключения к интернету.") }
#endif
