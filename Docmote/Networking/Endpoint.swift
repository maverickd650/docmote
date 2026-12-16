import Foundation

/// Every doco-cd endpoint Docmote is allowed to call. Mirrors the "Endpoints Docmote may call (v1)"
/// table in docs/api.md. Delete, stack, storage, sync-window and job endpoints are intentionally absent.
enum Endpoint: Sendable, Equatable {
    enum RunStatus: String, Sendable { case accepted, running, succeeded, failed, skipped }
    enum RunTrigger: String, Sendable { case webhook, poll, scheduledJob = "scheduled_job", mirrorCompaction = "mirror_compaction" }

    case health
    case runs(limit: Int? = nil, status: RunStatus? = nil, trigger: RunTrigger? = nil)
    case run(jobID: String)
    /// `body` is the user's poll config JSON array, sent as-is.
    case pollRun(body: Data, wait: Bool = true)
    case projects(all: Bool = false, context: String? = nil)
    case project(name: String, context: String? = nil)
    case startProject(name: String, context: String? = nil)
    case stopProject(name: String, context: String? = nil)
    case restartProject(name: String, timeout: Int? = nil, context: String? = nil)
    case recreateProject(name: String, service: String? = nil, timeout: Int? = nil, context: String? = nil)

    var method: String {
        switch self {
        case .health, .runs, .run, .projects, .project: "GET"
        case .pollRun, .startProject, .stopProject, .restartProject, .recreateProject: "POST"
        }
    }

    /// Minimum role, per docs/api.md. Decides which key `DocoClient` sends.
    var role: DocoRole {
        switch self {
        case .health, .runs, .run: .read
        case .projects, .project: .inspect
        case .pollRun, .startProject, .stopProject, .restartProject, .recreateProject: .write
        }
    }

    /// Path segments below the base URL (unescaped; URL building percent-encodes them).
    var pathComponents: [String] {
        switch self {
        case .health: ["v1", "health"]
        case .runs: ["v1", "api", "runs"]
        case .run(let id): ["v1", "api", "run", id]
        case .pollRun: ["v1", "api", "poll", "run"]
        case .projects: ["v1", "api", "projects"]
        case .project(let name, _): ["v1", "api", "project", name]
        case .startProject(let name, _): ["v1", "api", "project", name, "start"]
        case .stopProject(let name, _): ["v1", "api", "project", name, "stop"]
        case .restartProject(let name, _, _): ["v1", "api", "project", name, "restart"]
        case .recreateProject(let name, _, _, _): ["v1", "api", "project", name, "recreate"]
        }
    }

    var queryItems: [URLQueryItem] {
        var items: [URLQueryItem] = []
        func add(_ name: String, _ value: String?) {
            if let value { items.append(URLQueryItem(name: name, value: value)) }
        }
        switch self {
        case .health, .run:
            break
        case .runs(let limit, let status, let trigger):
            add("limit", limit.map(String.init))
            add("status", status?.rawValue)
            add("trigger", trigger?.rawValue)
        case .pollRun(_, let wait):
            if !wait { add("wait", "false") }
        case .projects(let all, let context):
            if all { add("all", "true") }
            add("context", context)
        case .project(_, let context), .startProject(_, let context), .stopProject(_, let context):
            add("context", context)
        case .restartProject(_, let timeout, let context):
            add("timeout", timeout.map(String.init))
            add("context", context)
        case .recreateProject(_, let service, let timeout, let context):
            add("service", service)
            add("timeout", timeout.map(String.init))
            add("context", context)
        }
        return items
    }

    var body: Data? {
        if case .pollRun(let body, _) = self { return body }
        return nil
    }
}
