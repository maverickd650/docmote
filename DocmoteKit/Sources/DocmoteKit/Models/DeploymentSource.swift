import Foundation

/// A repository or OCI artifact doco-cd can be told to poll.
public struct DeploymentSource: Codable, Hashable, Identifiable, Sendable {
    public struct Kind: OpenEnum {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let git = Kind(rawValue: "git")
        public static let oci = Kind(rawValue: "oci")
    }

    public var kind: Kind
    /// Never holds a username or token for HTTP(S). doco-cd has its own, and this gets saved and shown in Shortcuts.
    public private(set) var url: String
    /// Branch, tag or full ref. Unused for OCI, where the tag is part of the URL.
    public var reference: String
    /// Selects `.doco-cd.<target>.yml` instead of the default config file.
    public var target: String?

    public init(kind: Kind = .git, url: String, reference: String = "main", target: String? = nil) {
        self.kind = kind
        self.url = Self.withoutCredentials(url.trimmingCharacters(in: .whitespacesAndNewlines))
        self.reference = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = target?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.target = target.isEmpty ? nil : target
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            kind: try container.decode(Kind.self, forKey: .kind),
            url: try container.decode(String.self, forKey: .url),
            reference: try container.decode(String.self, forKey: .reference),
            target: try container.decodeIfPresent(String.self, forKey: .target)
        )
    }

    /// Leaves `ssh://git@host` and `git@host:path` alone, where the user is part of the address.
    private static func withoutCredentials(_ url: String) -> String {
        guard let scheme = url.range(of: "://"), ["http", "https"].contains(url[..<scheme.lowerBound].lowercased()) else {
            return url
        }
        let rest = url[scheme.upperBound...]
        guard let at = rest.prefix(while: { $0 != "/" }).lastIndex(of: "@") else { return url }
        return String(url[..<scheme.upperBound] + rest[rest.index(after: at)...])
    }

    public var id: String { [kind.rawValue, url, reference, target ?? ""].joined(separator: "\n") }

    public var isComplete: Bool { !url.isEmpty && (kind == .oci || !reference.isEmpty) }

    /// `github.com/me/repo`, without scheme, credentials or `.git`.
    public var displayName: String {
        var name = url
        if let scheme = name.range(of: "://") { name = String(name[scheme.upperBound...]) }
        let authority = name.prefix { $0 != "/" }
        if let at = authority.lastIndex(of: "@") { name = String(name[name.index(after: at)...]) }
        return name.hasSuffix(".git") ? String(name.dropLast(4)) : name
    }

    /// `repo`, from `github.com/me/repo`.
    public var shortName: String { displayName.split(separator: "/").last.map(String.init) ?? displayName }

    /// `github.com/me`, from `github.com/me/repo`.
    public var owner: String { displayName.split(separator: "/").dropLast().joined(separator: "/") }

    public var displayReference: String {
        for prefix in ["refs/heads/", "refs/tags/"] where reference.hasPrefix(prefix) {
            return String(reference.dropFirst(prefix.count))
        }
        return reference
    }
}

struct PollRequest: Encodable {
    var source: String
    var url: String
    var reference: String?
    var target: String?

    init(_ deployment: DeploymentSource) {
        source = deployment.kind.rawValue
        url = deployment.url
        reference = deployment.reference.isEmpty ? nil : deployment.reference
        target = deployment.target
    }
}
