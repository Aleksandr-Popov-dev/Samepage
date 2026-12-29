# 23. Загрузить профиль и добавить «Выйти»

Этап 9, клиент. Цель — личный профиль по [§ 2.6](../contract.md#26-профиль), § 1.8, 2.1, 2.3 и [дизайну](../Design/design.md#профиль). Редактирование и библиотека вне задачи.

Создать RefreshProfileUseCase, LogoutUseCase, ProfileHeaderView, AvatarView и ProfileTests. Изменить AuthSession, UserMe, AuthRepositoryProtocol, AuthRepository, SessionService, AuthViewModel, AppDependencies, ContentView, MainView, AccountTabsView, TabNavigationView. Адаптировать AuthRepositoryStub, AuthViewModelTests, MainViewModelTests и SessionTests.

Проверить обновление сохранённой сессии, отсутствие email в профиле, имя и инициалы с фото и без него, сохранность токенов, смену аккаунта во время запроса. При выходе без сети обе вкладки должны показать вход, книга сохраниться. Проверить истечение сессии из фонового запроса, реальный Keychain, сборку, превью и поведение на симуляторе.
