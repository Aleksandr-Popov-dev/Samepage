import SwiftUI

struct ContentView: View {
    private let covers: LoadCoverUseCase
    @StateObject private var book: BookViewModel
    @StateObject private var auth: AuthViewModel
    @StateObject private var uploads: LibraryUploadViewModel
    @StateObject private var folder: FolderUploadViewModel
    @StateObject private var recommendation: RecommendationViewModel
    @StateObject private var other: OtherProfileViewModel
    @StateObject private var friends: FriendsViewModel
    @StateObject private var library: LibraryViewModel
    @StateObject private var catalog: CatalogViewModel
    @StateObject private var main = MainViewModel()

    init(dependencies: AppDependencies) {
        _catalog = StateObject(wrappedValue: dependencies.makeCatalogViewModel())
        covers = dependencies.makeCoverLoader()
        _uploads = StateObject(wrappedValue: dependencies.makeLibraryUploadViewModel())
        _folder = StateObject(wrappedValue: dependencies.makeFolderUploadViewModel())
        _recommendation = StateObject(wrappedValue: dependencies.makeRecommendationViewModel())
        _other = StateObject(wrappedValue: dependencies.makeOtherProfileViewModel())
        _friends = StateObject(wrappedValue: dependencies.makeFriendsViewModel())
        _library = StateObject(wrappedValue: dependencies.makeLibraryViewModel())
        _book = StateObject(wrappedValue: dependencies.makeBookViewModel())
        _auth = StateObject(wrappedValue: dependencies.makeAuthViewModel())
    }

    var body: some View {
        MainView(viewModel: main, book: book, auth: auth)
            .environment(\.coverLoader, covers)
            .environmentObject(catalog)
            .environmentObject(uploads)
            .onChange(of: main.selected) { refreshCatalog() }
            .onChange(of: friends.accepted.map(\.id)) { refreshCatalog() }
            .onChange(of: library.revision) { refreshCatalog() }
            .environmentObject(folder)
            .environmentObject(library)
            .environmentObject(friends)
            .environmentObject(other)
            .environmentObject(recommendation)
            .onChange(of: uploads.uploadRevision) { library.invalidate() }
            .onChange(of: folder.running) { wasRunning, running in
                if wasRunning && !running, let summary = folder.summary, summary.added + summary.duplicates > 0 {
                    library.invalidate()
                }
            }
            .onChange(of: book.syncCount) { library.invalidate() }
            .onChange(of: auth.session?.user.id) {
                catalog.reset()
                refreshCatalog()
                recommendation.reset(owner: auth.session?.user.id)
                other.reset()
                friends.reset(owner: auth.session?.user.id)
                library.reset()
                uploads.clear()
                folder.resetSession(userID: auth.session?.user.id)
            }
            .task { await auth.restoreSession() }
            .task(id: auth.session?.user.id) { await auth.refreshProfile() }
            .task { await book.observeConnectivity() }
            .onChange(of: auth.signInCount) {
                Task { await book.didSignIn() }
            }
    }

    private func refreshCatalog() {
        if main.selected == .catalog, let user = auth.session?.user.id {
            catalog.refresh(user: user)
        }
    }
}

#Preview("Книга") {
    ContentView(dependencies: AppDependencies())
}
