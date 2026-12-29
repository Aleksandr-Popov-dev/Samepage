import SwiftUI

struct MainView: View {
    @ObservedObject var viewModel: MainViewModel
    @ObservedObject var book: BookViewModel
    @ObservedObject var auth: AuthViewModel

    var body: some View {
        ZStack {
            BookView(viewModel: book)
                .ignoresSafeArea(.keyboard)
                .opacity(viewModel.selected == .book ? 1 : 0)
                .allowsHitTesting(viewModel.selected == .book)
                .accessibilityHidden(viewModel.selected != .book)

            if viewModel.selected != .book {
                if auth.session == nil {
                    AuthSessionView(viewModel: auth)
                        .padding(.bottom, 70)
                } else {
                    Text(viewModel.selected.rawValue)
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding()
                }
            }
        }
        .overlay(alignment: .bottom) {
            if viewModel.showsPanel(for: book) {
                MainTabBarView(viewModel: viewModel)
            }
        }
        .preferredColorScheme(.dark)
    }
}

#if DEBUG
extension MainView {
    static func preview(
        _ tab: MainTab, auth: AuthPreview = .login, book: BookPreview = .empty, panel: Bool = false
    ) -> MainView {
        let model = MainViewModel()
        model.select(tab)
        let reader = book.makeViewModel()
        if panel, let page = reader.pagination?.currentPage {
            reader.tapPage(at: page.style.size.width / 2)
        }
        return MainView(viewModel: model, book: reader, auth: auth.makeViewModel())
    }
}

#Preview("Выбор книги") { MainView.preview(.book) }
#Preview("Чтение") { MainView.preview(.book, book: .reading) }
#Preview("Панель поверх страницы") { MainView.preview(.book, book: .reading, panel: true) }
#Preview("Загрузка") { MainView.preview(.book, book: .downloading) }
#Preview("Ошибка") { MainView.preview(.book, book: .error) }
#Preview("Вход") { MainView.preview(.friends) }
#Preview("Друзья") { MainView.preview(.friends, auth: .signedIn) }
#Preview("Профиль") { MainView.preview(.profile, auth: .signedIn) }
#endif
