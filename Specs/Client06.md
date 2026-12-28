# 06. Сохранение входа между запусками

Цель — восстанавливать пользователя локально и обеспечивать защищённые запросы общей сессией. Основание — [этап 2, строка 06](../plan.md#2-регистрация-и-вход), [§ 1.2](../contract.md#12-хранение-на-устройстве), [§ 1.8–1.9](../contract.md#18-аккаунт-и-сессия), [§ 2.3](../contract.md#23-вход-и-регистрация), [состояния формы](../Design/design.md#вход-и-регистрация) и [проверки клиента](../AGENTS.md#8-перед-завершением-задачи).

## Границы и файлы

Зона — клиент. Относительно `SamePageApp/SamePageApp/` создать следующие файлы.

- `Domain/Interfaces/SessionStorageProtocol.swift`, `Domain/UseCases/RestoreSessionUseCase.swift` — хранение и восстановление с уведомлением об изменениях.
- `Infrastructure/Storage/KeychainSessionStorage.swift`, `Infrastructure/Services/SessionService.swift` — одна запись Keychain на устройстве, общая сессия и согласование обновлений.

Изменить `Domain/Entities/{AuthSession,UserMe}.swift`, `Domain/Interfaces/AuthRepositoryProtocol.swift`, `Data/Repository/AuthRepository.swift`, `Infrastructure/Network/APIClient.swift`, `App/{AppDependencies,ContentView,AuthPreview}.swift`, `Presentation/Screens/Auth/AuthView/AuthView.swift` и `Presentation/Screens/Auth/AuthViewModel/AuthViewModel.swift`. Сохранить единственный сетевой клиент. Параметры запроса обновления задаёт репозиторий.

В `SamePageApp/SamePageAppTests/` создать `SessionStorageStub.swift`, `KeychainSessionStorageTests.swift`, `SessionTests.swift`. Обновить `APIClientTests.swift`, `AuthRepositoryTests.swift`, `AuthRepositoryStub.swift`, `AuthViewModelTests.swift`. После приёмки изменить только статус 06 в плане. Выход, загрузка профиля, навигация, оформление и изменения бэкенда вне задачи.

## Приёмка

1. Проверить запись, замену и чтение пользователя, пары токенов и абсолютного срока одним элементом Keychain. Восстановление не обращается к сети. Проверить начальное ожидание, отсутствие записи, успешный вход и возврат к форме с пояснением.
2. Проверить Bearer на защищённых запросах и его отсутствие на всех `auth/*`. При истечении срока обновить пару до отправки. Проверить однократный повтор после 401, общий refresh для параллельных запросов и запоздалый 401 со старой парой.
3. При сетевой ошибке, таймауте и 5xx сохранить сессию. При 401 с кодом `invalid_refresh_token` от refresh удалить запись и вернуть форму даже при фоновом запросе. Проверить, что старый ответ не затрагивает новую сессию.
4. Выполнить Swift Testing, XCUIAutomation, проверить предпросмотры и сборку без новых предупреждений. Для защищённых запросов использовать тестовый транспорт. С реальным локальным API пройти проверку этапа 2 на отдельных чистых симуляторах iPhone с iOS 27. Проверить diff и отсутствие секретов в логах.
