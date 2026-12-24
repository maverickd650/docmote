import Foundation

/// The minimum doco-cd role an endpoint needs. Roles are cumulative: read < inspect < write < full.
/// `full` is deliberately absent: Docmote never needs it.
enum DocoRole: Int, Sendable, Comparable {
    case read
    case inspect
    case write

    static func < (lhs: DocoRole, rhs: DocoRole) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// The two keys for one server. Browsing uses `inspect`; actions use `write`.
///
/// Values come from the Keychain (milestone 2) and must never be logged or stored in UserDefaults,
/// so `description` is redacted.
struct APIKeys: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible {
    var inspect: String
    var write: String?

    init(inspect: String, write: String? = nil) {
        self.inspect = inspect
        self.write = write
    }

    /// The key to send for an endpoint needing `role`, or `nil` if this server has no suitable key.
    func key(for role: DocoRole) -> String? {
        switch role {
        case .read, .inspect: inspect
        case .write: write
        }
    }

    var description: String { "APIKeys(inspect: <redacted>, write: \(write == nil ? "nil" : "<redacted>"))" }
    var debugDescription: String { description }
}
