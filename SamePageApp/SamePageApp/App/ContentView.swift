import SwiftUI

struct ContentView: View {
    @StateObject private var book: BookViewModel
    @StateObject private var auth: AuthViewModel
    @StateObject private var main = MainViewModel()

    init(dependencies: AppDependencies) {
        _book = StateObject(wrappedValue: dependencies.makeBookViewModel())
        _auth = StateObject(wrappedValue: dependencies.makeAuthViewModel())
    }

    var body: some View {
        MainView(viewModel: main, book: book, auth: auth)
            .task { await auth.restoreSession() }
            .task(id: auth.session?.user.id) { await auth.refreshProfile() }
            .task { await book.observeConnectivity() }
            .onChange(of: auth.signInCount) {
                Task { await book.didSignIn() }
            }
    }
}

#Preview("Книга") {
    ContentView(dependencies: AppDependencies())
}
