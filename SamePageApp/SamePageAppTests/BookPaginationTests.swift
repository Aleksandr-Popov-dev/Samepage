import Foundation
import Testing
@testable import SamePageApp

@MainActor
struct BookPaginationTests {
    private let compact = CGSize(width: 375, height: 720)
    private let wide = CGSize(width: 720, height: 375)

    private func model(service: PaginationServiceStub) -> BookViewModel {
        let repository = BookRepository(parser: EpubParserService())
        let storage = BookTestStorage.repository()
        return BookViewModel(
            importBook: ImportBookUseCase(repository: repository),
            paginateBook: PaginateBookUseCase(service: service),
            restoreBook: RestoreCurrentBookUseCase(repository: storage),
            saveBook: SaveCurrentBookUseCase(repository: storage),
            savePosition: SaveReadingPositionUseCase(repository: storage),
            uploadBook: BookTestStorage.guestUpload(storage)
        )
    }

    @Test
    func usesOneBasedFractionAndClampsPageIndex() {
        #expect(ReadingPosition(currentPage: 0, totalPages: 4).progress == 0.25)
        #expect(ReadingPosition(currentPage: 3, totalPages: 4).progress == 1)
        #expect(ReadingPosition(currentPage: 0, totalPages: 1).progress == 1)
        #expect(ReadingPosition(progress: 0, totalPages: 10).currentPage == 0)
        #expect(ReadingPosition(progress: 0.25, totalPages: 10).currentPage == 2)
        #expect(ReadingPosition(progress: 0.24, totalPages: 10).currentPage == 1)
        #expect(ReadingPosition(progress: 1, totalPages: 10).currentPage == 9)
        #expect(ReadingPosition(progress: 1.5, totalPages: 10).currentPage == 9)
        #expect(ReadingPosition(progress: -0.5, totalPages: 10).currentPage == 0)
    }

    @Test
    func useCaseReturnsCompleteLayoutAndRestoresLastPage() async throws {
        let useCase = PaginateBookUseCase(service: PaginationServiceStub())
        let source = Book(id: UUID(), title: "Тест", author: "", language: "", formatVersion: 1, chapters: [])
        let result = try await useCase.execute(
            source, style: PageStyle(size: compact), previous: ReadingPosition(currentPage: 3, totalPages: 4)
        )
        #expect(result?.bookID == source.id)
        #expect(result?.position == ReadingPosition(currentPage: 9, totalPages: 10))
        #expect(result?.pages.count == 10)
    }

    @Test
    func resizingUsesPreviousFractionAndFailedImportKeepsPages() async throws {
        let url = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: url) }
        let model = model(service: PaginationServiceStub())
        await model.openFile(url)
        let original = try #require(model.book)
        await model.paginate(for: compact, position: ReadingPosition(currentPage: 5, totalPages: 10))
        await model.paginate(for: .zero)
        await model.paginate(for: wide)
        #expect(model.pagination?.position == ReadingPosition(currentPage: 1, totalPages: 4))
        #expect(model.book == original)
        await model.openFile(url.appendingPathExtension("pdf"))
        #expect(model.pagination?.bookID == original.id)
        #expect(model.pagination?.pages.first?.style.size == wide)
        #expect(model.errorMessage != nil)
    }

    @Test
    func newBookCancelsPendingLayoutAndIgnoresLateResult() async throws {
        let url = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: url) }
        let service = PaginationServiceStub(delayFirst: true)
        let model = model(service: service)
        await model.openFile(url)
        let oldID = try #require(model.book?.id)
        let task = Task { await model.paginate(for: compact) }
        await service.waitForFirstRequest()
        #expect(model.isPaginating)
        #expect(model.pagination == nil)
        await model.openFile(url)
        await service.resumeFirstRequest()
        await task.value
        #expect(await service.cancelled)
        #expect(model.book?.id != oldID)
        #expect(model.pagination?.bookID == model.book?.id)
        #expect(model.pagination?.position.currentPage == 0)
        #expect(model.isPaginating == false)
    }

    @Test
    func secondSizeWinsEvenWhenFirstLayoutFinishesLast() async throws {
        let url = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: url) }
        let service = PaginationServiceStub(delayFirst: true)
        let model = model(service: service)
        await model.openFile(url)
        let task = Task { await model.paginate(for: compact) }
        await service.waitForFirstRequest()
        await model.paginate(for: wide)
        await service.resumeFirstRequest()
        await task.value
        #expect(await service.cancelled)
        #expect(model.pagination?.pages.first?.style.size == wide)
        #expect(model.pagination?.position.totalPages == 4)
        #expect(model.isPaginating == false)
    }

    @Test
    func cancellingCallerStopsLoadingWithoutPublishingPages() async throws {
        let url = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: url) }
        let service = PaginationServiceStub(delayFirst: true)
        let model = model(service: service)
        await model.openFile(url)
        let task = Task { await model.paginate(for: compact) }
        await service.waitForFirstRequest()
        task.cancel()
        await service.resumeFirstRequest()
        await task.value
        #expect(await service.cancelled)
        #expect(model.isPaginating == false)
        #expect(model.pagination == nil)
    }
}
