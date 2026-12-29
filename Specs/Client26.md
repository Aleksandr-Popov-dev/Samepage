# 26. Выгрузить одну книгу

Этап 10, клиент. Цель — добавить EPUB по § 1.7, 2.2, 2.7 contract.md и разделу «Выгрузка одной книги» Design/design.md. Загрузка списка и папки вне задачи.

Создать UploadLibraryBookUseCase, LibraryUploadViewModel, LibraryUploadView и LibraryUploadTests. Изменить тип статуса POST в LibraryRepositoryProtocol, LibraryRepository и вызове UploadCurrentBookUseCase. Изменить AppDependencies, ContentView, MainView, AccountTabsView, TabNavigationView. Использовать текущие ImportBookUseCase и LibraryRepository без записи в читалку.

Проверить сборку, состояния интерфейса, отмену, блокировку параллельного запуска, 201, дубликат, повтор с новым UUID, смену сессии, повреждённый EPUB и ошибку сети. Проверить тело POST, отсутствие записи локальной пары и изменения прогресса.
