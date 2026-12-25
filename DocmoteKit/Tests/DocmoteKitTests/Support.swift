import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import DocmoteKit

/// Answers each request with a canned response, and records what was asked.
actor StubTransport: Transport {
    typealias Reply = (status: Int, body: String, headers: [String: String])

    private(set) var requests: [URLRequest] = []
    private let reply: @Sendable (URLRequest) throws -> Reply

    init(_ reply: @escaping @Sendable (URLRequest) throws -> Reply) { self.reply = reply }

    init(status: Int = 200, _ body: String, headers: [String: String] = ["Content-Type": "application/json"]) {
        self.init { _ in (status, body, headers) }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let reply = try reply(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers)!
        return (Data(reply.body.utf8), response)
    }
}

func makeClient(_ transport: StubTransport, base: String = "https://cd.example.com", context: String = "") throws -> DocoClient {
    DocoClient(configuration: try ServerConfiguration(address: base, apiKey: "secret", writeKey: "write-secret", context: context), transport: transport)
}

func fixture(_ name: String) throws -> String {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try String(contentsOf: url, encoding: .utf8)
}
