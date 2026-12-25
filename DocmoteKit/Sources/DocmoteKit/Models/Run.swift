import Foundation

/// One tracked operation: a webhook or poll deployment, a scheduled job, or a mirror compaction.
/// doco-cd keeps these in memory only, so history resets when it restarts.
public struct Run: Decodable, Identifiable, Hashable, Sendable {
    public struct Status: OpenEnum {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        public static let accepted = Status(rawValue: "accepted")
        public static let running = Status(rawValue: "running")
        public static let succeeded = Status(rawValue: "succeeded")
        public static let failed = Status(rawValue: "failed")
        public static let skipped = Status(rawValue: "skipped")
        public static let known: [Status] = [.running, .accepted, .succeeded, .failed, .skipped]

        public var isActive: Bool { self == .accepted || self == .running }
    }

    public struct Trigger: OpenEnum {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        public static let webhook = Trigger(rawValue: "webhook")
        public static let poll = Trigger(rawValue: "poll")
        public static let scheduledJob = Trigger(rawValue: "scheduled_job")
        public static let mirrorCompaction = Trigger(rawValue: "mirror_compaction")
        public static let known: [Trigger] = [.webhook, .poll, .scheduledJob, .mirrorCompaction]
    }

    public struct Deployment: Decodable, Hashable, Sendable {
        public var stack: String?
        public var context: String
        public var diagnostics: [ContainerDiagnostic]?

        enum CodingKeys: String, CodingKey {
            case stack, context, diagnostics = "container_diagnostics"
        }
    }

    public var id: String
    public var trigger: Trigger
    public var status: Status
    public var repository: String?
    public var target: String?
    public var revision: String?
    public var deployments: [Deployment]?
    public var message: String?
    public var createdAt: Date
    public var startedAt: Date?
    public var finishedAt: Date?
    public var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id = "job_id"
        case trigger, status, repository, target, revision, deployments, message
        case createdAt = "created_at"
        case startedAt = "started_at"
        case finishedAt = "finished_at"
        case updatedAt = "updated_at"
    }

    /// The projects this run touched, in the order doco-cd reported them.
    public var projects: [String] { (deployments ?? []).compactMap(\.stack) }

    /// A name short enough for one line: the only project touched, else the repository.
    public var title: String {
        if projects.count == 1 { return projects[0] }
        guard let repository, !repository.isEmpty else {
            return projects.isEmpty ? "Unknown source" : "\(projects.count) projects"
        }
        if repository.hasPrefix("scheduled:") { return String(repository.dropFirst("scheduled:".count)) }
        if repository == "multiple" { return "Several sources" }
        return repository.split(separator: "/").last.map(String.init) ?? repository
    }

    /// The message, unless it only repeats that the run succeeded.
    public var notableMessage: String? {
        guard let message, !message.isEmpty else { return nil }
        return status == .succeeded && trigger != .mirrorCompaction ? nil : message
    }

    public func duration(now: Date = .now) -> TimeInterval? {
        guard let startedAt else { return nil }
        return max(0, (finishedAt ?? now).timeIntervalSince(startedAt))
    }
}

/// Why a container didn't come up. Missing values are unknown, not zero.
public struct ContainerDiagnostic: Decodable, Hashable, Sendable {
    public var service: String
    public var container: String
    public var state: String
    public var health: String?
    public var exitCode: Int?
    public var oomKilled: Bool?
    public var restartCount: Int?
    public var memoryLimitBytes: Int64?
    public var inspectionUnavailable: Bool?

    enum CodingKeys: String, CodingKey {
        case service, container, state, health
        case exitCode = "exit_code"
        case oomKilled = "oom_killed"
        case restartCount = "restart_count"
        case memoryLimitBytes = "memory_limit_bytes"
        case inspectionUnavailable = "inspection_unavailable"
    }
}
