import SwiftUI

struct ContentView: View {
    @StateObject private var book: BookViewModel
    #if DEBUG
    @StateObject private var auth: AuthViewModel
    @State private var showsAccount = false
    #endif

    init(dependencies: AppDependencies) {
        _book = StateObject(wrappedValue: dependencies.makeBookViewModel())
        #if DEBUG
        _auth = StateObject(wrappedValue: dependencies.makeAuthViewModel())
        #endif
    }

    var body: some View {
        BookView(viewModel: book)
            .task { await book.observeConnectivity() }
            #if DEBUG
            .overlay(alignment: .topTrailing) {
                if book.state.allowsSelection {
                    Button("Вход") { showsAccount = true }
                        .buttonStyle(.bordered)
                        .padding()
                }
            }
            .onChange(of: auth.signInCount) {
                Task { await book.didSignIn() }
            }
            .sheet(isPresented: $showsAccount) {
                NavigationStack {
                    AuthSessionView(viewModel: auth)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Закрыть", systemImage: "xmark") { showsAccount = false }
                            }
                        }
                }
            }
            #endif
    }
}

#Preview("Книга") {
    ContentView(dependencies: AppDependencies())
}
