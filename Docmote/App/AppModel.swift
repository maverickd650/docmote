import DocmoteKit
import Foundation
import Observation

@MainActor @Observable
final class AppModel {
    private(set) var connection: Connection?

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let address = defaults.string(forKey: Key.address), let apiKey = Keychain.read(.browse) {
            let context = defaults.string(forKey: Key.context) ?? ""
            let writeKey = Keychain.read(.write) ?? ""
            if let configuration = try? ServerConfiguration(
                address: address, apiKey: apiKey, writeKey: writeKey, context: context) {
                connection = makeConnection(configuration)
            }
        }
    }

    /// Saves the server only once it has answered and accepted the keys.
    func connect(address: String, apiKey: String, writeKey: String, context: String) async throws {
        let configuration = try ServerConfiguration(address: address, apiKey: apiKey, writeKey: writeKey, context: context)
        try await DocoClient(configuration: configuration).verify()
        try Keychain.write(configuration.apiKey, to: .browse)
        if let writeKey = configuration.writeKey {
            try Keychain.write(writeKey, to: .write)
        } else {
            Keychain.delete(.write)
        }
        defaults.set(configuration.baseURL.absoluteString, forKey: Key.address)
        defaults.set(configuration.context, forKey: Key.context)
        connection = makeConnection(configuration)
    }

    func startDemo() {
        let client = DocoClient(configuration: DemoTransport.configuration, transport: DemoTransport())
        connection = Connection(client: client, sources: SourcesStore(client: client), isDemo: true)
    }

    func disconnect() {
        if connection?.isDemo == false {
            Keychain.Item.allCases.forEach(Keychain.delete)
            defaults.removeObject(forKey: Key.address)
            defaults.removeObject(forKey: Key.context)
        }
        connection = nil
    }

    private func makeConnection(_ configuration: ServerConfiguration) -> Connection {
        let client = DocoClient(configuration: configuration)
        let key = Key.sources + configuration.baseURL.absoluteString
        let saved = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([DeploymentSource].self, from: $0) }
        let defaults = defaults
        let sources = SourcesStore(client: client, sources: saved ?? []) { sources in
            defaults.set(try? JSONEncoder().encode(sources), forKey: key)
        }
        return Connection(client: client, sources: sources, isDemo: false)
    }

    private enum Key {
        static let address = "server.address"
        static let context = "server.context"
        static let sources = "sources."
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
    let isDemo: Bool

    init(client: DocoClient, sources: SourcesStore, isDemo: Bool) {
        self.client = client
        self.sources = sources
        self.isDemo = isDemo
        projects = ProjectsStore(client: client)
        runs = RunsStore(client: client)
        jobs = JobsStore(client: client)
    }
}
