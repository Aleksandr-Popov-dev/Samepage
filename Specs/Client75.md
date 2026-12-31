# №75. Клиент — сведения о книге
По contract.md §§ 1.10, 2.4, 2.7, 2.9 и Design/design_v2.md «Экран книги» заменить представление меню на полноэкранный общий BookDetailsView. Создать BookDetails для отображения данных из LibraryItem и CatalogItem. Провести источник и атрибуцию через CurrentLibraryItemDTO, LibraryRepository, CatalogRepository и OpenLibraryBookUseCase.
Изменить LibraryView, OtherProfileView, LibraryMenuView, SharedBookMenuView, CatalogBookView, TabNavigationView. Действия уточняются в №76, раскрытие обложки в №77.
В BookDetailsTests и UI-тестах проверить прогресс владельца, нулевой прогресс без записи, сохранение раздела и позиции, заголовок своего профиля и возврат из всех источников. Приёмка по строке 75.

Для BookDetailsUITests на отдельном локальном симуляторе передать через окружение тестов DETAILS_LOGIN и DETAILS_PASSWORD временного читателя, DETAILS_PEER (username друга без полного имени), DETAILS_BOOK (UUID «Метели» в верхнем регистре). Читатель отложил её на 43%, друг читает на 67%. «Аси» у читателя нет. На устройстве не должно быть открытой книги. Не использовать аккаунт владельца.
