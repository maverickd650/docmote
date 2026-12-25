import DocmoteKit
import SwiftUI

struct RunDetailView: View {
    @State private var store: RunStore

    init(id: String, connection: Connection) {
        _store = State(initialValue: RunStore(id: id, client: connection.client))
    }

    var body: some View {
        ThemedList {
            StaleNotice(resource: store.resource)
            if let run = store.resource.value { content(run) }
        }
        .overlay {
            ResourcePlaceholder(resource: store.resource, isEmpty: false, title: "", symbol: "", message: "")
        }
        .navigationTitle("Run")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await store.load() }
        .task { await store.follow() }
    }

    @ViewBuilder
    private func content(_ run: Run) -> some View {
        Section {
            header(run)
                .frame(maxWidth: .infinity)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }

        if let message = run.notableMessage {
            Section {
                Text(message)
                    .font(.footnote.monospaced())
                    .foregroundStyle(run.status == .failed ? Color.red : Color.primary)
                    .textSelection(.enabled)
            }
        }

        if let deployments = run.deployments, !deployments.isEmpty {
            Section {
                ForEach(Array(deployments.enumerated()), id: \.offset) { _, deployment in
                    DeploymentRow(deployment: deployment)
                }
            } header: {
                SectionTitle(deployments.count == 1 ? "Project" : "\(deployments.count) projects")
            }
        }

        Section {
            if let repository = run.repository { DetailRow("Repository", repository) }
            if let target = run.target, !target.isEmpty { DetailRow("Target", target) }
            if let revision = run.revision, !revision.isEmpty { DetailRow("Revision", revision) }
            DetailRow("Job ID", run.id, monospaced: true)
                .contextMenu {
                    Button("Copy Job ID", systemImage: "doc.on.doc") { UIPasteboard.general.string = run.id }
                }
        } header: {
            SectionTitle("Details")
        }
    }

    private func header(_ run: Run) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().fill(run.status.color.opacity(0.15))
                if run.status.isActive {
                    ProgressView()
                } else {
                    Image(systemName: run.status.symbol).font(.title3.weight(.bold)).foregroundStyle(run.status.color)
                }
            }
            .frame(width: 52, height: 52)
            .padding(.bottom, 6)
            .accessibilityHidden(true)

            Text(run.status.label).font(.title2.weight(.semibold))
            Text(run.title).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)

            HStack(spacing: 5) {
                Text(run.trigger.label)
                Text(verbatim: "·")
                Text(run.createdAt, format: .dateTime.day().month().hour().minute())
                if run.startedAt != nil {
                    Text(verbatim: "·")
                    duration(run)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func duration(_ run: Run) -> some View {
        if run.status.isActive {
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                Text(Self.format(run.duration(now: timeline.date) ?? 0)).monospacedDigit()
            }
            .fixedSize()
        } else {
            Text(Self.format(run.duration() ?? 0))
        }
    }

    private static func format(_ interval: TimeInterval) -> String {
        interval < 10
            ? interval.formatted(.number.precision(.fractionLength(1))) + " s"
            : Duration.seconds(interval).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .narrow))
    }
}

private struct DeploymentRow: View {
    let deployment: Run.Deployment

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(deployment.stack ?? "Unnamed project").font(.subheadline.weight(.medium))
                Spacer(minLength: 8)
                if deployment.context != "default" {
                    Text(deployment.context).font(.footnote).foregroundStyle(.secondary)
                }
            }
            ForEach(deployment.diagnostics ?? [], id: \.self) { DiagnosticRow(diagnostic: $0) }
        }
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
            Text(diagnostic.container).font(.footnote.monospaced())
            Text(details.joined(separator: ", ")).font(.footnote).foregroundStyle(.red)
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
        .presentationBackground(Theme.canvas)
    }
}
