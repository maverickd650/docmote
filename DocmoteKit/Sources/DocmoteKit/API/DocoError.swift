import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum DocoError: Error, Equatable, Sendable {
    case invalidAddress
    case cannotConnect(String)
    /// The HTTPS handshake failed, usually because the server only speaks plain HTTP.
    case httpsFailed
    case unauthorized
    /// The write key was rejected while connecting, though the browsing key works.
    case writeKeyRejected
    case missingWriteKey
    /// The key is valid but lacks the permission this call needs.
    case forbidden(permission: String, role: String)
    /// A path doco-cd doesn't serve. With no `API_KEYS` set, that is the whole API.
    case apiUnavailable
    case notFound(String)
    case conflict(String)
    case server(status: Int, message: String, detail: String?)
    /// Usually a login page from a reverse proxy.
    case redirected(to: String?)
    case unexpectedResponse(String)
    case cancelled
}

extension DocoError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidAddress:
            "That isn’t a valid server address."
        case .cannotConnect(let reason):
            "Can’t reach doco-cd. \(reason)"
        case .httpsFailed:
            "This server doesn’t seem to use HTTPS. If that’s expected, type http:// before the address."
        case .unauthorized:
            "doco-cd rejected the API key."
        case .writeKeyRejected:
            "doco-cd rejected the write key."
        case .missingWriteKey:
            "This needs a write key. Disconnect in Settings, then connect again with one."
        case .forbidden(let permission, let role):
            "This API key can’t do that. It needs the “\(role)” role, or the \(permission) permission."
        case .apiUnavailable:
            "The address responded, but not with the doco-cd API. Check the address, and that API_KEYS is set on the server."
        case .notFound(let message), .conflict(let message):
            message
        case .server(_, let message, let detail):
            if let detail, !detail.isEmpty { "\(message): \(detail)" } else { message }
        case .redirected(let host):
            "The server redirected to \(host ?? "another page"), probably a login page. Let /v1/ through your proxy’s authentication."
        case .unexpectedResponse:
            "doco-cd sent a response Docmote doesn’t understand. The server version may be too old or too new."
        case .cancelled:
            "Cancelled."
        }
    }
}

extension DocoError {
    static func wrapping(_ error: any Error) -> DocoError {
        if let error = error as? DocoError { return error }
        if error is CancellationError { return .cancelled }
        if let error = error as? URLError {
            return switch error.code {
            case .cancelled: .cancelled
            case .secureConnectionFailed: .httpsFailed
            default: .cannotConnect(error.localizedDescription)
            }
        }
        return .cannotConnect(error.localizedDescription)
    }

    /// `nil` for cancellation, which isn't worth telling anyone about.
    static func reportable(_ error: any Error) -> DocoError? {
        let error = wrapping(error)
        return error == .cancelled ? nil : error
    }
}
