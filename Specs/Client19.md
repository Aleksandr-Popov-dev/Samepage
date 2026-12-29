# 19. Разрешить расхождения при повторном импорте

Этап 7, клиент. Цель — реализовать матрицу [§ 2.2](../contract.md#22-книга) по § 1.4–1.7. Отдельные действия библиотеки и изменения API вне задачи.

Создать BookUploadResult, LibraryBookStatus и ReadingProgress в Domain/Entities. Изменить BookUploadResponseDTO, LibraryRepositoryProtocol, LibraryRepository, SessionService, CurrentBookStorage, UploadCurrentBookUseCase, BookViewModel, BookUploadTests и BookDownloadTests (дождаться отправки до очистки временной БД).

Проверить все статусы до и после первого перелистывания во время POST. Сверить страницу, статус, UUID, точную долю PUT и количество запросов. Проверить одну запись пары, позиции и признака в SwiftData, поздние ответы старой книги и сессии, поворот и повторный запуск. Критерии — успешная сборка и тесты на симуляторе, проверка повторного импорта с локальным API.
