import Foundation

struct AppDependencies {
    private let client: APIClient

    init() {
        let session = URLSession(configuration: .ephemeral)
        client = APIClient(baseURL: "http://127.0.0.1:8000/api/v1") { request in
            try await session.data(for: request)
        }
    }

    func makeAuthViewModel() -> AuthViewModel {
        let repository = AuthRepository(client: client)
        return AuthViewModel(
            login: LoginUseCase(repository: repository),
            register: RegisterUseCase(repository: repository)
        )
    }
}
