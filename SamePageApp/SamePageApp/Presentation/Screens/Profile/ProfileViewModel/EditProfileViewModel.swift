import Combine
import Foundation
import ImageIO
import UniformTypeIdentifiers

@MainActor
final class EditProfileViewModel: ObservableObject {
    // MARK: - Published

    @Published private(set) var name: String
    @Published private(set) var preview: CGImage?
    @Published private(set) var error: String?
    @Published private(set) var busy = false

    // MARK: - Dependencies

    let user: UserMe
    private let saveProfile: SaveProfileUseCase
    private var avatar: Data?

    // MARK: - Init

    init(user: UserMe, save: SaveProfileUseCase) {
        self.user = user
        name = user.fullName
        saveProfile = save
    }

    // MARK: - Public Methods

    func setName(_ value: String) {
        name = value
    }

    func choosePhoto(_ load: () async throws -> Data?) async {
        guard busy == false else { return }
        busy = true
        defer { busy = false }
        do {
            let data = try await load()
            try Task.checkCancellation()
            guard let data else { throw APIError.invalidResponse }
            guard data.count <= 5 * 1024 * 1024 else {
                error = "Файл больше 5 МБ"
                return
            }
            guard let image = await Self.thumbnail(data) else { throw APIError.invalidResponse }
            try Task.checkCancellation()
            preview = image
            avatar = data
            error = nil
        } catch is CancellationError {
            return
        } catch {
            self.error = "Поддерживаются JPEG, PNG и HEIC"
        }
    }

    func save() async -> Bool {
        guard busy == false else { return false }
        busy = true
        defer { busy = false }
        do {
            try await saveProfile.execute(user: user, name: name, avatar: avatar)
            return true
        } catch ProfileError.nameTooLong {
            error = "Некорректные данные запроса"
            return false
        } catch {
            self.error = switch error as? APIError {
            case .offline: "Нет подключения к интернету."
            case .server(_, _, let message): message
            case .invalidResponse: "Не удалось обработать ответ сервера."
            default: "Сервер недоступен, попробуйте позже."
            }
            return false
        }
    }

    // MARK: - Private Methods

    @concurrent
    private static func thumbnail(_ data: Data) async -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?,
              [UTType.jpeg, .png, .heic].contains(where: { $0.identifier == type }) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 300
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    #if DEBUG
    func configurePreview(busy: Bool, error: String?) {
        self.busy = busy
        self.error = error
    }
    #endif
}
