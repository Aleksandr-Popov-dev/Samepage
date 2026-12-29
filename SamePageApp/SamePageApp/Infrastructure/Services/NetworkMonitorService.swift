import Network

struct NetworkMonitorService: NetworkMonitorServiceProtocol {
    func connectivity() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { path in
                continuation.yield(path.status == .satisfied)
            }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: .init(label: "SamePage.Connectivity"))
        }
    }
}
