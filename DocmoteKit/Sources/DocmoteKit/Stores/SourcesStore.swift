import Foundation
import Observation

/// The sources Docmote can reconcile. The list lives on the device because
/// doco-cd's API doesn't expose the polls configured on the server.
@MainActor @Observable
public final class SourcesStore {
    public private(set) var sources: [DeploymentSource] {
        didSet { save(sources) }
    }
    public private(set) var triggering: DeploymentSource.ID?
    public private(set) var isDiscovering = false
    public var actionError: DocoError?

    private let client: DocoClient
    @ObservationIgnored private let save: @MainActor ([DeploymentSource]) -> Void

    public init(
        client: DocoClient, sources: [DeploymentSource] = [],
        save: @escaping @MainActor ([DeploymentSource]) -> Void = { _ in }
    ) {
        self.client = client
        self.sources = sources
        self.save = save
    }

    public func add(_ source: DeploymentSource) {
        guard source.isComplete, !sources.contains(where: { $0.id == source.id }) else { return }
        sources.append(source)
    }

    public func replace(_ old: DeploymentSource, with new: DeploymentSource) {
        guard new.isComplete, let index = sources.firstIndex(where: { $0.id == old.id }) else { return }
        var updated = sources
        updated[index] = new
        // Editing one source to match another would otherwise leave a duplicate.
        var seen = Set<DeploymentSource.ID>()
        sources = updated.filter { seen.insert($0.id).inserted }
    }

    public func remove(_ source: DeploymentSource) {
        sources.removeAll { $0.id == source.id }
    }

    /// Reads the labels of everything deployed and adds the sources it finds. Returns how many were new.
    @discardableResult
    public func discover() async -> Int {
        guard !isDiscovering else { return 0 }
        isDiscovering = true
        actionError = nil
        defer { isDiscovering = false }

        let before = sources.count
        do {
            for project in try await client.projects() {
                let containers: [ComposeContainer]
                do {
                    containers = try await client.containers(in: project.name)
                } catch DocoError.notFound {
                    continue // Removed since the list was fetched.
                }
                for container in containers {
                    if let source = Provenance(labels: container.labels ?? [:])?.source { add(source) }
                }
            }
        } catch {
            actionError = DocoError.reportable(error)
        }
        return sources.count - before
    }

    /// Returns the run to follow, or `nil` if the poll didn't start.
    public func reconcile(_ source: DeploymentSource) async -> String? {
        guard triggering == nil else { return nil }
        triggering = source.id
        actionError = nil
        defer { triggering = nil }
        do {
            return try await client.reconcile(source)
        } catch {
            actionError = DocoError.reportable(error)
            return nil
        }
    }
}
