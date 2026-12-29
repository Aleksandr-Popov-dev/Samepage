# 28. Обработать очередь и показать итог

Этап 10, клиент. Цель — очередь и результат по § 1.7, 2.8 contract.md и разделу «Выгрузка из папки» Design/design.md. Системное продолжение и список библиотеки остаются отдельными задачами.

Создать UploadFolderUseCase, UploadFileState, UploadSummary, UploadQueueView и UploadQueueTests. Изменить FolderRepositoryProtocol, FolderRepository, FolderService, FolderUploadViewModel, FolderUploadView, LibraryUploadView, ContentView, AppDependencies и тесты папки. Переиспользовать импорт и POST из №26 с доступом к корню папки.

Проверить сборку, состояния шторки, перекрытие распаковки и отправки без параллельных POST, повтор, дубликат, повреждение, недоступность, 413, отмену, потерю сессии, сохранение итога и причин до нового запуска. Закрытие окна не должно останавливать очередь, смена папки и новый запуск во время обработки недоступны.
