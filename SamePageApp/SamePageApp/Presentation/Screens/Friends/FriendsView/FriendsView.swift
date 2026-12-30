import SwiftUI

struct FriendsView: View {
    @EnvironmentObject private var model: FriendsViewModel
    @EnvironmentObject private var reader: BookViewModel
    @EnvironmentObject private var main: MainViewModel
    @EnvironmentObject private var library: LibraryViewModel
    let notifications: Bool

    var body: some View {
        if !notifications { searchField }
        if model.loading || (!notifications && model.searching) {
            ProgressView(model.loaded ? "Обновление…" : "Загрузка…")
        }
        if let message = model.error ?? (notifications ? nil : model.searchError) {
            StatusMessage(text: message)
            Button("Повторить") { Task { await model.refresh() } }
                .buttonStyle(ActionButtonStyle(primary: false))
        }
        if notifications {
            if let error = model.recommendationError { Text(error) }
            if !model.recommendations.isEmpty {
                Text("Рекомендации").font(.headline)
                ForEach(model.recommendations) { item in
                    card(item).disabled(model.busy || model.loading)
                }
            }
            invitations
        } else {
            directory
        }
    }

    private var searchField: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
            TextField("Поиск по имени или username", text: Binding(
                get: { model.query }, set: model.setQuery
            ))
            .keyboardType(.asciiCapable)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            if !model.query.isEmpty {
                Button("Очистить", systemImage: "xmark.circle.fill") { model.setQuery("") }
                    .labelStyle(.iconOnly)
            }
        }
        .font(.system(size: 16)).frame(minHeight: 44).padding(.horizontal, 17)
        .background(Color(white: 0.14).opacity(0.8), in: Capsule())
    }

    private var directory: some View {
        LazyVStack(spacing: 28) {
            ForEach(model.users) { profile in
                let user = profile.user
                HStack(spacing: 13) {
                    NavigationLink(value: AccountRoute.person(user.id)) {
                        HStack(spacing: 13) {
                            identity(user, reading: profile.currentBook, friend: profile.relationship == .friend)
                            Spacer(minLength: 0)
                            if profile.relationship == .friend {
                                ReadingRing(progress: profile.currentBook?.progress)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if profile.relationship != .friend {
                        if profile.relationship == .outgoing || model.sent(to: user) {
                            Text("Запрос отправлен").font(.footnote).foregroundStyle(Theme.peach)
                        } else {
                            Button {
                                Task { await model.invite(user) }
                            } label: {
                                Image(systemName: "plus").font(.system(size: 20, weight: .bold))
                                    .foregroundStyle(.black).frame(width: 40, height: 40)
                                    .background(Theme.accent, in: Circle())
                            }
                            .accessibilityLabel("Добавить в друзья")
                            .accessibilityIdentifier("invite-" + user.username)
                            .disabled(model.busy || model.loading)
                        }
                    }
                }
            }
            if model.users.isEmpty && !model.searching && model.searchError == nil && model.error == nil {
                if model.hasQuery {
                    Text("Никого не найдено").foregroundStyle(Theme.muted).padding(.vertical, 48)
                } else if model.loaded {
                    VStack(spacing: 12) {
                        Image(systemName: "person.2").font(.system(size: 32)).foregroundStyle(Theme.accent)
                            .frame(width: 72, height: 72)
                            .background(Theme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 27))
                        Text("Пока нет друзей").font(Theme.section)
                        Text("Найдите друзей по имени или username.").foregroundStyle(Theme.muted)
                    }.multilineTextAlignment(.center).padding(.vertical, 48)
                }
            }
        }
    }

    @ViewBuilder private var invitations: some View {
        if !model.incoming.isEmpty || model.outgoing.isEmpty == false {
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
        } else if model.recommendations.isEmpty && model.loaded && !model.loading && model.error == nil {
            Text("Нет уведомлений")
        }
    }

    private func card(_ item: IncomingRecommendation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                AvatarView(url: item.sender.avatarUrl, initials: item.sender.initials)
                    .scaleEffect(0.42).frame(width: 36, height: 36)
                Text(item.sender.name + " советует")
                Spacer()
                Button("Отклонить", systemImage: "xmark") { answer(item, .reject) }
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
            }
            Text(item.book.title).font(.title2.bold())
            Text(item.book.author).foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack { actions(item) }.fixedSize()
                VStack { actions(item) }
            }
            .font(.subheadline)
        }
        .padding()
        .foregroundStyle(.white)
        .background(Color(red: 0.19, green: 0.15, blue: 0.13), in: RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder private func actions(_ item: IncomingRecommendation) -> some View {
        Button("Начать читать", systemImage: "book") { answer(item, .start) }
            .buttonStyle(.borderedProminent).tint(.orange)
        Button("Отложить", systemImage: "clock") { answer(item, .postpone) }
            .buttonStyle(.borderedProminent).tint(.black.opacity(0.45))
    }

    private func answer(_ item: IncomingRecommendation, _ action: RecommendationAction) {
        Task { await model.answer(item, action: action, reader: reader, main: main, library: library) }
    }

    private func identity(
        _ user: PublicUser, reading: FriendProfile.Reading? = nil, friend: Bool = false
    ) -> some View {
        HStack(spacing: 13) {
            AvatarView(url: user.avatarUrl, initials: user.initials, size: notifications ? 48 : 54)
            VStack(alignment: .leading, spacing: 5) {
                Text(user.name).font(.system(size: 17, weight: .semibold))
                if friend {
                    Text(reading?.caption ?? "Сейчас ничего не читает")
                        .font(.system(size: 14)).foregroundStyle(Theme.muted).lineLimit(2)
                }
                if notifications { Text("@"+user.username).foregroundStyle(.secondary) }
            }
        }.multilineTextAlignment(.leading)
    }
}

#if DEBUG
extension FriendsView {
    static func preview(
        _ notifications: Bool, loading: Bool = false, empty: Bool = false, error: String? = nil, query: String = ""
    ) -> some View {
        let model = AppDependencies().makeFriendsViewModel()
        model.preview(loading: loading, empty: empty, error: error, query: query)
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    FriendsView(notifications: notifications)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
            }
            .background(AccountBackground())
            .navigationDestination(for: AccountRoute.self) { route in Text(route.title) }
        }
        .environmentObject(model).preferredColorScheme(.dark).tint(Theme.accent)
    }
}

#Preview("Друзья") { FriendsView.preview(false) }
#Preview("Поиск") { FriendsView.preview(false, query: "а") }
#Preview("Нет совпадений") { FriendsView.preview(false, empty: true, query: "xyz") }
#Preview("Приглашения") { FriendsView.preview(true) }
#Preview("Нет уведомлений") { FriendsView.preview(true, empty: true) }
#Preview("Нет друзей") { FriendsView.preview(false, empty: true) }
#Preview("Загрузка") { FriendsView.preview(true, loading: true) }
#Preview("Ошибка") { FriendsView.preview(false, error: "Нет подключения к интернету.") }
#endif
