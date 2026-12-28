import Combine
import Foundation

@MainActor
final class AuthViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var account = ""
    @Published private(set) var username = ""
    @Published private(set) var password = ""
    @Published private(set) var isRegistering = false
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var session: AuthSession?

    // MARK: - Dependencies

    private let login: LoginUseCase
    private let register: RegisterUseCase

    // MARK: - Init

    init(login: LoginUseCase, register: RegisterUseCase) {
        self.login = login
        self.register = register
    }

    // MARK: - Public Methods

    func setAccount(_ value: String) {
        account = value
    }

    func setUsername(_ value: String) {
        username = value
    }

    func setPassword(_ value: String) {
        password = value
    }

    func toggleMode() {
        guard isLoading == false else { return }
        isRegistering.toggle()
        password = ""
        errorMessage = nil
    }

    func submit() async {
        guard isLoading == false, session == nil else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            if isRegistering {
                session = try await register.execute(email: account, username: username, password: password)
            } else {
                session = try await login.execute(login: account, password: password)
            }
            password = ""
        } catch {
            errorMessage = message(for: error)
        }
    }

    // MARK: - Private Methods

    private func message(for error: any Error) -> String {
        if let validation = error as? AuthError {
            return switch validation {
            case .missingCredentials: "Введите логин и пароль."
            case .invalidEmail: "Введите корректный email."
            case .invalidUsername: "Username: от 3 до 32 символов, латиница, цифры и _."
            case .invalidPassword: "Пароль должен содержать от 8 до 128 символов."
            }
        }
        return switch error as? APIError {
        case .offline: "Нет подключения к интернету."
        case .unavailable, nil: "Сервер недоступен, попробуйте позже."
        case .invalidResponse: "Не удалось обработать ответ сервера."
        case .server(_, _, let message): message
        }
    }
}

#if DEBUG
extension AuthViewModel {
    func configurePreview(registering: Bool, loading: Bool, error: (any Error)?, result: AuthSession?) {
        isRegistering = registering
        isLoading = loading
        errorMessage = error.map(message)
        session = result
    }
}
#endif
