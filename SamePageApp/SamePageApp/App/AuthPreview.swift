#if DEBUG
import Foundation

enum AuthPreview: CaseIterable {
    case checking, expired, login, registration, loginLoading, registrationLoading, loginError, registrationError, signedIn

    func makeViewModel() -> AuthViewModel {
        let model = AppDependencies().makeAuthViewModel()
        let registering = [.registration, .registrationLoading, .registrationError].contains(self)
        let loading = self == .loginLoading || self == .registrationLoading
        var error: (any Error)?
        var result: AuthSession?
        if self == .loginError { error = APIError.server(status: 401, code: "invalid_credentials", message: "Неверный логин или пароль") }
        if self == .registrationError { error = AuthError.invalidUsername }
        if loading || error != nil || self == .signedIn {
            let user = UserMe(
                id: UUID(), username: "reader", email: "reader@example.com",
                fullName: "Алексей", avatarURL: nil
            )
            model.setAccount(user.email)
            if registering { model.setUsername(self == .registrationError ? "Я" : user.username) }
            if self == .signedIn {
                result = AuthSession(user: user, accessToken: "", refreshToken: "", expiresIn: 0)
            }
        }
        model.configurePreview(
            registering: registering, loading: loading, checking: self == .checking,
            expired: self == .expired, error: error, result: result
        )
        return model
    }
}
#endif
