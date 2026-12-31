import Foundation
@testable import SamePageApp

actor PaginationServiceStub {
    private var blocked: CheckedContinuation<Void, Never>?
    private var waiter: CheckedContinuation<Void, Never>?
    private(set) var cancelled = false
    private var delayFirst: Bool

    init(delayFirst: Bool = false) {
        self.delayFirst = delayFirst
    }

    func paginate(_ book: Book, style: PageStyle) async throws -> [BookPage] {
        if delayFirst {
            delayFirst = false
            await withCheckedContinuation { continuation in
                blocked = continuation
                waiter?.resume()
                waiter = nil
            }
            cancelled = Task.isCancelled
        }
        let line = PageLine(text: book.title, kind: .bookTitle, baseline: .zero)
        let page = BookPage(style: style, lines: [line])
        return Array(repeating: page, count: style.size.width < 400 ? 10 : 4)
    }

    func waitForFirstRequest() async {
        if blocked == nil {
            await withCheckedContinuation { waiter = $0 }
        }
    }

    func resumeFirstRequest() {
        blocked?.resume()
        blocked = nil
    }
}

extension PaginationServiceStub: PaginationServiceProtocol {}
