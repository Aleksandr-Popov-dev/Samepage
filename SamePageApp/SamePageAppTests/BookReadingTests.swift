import Foundation
import ImageIO
import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct BookReadingTests {
    private let size = CGSize(width: 402, height: 780)

    private func makeModel(service: PaginationServiceStub) -> BookViewModel {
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
    func cancellationPreservesEmptyAndErrorScreens() async throws {
        let model = BookTestStorage.dependencies().makeBookViewModel()
        await model.handleSelection(.failure(CocoaError(.userCancelled)))
        guard case .empty = model.state else {
            Issue.record("После отмены должно остаться предложение открыть книгу")
            return
        }
        await model.handleSelection(.failure(CocoaError(.fileReadNoPermission)))
        let message = try #require(model.errorMessage)
        #expect(message == "Не удалось получить доступ к файлу.")
        #expect(model.state.allowsSelection)
        await model.handleSelection(.failure(CancellationError()))
        #expect(model.errorMessage == message)
        model.returnToBook()
        #expect(model.errorMessage == message)
    }

    @Test
    func singlePageFinishesAtOpenAndCanRetryDamagedFile() async throws {
        let model = BookTestStorage.dependencies().makeBookViewModel()
        await model.paginate(for: size)
        var fixture = EpubFixture()
        fixture.files["OPS/b.xhtml"] = "<html><body/></html>"
        let damaged = try fixture.write(Data("bad".utf8))
        defer { try? FileManager.default.removeItem(at: damaged) }
        let url = try fixture.write()
        defer { try? FileManager.default.removeItem(at: url) }
        await model.handleSelection(.success(damaged))
        guard case .error(_, false) = model.state else {
            Issue.record("Ожидалась ошибка без предыдущей книги")
            return
        }
        await model.handleSelection(.success(url))
        guard case .reading(_, let counter) = model.state else {
            Issue.record("Ожидалась готовая страница")
            return
        }
        #expect(counter == "1 / 1")
        #expect(model.status == .finished)
        #expect(model.state.allowsSelection == false)
        model.tapPage(at: 401)
        model.tapPage(at: 1)
        #expect(model.pagination?.position.currentPage == 0)
        await model.handleSelection(.success(damaged))
        #expect(model.errorMessage == nil)
    }

    @Test
    func shortChaptersStartOnSeparatePages() async throws {
        let model = BookTestStorage.dependencies().makeBookViewModel()
        await model.paginate(for: size)
        let url = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: url) }
        await model.handleSelection(.success(url))
        let layout = try #require(model.pagination)
        #expect(layout.pages.count == 2)
        #expect(layout.currentPage.lines.first?.kind == .bookTitle)
        #expect(layout.currentPage.lines.filter { $0.kind == .chapterTitle }.map(\.text) == ["Первая глава"])
        #expect(model.status == .reading)
        model.tapPage(at: 400)
        let next = try #require(model.pagination?.currentPage)
        #expect(next.lines.first?.kind == .chapterTitle)
        #expect(next.lines.map(\.text) == ["Глава 2", "Финал."])
        #expect(model.status == .finished)
        model.tapPage(at: 1)
        #expect(model.pagination?.currentPage == layout.currentPage)
    }

    @Test
    func waitsForAllPagesAndIgnoresInputWhileLoading() async throws {
        let service = PaginationServiceStub(delayFirst: true)
        let model = makeModel(service: service)
        await model.paginate(for: size)
        let url = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: url) }
        let task = Task { await model.handleSelection(.success(url)) }
        await service.waitForFirstRequest()
        if case .loading = model.state {
            #expect(model.state.allowsSelection == false)
        } else {
            Issue.record("Во время разбивки должна оставаться загрузка")
        }
        model.tapPage(at: 400)
        await model.handleSelection(.failure(CocoaError(.fileReadNoPermission)))
        #expect(model.pagination == nil)
        #expect(model.status == nil)
        #expect(model.errorMessage == nil)
        await service.resumeFirstRequest()
        await task.value
        #expect(model.pagination?.position == ReadingPosition(currentPage: 0, totalPages: 4))
        #expect(model.status == .reading)
    }

    @Test
    func thirdsAndBoundariesPreserveFinishedStatus() async throws {
        let model = makeModel(service: PaginationServiceStub())
        await model.paginate(for: size)
        let url = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: url) }
        await model.openFile(url)
        for x: CGFloat in [0, 134, 200, 267] { model.tapPage(at: x) }
        #expect(model.pagination?.position.currentPage == 0)
        model.tapPage(at: 268)
        guard case .reading(_, let counter) = model.state else {
            Issue.record("Нет страницы после перелистывания")
            return
        }
        #expect(counter == "2 / 4")
        #expect(model.status == .reading)
        for _ in 0..<4 { model.tapPage(at: 400) }
        #expect(model.pagination?.position.currentPage == 3)
        #expect(model.status == .finished)
        model.tapPage(at: 133)
        #expect(model.pagination?.position.currentPage == 2)
        #expect(model.status == .finished)
        await model.paginate(for: CGSize(width: 375, height: 720))
        #expect(model.status == .finished)
    }

    @Test
    func returnFromErrorRestoresSamePage() async throws {
        let model = makeModel(service: PaginationServiceStub())
        await model.paginate(for: size)
        let url = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: url) }
        await model.openFile(url)
        model.tapPage(at: 350)
        let id = try #require(model.book?.id)
        await model.openFile(url.appendingPathExtension("pdf"))
        guard case .error(_, true) = model.state else {
            Issue.record("Ожидалась ошибка с возвратом к книге")
            return
        }
        model.tapPage(at: 350)
        await model.handleSelection(.failure(CocoaError(.userCancelled)))
        #expect(model.errorMessage != nil)
        model.returnToBook()
        #expect(model.errorMessage == nil)
        #expect(model.pagination?.position.currentPage == 1)
        #expect(model.pagination?.bookID == id)
        #expect(model.status == .reading)
    }

    #if DEBUG
    @Test
    func rendersBookPreviews() throws {
        for preview in BookPreview.allCases {
            let view = BookView(viewModel: preview.makeViewModel())
                .frame(width: 402, height: 780)
                .environment(\.colorScheme, .dark)
            let image = try #require(ImageRenderer(content: view).cgImage)
            #expect(image.width == 402)
            #expect(image.height == 780)
            let data = NSMutableData()
            let output = try #require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(output, image, nil)
            try #require(CGImageDestinationFinalize(output))
            Attachment.record(data as Data, named: "book-\(preview).png")
        }
    }
    #endif
}
