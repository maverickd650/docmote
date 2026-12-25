import Foundation

public enum HealthLevel: Int, Comparable, Sendable {
    case good, idle, warning, bad

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct ComposeProject: Decodable, Identifiable, Hashable, Sendable {
    public var name: String
    /// Compose's summary, such as `running(2)` or `exited(1), running(1)`.
    public var status: String

    public var id: String { name }

    enum CodingKeys: String, CodingKey { case name = "Name", status = "Status" }

    public struct StateCount: Hashable, Sendable {
        public var state: String
        public var count: Int
    }

    public var states: [StateCount] {
        status.split(separator: ",").compactMap { part in
            let part = part.trimmingCharacters(in: .whitespaces)
            guard let open = part.firstIndex(of: "("), part.hasSuffix(")"),
                  let count = Int(part[part.index(after: open)...].dropLast())
            else { return part.isEmpty ? nil : StateCount(state: part, count: 1) }
            return StateCount(state: String(part[..<open]), count: count)
        }
    }

    /// `2 running`, or `1 exited, 1 running`.
    public var summary: String { states.map { "\($0.count) \($0.state)" }.joined(separator: ", ") }

    public var health: HealthLevel {
        let states = Set(states.map(\.state))
        if !states.isDisjoint(with: ["dead", "restarting"]) { return .bad }
        if states == ["running"] { return .good }
        // Some services up and others not. This can be normal for one-shot containers.
        return states.contains("running") ? .warning : .idle
    }
}

public struct ComposeContainer: Decodable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var image: String
    public var service: String
    public var state: String
    /// Docker's own wording, such as `Up 2 hours (healthy)`.
    public var status: String
    public var healthCheck: String?
    public var exitCode: Int
    public var labels: [String: String]?

    enum CodingKeys: String, CodingKey {
        case id = "ID", name = "Name", image = "Image", service = "Service"
        case state = "State", status = "Status", healthCheck = "Health", exitCode = "ExitCode", labels = "Labels"
    }

    public var health: HealthLevel {
        switch state {
        case "running":
            switch healthCheck {
            case "unhealthy": .bad
            case "starting": .warning
            default: .good
            }
        case "exited": exitCode == 0 ? .idle : .bad
        case "dead", "restarting": .bad
        case "paused": .warning
        default: .idle
        }
    }

    /// `vault:2.4.1`, without the registry or digest.
    public var shortImage: String {
        let name = image.split(separator: "@")[0].split(separator: "/").last ?? ""
        return name.isEmpty || image.hasPrefix("sha256:") ? String(image.prefix(19)) : String(name)
    }

    /// Stopping this container would cut off the API Docmote is using.
    public var isDocoCD: Bool {
        let repository = image.split(separator: "@")[0].split(separator: "/").last ?? ""
        return repository.split(separator: ":").first == "doco-cd"
    }
}

/// Where a project was deployed from, read from the labels doco-cd puts on its containers.
public struct Provenance: Hashable, Sendable {
    public var source: DeploymentSource?
    public var repository: String?
    public var commit: String?
    public var deployedAt: Date?
    public var trigger: String?

    public init?(labels: [String: String]) {
        guard labels["cd.doco.metadata.manager"] != nil || labels["cd.doco.deployment.name"] != nil else { return nil }
        func value(_ key: String) -> String? { labels[key].flatMap { $0.isEmpty ? nil : $0 } }

        repository = value("cd.doco.source.name")
        commit = value("cd.doco.deployment.target.sha")
        deployedAt = value("cd.doco.deployment.timestamp").flatMap(GoTimestamp.parse)
        trigger = value("cd.doco.deployment.trigger")
        if let url = value("cd.doco.source.url") {
            source = DeploymentSource(
                kind: value("cd.doco.source").map(DeploymentSource.Kind.init(rawValue:)) ?? .git,
                url: url,
                reference: value("cd.doco.deployment.target.ref") ?? "",
                target: value("cd.doco.deployment.config.target")
            )
        }
    }
}
