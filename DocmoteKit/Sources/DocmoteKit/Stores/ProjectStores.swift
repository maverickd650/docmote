import Foundation
import Observation

@MainActor @Observable
public final class ProjectsStore {
    public let resource = ResourceStore<[ComposeProject]>()
    private let client: DocoClient

    public init(client: DocoClient) { self.client = client }

    public func load() async {
        let client = client
        await resource.load {
            // Trouble first, then by name.
            try await client.projects().sorted {
                ($1.health == .bad ? 1 : 0, $0.name.lowercased()) < ($0.health == .bad ? 1 : 0, $1.name.lowercased())
            }
        }
    }
}

@MainActor @Observable
public final class ProjectStore {
    public let name: String
    public let resource = ResourceStore<[ComposeContainer]>()
    public private(set) var runningAction: ProjectAction?
    public var actionError: DocoError?

    private let client: DocoClient

    public init(name: String, client: DocoClient) {
        self.name = name
        self.client = client
    }

    public var containers: [ComposeContainer] { resource.value ?? [] }

    public var provenance: Provenance? {
        containers.lazy.compactMap { Provenance(labels: $0.labels ?? [:]) }.first
    }

    public var hostsDocoCD: Bool { containers.contains(where: \.isDocoCD) }

    public func load() async {
        let client = client, name = name
        await resource.load {
            try await client.containers(in: name).sorted { ($0.service, $0.name) < ($1.service, $1.name) }
        }
    }

    public func perform(_ action: ProjectAction, service: String? = nil) async {
        guard runningAction == nil else { return }
        runningAction = action
        actionError = nil
        do {
            try await client.perform(action, on: name, service: service)
        } catch {
            actionError = DocoError.reportable(error)
        }
        runningAction = nil
        await load()
    }
}
