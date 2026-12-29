import Testing
@testable import SamePageApp

@MainActor
struct AuthViewModelTests {
    private let repository = AuthRepositoryStub()

    private func makeModel() -> AuthViewModel {
        AuthViewModel(
            restore: RestoreSessionUseCase(repository: repository),
            login: LoginUseCase(repository: repository),
            register: RegisterUseCase(repository: repository),
            refresh: RefreshProfileUseCase(repository: repository),
            logout: LogoutUseCase(repository: repository),
            saveProfile: SaveProfileUseCase(repository: repository)
        )
    }

    @Test
    func restoreAndExpirationUpdateTheForm() async {
        let model = makeModel()
        let stored = SessionStorageStub.sample(expired: true)
        repository.storedSession = stored
        #expect(model.isChecking)
        await model.restoreSession()
        #expect(model.isChecking == false)
        #expect(model.session == stored)
        #expect(repository.calls == 0)
        repository.onChange?(nil)
        #expect(model.session == nil)
        #expect(model.sessionExpired)
        #expect(model.isRegistering == false)
        await model.restoreSession()
        #expect(model.session == nil)
        model.toggleMode()
        #expect(model.sessionExpired == false)
    }

    @Test
    func switchKeepsIdentifiersButClearsErrorAndPassword() async {
        let model = makeModel()
        await model.submit()
        #expect(model.errorMessage == "Введите логин и пароль.")
        model.toggleMode()
        #expect(model.errorMessage == nil)
        model.setAccount("a@b.com")
        model.setUsername("reader")
        model.setPassword("x")
        await model.submit()
        #expect(model.errorMessage == "Пароль должен содержать от 8 до 128 символов.")
        model.toggleMode()
        #expect(model.password.isEmpty)
        #expect(model.errorMessage == nil)
        #expect(model.account == "a@b.com")
        model.toggleMode()
        #expect(model.username == "reader")
        #expect(repository.calls == 0)
    }

    @Test
    func failureRetainsFieldsForRetry() async {
        let model = makeModel()
        model.toggleMode()
        model.setAccount("a@b.com")
        model.setUsername("Reader")
        let password = String(repeating: "a", count: 8)
        model.setPassword(password)
        repository.onRequest = {
            throw APIError.server(status: 409, code: "email_taken", message: "Этот email уже зарегистрирован")
        }
        await model.submit()
        #expect(model.session == nil)
        #expect(model.errorMessage == "Этот email уже зарегистрирован")
        #expect(model.account == "a@b.com")
        #expect(model.username == "Reader")
        #expect(model.password == password)
        #expect(model.isLoading == false)
        repository.onRequest = {}
        await model.submit()
        #expect(model.session?.user.username == "Reader")
        #expect(model.errorMessage == nil)
        #expect(model.password.isEmpty)
    }

    @Test
    func pendingRequestBlocksRepeatAndModeChange() async {
        let model = makeModel()
        model.setAccount("reader")
        model.setPassword("x")
        repository.onRequest = { [weak model, weak repository] in
            guard let model, repository?.calls == 1 else { return }
            #expect(model.isLoading)
            model.toggleMode()
            #expect(model.isRegistering == false)
            await model.submit()
        }
        await model.submit()
        #expect(repository.calls == 1)
        #expect(model.session?.user.username == "reader")
        #expect(model.isLoading == false)
    }
}
