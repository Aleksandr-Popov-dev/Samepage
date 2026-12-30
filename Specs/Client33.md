# 33. Подключить меню книги и чтение

Этап 11, клиент. Цель — чтение и статусы по § 1.2, 1.4–1.6, 2.7 contract.md и меню из Design/design.md. Удаление и отправка рекомендации остаются для №35 и №49.

Создать LibraryActionRepositoryProtocol, OpenLibraryBookUseCase, ChangeLibraryStatusUseCase, LibraryMenuView и LibraryActionTests. Изменить LibraryRepository, CurrentBookStorage, AppDependencies, MainView, BookViewModel, LibraryViewModel, LibraryView и LibraryListTests.

Проверить меню и разделы, повторное использование локального текста по паре, чтение с сохранённой доли и с начала, ошибку скачивания и PUT, последний лист и закрытие, защиту от повторного действия и смены аккаунта. Проверить сборку, тесты, состояния интерфейса и переходы на симуляторе.
