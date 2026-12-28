import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel: AuthViewModel

    init(viewModel: AuthViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        content.task { await viewModel.restoreSession() }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isChecking {
            ProgressView("Проверка входа…")
        } else if let user = viewModel.session?.user {
            VStack {
                if user.fullName.isEmpty == false {
                    Text(user.fullName).font(.title)
                }
                Text("@\(user.username)")
            }
        } else {
            AuthView(viewModel: viewModel)
        }
    }
}

#if DEBUG
#Preview("Проверка входа") {
    ContentView(viewModel: AuthPreview.checking.makeViewModel())
}

#Preview("Сессия истекла") {
    ContentView(viewModel: AuthPreview.expired.makeViewModel())
}

#Preview("Вход") {
    ContentView(viewModel: AuthPreview.login.makeViewModel())
}

#Preview("Пользователь") {
    ContentView(viewModel: AuthPreview.signedIn.makeViewModel())
}
#endif
