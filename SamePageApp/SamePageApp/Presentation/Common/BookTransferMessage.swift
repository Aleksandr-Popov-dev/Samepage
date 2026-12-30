import Foundation

enum BookTransferMessage {
    static func reason(_ error: Error) -> String {
        if let api = error as? APIError {
            return switch api {
            case .offline: "Нет подключения к интернету."
            case .unavailable: "Сервер недоступен, попробуйте позже."
            case .invalidResponse: "Не удалось обработать ответ сервера."
            case .server(_, _, let message): message
            }
        }
        return switch error as? BookImportError {
        case .accessDenied, nil: "Не удалось получить доступ к файлу."
        case .unsupportedFormat: "Неподдерживаемый формат файла. Выберите книгу в формате EPUB."
        case .damagedArchive: "Файл книги повреждён и не может быть распакован."
        case .tooLarge: "Файл книги слишком большой."
        case .invalidStructure: "Некорректная структура EPUB: не удалось найти содержимое книги."
        case .protectedContent: "Книга защищена от копирования (DRM) и не может быть открыта."
        case .noText: "В книге не найдено текста для чтения."
        }
    }
}
