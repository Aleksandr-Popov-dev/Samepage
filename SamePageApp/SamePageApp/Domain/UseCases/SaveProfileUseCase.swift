import Foundation

struct SaveProfileUseCase {
    let repository: any AuthRepositoryProtocol

    func execute(user: UserMe, name: String, avatar: Data?) async throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.unicodeScalars.count <= 100 else {
            throw ProfileError.nameTooLong
        }
        try await repository.saveProfile(user: user, name: trimmed, avatar: avatar)
    }
}
