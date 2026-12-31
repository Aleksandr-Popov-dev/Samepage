import SwiftUI

struct CatalogView: View {
    @ObservedObject var model: CatalogViewModel
    @EnvironmentObject private var reader: BookViewModel
    @EnvironmentObject private var library: LibraryViewModel
    @EnvironmentObject private var main: MainViewModel
    @Environment(\.accessibilityReduceMotion) private var reduced
    @FocusState private var focused: Bool
    var active = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Каталог").font(.system(size: 34, weight: .bold)).tracking(-1.15)
                .accessibilityAddTraits(.isHeader).padding(.horizontal, 22).padding(.bottom, 22)
            HStack(spacing: 11) {
                Image("v2Search").resizable().frame(width: 19, height: 19)
                    .foregroundStyle(focused ? Theme.accent : Theme.muted).accessibilityHidden(true)
                TextField("Название или автор", text: Binding(get: { model.query }, set: model.setQuery))
                    .focused($focused)
                    .font(.system(size: 16)).foregroundStyle(Theme.text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                if !model.query.isEmpty {
                    Button("Очистить", systemImage: "xmark.circle.fill") { model.setQuery("") }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44).contentShape(Rectangle()).padding(.trailing, -12)
                }
            }
            .padding(.horizontal, 17).frame(height: 44)
            .background(Color(red: 35/255, green: 35/255, blue: 36/255).opacity(201/255), in: Capsule()).padding(.horizontal, 22)
            if let error = model.actionError, model.selection == nil {
                StatusMessage(text: error).padding(.horizontal, 22)
                if model.canRetry { Button("Повторить") { perform(nil, false) }.padding(.horizontal, 22) }
            }
            if let error = model.error {
                VStack {
                    StatusMessage(text: error)
                    Button("Повторить", action: model.retry).buttonStyle(ActionButtonStyle(primary: false))
                }
                .frame(maxWidth: .infinity)
            }
            ZStack(alignment: .top) {
                overview
                    .opacity(model.showsFeeds ? 1 : 0)
                    .allowsHitTesting(model.showsFeeds)
                    .accessibilityHidden(!model.showsFeeds)
                if !model.showsFeeds { results.id(model.query) }
            }
            .scrollDismissesKeyboard(.immediately)
            .padding(.top, model.showsFeeds ? 30 : 23)
        }
        .padding(.top, 16).frame(maxWidth: 600)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AccountBackground())
        .bookPresentation(item: Binding(get: { model.selection }, set: model.select)) { _ in
            CatalogBookView(model: model, perform: perform)
        }
        .onChange(of: active) { focused = false }
    }

    private var overview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                if model.loadingFeeds {
                    ProgressView("Загрузка каталога…").frame(maxWidth: .infinity).padding(.vertical, 24)
                } else if model.feeds.isEmpty && model.feedError == nil {
                    Text("Найдите книгу по названию или автору")
                        .foregroundStyle(Theme.muted).frame(maxWidth: .infinity).padding(.vertical, 48)
                }
                shelf("От любимых авторов", items: model.feeds.favoriteAuthors)
                shelf("Читают друзья", items: model.feeds.friendsReading)
            }
            .padding(.bottom, Theme.panelClearance + 18)
        }
        .modifier(ListFade())
    }

    @ViewBuilder
    private func shelf(_ title: String, items: [CatalogItem]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                Text(title).font(Theme.section).tracking(-0.68).accessibilityAddTraits(.isHeader).padding(.horizontal, 22)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 15) {
                        ForEach(items) { item in card(item).frame(width: 137) }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, 22, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByFew, anchor: .leading))
                .scrollIndicators(.hidden)
            }
        }
    }

    private var results: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 2), spacing: 24) {
                ForEach(model.matches) { item in card(item) }
                if model.hasMore && !model.searching && model.searchError == nil {
                    Color.clear.frame(height: 1).onAppear { model.nextPage() }
                }
            }
            if model.searching {
                ProgressView("Загрузка…")
            } else if model.matches.isEmpty && model.searchError == nil {
                Text("Книги не найдены").foregroundStyle(Theme.muted).padding(.vertical, 48)
            }
            Color.clear.frame(height: Theme.panelClearance + 18)
        }
        .padding(.horizontal, 22)
        .modifier(ListFade())
    }

    private func perform(_ item: CatalogItem?, _ read: Bool) {
        Task { await model.perform(item, read: read, reader: reader, library: library, main: main) }
    }

    private func card(_ item: CatalogItem) -> some View {
        ZStack(alignment: .topTrailing) {
            Button {
                focused = false
                model.select(item)
            } label: {
                jacket(item).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.title)
            .accessibilityValue(item.subtitle)
            .disabled(model.busy)
            let saved = item.libraryItem != nil
            let animate = saved && !reduced
            Button {
                perform(item, false)
            } label: {
                Image(saved ? "v2BookmarkSelected" : "v2Bookmark")
                    .resizable().frame(width: 19, height: 19)
                    .keyframeAnimator(initialValue: 1.0, trigger: saved) { icon, value in
                        icon.scaleEffect(animate ? value : 1)
                    } keyframes: { _ in
                        LinearKeyframe(0.6, duration: 0)
                        LinearKeyframe(1.25, duration: 0.135)
                        LinearKeyframe(1, duration: 0.135)
                    }
                    .foregroundStyle(saved ? Theme.peach : .white)
                    .frame(width: 36, height: 36).background(Color(red: 9/255, green: 8/255, blue: 7/255).opacity(184/255), in: Circle())
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(1)
            .accessibilityLabel(saved ? "Уже в библиотеке" : "Сохранить в отложенное")
            .accessibilityValue(item.title)
            .disabled(saved || model.busy)
        }
    }

    private func jacket(_ item: CatalogItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            BookCoverView(id: item.id, cover: item.cover, jacket: true)
                .aspectRatio(2.0 / 3, contentMode: .fit)
                .overlay {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0.35),
                        .init(color: Color(red: 13/255, green: 9/255, blue: 6/255).opacity(237/255), location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
                .overlay(alignment: .bottomLeading) {
                    Text(item.title).font(.custom("Georgia-Bold", size: 17))
                        .tracking(-0.5).multilineTextAlignment(.leading)
                        .foregroundStyle(Color(red: 1, green: 246/255, blue: 229/255))
                        .padding(.horizontal, 9).padding(.bottom, 15)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .clipShape(.rect(cornerRadius: 10))
            if !item.subtitle.isEmpty {
                Text(item.subtitle).multilineTextAlignment(.leading).font(.system(size: 13)).foregroundStyle(Theme.muted)
            }
        }
    }
}

#if DEBUG
#Preview("Ленты") { CatalogView.preview() }
#Preview("Пусто") { CatalogView.preview(empty: true) }
#Preview("Поиск") { CatalogView.preview(query: "А") }
#Preview("Нет совпадений") { CatalogView.preview(query: "А", empty: true) }
#Preview("Ожидание") { CatalogView.preview(empty: true, loading: true) }
#Preview("Ошибка") { CatalogView.preview(error: "Нет подключения к интернету.") }
#endif
