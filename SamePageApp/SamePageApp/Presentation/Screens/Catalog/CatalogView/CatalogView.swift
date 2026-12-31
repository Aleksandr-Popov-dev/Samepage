import SwiftUI

struct CatalogView: View {
    @ObservedObject var model: CatalogViewModel
    @EnvironmentObject private var reader: BookViewModel
    @EnvironmentObject private var library: LibraryViewModel
    @EnvironmentObject private var main: MainViewModel
    @FocusState private var focused: Bool
    var active = true

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Каталог").font(.largeTitle.bold()).padding(.horizontal, 22)
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                TextField("Название или автор", text: Binding(get: { model.query }, set: model.setQuery))
                    .focused($focused)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                if !model.query.isEmpty {
                    Button("Очистить", systemImage: "xmark.circle.fill") { model.setQuery("") }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal, 16).frame(height: 44)
            .background(Theme.panel, in: Capsule()).padding(.horizontal, 22)
            if let error = model.actionError, model.selection == nil {
                Text(error).foregroundStyle(Theme.error).padding(.horizontal, 22)
                if model.canRetry { Button("Повторить") { perform(nil, false) }.padding(.horizontal, 22) }
            }
            if let error = model.error {
                VStack {
                    Text(error).foregroundStyle(Theme.error)
                    Button("Повторить", action: model.retry)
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
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AccountBackground())
        .fullScreenCover(item: Binding(get: { model.selection }, set: model.select)) { _ in
            CatalogBookView(model: model, perform: perform)
        }
        .onChange(of: active) { focused = false }
    }

    private var overview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                if model.loadingFeeds {
                    ProgressView("Загрузка каталога…").frame(maxWidth: .infinity)
                } else if model.feeds.isEmpty && model.feedError == nil {
                    Text("Найдите книгу по названию или автору")
                        .foregroundStyle(Theme.muted).frame(maxWidth: .infinity)
                }
                shelf("От любимых авторов", items: model.feeds.favoriteAuthors)
                shelf("Читают друзья", items: model.feeds.friendsReading)
            }
            .padding(.bottom, Theme.panelClearance)
        }
    }

    @ViewBuilder
    private func shelf(_ title: String, items: [CatalogItem]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                Text(title).font(Theme.section).padding(.horizontal, 22)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 15) {
                        ForEach(items) { item in card(item).frame(width: 137) }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, 22, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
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
                Text("Книги не найдены")
            }
            Color.clear.frame(height: Theme.panelClearance)
        }
        .padding(.horizontal, 22)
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
                jacket(item)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.title)
            .accessibilityValue(item.subtitle)
            .disabled(model.busy)
            let saved = item.libraryItem != nil
            Button {
                perform(item, false)
            } label: {
                Image(systemName: saved ? "bookmark.fill" : "bookmark")
                    .foregroundStyle(saved ? Theme.peach : .white)
                    .frame(width: 36, height: 36).background(.black.opacity(0.75), in: Circle())
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(saved ? "Уже в библиотеке" : "Сохранить в отложенное")
            .accessibilityValue(item.title)
            .disabled(saved || model.busy)
        }
    }

    private func jacket(_ item: CatalogItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            BookCoverView(id: item.id, cover: item.cover)
                .aspectRatio(2.0 / 3, contentMode: .fit)
                .overlay(alignment: .bottomLeading) {
                    Text(item.title).font(.custom("Georgia-Bold", size: 17))
                        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.black.opacity(0.65))
                }
                .clipShape(.rect(cornerRadius: 10))
            if !item.subtitle.isEmpty {
                Text(item.subtitle).font(.footnote).foregroundStyle(Theme.muted)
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
