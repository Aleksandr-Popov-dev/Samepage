# 04. Формы входа и регистрации

Цель — открыть общую форму при запуске и показать пользователя из успешного ответа. Основание — [строка 04](../plan.md#2-регистрация-и-вход), [контракт § 1.8–1.10](../contract.md#18-аккаунт-и-сессия) и [§ 2.3](../contract.md#23-вход-и-регистрация), [форма](../Design/design.md#вход-и-регистрация), [общие ошибки](../Design/design.md#общие-ошибки) и [правила клиента](../AGENTS.md#5-зона-клиент).

## Границы и файлы

Зона — клиент. Относительно `SamePageApp/SamePageApp/` изменить `App/ContentView.swift` и создать следующие файлы.

- `App/AppDependencies.swift`, `App/AuthPreview.swift` — сборка зависимостей с единым адресом API и состояния для предпросмотра в Debug.
- `Domain/Entities/{UserMe,AuthSession,AuthError}.swift`, `Domain/Interfaces/AuthRepositoryProtocol.swift`, `Domain/UseCases/{LoginUseCase,RegisterUseCase}.swift` — результат, ошибки и проверка полей перед запросом.
- `Infrastructure/Network/APIClient.swift`, `Infrastructure/Network/DTOs/{AuthResponseDTO,UserMeDTO,ErrorResponseDTO}.swift`, `Data/Repository/AuthRepository.swift` — запросы, разбор ответов и преобразование данных.
- `Presentation/Screens/Auth/AuthViewModel/AuthViewModel.swift`, `Presentation/Screens/Auth/AuthView/AuthView.swift` — состояние, действия и стандартная форма SwiftUI.

Создать в `SamePageApp/SamePageAppTests/` файлы `AuthRepositoryStub.swift`, `AuthUseCaseTests.swift`, `AuthRepositoryTests.swift`, `AuthViewModelTests.swift`, `AuthPreviewTests.swift`. В `SamePageApp/SamePageAppUITests/` добавить `AuthUITests.swift`. После проверки изменить только статус 04 в плане.

Сессия остаётся в памяти. Вкладки, синхронизация книги, Keychain, обновление и восстановление сессии, выход и итоговое оформление находятся за пределами задачи. Настройки Xcode и бэкенд не менять.

## Сценарии и приёмка

1. Проверить порядок полей, русские подписи и ошибки, клавиатуру email, отключение автозамены и заглавных букв, типы автозаполнения. При переключении сохранить общее первое поле и отдельный username. Проверить сброс ошибки и пароля.
2. Проверить пустые поля, формат и границы регистрации, обрезку внешних пробелов идентификаторов и неизменность пароля. При входе не применять ограничения регистрации. Невалидная форма не вызывает репозиторий.
3. Проверить метод, путь, JSON, успешные ответы обеих ручек, ошибки 401, 409, 422, недоступность сети и сервера, повреждённый ответ. Запрос блокирует повторную отправку и смену режима. После ошибки значения сохраняются для повтора.
4. Проверить Swift Testing, предпросмотры пустых форм, загрузки, ошибок и успеха, XCUIAutomation и сборку без новых предупреждений на iPhone с iOS 27. Для проверки регистрации и обоих способов входа использовать реальный локальный API с изолированной базой. После успеха на экране виден @username из ответа. Проверить diff.

## Уточнение 04 по запросу владельца. Общий клиент и правила полей

В пределах тех же слоёв выделить общие правила значений в Domain, оставив в UseCase порядок действий, выбор правила и ошибки. Основание — [§ 1.9](../contract.md#19-соглашения-api), [§ 2.3](../contract.md#23-вход-и-регистрация) и [разделение общих правил и сценариев в Clean Architecture](https://blog.cleancoder.com/uncle-bob/2012/08/13/the-clean-architecture.html).

- В `Domain/Validators/` создать `TextValidator.swift` и `TextFieldValidator.swift`. Проверки непустой строки, длины, шаблона и адреса комбинируются с опциональной обрезкой внешних пробелов. Обновить оба UseCase. Пароль остаётся без преобразований.
- В `Infrastructure/Network/` создать `APIRequest.swift` и `HTTPMethod.swift`, изменить `APIClient.swift`. Один экземпляр на граф приложения собирает запрос по параметрам репозитория. Поддержать параметры URL, заголовки, необязательное тело JSON, проверку статуса и ответы с JSON или без тела. Общие ошибки выделить из `AuthError.swift` в `Domain/Entities/APIError.swift`.
- Обновить `App/{MyApp,ContentView,AppDependencies,AuthPreview}.swift`, `AuthRepository.swift` и `AuthViewModel.swift`. Сохранить тексты и поведение формы. Другие ручки и хранение сессии не добавлять.
- Добавить `APIClientTests.swift` и `TextFieldValidatorTests.swift`, обновить тесты репозитория, модели представления и сборки приложения. Проверить разные методы на одном клиенте, кодирование данных, отсутствие переноса параметров между запросами, правила отдельно и в сценариях, затем всю схему на iPhone.
