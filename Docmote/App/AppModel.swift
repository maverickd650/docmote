import DocmoteKit
import Observation

@MainActor @Observable
final class AppModel {
    private(set) var connection: Connection?

    init() { restore() }

    /// Also called when the app comes to the front. The system can launch it for Shortcuts while
    /// the device is locked, when the keys can't be read.
    func restore() {
        guard connection == nil, let configuration = SavedServer.configuration() else { return }
        connection = makeConnection(configuration)
    }

    /// Saves the server only once it has answered and accepted the keys.
    func connect(address: String, apiKey: String, writeKey: String, context: String) async throws {
        let configuration = try ServerConfiguration(address: address, apiKey: apiKey, writeKey: writeKey, context: context)
        try await DocoClient(configuration: configuration).verify()
        try SavedServer.save(configuration)
        connection = makeConnection(configuration)
        DocmoteShortcuts.updateAppShortcutParameters()
    }

    func startDemo() {
        let client = DocoClient(configuration: DemoTransport.configuration, transport: DemoTransport())
        connection = Connection(client: client, sources: SourcesStore(client: client), isDemo: true)
    }

    func disconnect() {
        if connection?.isDemo == false {
            SavedServer.forget()
            DocmoteShortcuts.updateAppShortcutParameters()
        }
        connection = nil
    }

    private func makeConnection(_ configuration: ServerConfiguration) -> Connection {
        let client = DocoClient(configuration: configuration)
        // Loading drops any tokens an earlier version kept in source URLs. Saving clears them from disk.
        let saved = SavedServer.sources()
        if !saved.isEmpty { SavedServer.save(saved, for: configuration) }
        let sources = SourcesStore(client: client, sources: saved) { sources in
            SavedServer.save(sources, for: configuration)
            DocmoteShortcuts.updateAppShortcutParameters()
        }
        return Connection(client: client, sources: sources, isDemo: false)
    }
}

/// Everything tied to one server. Replaced as a whole when the server changes.
@MainActor
final class Connection: Identifiable {
    let client: DocoClient
    let projects: ProjectsStore
    let runs: RunsStore
    let jobs: JobsStore
    let sources: SourcesStore
    let tracker: RunTracker
    let isDemo: Bool

    init(client: DocoClient, sources: SourcesStore, isDemo: Bool) {
        self.client = client
        self.sources = sources
        self.isDemo = isDemo
        projects = ProjectsStore(client: client)
        runs = RunsStore(client: client)
        jobs = JobsStore(client: client)
        tracker = RunTracker(client: client)
    }
}
