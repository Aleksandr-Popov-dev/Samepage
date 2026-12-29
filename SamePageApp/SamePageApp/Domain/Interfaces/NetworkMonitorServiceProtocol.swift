protocol NetworkMonitorServiceProtocol {
    func connectivity() -> AsyncStream<Bool>
}
