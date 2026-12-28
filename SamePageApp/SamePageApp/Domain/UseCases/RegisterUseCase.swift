struct RegisterUseCase {
    let repository: any AuthRepositoryProtocol

    func execute(email: String, username: String, password: String) async throws -> AuthSession {
        let email = try TextFieldValidator.email.validate(email, or: AuthError.invalidEmail)
        let username = try TextFieldValidator.username.validate(username, or: AuthError.invalidUsername)
        let password = try TextFieldValidator.newPassword.validate(password, or: AuthError.invalidPassword)
        return try await repository.register(email: email, username: username, password: password)
    }
}
