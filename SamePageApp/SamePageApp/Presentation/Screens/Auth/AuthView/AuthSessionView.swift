import SwiftUI

struct AuthSessionView: View {
    @ObservedObject var viewModel: AuthViewModel

    var body: some View {
        content.task { await viewModel.restoreSession() }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isChecking {
            ProgressView("Проверка входа…")
        } else {
            AuthView(viewModel: viewModel)
        }
    }
}

#if DEBUG
#Preview("Проверка входа") {
    AuthSessionView(viewModel: AuthPreview.checking.makeViewModel())
}

#Preview("Сессия истекла") {
    AuthSessionView(viewModel: AuthPreview.expired.makeViewModel())
}

#Preview("Вход") {
    AuthSessionView(viewModel: AuthPreview.login.makeViewModel())
}
#endif
