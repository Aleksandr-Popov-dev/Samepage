# 27. Выбрать папку и найти EPUB

Этап 10, клиент. Цель — выбор и поиск по § 2.8 contract.md и разделу «Выгрузка из папки» Design/design.md. Обработка очереди и системный фон вне задачи.

Создать UploadFolder, FolderRepositoryProtocol, FolderRepository, FolderService, SelectFolderUseCase, FindBooksUseCase, FolderUploadViewModel, FolderUploadView, FolderUploadTests. Обновить сборку в AppDependencies, ContentView, превью MainView, AccountTabsView, AccountSheetView, кнопки TabNavigationView и LibraryUploadView, переход в TabNavigationUITests.

Проверить реальную закладку, повторное открытие, отмену и недоступность, рекурсивный обход по пути без скрытых файлов, пустую папку, регистр расширения и распознавание iCloud. Файлы запрашивать у провайдера при обработке. Проверить состояния шторки, сборку и тесты на симуляторе.
