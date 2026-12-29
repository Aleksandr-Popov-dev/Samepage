# 20. Собрать три вкладки

Этап 8, клиент. Цель — [навигация](../Design/design.md#навигация) по [§ 2.1–2.3](../contract.md#21-запуск-и-навигация). Вкладки после входа обозначить заголовками. Маршруты относятся к №21, оформление и загрузка профиля — к следующим этапам.

Создать MainTab, MainViewModel, MainView, MainTabBarView и MainViewModelTests. Изменить ContentView, AuthSessionView, BookView, BookViewModel, AuthPreviewTests, AuthUITests и LaunchTests.

Проверить начальную вкладку, общую форму, вход и истечение сессии, возврат к чтению, нажатия по третям и неизменность позиции и разбиения. Панель доступна при выборе книги, ошибке и загрузке. Проверки — Swift Testing, рендер состояний и XCUIAutomation на iPhone.
