import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import DocmoteKit

struct GoTimestampTests {
    @Test(arguments: [
        ("1970-01-01T00:00:00Z", 0.0),
        ("2026-01-03T10:00:00.120391+01:00", 1_767_430_800.120391),
        ("2026-01-03T10:00:00.123456789Z", 1_767_434_400.123456789),
        ("2024-02-29T23:59:59-05:30", 1_709_270_999.0),
    ])
    func parses(string: String, expected: Double) throws {
        let date = try #require(GoTimestamp.parse(string))
        #expect(abs(date.timeIntervalSince1970 - expected) < 0.00001)
    }

    @Test(arguments: ["", "2026-01-03", "2026-01-03T10:00:00", "2026-13-03T10:00:00Z", "2026-01-03T10:00:00.Z", "2026-01-03T10:00:00Zjunk"])
    func rejects(string: String) { #expect(GoTimestamp.parse(string) == nil) }
}

struct ServerConfigurationTests {
    @Test(arguments: [
        ("cd.example.com", "https://cd.example.com"),
        (" https://cd.example.com/ ", "https://cd.example.com"),
        ("http://192.168.1.5:8080", "http://192.168.1.5:8080"),
        ("https://example.com/doco/v1/api/", "https://example.com/doco"),
        ("https://user:pass@cd.example.com/v1/health?x=1#y", "https://cd.example.com"),
    ])
    func normalizes(address: String, expected: String) throws {
        #expect(try ServerConfiguration(address: address, apiKey: "k").baseURL.absoluteString == expected)
    }

    @Test(arguments: ["", "   ", "ftp://example.com", "https://"])
    func rejects(address: String) {
        #expect(throws: DocoError.invalidAddress) { try ServerConfiguration(address: address, apiKey: "k") }
    }
}

struct RequestTests {
    @Test func sendsKeyContextAndEscapedPath() async throws {
        let transport = StubTransport(#"{"content":"done"}"#)
        let client = try makeClient(transport, base: "https://example.com/doco", context: "nas+1")
        try await client.perform(.recreate, on: "a/b c", service: "web")

        let request = try #require(await transport.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://example.com/doco/v1/api/project/a%2Fb%20c/recreate?context=nas%2B1&service=web")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "write-secret")
    }

    @Test func readsUseTheBrowsingKey() async throws {
        let transport = StubTransport(#"{"content":[]}"#)
        _ = try await makeClient(transport).projects()
        #expect(await transport.requests.first?.value(forHTTPHeaderField: "x-api-key") == "secret")
    }

    @Test func writesWithoutAWriteKeySendNothing() async throws {
        let transport = StubTransport(#"{"content":"done"}"#)
        let configuration = try ServerConfiguration(address: "cd.example.com", apiKey: "secret", writeKey: " ")
        let client = DocoClient(configuration: configuration, transport: transport)
        await #expect(throws: DocoError.missingWriteKey) { try await client.perform(.stop, on: "app") }
        await #expect(throws: DocoError.missingWriteKey) { try await client.reconcile(DeploymentSource(url: "https://x/y")) }
        #expect(await transport.requests.isEmpty)
    }

    @Test func descriptionsHideKeys() throws {
        let configuration = try ServerConfiguration(address: "cd.example.com", apiKey: "secret", writeKey: "write-secret")
        #expect(!"\(configuration) \(String(reflecting: configuration))".contains("secret"))
    }

    @Test func healthDoesNotSendTheKey() async throws {
        let transport = StubTransport(#"{"content":"healthy"}"#)
        try await makeClient(transport).health()
        #expect(await transport.requests.first?.value(forHTTPHeaderField: "x-api-key") == nil)
    }

    @Test func serviceOnlyAppliesToRecreate() async throws {
        let transport = StubTransport(#"{"content":"done"}"#)
        try await makeClient(transport).perform(.restart, on: "app", service: "web")
        #expect(await transport.requests.first?.url?.query == nil)
    }

    @Test func reconcileSendsTheWholeSource() async throws {
        let transport = StubTransport(status: 202, #"{"content":"poll jobs started","job_id":"abc"}"#)
        let source = DeploymentSource(url: "https://github.com/me/stacks.git", reference: "main", target: " ")
        #expect(try await makeClient(transport).reconcile(source) == "abc")

        let request = try #require(await transport.requests.first)
        #expect(request.url?.absoluteString.hasSuffix("/v1/api/poll/run?wait=false") == true)
        let body = try JSONDecoder().decode([[String: String]].self, from: #require(request.httpBody))
        #expect(body == [["source": "git", "url": "https://github.com/me/stacks.git", "reference": "main"]])
    }
}

struct ResponseTests {
    @Test func emptyListsArriveAs404OrNull() async throws {
        #expect(try await makeClient(StubTransport(status: 404, #"{"error":"no projects found"}"#)).projects().isEmpty)
        #expect(try await makeClient(StubTransport(#"{"content":null}"#)).jobs().isEmpty)
    }

    @Test(arguments: [
        (401, #"{"error":"invalid api key"}"#, DocoError.unauthorized),
        (403, #"{"error":"insufficient API key permissions"}"#, .forbidden(permission: "projects:inspect", role: "inspect")),
        (404, "404 page not found\n", .apiUnavailable),
        (409, #"{"error":"conflict"}"#, .conflict("conflict")),
        (500, #"{"error":"boom","content":"why"}"#, .server(status: 500, message: "boom", detail: "why")),
        (502, "<html>", .server(status: 502, message: "The server returned HTTP 502", detail: nil)),
    ])
    func mapsErrors(status: Int, body: String, expected: DocoError) async throws {
        let client = try makeClient(StubTransport(status: status, body))
        await #expect(throws: expected) { try await client.projects() }
    }

    @Test func recognisesLoginPages() async throws {
        let redirect = StubTransport(status: 302, "", headers: ["Location": "https://id.example.com/authorize?x=1"])
        await #expect(throws: DocoError.redirected(to: "id.example.com")) { try await makeClient(redirect).runs() }
        let page = StubTransport("<html>Sign in</html>", headers: ["Content-Type": "text/html"])
        await #expect(throws: DocoError.apiUnavailable) { try await makeClient(page).runs() }
    }

    @Test func verifyAcceptsNarrowKeysButNotWrongOnes() async throws {
        func client(runsStatus: Int) throws -> DocoClient {
            try makeClient(StubTransport { request in
                request.url!.path.hasSuffix("/health")
                    ? (200, #"{"content":"healthy"}"#, [:])
                    : (runsStatus, #"{"error":"no"}"#, [:])
            })
        }
        try await client(runsStatus: 403).verify()
        await #expect(throws: DocoError.unauthorized) { try await client(runsStatus: 401).verify() }
    }

    @Test func plainHTTPServersGetAHint() async throws {
        func client(_ code: URLError.Code) throws -> DocoClient { try makeClient(StubTransport { _ in throw URLError(code) }) }
        await #expect(throws: DocoError.httpsFailed) { try await client(.secureConnectionFailed).verify() }
        await #expect(throws: DocoError.cancelled) { try await client(.cancelled).verify() }
        // A bad certificate is a different problem, and http:// would be the wrong advice.
        do {
            try await client(.serverCertificateUntrusted).verify()
            Issue.record("expected an error")
        } catch let error as DocoError {
            guard case .cannotConnect = error else { Issue.record("got \(error)"); return }
        }
    }

    @Test func verifySaysWhichKeyIsWrong() async throws {
        let transport = StubTransport { request in
            request.value(forHTTPHeaderField: "x-api-key") == "write-secret"
                ? (401, #"{"error":"invalid api key"}"#, [:])
                : (200, request.url!.path.hasSuffix("/health") ? #"{"content":"healthy"}"# : #"{"content":[]}"#, [:])
        }
        await #expect(throws: DocoError.writeKeyRejected) { try await makeClient(transport).verify() }
    }

    @Test func unknownStatusesSurvive() async throws {
        let body = #"{"content":[{"job_id":"1","trigger":"carrier_pigeon","status":"pondering","created_at":"2026-01-01T00:00:00Z","updated_at":"2026-01-01T00:00:00Z"}]}"#
        let run = try #require(try await makeClient(StubTransport(body)).runs().first)
        #expect(run.status.rawValue == "pondering")
        #expect(!run.status.isActive)
    }
}

struct ModelTests {
    func project(_ status: String) -> ComposeProject { ComposeProject(name: "a", status: status) }

    @Test func projectHealthFollowsContainerStates() {
        #expect(project("running(2)").health == .good)
        #expect(project("exited(1), running(1)").health == .warning)
        #expect(project("exited(3)").health == .idle)
        #expect(project("restarting(1), running(4)").health == .bad)
        #expect(project("exited(1), running(12)").states == [.init(state: "exited", count: 1), .init(state: "running", count: 12)])
    }

    @Test(arguments: [
        ("https://github.com/me/stacks.git", "github.com/me/stacks"),
        ("https://oauth2:token@gitlab.com/me/stacks", "gitlab.com/me/stacks"),
        ("git@github.com:me/stacks.git", "github.com:me/stacks"),
        ("ghcr.io/me/stacks@sha256:abc", "ghcr.io/me/stacks@sha256:abc"),
    ])
    func sourceNamesHideCredentials(url: String, expected: String) {
        #expect(DeploymentSource(url: url).displayName == expected)
    }

    @Test(arguments: [
        ("https://oauth2:glpat-x@gitlab.com/me/a.git", "https://gitlab.com/me/a.git"),
        ("HTTPS://token@host:8443/a@b", "HTTPS://host:8443/a@b"),
        ("https://github.com/me/a.git", "https://github.com/me/a.git"),
        ("ssh://git@github.com/me/a.git", "ssh://git@github.com/me/a.git"),
        ("git@github.com:me/a.git", "git@github.com:me/a.git"),
        ("ghcr.io/me/a@sha256:abc", "ghcr.io/me/a@sha256:abc"),
    ])
    func sourcesNeverHoldTokens(url: String, expected: String) throws {
        #expect(DeploymentSource(url: url).url == expected)
        // Including ones saved by an earlier version.
        let saved = Data(#"{"kind":"git","url":"\#(url)","reference":"main"}"#.utf8)
        #expect(try JSONDecoder().decode(DeploymentSource.self, from: saved).url == expected)
    }

    @Test func recognisesDocoCDItself() {
        func container(_ image: String) -> ComposeContainer {
            ComposeContainer(id: "1", name: "n", image: image, service: "s", state: "running", status: "", exitCode: 0)
        }
        #expect(container("ghcr.io/kimdre/doco-cd:0.145.0").isDocoCD)
        #expect(container("registry:5000/doco-cd@sha256:abc").isDocoCD)
        #expect(!container("ghcr.io/me/doco-cd-helper:1").isDocoCD)
    }

    private func run(repository: String?, stacks: [String], status: Run.Status = .succeeded) -> Run {
        Run(id: "1", trigger: .poll, status: status, repository: repository,
            deployments: stacks.map { .init(stack: $0, context: "default") }, message: "poll jobs complete",
            createdAt: .now, updatedAt: .now)
    }

    @Test func runTitlesStayShort() {
        #expect(run(repository: "me/home-ops", stacks: ["web"]).title == "web")
        #expect(run(repository: "me/home-ops", stacks: ["00-frr", "01-dexd", "02-traefik"]).title == "home-ops")
        #expect(run(repository: "scheduled:backup-1", stacks: []).title == "backup-1")
        #expect(run(repository: nil, stacks: ["a", "b"]).title == "2 projects")
    }

    @Test func successMessagesAreNoise() {
        #expect(run(repository: nil, stacks: []).notableMessage == nil)
        #expect(run(repository: nil, stacks: [], status: .failed).notableMessage == "poll jobs complete")
    }

    @Test func shortNames() {
        func image(_ image: String) -> String {
            ComposeContainer(id: "1", name: "n", image: image, service: "s", state: "running", status: "", exitCode: 0).shortImage
        }
        #expect(image("registry:5000/me/vault:2.4.1@sha256:abc") == "vault:2.4.1")
        #expect(image("traefik:v3") == "traefik:v3")
        #expect(image("sha256:0123456789abcdef") == "sha256:0123456789ab")
        let source = DeploymentSource(url: "https://github.com/me/stacks.git")
        #expect(source.shortName == "stacks" && source.owner == "github.com/me")
    }
}
