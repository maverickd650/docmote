import Foundation

public struct SyncWindowReport: Decodable, Hashable, Sendable {
    public var time: Date
    @EmptyIfNull public var windows: [SyncWindow]
}

public struct SyncWindow: Decodable, Identifiable, Hashable, Sendable {
    public struct Kind: OpenEnum {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let allow = Kind(rawValue: "allow")
        public static let deny = Kind(rawValue: "deny")
    }

    public var name: String
    public var kind: Kind
    public var schedule: String
    public var duration: String
    public var timezone: String
    @EmptyIfNull public var repositories: [String]
    @EmptyIfNull public var deployments: [String]
    @EmptyIfNull public var contexts: [String]
    /// Whether manual reconciles, such as Docmote's, may ignore this window.
    public var manualSync: Bool
    public var active: Bool
    public var activeUntil: Date?
    public var nextStart: Date?

    public var id: String { name }

    /// Empty when the window covers everything.
    public var scope: [String] { repositories + deployments + contexts }

    enum CodingKeys: String, CodingKey {
        case name, kind, schedule, duration, timezone, repositories, deployments, contexts, active
        case manualSync = "manual_sync"
        case activeUntil = "active_until"
        case nextStart = "next_start"
    }
}

/// Go encodes a nil slice as `null`.
@propertyWrapper
public struct EmptyIfNull<Element: Decodable & Hashable & Sendable>: Decodable, Hashable, Sendable {
    public var wrappedValue: [Element]

    public init(wrappedValue: [Element]) { self.wrappedValue = wrappedValue }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        wrappedValue = container.decodeNil() ? [] : try container.decode([Element].self)
    }
}
