import Foundation

nonisolated struct AuthSession: Codable, Equatable, Sendable {
    let user: UserMe
    let accessToken: String
    let refreshToken: String
    let expiresIn: Int
    let expiresAt: Date

    init(user: UserMe, accessToken: String, refreshToken: String, expiresIn: Int, issuedAt: Date = .now) {
        self.user = user
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresIn = expiresIn
        expiresAt = issuedAt.addingTimeInterval(TimeInterval(expiresIn))
    }
}
