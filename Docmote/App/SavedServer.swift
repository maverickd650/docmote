import DocmoteKit
import Foundation

/// The server and sources kept between launches. The app and its intents both read this.
/// Keys are only ever in the keychain.
enum SavedServer {
    private static var defaults: UserDefaults { .standard }

    private static let addressKey = "server.address"
    private static let contextKey = "server.context"

    static func configuration() -> ServerConfiguration? {
        guard let address = defaults.string(forKey: addressKey), let apiKey = Keychain.read(.browse) else { return nil }
        return try? ServerConfiguration(
            address: address, apiKey: apiKey, writeKey: Keychain.read(.write) ?? "",
            context: defaults.string(forKey: contextKey) ?? "")
    }

    static func save(_ configuration: ServerConfiguration) throws {
        try Keychain.write(configuration.apiKey, to: .browse)
        if let writeKey = configuration.writeKey {
            try Keychain.write(writeKey, to: .write)
        } else {
            Keychain.delete(.write)
        }
        defaults.set(configuration.baseURL.absoluteString, forKey: addressKey)
        defaults.set(configuration.context, forKey: contextKey)
    }

    /// Sources stay, so they're still there after reconnecting to the same server.
    static func forget() {
        Keychain.Item.allCases.forEach(Keychain.delete)
        defaults.removeObject(forKey: addressKey)
        defaults.removeObject(forKey: contextKey)
    }

    /// The current server's sources. Doesn't need the keychain, so it also works while the device is locked.
    static func sources() -> [DeploymentSource] {
        guard let address = defaults.string(forKey: addressKey), let data = defaults.data(forKey: sourcesKey(address)) else {
            return []
        }
        return (try? JSONDecoder().decode([DeploymentSource].self, from: data)) ?? []
    }

    static func save(_ sources: [DeploymentSource], for configuration: ServerConfiguration) {
        defaults.set(try? JSONEncoder().encode(sources), forKey: sourcesKey(configuration.baseURL.absoluteString))
    }

    private static func sourcesKey(_ address: String) -> String { "sources." + address }
}
