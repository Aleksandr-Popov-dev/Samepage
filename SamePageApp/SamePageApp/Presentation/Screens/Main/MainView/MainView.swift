import SwiftUI

struct MainView: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject var viewModel: MainViewModel
    @ObservedObject var book: BookViewModel
    @ObservedObject var auth: AuthViewModel

    var body: some View {
        ZStack {
            tabs
                .blur(radius: viewModel.overlay == nil ? 0 : 18)
                .allowsHitTesting(viewModel.overlay == nil)
                .disabled(viewModel.overlay != nil)
                .accessibilityElement(children: viewModel.overlay == nil ? .contain : .ignore)
                .accessibilityHidden(viewModel.overlay != nil)
            if let window = viewModel.overlay, let user = auth.session?.user {
                Group {
                    switch window {
                    case .folder:
                        FolderUploadView {
                            if viewModel.overlay == .folder { viewModel.present(nil) }
                        }
                    case .edit:
                        EditProfileView(user: user, save: auth.saveProfile) { viewModel.present(nil) }
                    }
                }
                .id(user.id)
                .transition(reduced ? .opacity : .scale(scale: 0.97).combined(with: .opacity))
            }
        }
        .animation(reduced ? nil : .easeInOut(duration: 0.3), value: viewModel.overlay)
        .onChange(of: auth.session?.user.id) { viewModel.present(nil) }
        .ignoresSafeArea(.container, edges: .bottom)
        .animation(reduced ? nil : .timingCurve(0.22, 0.72, 0.24, 1, duration: 0.31), value: book.isPanelVisible)
        .background(Color.black.ignoresSafeArea())
        .transaction { transaction in
            if reduced { transaction.animation = nil; transaction.disablesAnimations = true }
        }
        .font(.system(size: 15))
        .tint(Theme.accent)
        .foregroundStyle(Theme.text)
        .preferredColorScheme(viewModel.selected == .book && book.readingSettings.light ? .light : .dark)
    }

    private var tabs: some View {
        ZStack {
            BookView(viewModel: book, isActive: viewModel.selected == .book)
                .ignoresSafeArea(.keyboard)
                .opacity(viewModel.selected == .book ? 1 : 0)
                .allowsHitTesting(viewModel.selected == .book)
                .accessibilityHidden(viewModel.selected != .book)

            if let user = auth.session?.user {
                AccountTabsView(selected: viewModel.selected)
                    .environmentObject(auth)
                    .environmentObject(book)
                    .environmentObject(viewModel)
                    .id(user.id)
            } else if viewModel.selected != .book {
                AuthSessionView(viewModel: auth)
                    .padding(.bottom, Theme.panelClearance)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AccountBackground())
            }
        }
        .modifier(ScreenEntrance(value: viewModel.selected, distance: 24 * viewModel.direction, duration: 0.235))
        .overlay(alignment: .bottom) {
            if viewModel.showsPanel(for: book) {
                MainTabBarView(viewModel: viewModel)
                    .padding(.bottom, 27)
                    .transition(.asymmetric(insertion: .offset(y: 110), removal: .identity))
            }
        }
    }
}

#if DEBUG
extension MainView {
    static func preview(
        _ tab: MainTab, auth: AuthPreview = .login, book: BookPreview = .empty, panel: Bool = false
    ) -> some View {
        let model = MainViewModel()
        model.select(tab)
        let reader = book.makeViewModel()
        if panel, let page = reader.pagination?.currentPage {
            let point = CGPoint(x: page.style.size.width / 2, y: 100)
            for time in [0.0, 0.2] {
                reader.beginTouch(point, time: time)
                reader.endTouch(point, time: time + 0.05)
            }
        }
        return MainView(viewModel: model, book: reader, auth: auth.makeViewModel())
            .environmentObject(AppDependencies().makeCatalogViewModel())
            .environmentObject(AppDependencies().makeLibraryUploadViewModel())
            .environmentObject(AppDependencies().makeFolderUploadViewModel())
            .environmentObject(AppDependencies().makeOtherProfileViewModel())
            .environmentObject(AppDependencies().makeFriendsViewModel())
            .environmentObject(AppDependencies().makeLibraryViewModel())
    }
}

#Preview("Выбор книги") { MainView.preview(.book) }
#Preview("Чтение") { MainView.preview(.book, book: .reading) }
#Preview("Компактная страница") { MainView.preview(.book, book: .reading, panel: true) }
#Preview("Загрузка") { MainView.preview(.book, book: .downloading) }
#Preview("Ошибка") { MainView.preview(.book, book: .error) }
#Preview("Каталог") { MainView.preview(.catalog, auth: .signedIn) }
#Preview("Вход из каталога") { MainView.preview(.catalog) }
#Preview("Вход") { MainView.preview(.friends) }
#Preview("Друзья") { MainView.preview(.friends, auth: .signedIn) }
#Preview("Профиль") { MainView.preview(.profile, auth: .signedIn) }
#endif
