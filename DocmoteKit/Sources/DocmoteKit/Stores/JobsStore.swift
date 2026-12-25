import Foundation
import Observation

@MainActor @Observable
public final class JobsStore {
    public let resource = ResourceStore<[ScheduledJob]>()
    public private(set) var triggering: ScheduledJob.ID?
    public var actionError: DocoError?

    private let client: DocoClient

    public init(client: DocoClient) { self.client = client }

    public func load() async {
        let client = client
        await resource.load {
            try await client.jobs().sorted { ($0.stack ?? "", $0.name) < ($1.stack ?? "", $1.name) }
        }
    }

    /// Returns the run to follow, or `nil` if the job didn't start.
    public func trigger(_ job: ScheduledJob) async -> String? {
        guard triggering == nil else { return nil }
        triggering = job.id
        actionError = nil
        defer { triggering = nil }
        do {
            return try await client.trigger(job)
        } catch {
            actionError = DocoError.reportable(error)
            return nil
        }
    }
}
