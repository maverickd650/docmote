import Foundation
import Observation

@MainActor @Observable
public final class RunsStore {
    public let resource = ResourceStore<[Run]>()
    public var filter: Run.Status? {
        didSet { if filter != oldValue { resource.reset() } }
    }

    /// Polls run every few minutes, so they can bury everything else.
    public var trigger: Run.Trigger? {
        didSet { if trigger != oldValue { resource.reset() } }
    }

    private let client: DocoClient

    public init(client: DocoClient) { self.client = client }

    public var isFiltered: Bool { filter != nil || trigger != nil }

    public func load() async {
        let client = client, filter = filter, trigger = trigger
        await resource.load {
            try await client.runs(limit: 200, status: filter, trigger: trigger).sorted { $0.createdAt > $1.createdAt }
        }
    }

    /// Check often while something is happening, and rarely otherwise.
    public var refreshInterval: Duration {
        guard resource.error == nil else { return .seconds(20) }
        return (resource.value ?? []).contains { $0.status.isActive } ? .seconds(3) : .seconds(20)
    }
}

/// Follows one run until it finishes.
@MainActor @Observable
public final class RunStore {
    public let id: String
    public let resource = ResourceStore<Run>()
    /// Set once a followed run has outlasted its first check.
    public private(set) var isTakingLong = false
    private let client: DocoClient
    private let interval: Duration

    public init(id: String, client: DocoClient, interval: Duration = .seconds(2)) {
        self.id = id
        self.client = client
        self.interval = interval
    }

    public func load() async {
        let client = client, id = id
        await resource.load { try await client.run(id: id) }
    }

    /// Asking again won't help: doco-cd has forgotten the run, or the key may not read runs.
    public var isLost: Bool {
        switch resource.error {
        case .notFound, .unauthorized, .forbidden: true
        default: false
        }
    }

    public var hasEnded: Bool {
        isLost || (resource.error == nil && resource.value.map { !$0.status.isActive } ?? false)
    }

    public func follow() async {
        var delay = interval
        while !Task.isCancelled {
            await load()
            if hasEnded { return }
            do { try await Task.sleep(for: delay) } catch { return }
            if !isTakingLong { isTakingLong = true }
            // Quick at first, then easing off for long deployments and unreachable servers.
            delay = min(delay * 1.5, max(interval, .seconds(10)))
        }
    }
}
