import Foundation
@testable import SamePageApp

actor SessionStorageStub: SessionStorageProtocol {
    private var session: AuthSession?

    init(_ session: AuthSession? = nil) {
        self.session = session
    }

    func load() -> AuthSession? { session }

    func save(_ session: AuthSession) {
        self.session = session
    }

    func delete() {
        session = nil
    }

    static func sample(expired: Bool = false) -> AuthSession {
        AuthSession(
            user: UserMe(
                id: UUID(), username: "reader", email: "reader@example.com",
                fullName: "Иван", avatarURL: URL(string: "https://example.com/image.jpg")
            ),
            accessToken: UUID().uuidString,
            refreshToken: UUID().uuidString,
            expiresIn: 900,
            issuedAt: expired ? .now.addingTimeInterval(-901) : .now
        )
    }
}
