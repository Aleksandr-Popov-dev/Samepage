# №45. Открыть или отложить чужую книгу

Клиент, contract.md §1.4, §2.4, §2.7 и Design/design.md «Чужая библиотека». В LibraryRepository и его протокол добавить POST, в Domain сценарий добавления. Собрать в AppDependencies с OpenLibraryBookUseCase. Подключить меню и состояние OtherProfileView и OtherProfileViewModel, убрать заготовку шторки.

В OtherProfileTests и на симуляторе проверить закрытие, возвращённый сервером ID и позицию, прежний текст при ошибке, отложенную текущую книгу и обновление личных разделов. Записи владельца не меняются.
