import Observation

/// Follows the runs started from this device, so their results can be shown where they were started.
/// Lives as long as the connection, not the screen.
@MainActor @Observable
public final class RunTracker {
    /// The latest run for each thing that can be started.
    public private(set) var runs: [String: RunStore] = [:]
    /// Goes up each time a run ends.
    public private(set) var endedCount = 0
    public private(set) var lastEndedWell = true

    private let client: DocoClient
    private let interval: Duration
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]

    public init(client: DocoClient, interval: Duration = .seconds(1)) {
        self.client = client
        self.interval = interval
    }

    deinit {
        for task in tasks.values { task.cancel() }
    }

    public func follow(_ id: String, for key: String) {
        tasks[key]?.cancel()
        let store = RunStore(id: id, client: client, interval: interval)
        runs[key] = store
        tasks[key] = Task { [weak self] in
            await store.follow()
            guard !Task.isCancelled else { return }
            self?.ended(store)
        }
    }

    public func isFollowing(_ key: String) -> Bool { runs[key].map { !$0.hasEnded } ?? false }

    private func ended(_ store: RunStore) {
        lastEndedWell = store.resource.value?.status == .succeeded
        endedCount += 1
    }
}
