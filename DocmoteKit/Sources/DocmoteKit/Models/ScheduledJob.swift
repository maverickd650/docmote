import Foundation

public struct ScheduledJob: Decodable, Identifiable, Hashable, Sendable {
    public var name: String
    public var context: String
    public var stack: String?
    public var schedule: String?
    public var status: String?
    public var scheduleError: String?
    public var lastRunAt: Date?
    public var nextRunAt: Date?
    public var enabled: Bool
    public var valid: Bool
    public var lastRun: Run?

    public var id: String { [context, stack ?? "", name].joined(separator: "\n") }

    enum CodingKeys: String, CodingKey {
        case name, context, stack, schedule, status, enabled, valid
        case scheduleError = "schedule_error"
        case lastRunAt = "last_run_at"
        case nextRunAt = "next_run_at"
        case lastRun = "last_run"
    }
}
