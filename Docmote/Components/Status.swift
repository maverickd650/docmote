import DocmoteKit
import SwiftUI

extension HealthLevel {
    var color: Color {
        switch self {
        case .good: .green
        case .idle: .secondary
        case .warning: .orange
        case .bad: .red
        }
    }

    var label: String {
        switch self {
        case .good: "Healthy"
        case .idle: "Not running"
        case .warning: "Needs attention"
        case .bad: "Failing"
        }
    }
}

extension Run.Status {
    var color: Color {
        switch self {
        case .succeeded: .green
        case .failed: .red
        case .running, .accepted: .accentColor
        default: .secondary
        }
    }

    var symbol: String {
        switch self {
        case .succeeded: "checkmark"
        case .failed: "xmark"
        case .running: "arrow.triangle.2.circlepath"
        case .accepted: "clock"
        case .skipped: "forward.fill"
        default: "questionmark"
        }
    }

    var label: String { self == .accepted ? "Queued" : rawValue.capitalized }
}

extension Run.Trigger {
    var label: String {
        switch self {
        case .webhook: "Webhook"
        case .poll: "Poll"
        case .scheduledJob: "Scheduled job"
        case .mirrorCompaction: "Mirror compaction"
        default: rawValue
        }
    }
}

/// "5 minutes ago", kept current while on screen.
struct RelativeDate: View {
    let date: Date

    var body: some View {
        TimelineView(.everyMinute) { _ in
            // Formatted here, so every tick gives Text a new string.
            Text(date.formatted(.relative(presentation: .named)))
        }
    }
}
