import Testing
@testable import SamePageApp

@MainActor
struct AuthUseCaseTests {
    @Test
    func loginRequiresBothFieldsButDoesNotValidatePasswordLength() async throws {
        let repository = AuthRepositoryStub()
        let login = LoginUseCase(repository: repository)
        for (account, password) in [(" \n", "a"), ("reader", "")] {
            await #expect(throws: AuthError.missingCredentials) {
                try await login.execute(login: account, password: password)
            }
        }
        #expect(repository.calls == 0)
        _ = try await login.execute(login: " Reader ", password: " a ")
        #expect(repository.account == "Reader")
        #expect(repository.password == " a ")
        #expect(repository.username == nil)
    }

    @Test
    func registrationChecksFieldsInOrder() async {
        let repository = AuthRepositoryStub()
        let register = RegisterUseCase(repository: repository)
        for email in ["", "a@", "@example.com", "a@b", "a..b@c.de", "a@-b.com", "a b@c.de",
                      String(repeating: "a", count: 243) + "@example.com"] {
            await #expect(throws: AuthError.invalidEmail) {
                try await register.execute(email: email, username: "", password: "")
            }
        }
        for username in ["xy", "Иван", "a-b", "a b", String(repeating: "a", count: 33)] {
            await #expect(throws: AuthError.invalidUsername) {
                try await register.execute(email: "a@b.com", username: username, password: "")
            }
        }
        for size in [0, 7, 129] {
            await #expect(throws: AuthError.invalidPassword) {
                try await register.execute(
                    email: "a@b.com", username: "abc", password: String(repeating: "a", count: size)
                )
            }
        }
        #expect(repository.calls == 0)
    }

    @Test
    func registrationAcceptsBoundariesAndPreservesCaseAndPassword() async throws {
        let repository = AuthRepositoryStub()
        let register = RegisterUseCase(repository: repository)
        let email = String(repeating: "a", count: 64) + "@" + String(repeating: String(repeating: "b", count: 61) + ".", count: 3) + "COM"
        for (username, size) in [("A_1", 8), (String(repeating: "B", count: 32), 128)] {
            let password = " " + String(repeating: "a", count: size - 2) + " "
            _ = try await register.execute(email: " \(email) ", username: " \(username) ", password: password)
            #expect(repository.account == email)
            #expect(repository.username == username)
            #expect(repository.password == password)
        }
    }
}
