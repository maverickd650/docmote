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

    var symbol: String {
        switch self {
        case .good: "checkmark.circle.fill"
        case .idle: "stop.circle"
        case .warning: "exclamationmark.circle.fill"
        case .bad: "xmark.octagon.fill"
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

struct HealthIcon: View {
    let level: HealthLevel

    var body: some View {
        Image(systemName: level.symbol)
            .foregroundStyle(level.color)
            .accessibilityLabel(level.label)
    }
}

extension Run.Status {
    var color: Color {
        switch self {
        case .succeeded: .green
        case .failed: .red
        case .running, .accepted: .blue
        default: .secondary
        }
    }

    var symbol: String {
        switch self {
        case .succeeded: "checkmark.circle.fill"
        case .failed: "xmark.octagon.fill"
        case .running: "arrow.triangle.2.circlepath.circle.fill"
        case .accepted: "clock.fill"
        case .skipped: "forward.circle"
        default: "questionmark.circle"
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

struct RunStatusIcon: View {
    let status: Run.Status

    var body: some View {
        Image(systemName: status.symbol)
            .foregroundStyle(status.color)
            .symbolEffect(.pulse, isActive: status.isActive)
            .accessibilityLabel(status.label)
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
