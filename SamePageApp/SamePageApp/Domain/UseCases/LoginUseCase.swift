struct LoginUseCase {
    let repository: any AuthRepositoryProtocol

    func execute(login: String, password: String) async throws -> AuthSession {
        let login = try TextFieldValidator.identifier.validate(login, or: AuthError.missingCredentials)
        let password = try TextFieldValidator.required.validate(password, or: AuthError.missingCredentials)
        return try await repository.login(login: login, password: password)
    }
}
