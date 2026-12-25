import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum ProjectAction: String, CaseIterable, Sendable {
    case start, stop, restart, recreate
}

/// Typed access to doco-cd's REST API. Shapes follow doco-cd v0.145.
public struct DocoClient: Sendable {
    public let configuration: ServerConfiguration
    private let transport: any Transport

    public init(configuration: ServerConfiguration, transport: any Transport = URLSessionTransport()) {
        self.configuration = configuration
        self.transport = transport
    }

    // MARK: Connection

    /// Confirms the server is reachable and accepts the keys.
    ///
    /// `/v1/health` is unauthenticated, so each key is checked with a cheap authenticated call.
    /// A 403 there still proves the key is real: it just has narrow permissions.
    public func verify() async throws {
        _ = try await health()
        try await check(key: configuration.apiKey)
        if let writeKey = configuration.writeKey {
            do {
                try await check(key: writeKey)
            } catch DocoError.unauthorized {
                throw DocoError.writeKeyRejected
            }
        }
    }

    private func check(key: String) async throws {
        var configuration = configuration
        configuration.apiKey = key
        do {
            _ = try await DocoClient(configuration: configuration, transport: transport).runs(limit: 1)
        } catch DocoError.forbidden {
            return
        }
    }

    @discardableResult
    public func health() async throws -> String {
        try await call(.get, "/v1/health", authenticated: false)
    }

    // MARK: Projects

    public func projects(includeInactive: Bool = true) async throws -> [ComposeProject] {
        do {
            return try await list(
                .get, "/v1/api/projects",
                query: contextQuery + [URLQueryItem(name: "all", value: String(includeInactive))],
                needs: .init("projects:inspect", role: "inspect")
            )
        } catch DocoError.notFound {
            // doco-cd answers an empty list with a 404.
            return []
        }
    }

    public func containers(in project: String) async throws -> [ComposeContainer] {
        try await list(
            .get, "/v1/api/project/\(segment(project))",
            query: contextQuery,
            needs: .init("projects:inspect", role: "inspect")
        )
    }

    /// Runs a lifecycle action and returns doco-cd's message. The server replies once Docker has finished.
    /// - Parameter service: Limits a `recreate` to one service. The other actions ignore it.
    @discardableResult
    public func perform(_ action: ProjectAction, on project: String, service: String? = nil) async throws -> String {
        var query = contextQuery
        if action == .recreate, let service { query.append(URLQueryItem(name: "service", value: service)) }
        return try await call(
            .post, "/v1/api/project/\(segment(project))/\(action.rawValue)",
            query: query,
            needs: .init("projects:control", role: "write"),
            timeout: 300
        )
    }

    // MARK: Runs

    public func runs(limit: Int = 50, status: Run.Status? = nil, trigger: Run.Trigger? = nil) async throws -> [Run] {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let status { query.append(URLQueryItem(name: "status", value: status.rawValue)) }
        if let trigger { query.append(URLQueryItem(name: "trigger", value: trigger.rawValue)) }
        return try await list(.get, "/v1/api/runs", query: query, needs: .init("runs:read", role: "read"))
    }

    public func run(id: String) async throws -> Run {
        try await call(.get, "/v1/api/run/\(segment(id))", needs: .init("runs:read", role: "read"))
    }

    // MARK: Scheduled jobs

    public func jobs() async throws -> [ScheduledJob] {
        try await list(.get, "/v1/api/jobs", query: contextQuery, needs: .init("jobs:read", role: "read"))
    }

    /// Starts a job in the background and returns the run ID to follow.
    public func trigger(_ job: ScheduledJob) async throws -> String {
        var query = [URLQueryItem(name: "wait", value: "false"), URLQueryItem(name: "context", value: job.context)]
        if let stack = job.stack { query.append(URLQueryItem(name: "stack", value: stack)) }
        return try await start(
            "/v1/api/job/\(segment(job.name))/run", query: query,
            needs: .init("jobs:trigger", role: "write")
        )
    }

    // MARK: Reconcile

    /// Polls a source now, in the background, and returns the run ID to follow.
    ///
    /// The API has no way to list or trigger the polls configured on the server,
    /// so the source is sent in full.
    public func reconcile(_ source: DeploymentSource) async throws -> String {
        let body: Data
        do {
            body = try JSONEncoder().encode([PollRequest(source)])
        } catch {
            throw DocoError.unexpectedResponse("could not encode poll request")
        }
        return try await start(
            "/v1/api/poll/run", query: [URLQueryItem(name: "wait", value: "false")], body: body,
            needs: .init("poll:trigger", role: "write")
        )
    }

    // MARK: Sync windows

    public func syncWindows() async throws -> SyncWindowReport {
        try await call(.get, "/v1/api/sync-windows", needs: .init("sync_windows:read", role: "read"))
    }
}

// MARK: - Plumbing

extension DocoClient {
    private enum Method: String { case get = "GET", post = "POST" }

    private struct Need {
        var permission: String
        var role: String
        init(_ permission: String, role: String) {
            self.permission = permission
            self.role = role
        }
    }

    private struct Envelope<Content: Decodable>: Decodable {
        var content: Content?
        var jobID: String?
        enum CodingKeys: String, CodingKey { case content, jobID = "job_id" }
    }

    private struct ErrorEnvelope: Decodable {
        var error: String
        var detail: String?
        enum CodingKeys: String, CodingKey { case error, content }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            error = try container.decode(String.self, forKey: .error)
            detail = try? container.decodeIfPresent(String.self, forKey: .content)
        }
    }

    private var contextQuery: [URLQueryItem] {
        configuration.context.map { [URLQueryItem(name: "context", value: $0)] } ?? []
    }

    private func call<Content: Decodable>(
        _ method: Method, _ path: String, query: [URLQueryItem] = [], authenticated: Bool = true,
        needs need: Need? = nil, timeout: TimeInterval = 20
    ) async throws -> Content {
        let envelope: Envelope<Content> = try await send(
            method, path, query: query, authenticated: authenticated, need: need, timeout: timeout)
        guard let content = envelope.content else { throw DocoError.unexpectedResponse("missing content for \(path)") }
        return content
    }

    /// Go encodes a nil slice as `null`, which means "none" here rather than an error.
    private func list<Element: Decodable>(
        _ method: Method, _ path: String, query: [URLQueryItem] = [], needs need: Need
    ) async throws -> [Element] {
        let envelope: Envelope<[Element]> = try await send(method, path, query: query, need: need)
        return envelope.content ?? []
    }

    private func start(
        _ path: String, query: [URLQueryItem], body: Data? = nil, needs need: Need
    ) async throws -> String {
        let envelope: Envelope<String> = try await send(.post, path, query: query, body: body, need: need)
        guard let id = envelope.jobID, !id.isEmpty else { throw DocoError.unexpectedResponse("missing job_id for \(path)") }
        return id
    }

    private func send<Content: Decodable>(
        _ method: Method, _ path: String, query: [URLQueryItem] = [], body: Data? = nil,
        authenticated: Bool = true, need: Need? = nil, timeout: TimeInterval = 20
    ) async throws -> Envelope<Content> {
        var request = URLRequest(url: try url(path, query: query), timeoutInterval: timeout)
        request.httpMethod = method.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if authenticated {
            let key = method == .get ? configuration.apiKey : configuration.writeKey
            guard let key else { throw DocoError.missingWriteKey }
            request.setValue(key, forHTTPHeaderField: "x-api-key")
        }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.send(request)
        } catch {
            throw DocoError.wrapping(error)
        }

        guard (200..<300).contains(response.statusCode) else {
            throw failure(data, response, need: need)
        }
        do {
            return try JSONDecoder.docoCD.decode(Envelope<Content>.self, from: data)
        } catch {
            if response.value(forHTTPHeaderField: "Content-Type")?.contains("json") != true { throw DocoError.apiUnavailable }
            throw DocoError.unexpectedResponse(String(describing: error))
        }
    }

    private func failure(_ data: Data, _ response: HTTPURLResponse, need: Need?) -> DocoError {
        let status = response.statusCode
        if (300..<400).contains(status) {
            let location = response.value(forHTTPHeaderField: "Location")
            return .redirected(to: location.flatMap { URL(string: $0)?.host })
        }

        // doco-cd's own errors are always JSON. Anything else came from the router or a proxy in front.
        guard let envelope = try? JSONDecoder().decode(ErrorEnvelope.self, from: data) else {
            return status == 404
                ? .apiUnavailable
                : .server(status: status, message: "The server returned HTTP \(status)", detail: nil)
        }
        switch status {
        case 401: return .unauthorized
        case 403: return .forbidden(permission: need?.permission ?? "required", role: need?.role ?? "full")
        case 404: return .notFound(envelope.error)
        case 409: return .conflict(envelope.error)
        default: return .server(status: status, message: envelope.error, detail: envelope.detail)
        }
    }

    private func url(_ path: String, query: [URLQueryItem]) throws -> URL {
        guard var components = URLComponents(url: configuration.baseURL, resolvingAgainstBaseURL: false) else {
            throw DocoError.invalidAddress
        }
        components.percentEncodedPath += path
        if !query.isEmpty {
            components.queryItems = query
            // URLComponents leaves "+" alone, but Go reads it as a space.
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = components.url else { throw DocoError.invalidAddress }
        return url
    }

    private func segment(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
