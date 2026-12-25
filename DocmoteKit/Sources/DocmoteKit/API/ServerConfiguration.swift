import Foundation

public struct ServerConfiguration: Equatable, Sendable {
    public var baseURL: URL
    /// Used for everything that only reads.
    public var apiKey: String
    /// Used only for calls that change something. Without it, the app is read-only.
    public var writeKey: String?
    /// Docker context sent with project and job calls. `nil` means the server's default.
    public var context: String?

    public init(baseURL: URL, apiKey: String, writeKey: String? = nil, context: String? = nil) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.writeKey = writeKey
        self.context = context
    }

    public init(address: String, apiKey: String, writeKey: String = "", context: String = "") throws {
        guard let url = Self.normalize(address) else { throw DocoError.invalidAddress }
        let writeKey = writeKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let context = context.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(
            baseURL: url,
            apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
            writeKey: writeKey.isEmpty ? nil : writeKey,
            context: context.isEmpty ? nil : context
        )
    }

    /// Accepts what people paste: a bare host, a trailing slash, or a full `/v1/api` URL. Defaults to HTTPS.
    static func normalize(_ address: String) -> URL? {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard var components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty
        else { return nil }

        components.scheme = scheme
        components.user = nil
        components.password = nil
        components.query = nil
        components.fragment = nil
        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        for suffix in ["/v1/api", "/v1/health", "/v1"] where path.hasSuffix(suffix) {
            path.removeLast(suffix.count)
            break
        }
        components.path = path
        return components.url
    }
}

extension ServerConfiguration: CustomStringConvertible, CustomDebugStringConvertible {
    /// Leaves the keys out, so logging a configuration can't leak them.
    public var description: String { "ServerConfiguration(\(baseURL.absoluteString))" }
    public var debugDescription: String { description }
}
