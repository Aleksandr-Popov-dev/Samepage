# 18. Отправлять последнюю позицию

Этап 7, клиент. Цель — сверка по [§ 1.5–1.7](../contract.md#16-синхронизация), § 2.1–2.3 и [дизайну чтения](../Design/design.md#чтение). Разрешение duplicate относится к №19. Интерфейс и схема хранилища без изменений.

Создать NetworkMonitorServiceProtocol, NetworkMonitorService, ObserveConnectivityUseCase, ProgressUpdateDTO, NetworkMonitorStub. Изменить AppDependencies, ContentView, AuthViewModel, BookViewModel, UploadCurrentBookUseCase, LibraryRepositoryProtocol и LibraryRepository. Дополнить BookUploadTests и BookDownloadTests.

Проверить отправку после локального запуска и входа, свою и чужую пару, гостя, задержку и объединение событий сети и листания, PUT после медленного POST, 404, сбой без автоповтора, замену книги и пользователя. Проверить тело и время запросов. Поворот, начальный сигнал сети и получение книги с сервера сами отправку не запускают. Приёмка — сборка и Swift Testing на iPhone, неизменность экрана чтения.
