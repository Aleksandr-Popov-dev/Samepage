struct ObserveConnectivityUseCase {
    let service: any NetworkMonitorServiceProtocol

    func execute(onReconnect: () -> Void) async {
        var previous: Bool?
        for await connected in service.connectivity() {
            if previous == false, connected { onReconnect() }
            previous = connected
        }
    }
}
