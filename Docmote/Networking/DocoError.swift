import Foundation

/// Errors from `DocoClient`. Bodies are kept as raw text until real 401/403 samples
/// exist in fixtures/ to model them from.
enum DocoError: Error, Sendable, Equatable {
    /// 401: missing or invalid API key.
    case unauthorized(body: String?)
    /// 403: valid key without the needed permission.
    case forbidden(body: String?)
    /// 404: unknown project, run, or action path.
    case notFound(body: String?)
    /// Any other non-2xx status.
    case http(status: Int, body: String?)
    /// A write endpoint was called but this server has no write key configured.
    case missingWriteKey
    /// The response wasn't HTTP.
    case invalidResponse
    /// The request never got a response (offline, DNS, TLS, timeout, ...).
    case transport(URLError.Code)
    /// The body didn't match the expected model.
    case decoding(String)
}

extension DocoError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .unauthorized: "The API key was rejected. Check it in Settings."
        case .forbidden: "This API key doesn't have permission for that action."
        case .notFound: "Not found on the server."
        case .http(let status, _): "The server returned HTTP \(status)."
        case .missingWriteKey: "Add a write key for this server in Settings to use actions."
        case .invalidResponse: "The server sent an unexpected response."
        case .transport(let code): "Couldn't reach the server (\(code.rawValue))."
        case .decoding: "The server's response couldn't be read."
        }
    }
}
