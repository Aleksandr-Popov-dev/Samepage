# 25. Подключить «Редактировать профиль»

Этап 9, клиент. Цель — форма из [дизайна](../Design/design.md#личные-данные) и операции по [§ 2.6](../contract.md#26-профиль). Библиотека и изменения API вне задачи.

Создать ProfileError, SaveProfileUseCase, EditProfileViewModel, EditProfileView и ProfileEditTests. Обновить AuthRepositoryProtocol, AuthRepository, SessionService, APIRequest, APIClient, AppDependencies, AuthViewModel, TabNavigationView, AccountSheetView и соответствующие тестовые вызовы и заглушку.

До сохранения держать правки в форме. Проверить отмену, пустое имя и лимит, системный выбор, тип и размер, multipart, Keychain и обновление общей сессии. При ошибке второго запроса попытаться вернуть прежнее имя. Исключить перезапись запоздалым GET. Проверить тесты логики, сборку, состояния формы и сценарий на симуляторе.
