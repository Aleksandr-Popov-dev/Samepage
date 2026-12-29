import Combine
import Foundation

@MainActor
final class AuthViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var isChecking = true
    @Published private(set) var sessionExpired = false
    @Published private(set) var account = ""
    @Published private(set) var username = ""
    @Published private(set) var password = ""
    @Published private(set) var isRegistering = false
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var session: AuthSession?
    @Published private(set) var signInCount = 0

    // MARK: - Dependencies

    private let restore: RestoreSessionUseCase
    private var didStart = false
    private let login: LoginUseCase
    private let register: RegisterUseCase

    private let refresh: RefreshProfileUseCase
    let saveProfile: SaveProfileUseCase
    private let logout: LogoutUseCase
    private var signingOut = false

    // MARK: - Init

    init(
        restore: RestoreSessionUseCase, login: LoginUseCase, register: RegisterUseCase,
        refresh: RefreshProfileUseCase, logout: LogoutUseCase, saveProfile: SaveProfileUseCase
    ) {
        self.saveProfile = saveProfile
        self.refresh = refresh
        self.logout = logout
        self.restore = restore
        self.login = login
        self.register = register
    }

    // MARK: - Public Methods

    func restoreSession() async {
        guard didStart == false else { return }
        didStart = true
        defer { isChecking = false }
        do {
            session = try await restore.execute { [weak self] value in
                self?.sessionChanged(value)
            }
        } catch {
            errorMessage = message(for: error)
        }
    }

    func refreshProfile() async {
        guard session != nil else { return }
        do {
            try await refresh.execute()
        } catch {
            // При сбое фонового запроса остаются данные из Keychain.
            return
        }
    }

    func signOut() async {
        guard session != nil, signingOut == false else { return }
        signingOut = true
        do {
            try await logout.execute()
        } catch {
            if session == nil { errorMessage = message(for: error) }
        }
        signingOut = false
    }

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
        sessionExpired = false
        isRegistering.toggle()
        password = ""
        errorMessage = nil
    }

    func submit() async {
        guard isLoading == false, session == nil else { return }
        sessionExpired = false
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            if isRegistering {
                session = try await register.execute(email: account, username: username, password: password)
            } else {
                session = try await login.execute(login: account, password: password)
            }
            signInCount += 1
            password = ""
        } catch {
            errorMessage = message(for: error)
        }
    }

    // MARK: - Private Methods

    private func sessionChanged(_ value: AuthSession?) {
        session = value
        sessionExpired = value == nil && signingOut == false
        if value == nil {
            signingOut = false
            account = ""
            username = ""
            isRegistering = false
            password = ""
            errorMessage = nil
        }
    }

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
    func configurePreview(
        registering: Bool, loading: Bool, checking: Bool, expired: Bool,
        error: (any Error)?, result: AuthSession?
    ) {
        didStart = true
        isChecking = checking
        sessionExpired = expired
        isRegistering = registering
        isLoading = loading
        errorMessage = error.map(message)
        session = result
    }
}
#endif
