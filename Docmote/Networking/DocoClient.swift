import Foundation

/// Talks to one doco-cd server.
///
/// Picks the key by the endpoint's role (inspect key for reads, write key for actions), sends it in
/// `x-api-key`, and maps 401/403/404 to typed errors. Confirming write actions with the user is the
/// caller's job (UI layer); this type only refuses to send a write without a write key.
actor DocoClient {
    nonisolated let baseURL: URL
    private let keys: APIKeys
    private let session: URLSession
    private let decoder: JSONDecoder

    init(baseURL: URL, keys: APIKeys, session: URLSession = .shared, decoder: JSONDecoder = JSONDecoder()) {
        self.baseURL = baseURL
        self.keys = keys
        self.session = session
        self.decoder = decoder
    }

    /// Sends the request and returns the raw body of a 2xx response.
    @discardableResult
    func data(for endpoint: Endpoint) async throws(DocoError) -> Data {
        try await send(endpoint).data
    }

    /// Sends the request and returns the body and response of a 2xx response
    /// (callers that care about 200 vs 202, such as `pollRun`, use this).
    func send(_ endpoint: Endpoint) async throws(DocoError) -> (data: Data, response: HTTPURLResponse) {
        let request = try makeRequest(for: endpoint)

        let result: (Data, URLResponse)
        do {
            result = try await session.data(for: request)
        } catch let error as URLError {
            throw DocoError.transport(error.code)
        } catch is CancellationError {
            throw DocoError.transport(.cancelled)
        } catch {
            throw DocoError.transport(.unknown)
        }

        let (data, response) = result
        guard let http = response as? HTTPURLResponse else { throw DocoError.invalidResponse }
        let body = String(data: data, encoding: .utf8)

        switch http.statusCode {
        case 200..<300: return (data, http)
        case 401: throw DocoError.unauthorized(body: body)
        case 403: throw DocoError.forbidden(body: body)
        case 404: throw DocoError.notFound(body: body)
        default: throw DocoError.http(status: http.statusCode, body: body)
        }
    }

    /// Sends the request and decodes a 2xx body as `T`. Only use with models built from fixtures/.
    func decode<T: Decodable & Sendable>(_ type: T.Type, from endpoint: Endpoint) async throws(DocoError) -> T {
        let body = try await send(endpoint).data
        do {
            return try decoder.decode(T.self, from: body)
        } catch {
            throw DocoError.decoding(String(describing: error))
        }
    }

    func makeRequest(for endpoint: Endpoint) throws(DocoError) -> URLRequest {
        guard let key = keys.key(for: endpoint.role) else { throw DocoError.missingWriteKey }

        var url = baseURL
        for component in endpoint.pathComponents {
            url.append(path: component, directoryHint: .notDirectory)
        }
        let query = endpoint.queryItems
        if !query.isEmpty {
            url.append(queryItems: query)
        }

        var request = URLRequest(url: url)
        request.httpMethod = endpoint.method
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body = endpoint.body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }
}
