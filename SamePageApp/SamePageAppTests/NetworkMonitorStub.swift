@testable import SamePageApp

struct NetworkMonitorStub: NetworkMonitorServiceProtocol {
    let events: [Bool]

    func connectivity() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            for event in events { continuation.yield(event) }
            continuation.finish()
        }
    }
}
