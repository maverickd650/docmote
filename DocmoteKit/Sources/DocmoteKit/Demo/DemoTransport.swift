import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A tiny in-memory doco-cd, for trying the app without a server.
/// It speaks the same JSON, so demo mode exercises the real client.
public actor DemoTransport: Transport {
    public static let configuration = ServerConfiguration(baseURL: URL(string: "https://demo.invalid")!, apiKey: "demo", writeKey: "demo")

    private struct Service {
        var name: String
        var image: String
        var state = "running"
        var health = "healthy"
    }

    private struct Project {
        var name: String
        var commit: String
        var services: [Service]
    }

    private struct DemoRun {
        var id: String
        var trigger: String
        var status: String
        var repository: String
        var stack: String
        var message: String?
        var startedAgo: TimeInterval
        var duration: TimeInterval
        var diagnostics: [[String: any Sendable]] = []
    }

    private static let repository = "github.com/example/stacks"
    private let launch: Date
    private let runLength: TimeInterval
    private var projects: [Project]
    private var runs: [DemoRun]
    private var live: [String: (started: Date, run: DemoRun)] = [:]

    public init(runLength: TimeInterval = 5) {
        self.runLength = runLength
        launch = .now
        projects = [
            Project(name: "secrets", commit: "9f2c4e17ab03d58c6e41b7702fd9a6c35e8810bd", services: [
                Service(name: "vault", image: "ghcr.io/example/vault:2.4.1"),
                Service(name: "db", image: "postgres:18-alpine"),
                Service(name: "cache", image: "valkey/valkey:9-alpine"),
            ]),
            Project(name: "registry", commit: "9f2c4e17ab03d58c6e41b7702fd9a6c35e8810bd", services: [
                Service(name: "registry", image: "ghcr.io/example/registry:3.1.0"),
            ]),
            Project(name: "proxy", commit: "41d07be2c96f3a8850b1e4d2f7a90c63ed185b24", services: [
                Service(name: "proxy", image: "traefik:v3", health: "unhealthy"),
            ]),
            Project(name: "backup", commit: "9f2c4e17ab03d58c6e41b7702fd9a6c35e8810bd", services: [
                Service(name: "nightly", image: "ghcr.io/example/backup:1.8.0", state: "exited", health: ""),
            ]),
        ]
        runs = [
            DemoRun(id: "demo-1", trigger: "webhook", status: "succeeded", repository: Self.repository, stack: "secrets",
                    message: "deployment completed", startedAgo: 1_500, duration: 21),
            DemoRun(id: "demo-2", trigger: "webhook", status: "failed", repository: Self.repository, stack: "proxy",
                    message: "container proxy-proxy-1 is unhealthy", startedAgo: 5_400, duration: 64,
                    diagnostics: [[
                        "service": "proxy", "container": "proxy-proxy-1", "state": "running",
                        "health": "unhealthy", "restart_count": 3, "memory_limit_bytes": 268_435_456,
                    ]]),
            DemoRun(id: "demo-3", trigger: "scheduled_job", status: "succeeded", repository: "scheduled:backup-nightly-1",
                    stack: "backup", message: "scheduled job completed", startedAgo: 72_000, duration: 312),
            DemoRun(id: "demo-4", trigger: "poll", status: "skipped", repository: Self.repository, stack: "registry",
                    message: "deployment of registry deferred by sync window weekday-evenings", startedAgo: 90_000, duration: 1),
        ]
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await Task.sleep(for: .milliseconds(runLength > 1 ? 250 : 0))
        guard let url = request.url, let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw DocoError.invalidAddress
        }
        let (status, body) = respond(
            method: request.httpMethod ?? "GET",
            path: components.path.split(separator: "/").map(String.init),
            query: Dictionary((components.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { $1 }
        )
        let data = try JSONSerialization.data(withJSONObject: body)
        let response = HTTPURLResponse(
            url: url, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        return (data, response)
    }

    private func respond(method: String, path: [String], query: [String: String]) -> (Int, [String: Any]) {
        switch (method, path.dropFirst().first, path.count) {
        case ("GET", "health", 2):
            return ok("healthy")
        default:
            break
        }
        let route = Array(path.dropFirst(2)) // Past /v1/api.
        switch (method, route.first ?? "", route.count) {
        case ("GET", "projects", 1):
            return ok(projects.map { ["ID": $0.name, "Name": $0.name, "Status": summary($0), "ConfigFiles": ""] })
        case ("GET", "project", 2):
            guard let project = projects.first(where: { $0.name == route[1] }) else { return missing("project not found: \(route[1])") }
            return ok(project.services.map { container($0, in: project) })
        case ("POST", "project", 3):
            guard let index = projects.firstIndex(where: { $0.name == route[1] }) else { return missing("project not found: \(route[1])") }
            for service in projects[index].services.indices {
                projects[index].services[service].state = route[2] == "stop" ? "exited" : "running"
                projects[index].services[service].health = route[2] == "stop" ? "" : "healthy"
            }
            return ok("project \(route[2]) completed: \(route[1])")
        case ("GET", "runs", 1):
            return ok(allRuns.map(json).filter { run in
                ["status", "trigger"].allSatisfy { query[$0] == nil || run[$0] as? String == query[$0] }
            })
        case ("GET", "run", 2):
            guard let run = allRuns.first(where: { $0.id == route[1] }) else { return missing("run not found: \(route[1])") }
            return ok(json(run))
        case ("GET", "jobs", 1):
            return ok([job])
        case ("POST", "job", 3):
            return begin(trigger: "scheduled_job", repository: "scheduled:\(route[1])", stack: "backup")
        case ("POST", "poll", 2):
            return begin(trigger: "poll", repository: Self.repository, stack: "secrets")
        case ("GET", "sync-windows", 1):
            return ok(["time": stamp(.now), "windows": [window]])
        default:
            return missing("not found")
        }
    }

    // MARK: Runs

    private var allRuns: [DemoRun] {
        live.values.sorted { $0.started > $1.started }.map(\.run) + runs
    }

    private func begin(trigger: String, repository: String, stack: String) -> (Int, [String: Any]) {
        let id = UUID().uuidString.lowercased()
        live[id] = (.now, DemoRun(id: id, trigger: trigger, status: "running", repository: repository, stack: stack,
                                  startedAgo: 0, duration: runLength))
        return (202, ["content": "started", "job_id": id])
    }

    private func json(_ run: DemoRun) -> [String: Any] {
        let started = live[run.id]?.started ?? launch.addingTimeInterval(-run.startedAgo)
        let finished = started.addingTimeInterval(run.duration)
        let isDone = finished <= .now
        var deployment: [String: Any] = ["stack": run.stack, "context": "default"]
        if !run.diagnostics.isEmpty { deployment["container_diagnostics"] = run.diagnostics }
        var json: [String: Any] = [
            "job_id": run.id, "trigger": run.trigger, "repository": run.repository, "deployments": [deployment],
            "status": live[run.id] == nil ? run.status : (isDone ? "succeeded" : "running"),
            "created_at": stamp(started), "started_at": stamp(started), "updated_at": stamp(isDone ? finished : started),
        ]
        if isDone { json["finished_at"] = stamp(finished) }
        if let message = run.message ?? (isDone ? "completed" : nil) { json["message"] = message }
        return json
    }

    // MARK: JSON

    private func summary(_ project: Project) -> String {
        Dictionary(grouping: project.services, by: \.state).sorted { $0.key < $1.key }
            .map { "\($0.key)(\($0.value.count))" }.joined(separator: ", ")
    }

    private func container(_ service: Service, in project: Project) -> [String: Any] {
        let isUp = service.state == "running"
        return [
            "ID": "\(project.name)-\(service.name)", "Name": "\(project.name)-\(service.name)-1",
            "Image": service.image, "Project": project.name, "Service": service.name,
            "State": service.state, "Status": isUp ? "Up 3 days (\(service.health))" : "Exited (0) 20 hours ago",
            "Health": service.health, "ExitCode": 0,
            "Labels": [
                "cd.doco.metadata.manager": "doco-cd",
                "cd.doco.source": "git",
                "cd.doco.source.name": Self.repository,
                "cd.doco.source.url": "https://\(Self.repository).git",
                "cd.doco.deployment.name": project.name,
                "cd.doco.deployment.target.ref": "refs/heads/main",
                "cd.doco.deployment.target.sha": project.commit,
                "cd.doco.deployment.timestamp": stamp(launch.addingTimeInterval(-259_200)),
            ],
        ]
    }

    private var job: [String: Any] {
        [
            "name": "backup-nightly-1", "context": "default", "stack": "backup", "mode": "compose",
            "schedule": "0 3 * * *", "status": "exited (0)", "enabled": true, "valid": true, "skip_running": true,
            "next_run_at": stamp(launch.addingTimeInterval(14_400)),
            "last_run_at": stamp(launch.addingTimeInterval(-72_000)),
            "last_run": json(runs[2]),
        ]
    }

    private var window: [String: Any] {
        [
            "name": "weekday-evenings", "kind": "deny", "schedule": "0 18 * * 1-5", "duration": "5h0m0s",
            "timezone": "Europe/London", "repositories": [String](), "deployments": ["registry"], "contexts": [String](),
            "manual_sync": true, "active": false, "next_start": stamp(launch.addingTimeInterval(50_000)),
        ]
    }

    private func ok(_ content: Any) -> (Int, [String: Any]) { (200, ["content": content, "job_id": "demo"]) }
    private func missing(_ message: String) -> (Int, [String: Any]) { (404, ["error": message, "job_id": "demo"]) }

    private func stamp(_ date: Date) -> String { date.formatted(.iso8601) }
}
