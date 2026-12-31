# №71. Клиент — ленты и поиск
Реализовать чтение каталога по contract.md §§ 1.8–1.10, 2.9, 2.10 и Design/design_v2.md «Каталог». Действия с книгами остаются в №72.
Создать CatalogItem, CatalogFeeds, CatalogRepositoryProtocol, LoadCatalogFeedsUseCase, SearchCatalogUseCase, CatalogRepository, DTO каталога, CatalogView и CatalogViewModel. Подключить в AppDependencies, ContentView, MainView и AccountTabsView, отслеживать изменения библиотеки и дружбы.
В CatalogTests проверить запросы, пагинацию, смену и очистку запроса, устаревшие ответы, ошибку и повтор. На симуляторе проверить состояния Preview, независимые позиции и очистку сеанса. Приёмка по строке 71.
