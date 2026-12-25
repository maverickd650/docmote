import DocmoteKit
import SwiftUI

struct RunDetailView: View {
    @State private var store: RunStore

    init(id: String, connection: Connection) {
        _store = State(initialValue: RunStore(id: id, client: connection.client))
    }

    var body: some View {
        List {
            StaleNotice(resource: store.resource)
            if let run = store.resource.value { content(run) }
        }
        .overlay {
            ResourcePlaceholder(resource: store.resource, isEmpty: false, title: "", symbol: "", message: "")
        }
        .navigationTitle(store.resource.value?.title ?? "Run")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await store.load() }
        .task { await store.follow() }
    }

    @ViewBuilder
    private func content(_ run: Run) -> some View {
        Section {
            LabeledContent("Status") {
                Label { Text(run.status.label) } icon: { RunStatusIcon(status: run.status) }
            }
            LabeledContent("Trigger", value: run.trigger.label)
            LabeledContent("Created") { Text(run.createdAt, format: .dateTime.day().month().hour().minute().second()) }
            if run.startedAt != nil {
                LabeledContent("Duration") {
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        Text(Self.format(run.duration(now: timeline.date) ?? 0)).monospacedDigit()
                    }
                }
            }
        }

        if let message = run.message, !message.isEmpty {
            Section("Message") {
                Text(message).font(.callout.monospaced()).textSelection(.enabled)
            }
        }

        ForEach(Array((run.deployments ?? []).enumerated()), id: \.offset) { _, deployment in
            Section {
                LabeledContent("Docker context", value: deployment.context)
                ForEach(deployment.diagnostics ?? [], id: \.self) { DiagnosticRow(diagnostic: $0) }
            } header: {
                Text(deployment.stack ?? "Deployment")
            }
        }

        Section("Source") {
            if let repository = run.repository { LabeledContent("Repository", value: repository) }
            if let target = run.target, !target.isEmpty { LabeledContent("Target", value: target) }
            if let revision = run.revision, !revision.isEmpty { LabeledContent("Revision", value: revision) }
            LabeledContent("Job ID") {
                Text(run.id).font(.footnote.monospaced()).textSelection(.enabled)
            }
        }
    }

    private static func format(_ interval: TimeInterval) -> String {
        interval < 10
            ? interval.formatted(.number.precision(.fractionLength(1))) + " s"
            : Duration.seconds(interval).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .narrow))
    }
}

private struct DiagnosticRow: View {
    let diagnostic: ContainerDiagnostic

    private var details: [String] {
        var details = [diagnostic.state]
        if let health = diagnostic.health { details.append(health) }
        if let code = diagnostic.exitCode { details.append("exit code \(code)") }
        if diagnostic.oomKilled == true { details.append("out of memory") }
        if let count = diagnostic.restartCount, count > 0 { details.append("restarted \(count) times") }
        if let limit = diagnostic.memoryLimitBytes, limit > 0 {
            details.append("limit " + limit.formatted(.byteCount(style: .memory)))
        }
        if diagnostic.inspectionUnavailable == true { details.append("some details unavailable") }
        return details
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(diagnostic.service)
            Text(details.joined(separator: ", ")).font(.subheadline).foregroundStyle(.red)
            Text(diagnostic.container).font(.caption.monospaced()).foregroundStyle(.secondary)
        }
    }
}

struct FollowedRun: Identifiable {
    let id: String
}

/// Shown after starting something, so you see how it ends.
struct FollowedRunSheet: View {
    @Environment(\.dismiss) private var dismiss
    let run: FollowedRun
    let connection: Connection

    var body: some View {
        NavigationStack {
            RunDetailView(id: run.id, connection: connection)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .presentationDetents([.medium, .large])
    }
}
