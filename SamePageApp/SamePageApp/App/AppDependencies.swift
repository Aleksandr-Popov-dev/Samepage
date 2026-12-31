import SwiftUI
import BackgroundTasks
import Foundation
import SwiftData

struct AppDependencies {
    private let sessions: SessionService
    private let client: APIClient

    private let currentBook: CurrentBookRepository

    init(sessionStorage: any SessionStorageProtocol = KeychainSessionStorage(service: "SamePage.AuthSession"),
         bookDirectory: URL = URL.applicationSupportDirectory.appending(path: "CurrentBook"),
         bookConfiguration: ModelConfiguration = ModelConfiguration()) {
        currentBook = CurrentBookRepository(storage: CurrentBookStorage(
            directory: bookDirectory, configuration: bookConfiguration
        ))
        sessions = SessionService(storage: sessionStorage, refresh: AuthRepository.refresh)
        let session = URLSession(configuration: .ephemeral)
        client = APIClient(baseURL: "http://127.0.0.1:8000/api/v1", sessions: sessions) { request in
            try await session.data(for: request)
        }
    }

    func makeCatalogViewModel() -> CatalogViewModel {
        let repo = CatalogRepository(client: client)
        return CatalogViewModel(
            load: LoadCatalogFeedsUseCase(repository: repo),
            search: SearchCatalogUseCase(repository: repo),
            add: AddCatalogBookUseCase(repository: repo),
            open: OpenLibraryBookUseCase(
                repository: LibraryRepository(client: client, sessions: sessions, storage: currentBook.storage),
                paginate: PaginateBookUseCase(service: PaginationService())
            )
        )
    }

    func makeCoverLoader() -> LoadCoverUseCase {
        LoadCoverUseCase(repository: CoverRepository(client: client, sessions: sessions, storage: currentBook.storage))
    }

    func makeBookViewModel(defaults: UserDefaults? = .standard) -> BookViewModel {
        let repository = BookRepository(parser: EpubParserService())
        let library = LibraryRepository(client: client, sessions: sessions, storage: currentBook.storage)
        return BookViewModel(
            importBook: ImportBookUseCase(repository: repository),
            paginateBook: PaginateBookUseCase(service: PaginationService()),
            restoreBook: RestoreCurrentBookUseCase(repository: currentBook, library: library),
            saveBook: SaveCurrentBookUseCase(repository: currentBook),
            savePosition: SaveReadingPositionUseCase(repository: currentBook),
            uploadBook: UploadCurrentBookUseCase(repository: library),
            findDefinition: FindDefinitionUseCase(service: DictionaryService()),
            preferences: defaults.map { ReaderSettingsUseCase(repository: ReaderSettingsRepository(defaults: $0)) },
            connectivity: ObserveConnectivityUseCase(service: NetworkMonitorService())
        )
    }

    func makeRecommendationViewModel() -> RecommendationViewModel {
        let library = LibraryRepository(client: client, sessions: sessions, storage: currentBook.storage)
        return RecommendationViewModel(
            library: LoadLibraryUseCase(repository: library),
            friends: LoadRecipientsUseCase(repository: FriendsRepository(client: client)),
            importer: ImportBookUseCase(repository: BookRepository(parser: EpubParserService())),
            send: SendRecommendationUseCase(repository: RecommendationRepository(client: client))
        )
    }

    func makeOtherProfileViewModel() -> OtherProfileViewModel {
        let repository = FriendsRepository(client: client)
        let library = LibraryRepository(client: client, sessions: sessions, storage: currentBook.storage)
        return OtherProfileViewModel(
            remove: RemoveFriendUseCase(repository: repository),
            load: LoadOtherProfileUseCase(repository: repository),
            add: AddSharedBookUseCase(repository: library),
            open: OpenLibraryBookUseCase(repository: library, paginate: PaginateBookUseCase(service: PaginationService()))
        )
    }

    func makeFriendsViewModel() -> FriendsViewModel {
        let repository = FriendsRepository(client: client)
        return FriendsViewModel(
            search: SearchUsersUseCase(repository: repository),
            load: LoadInvitationsUseCase(repository: repository),
            send: SendInvitationUseCase(repository: repository),
            respond: RespondToInvitationUseCase(repository: repository),
            recommendations: LoadRecommendationsUseCase(repository: RecommendationRepository(client: client)),
            answer: RespondToRecommendationUseCase(repository: RecommendationRepository(client: client)),
            open: OpenLibraryBookUseCase(
                repository: LibraryRepository(client: client, sessions: sessions, storage: currentBook.storage),
                paginate: PaginateBookUseCase(service: PaginationService())
            )
        )
    }

    func makeLibraryViewModel() -> LibraryViewModel {
        let repo = LibraryRepository(client: client, sessions: sessions, storage: currentBook.storage)
        return LibraryViewModel(
            load: LoadLibraryUseCase(repository: repo),
            open: OpenLibraryBookUseCase(repository: repo, paginate: PaginateBookUseCase(service: PaginationService())),
            change: ChangeLibraryStatusUseCase(repository: repo),
            remove: DeleteLibraryBookUseCase(repository: repo)
        )
    }

    func makeFolderUploadViewModel() -> FolderUploadViewModel {
        let service = FolderService(bookmark: URL.applicationSupportDirectory.appending(path: "UploadFolder.bookmark"))
        let repo = FolderRepository(service: service, books: BookRepository(parser: EpubParserService()))
        return FolderUploadViewModel(
            select: SelectFolderUseCase(repository: repo), find: FindBooksUseCase(repository: repo),
            queue: UploadFolderUseCase(
                repository: repo, upload: UploadLibraryBookUseCase(repository: LibraryRepository(
                    client: client, sessions: sessions, storage: currentBook.storage
                ))
            ),
            background: ContinueUploadUseCase(service: BackgroundUploadService(
                storage: UploadCheckpointStorage(defaults: .standard),
                bundleID: Bundle.main.bundleIdentifier ?? ""
            ))
        )
    }

    func makeLibraryUploadViewModel() -> LibraryUploadViewModel {
        LibraryUploadViewModel(
            importer: ImportBookUseCase(repository: BookRepository(parser: EpubParserService())),
            upload: UploadLibraryBookUseCase(repository: LibraryRepository(
                client: client, sessions: sessions, storage: currentBook.storage
            ))
        )
    }

    func makeAuthViewModel() -> AuthViewModel {
        let repository = AuthRepository(client: client, sessions: sessions)
        return AuthViewModel(
            restore: RestoreSessionUseCase(repository: repository),
            login: LoginUseCase(repository: repository),
            register: RegisterUseCase(repository: repository),
            refresh: RefreshProfileUseCase(repository: repository),
            logout: LogoutUseCase(repository: repository),
            saveProfile: SaveProfileUseCase(repository: repository)
        )
    }
}

#if DEBUG
extension CatalogView {
    static func preview(
        query: String = "", empty: Bool = false, loading: Bool = false, error: String? = nil
    ) -> some SwiftUI.View {
        let model = AppDependencies().makeCatalogViewModel()
        let items = ["Метель", "Гробовщик", "Станционный смотритель"].map {
            CatalogItem(id: UUID(), title: $0, author: "А. С. Пушкин")
        }
        model.preview(items: empty ? [] : items, query: query, loading: loading, error: error)
        return CatalogView(model: model).preferredColorScheme(.dark)
    }
}
#endif

#if DEBUG
extension CatalogBookView {
    static func preview(saved: Bool, busy: Bool = false, error: String? = nil) -> some View {
        let model = AppDependencies().makeCatalogViewModel()
        let id = UUID()
        let entry = LibraryItem(id: id, title: "Метель", author: "А. С. Пушкин", language: "ru",
                                status: .reading, progress: 0.25, updatedAt: .now)
        model.previewSelection(
            CatalogItem(id: id, title: entry.title, author: entry.author, libraryItem: saved ? entry : nil),
            busy: busy, error: error
        )
        return CatalogBookView(model: model) { _, _ in }
    }
}
#endif
