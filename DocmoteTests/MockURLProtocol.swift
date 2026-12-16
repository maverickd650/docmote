import Foundation

/// Intercepts requests made through a session from `MockURLProtocol.session(handler:)`.
///
/// Each session gets its own handler, keyed by a token header, so tests can run in parallel.
final class MockURLProtocol: URLProtocol {
    typealias Handler = @Sendable (URLRequest) throws -> (HTTPURLResponse, Data)

    private static let tokenHeader = "X-Mock-Token"
    private static let lock = NSLock()
    nonisolated(unsafe) private static var handlers: [String: Handler] = [:]

    /// A session whose requests are answered by `handler`.
    static func session(handler: @escaping Handler) -> URLSession {
        let token = UUID().uuidString
        lock.withLock { handlers[token] = handler }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        config.httpAdditionalHeaders = [tokenHeader: token]
        return URLSession(configuration: config)
    }

    /// A canned response helper.
    static func response(
        for request: URLRequest,
        status: Int,
        body: String = "",
        headers: [String: String] = ["Content-Type": "application/json"]
    ) -> (HTTPURLResponse, Data) {
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        return (response, Data(body.utf8))
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let token = request.value(forHTTPHeaderField: Self.tokenHeader) ?? ""
        let handler = Self.lock.withLock { Self.handlers[token] }
        guard let handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        do {
            let (response, data) = try handler(request.withBodyFromStream())
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private extension URLRequest {
    /// URLSession moves `httpBody` into `httpBodyStream` before it reaches a URLProtocol.
    /// Read it back so handlers can inspect the body.
    func withBodyFromStream() -> URLRequest {
        guard httpBody == nil, let stream = httpBodyStream else { return self }
        var copy = self
        var data = Data()
        stream.open()
        defer { stream.close() }
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        copy.httpBody = data
        return copy
    }
}
