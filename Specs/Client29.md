# 29. Продолжить выгрузку в фоне

Этап 10, клиент. Цель — системное продолжение очереди по § 2.8 contract.md и разделу «Выгрузка из папки» Design/design.md. Владелец согласовал настройки Xcode и Info.plist.

Добавить Info.plist, BackgroundUploadServiceProtocol, BackgroundUploadService, ContinueUploadUseCase, UploadCheckpoint, UploadCheckpointStorage, BackgroundUploadStub и BackgroundUploadTests. Изменить app target в project.pbxproj, AppDependencies, ContentView, FolderUploadViewModel, UploadSummary. Без новых пакетов и изменения API.

Для каждого запуска зарегистрировать уникальную задачу. Передавать прогресс, системную отмену и истечение времени в ту же очередь. При отказе планировщика оставить возможность обычной выгрузки. Сохранять по пользователю пять счётчиков и ошибки до новой выгрузки. Проверить симулятор, сборку iOS, итог после прерывания, состав Info.plist. На физическом iPhone сверить системный прогресс, отмену, прерывание и итог при возврате.
