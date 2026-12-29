# 14. Отправить открытую книгу после импорта

Этап 5, клиент. Цель — подключить [POST /me/library по § 2.2](../contract.md#22-книга) к успешному импорту согласно § 1.5–1.10 и [строке 14](../plan.md). Сверка при запуске и входе, PUT и выбор позиции при duplicate относятся к строкам 18–19.

## Файлы

- Добавить Domain/Interfaces/LibraryRepositoryProtocol.swift, Domain/UseCases/UploadCurrentBookUseCase.swift, Data/Repository/LibraryRepository.swift и Infrastructure/Network/DTOs/BookUploadDTO.swift, BookUploadResponseDTO.swift.
- В APIRequest и APIClient поддержать фоновое кодирование, два успешных статуса и привязку запроса к пользователю. В SessionService читать пользователя без замены наблюдателя. В CurrentBookStorage записать пару одной операцией. Передать время импорта через CurrentBookRepository, CurrentBookRepositoryProtocol и SaveCurrentBookUseCase. Обновить AuthRepository и APIClientTests для списка допустимых HTTP-статусов.
- Подключить зависимости в AppDependencies и BookViewModel. Добавить BookUploadTests, адаптировать BookTestStorage, BookImportTests, BookPaginationTests, BookReadingTests, BookRestorationTests и CurrentBookStorageTests к изолированным сессиям.

## Приёмка

После сохранения нового EPUB показать страницу и отправить модель, статус, долю и время. Проверить чтение при задержанном ответе, гостевой режим, сбой сети, один повтор конфликта, неизменность локального UUID и прогресса при записи пары. При замене книги отменять отправку, игнорировать поздние ответы прежней книги и аккаунта. Для дубликата сохранить локальное состояние до реализации § 1.6 в задаче 19. Проверить полный набор тестов на iPhone и сценарий этапа с реальным API.
