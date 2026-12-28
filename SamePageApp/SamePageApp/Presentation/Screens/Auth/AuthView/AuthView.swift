import SwiftUI

struct AuthView: View {
    @ObservedObject var viewModel: AuthViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "book.fill")
                    .font(.largeTitle)
                    .foregroundStyle(.orange)
                    .accessibilityLabel("SamePage")
                Text(viewModel.isRegistering ? "Регистрация" : "Вход")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)

                if viewModel.sessionExpired {
                    Text("Сессия истекла, войдите снова.")
                        .foregroundStyle(.red)
                }
                fields

                Button {
                    Task { await viewModel.submit() }
                } label: {
                    Text(viewModel.isLoading ? "Загрузка…" : (viewModel.isRegistering ? "Зарегистрироваться" : "Войти"))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                if let error = viewModel.errorMessage {
                    Text(error)
                        .foregroundStyle(.red)
                }

                Button(
                    viewModel.isRegistering ? "Уже есть аккаунт? Войти" : "Нет аккаунта? Зарегистрироваться",
                    action: viewModel.toggleMode
                )
                .frame(maxWidth: .infinity)
            }
            .disabled(viewModel.isLoading)
            .padding(24)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollDismissesKeyboard(.interactively)
    }

    private var fields: some View {
        Group {
            TextField(
                viewModel.isRegistering ? "Email" : "Email или username",
                text: Binding(get: { viewModel.account }, set: viewModel.setAccount)
            )
            .textContentType(viewModel.isRegistering ? .emailAddress : .username)
            .keyboardType(viewModel.isRegistering ? .emailAddress : .default)

            if viewModel.isRegistering {
                TextField("Username", text: Binding(get: { viewModel.username }, set: viewModel.setUsername))
                    .textContentType(.username)
            }

            SecureField("Пароль", text: Binding(get: { viewModel.password }, set: viewModel.setPassword))
                .textContentType(viewModel.isRegistering ? .newPassword : .password)
                .onSubmit { Task { await viewModel.submit() } }
        }
        .textFieldStyle(.roundedBorder)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
    }
}

#if DEBUG
#Preview("Сессия истекла") {
    AuthView(viewModel: AuthPreview.expired.makeViewModel())
}

#Preview("Вход") {
    AuthView(viewModel: AuthPreview.login.makeViewModel())
}

#Preview("Регистрация") {
    AuthView(viewModel: AuthPreview.registration.makeViewModel())
}

#Preview("Вход · загрузка") {
    AuthView(viewModel: AuthPreview.loginLoading.makeViewModel())
}

#Preview("Регистрация · загрузка") {
    AuthView(viewModel: AuthPreview.registrationLoading.makeViewModel())
}

#Preview("Ошибка входа") {
    AuthView(viewModel: AuthPreview.loginError.makeViewModel())
}

#Preview("Ошибка регистрации") {
    AuthView(viewModel: AuthPreview.registrationError.makeViewModel())
}
#endif
