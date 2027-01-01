import SwiftUI

struct AuthView: View {
    @ObservedObject var viewModel: AuthViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                Image(.appMark).resizable().frame(width: 57, height: 57)
                    .padding(.bottom, 6)
                    .accessibilityLabel("SamePage")
                Text(viewModel.isRegistering ? "Регистрация" : "Вход")
                    .font(.largeTitle.bold()).tracking(-1.15).padding(.bottom, 13)
                    .accessibilityAddTraits(.isHeader)

                if viewModel.sessionExpired {
                    StatusMessage(text: "Сессия истекла, войдите снова.")
                }
                fields

                Button {
                    Task { await viewModel.submit() }
                } label: {
                    Text(viewModel.isLoading ? "Загрузка…" : (viewModel.isRegistering ? "Зарегистрироваться" : "Войти"))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(ActionButtonStyle(wide: true))
                .padding(.top, 5)

                if let error = viewModel.errorMessage {
                    StatusMessage(text: error)
                }

                Button(action: viewModel.toggleMode) {
                    HStack(spacing: 5) {
                        Text(viewModel.isRegistering ? "Уже есть аккаунт?" : "Нет аккаунта?").foregroundStyle(Theme.muted)
                        Text(viewModel.isRegistering ? "Войти" : "Зарегистрироваться").foregroundStyle(Theme.accent)
                    }
                    .font(.system(size: 14))
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityLabel(viewModel.isRegistering ? "Уже есть аккаунт? Войти" : "Нет аккаунта? Зарегистрироваться")
            }
            .disabled(viewModel.isLoading)
            .padding(.horizontal, 28).padding(.vertical, 16)
            .frame(maxWidth: 430)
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
            .keyboardType(viewModel.isRegistering ? .emailAddress : .asciiCapable)
            .textFieldStyle(InputFieldStyle(icon: "v2Mail", capsule: true))

            if viewModel.isRegistering {
                TextField("Username", text: Binding(get: { viewModel.username }, set: viewModel.setUsername))
                    .textContentType(.username)
                    .textFieldStyle(InputFieldStyle(icon: "v2At", capsule: true))
            }

            SecureField("Пароль", text: Binding(get: { viewModel.password }, set: viewModel.setPassword))
                .textContentType(viewModel.isRegistering ? .newPassword : .password)
                .textFieldStyle(InputFieldStyle(icon: "v2Lock", capsule: true))
                .onSubmit { Task { await viewModel.submit() } }
        }
        .keyboardType(.asciiCapable)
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
