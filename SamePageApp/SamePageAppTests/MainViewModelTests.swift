import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct MainViewModelTests {
    #if DEBUG
    @Test
    func panelDoesNotMoveThePage() throws {
        let main = MainViewModel()
        #expect(main.selected == .book)
        let book = BookPreview.reading.makeViewModel()
        let layout = try #require(book.pagination)
        #expect(main.showsPanel(for: book) == false)
        book.tapPage(at: layout.currentPage.style.size.width / 2)
        #expect(main.showsPanel(for: book) == false)
        book.tapPage(at: layout.currentPage.style.size.width / 2)
        #expect(main.showsPanel(for: book))
        for tab in [MainTab.catalog, .friends, .profile, .book] {
            main.select(tab)
            #expect(main.selected == tab && main.showsPanel(for: book))
        }
        book.tapPage(at: layout.currentPage.style.size.width / 2)
        #expect(main.showsPanel(for: book) == false)
        #expect(layout.position == book.pagination?.position)
        #expect(layout.bookID == book.pagination?.bookID)
    }
    #endif

    @Test
    func sharedSessionKeepsSelectedTab() async {
        let repo = AuthRepositoryStub()
        let auth = AuthViewModel(
            restore: RestoreSessionUseCase(repository: repo),
            login: LoginUseCase(repository: repo),
            register: RegisterUseCase(repository: repo),
            refresh: RefreshProfileUseCase(repository: repo),
            logout: LogoutUseCase(repository: repo),
            saveProfile: SaveProfileUseCase(repository: repo)
        )
        let main = MainViewModel()
        main.select(.friends)
        await auth.restoreSession()
        auth.setAccount("reader")
        auth.setPassword(UUID().uuidString)
        main.select(.catalog)
        await auth.submit()
        #expect(auth.session != nil && main.selected == .catalog)
        main.select(.friends)
        #expect(auth.session != nil)
        repo.onChange?(nil)
        #expect(auth.sessionExpired && auth.session == nil)
    }

    #if DEBUG
    @Test
    func rendersTabs() throws {
        #expect(MainTab.allCases == [.book, .catalog, .friends, .profile])
        let catalog = MainView.preview(.catalog, auth: .signedIn).frame(width: 402, height: 780)
        #expect(ImageRenderer(content: catalog).cgImage != nil)
        for tab in MainTab.allCases {
            let view = MainView.preview(tab).frame(width: 402, height: 780)
            #expect(ImageRenderer(content: view).cgImage != nil)
        }
        let panel = MainView.preview(.book, book: .reading, panel: true).frame(width: 402, height: 780)
        #expect(ImageRenderer(content: panel).cgImage != nil)
        for state in BookPreview.allCases {
            let view = MainView.preview(.book, book: state).frame(width: 402, height: 780)
            #expect(ImageRenderer(content: view).cgImage != nil)
        }
    }
    #endif
}
