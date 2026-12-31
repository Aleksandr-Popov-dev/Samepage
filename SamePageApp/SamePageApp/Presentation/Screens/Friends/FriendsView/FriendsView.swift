import SwiftUI

struct FriendsView: View {
    @EnvironmentObject private var model: FriendsViewModel
    @EnvironmentObject private var reader: BookViewModel
    @EnvironmentObject private var main: MainViewModel
    @EnvironmentObject private var library: LibraryViewModel
    let notifications: Bool
    var open: ((AccountRoute) -> Void)?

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
            if let error = model.recommendationError { StatusMessage(text: error) }
            if !model.recommendations.isEmpty {
                Text("Рекомендации").font(Theme.section)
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
            Image("v2Search").resizable().frame(width: 19, height: 19).foregroundStyle(Theme.muted)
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
        LazyVStack(spacing: 32) {
            ForEach(model.users) { profile in
                let user = profile.user
                HStack(spacing: 13) {
                    Button { open?(.person(user.id)) } label: {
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
                                Image("v2Plus").resizable().frame(width: 22, height: 22)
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
                        Image("v2Users").resizable().frame(width: 34, height: 34).foregroundStyle(Theme.accent)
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
            Text("Приглашения в друзья").font(Theme.section)
            ForEach(model.incoming) { item in
                HStack {
                    identity(item.sender)
                    Spacer()
                    Button("Принять", systemImage: "checkmark") {
                        Task { await model.answer(item, accept: true) }
                    }
                    .foregroundStyle(Theme.accent).font(.system(size: 22, weight: .bold))
                    .frame(minWidth: 44, minHeight: 44)
                    Button("Отклонить", systemImage: "xmark") {
                        Task { await model.answer(item, accept: false) }
                    }
                    .foregroundStyle(Theme.muted).font(.system(size: 20, weight: .medium))
                    .frame(minWidth: 44, minHeight: 44)
                }
                .labelStyle(.iconOnly)
                .disabled(model.busy || model.loading)
            }
            ForEach(model.outgoing) { item in
                HStack {
                    identity(item.receiver)
                    Spacer()
                    Text("Ждёт ответа").font(.footnote).foregroundStyle(Theme.muted)
                }
            }
        } else if model.recommendations.isEmpty && model.loaded && !model.loading && model.error == nil {
            Text("Нет уведомлений").foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity).padding(.vertical, 48)
        }
    }

    private func card(_ item: IncomingRecommendation) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                AvatarView(url: item.sender.avatarUrl, initials: item.sender.initials, size: 26)
                Text(item.sender.name)
                Text("советует").foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                Button { answer(item, .reject) } label: {
                    Image(systemName: "xmark").font(.system(size: 19, weight: .medium))
                        .foregroundStyle(Theme.muted).frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Отклонить рекомендацию")
            }
            .font(.footnote).padding(.trailing, -8)
            if let id = item.book.bookId {
                BookCoverView(id: id, cover: item.book.cover, detail: true)
                    .frame(width: 80, height: 120).clipShape(.rect(cornerRadius: 8))
            }
            Text(item.book.title).font(.system(size: 24, weight: .bold))
            if !item.book.author.isEmpty {
                Text(item.book.author).font(.system(size: 15)).foregroundStyle(Theme.muted)
            }
            HStack(spacing: 10) {
                Button("Начать читать", systemImage: "book") { answer(item, .start) }
                    .buttonStyle(ActionButtonStyle(wide: true, compact: true))
                Button("Отложить", systemImage: "clock") { answer(item, .postpone) }
                    .buttonStyle(ActionButtonStyle(primary: false, wide: true, compact: true))
            }
            .lineLimit(1).minimumScaleFactor(0.75).padding(.top, 14)
        }
        .padding(.horizontal, 16).padding(.bottom, 16).padding(.top, 8)
        .background(LinearGradient(
            colors: [Color(red: 0.20, green: 0.125, blue: 0.08), Color(red: 0.13, green: 0.105, blue: 0.09)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        ), in: RoundedRectangle(cornerRadius: 21))
    }

    private func answer(_ item: IncomingRecommendation, _ action: RecommendationAction) {
        Task { await model.answer(item, action: action, reader: reader, main: main, library: library) }
    }

    private func identity(
        _ user: PublicUser, reading: FriendProfile.Reading? = nil, friend: Bool = false
    ) -> some View {
        HStack(spacing: 13) {
            AvatarView(url: user.avatarUrl, initials: user.initials, size: notifications || !friend ? 48 : 54)
            VStack(alignment: .leading, spacing: 5) {
                Text(user.name).font(.system(size: 17, weight: .semibold))
                if friend {
                    Text(reading?.caption ?? "Сейчас ничего не читает")
                        .font(.system(size: 14)).foregroundStyle(Color(red: 182/255, green: 179/255, blue: 176/255)).lineLimit(2)
                }
                if notifications { Text("@" + user.username).font(.footnote).foregroundStyle(Theme.muted) }
            }
        }.multilineTextAlignment(.leading)
    }
}

#if DEBUG
extension FriendsView {
    static func preview(
        _ notifications: Bool, loading: Bool = false, empty: Bool = false, error: String? = nil, query: String = ""
    ) -> some View {
        return NavigationStack {
            ScrollView {
                previewContent(notifications, loading: loading, empty: empty, error: error, query: query)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
            }
            .background(AccountBackground())
        }
        .preferredColorScheme(.dark).tint(Theme.accent)
    }

    static func previewContent(
        _ notifications: Bool, loading: Bool = false, empty: Bool = false, error: String? = nil, query: String = ""
    ) -> some View {
        let model = AppDependencies().makeFriendsViewModel()
        model.preview(loading: loading, empty: empty, error: error, query: query)
        return VStack(alignment: .leading, spacing: 24) {
            FriendsView(notifications: notifications)
        }.environmentObject(model)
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
