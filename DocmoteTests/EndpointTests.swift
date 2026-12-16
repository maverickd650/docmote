import Foundation
import Testing
@testable import Docmote

@Suite("Endpoint")
struct EndpointTests {
    private let client = DocoClient(
        baseURL: URL(string: "https://doco.example.lan")!,
        keys: APIKeys(inspect: "inspect-key", write: "write-key")
    )

    private func url(_ endpoint: Endpoint) async throws -> String {
        try await client.makeRequest(for: endpoint).url!.absoluteString
    }

    @Test func health() async throws {
        #expect(try await url(.health) == "https://doco.example.lan/v1/health")
    }

    @Test func projects() async throws {
        #expect(try await url(.projects()) == "https://doco.example.lan/v1/api/projects")
        #expect(try await url(.projects(all: true)) == "https://doco.example.lan/v1/api/projects?all=true")
        #expect(try await url(.projects(context: "nas")) == "https://doco.example.lan/v1/api/projects?context=nas")
    }

    @Test func projectDetailEscapesName() async throws {
        #expect(try await url(.project(name: "my app")) == "https://doco.example.lan/v1/api/project/my%20app")
    }

    @Test func projectActions() async throws {
        #expect(try await url(.startProject(name: "web")) == "https://doco.example.lan/v1/api/project/web/start")
        #expect(try await url(.stopProject(name: "web")) == "https://doco.example.lan/v1/api/project/web/stop")
        #expect(try await url(.restartProject(name: "web", timeout: 60)) == "https://doco.example.lan/v1/api/project/web/restart?timeout=60")
        #expect(
            try await url(.recreateProject(name: "web", service: "api", timeout: 10))
                == "https://doco.example.lan/v1/api/project/web/recreate?service=api&timeout=10"
        )
    }

    @Test func runs() async throws {
        #expect(try await url(.runs()) == "https://doco.example.lan/v1/api/runs")
        #expect(
            try await url(.runs(limit: 20, status: .failed, trigger: .scheduledJob))
                == "https://doco.example.lan/v1/api/runs?limit=20&status=failed&trigger=scheduled_job"
        )
        #expect(try await url(.run(jobID: "abc-123")) == "https://doco.example.lan/v1/api/run/abc-123")
    }

    @Test func pollRun() async throws {
        #expect(try await url(.pollRun(body: Data("[]".utf8))) == "https://doco.example.lan/v1/api/poll/run")
        #expect(try await url(.pollRun(body: Data("[]".utf8), wait: false)) == "https://doco.example.lan/v1/api/poll/run?wait=false")
    }

    @Test func baseURLWithPathPrefix() async throws {
        let prefixed = DocoClient(baseURL: URL(string: "https://nas.lan/doco/")!, keys: APIKeys(inspect: "k"))
        let url = try await prefixed.makeRequest(for: .projects()).url!.absoluteString
        #expect(url == "https://nas.lan/doco/v1/api/projects")
    }

    @Test func methodsAndRoles() {
        #expect(Endpoint.health.method == "GET")
        #expect(Endpoint.projects().role == .inspect)
        #expect(Endpoint.runs().role == .read)
        for write in [
            Endpoint.startProject(name: "a"), .stopProject(name: "a"), .restartProject(name: "a"),
            .recreateProject(name: "a"), .pollRun(body: Data()),
        ] {
            #expect(write.method == "POST")
            #expect(write.role == .write)
        }
    }

    @Test func keysAreRedactedInDescriptions() {
        let keys = APIKeys(inspect: "secret-inspect", write: "secret-write")
        #expect(!String(describing: keys).contains("secret"))
        #expect(!String(reflecting: keys).contains("secret"))
    }
}
