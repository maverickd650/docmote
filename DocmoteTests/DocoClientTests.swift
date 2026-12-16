import Foundation
import Testing
@testable import Docmote

@Suite("DocoClient")
struct DocoClientTests {
    private let baseURL = URL(string: "https://doco.example.lan")!
    private let keys = APIKeys(inspect: "inspect-key", write: "write-key")

    private func client(_ handler: @escaping MockURLProtocol.Handler) -> DocoClient {
        DocoClient(baseURL: baseURL, keys: keys, session: MockURLProtocol.session(handler: handler))
    }

    // MARK: Keys and headers

    @Test func readsSendInspectKey() async throws {
        let recorder = RequestRecorder()
        let client = client { recorder.record($0, status: 200, body: "[]") }
        let data = try await client.data(for: .projects())
        #expect(String(decoding: data, as: UTF8.self) == "[]")
        let request = try #require(recorder.last)
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "inspect-key")
    }

    @Test func writesSendWriteKey() async throws {
        let recorder = RequestRecorder()
        let client = client { recorder.record($0, status: 200) }
        try await client.data(for: .restartProject(name: "web"))
        let request = try #require(recorder.last)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "write-key")
    }

    @Test func writeWithoutWriteKeyNeverHitsNetwork() async {
        let recorder = RequestRecorder()
        let session = MockURLProtocol.session { recorder.record($0, status: 200) }
        let client = DocoClient(baseURL: baseURL, keys: APIKeys(inspect: "inspect-key"), session: session)
        await #expect(throws: DocoError.missingWriteKey) {
            try await client.data(for: .stopProject(name: "web"))
        }
        #expect(recorder.last == nil)
    }

    @Test func pollRunSendsBodyAndReportsStatus() async throws {
        let config = #"[{"url":"https://git.example/repo.git"}]"#
        let recorder = RequestRecorder()
        let client = client { recorder.record($0, status: 202) }
        let (_, response) = try await client.send(.pollRun(body: Data(config.utf8)))
        #expect(response.statusCode == 202)
        let request = try #require(recorder.last)
        #expect(request.url?.path() == "/v1/api/poll/run")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "write-key")
        #expect(request.httpBody.map { String(decoding: $0, as: UTF8.self) } == config)
    }

    // MARK: Error mapping

    @Test func unauthorizedMapsTo401Error() async {
        let client = client { MockURLProtocol.response(for: $0, status: 401, body: "unauthorized") }
        await #expect(throws: DocoError.unauthorized(body: "unauthorized")) {
            try await client.data(for: .projects())
        }
    }

    @Test func forbiddenMapsTo403Error() async {
        let client = client { MockURLProtocol.response(for: $0, status: 403, body: "forbidden") }
        await #expect(throws: DocoError.forbidden(body: "forbidden")) {
            try await client.data(for: .projects())
        }
    }

    @Test func notFoundMapsTo404Error() async {
        let client = client { MockURLProtocol.response(for: $0, status: 404, body: "404 page not found") }
        await #expect(throws: DocoError.notFound(body: "404 page not found")) {
            try await client.data(for: .project(name: "missing"))
        }
    }

    @Test(arguments: [400, 409, 500, 503])
    func otherStatusesMapToHTTPError(status: Int) async {
        let client = client { MockURLProtocol.response(for: $0, status: status, body: "nope") }
        await #expect(throws: DocoError.http(status: status, body: "nope")) {
            try await client.data(for: .health)
        }
    }

    @Test func transportFailureMapsToTransportError() async {
        let client = client { _ in throw URLError(.cannotConnectToHost) }
        await #expect(throws: DocoError.transport(.cannotConnectToHost)) {
            try await client.data(for: .health)
        }
    }

    // MARK: Decoding

    private struct Probe: Decodable, Equatable, Sendable { let ok: Bool }  // test-only type, not an API model

    @Test func decodeSuccess() async throws {
        let client = client { MockURLProtocol.response(for: $0, status: 200, body: #"{"ok":true}"#) }
        #expect(try await client.decode(Probe.self, from: .health) == Probe(ok: true))
    }

    @Test func decodeFailureIsTyped() async {
        let client = client { MockURLProtocol.response(for: $0, status: 200, body: "not json") }
        let error = await #expect(throws: DocoError.self) {
            try await client.decode(Probe.self, from: .health)
        }
        guard case .decoding = error else {
            Issue.record("Expected a decoding error, got \(String(describing: error))")
            return
        }
    }
}

/// Records the last request a mock session saw, so assertions run on the test's own task.
private final class RequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _last: URLRequest?

    var last: URLRequest? { lock.withLock { _last } }

    func record(_ request: URLRequest, status: Int, body: String = "") -> (HTTPURLResponse, Data) {
        lock.withLock { _last = request }
        return MockURLProtocol.response(for: request, status: status, body: body)
    }
}
