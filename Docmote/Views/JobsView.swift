import DocmoteKit
import SwiftUI

struct JobsView: View {
    let connection: Connection
    @State private var confirming: ScheduledJob?

    private var store: JobsStore { connection.jobs }

    var body: some View {
        ThemedList {
            StaleNotice(resource: store.resource)
            ForEach(store.resource.value ?? []) { job in
                JobRow(
                    job: job, isRunning: store.triggering == job.id || connection.tracker.isFollowing(job.id),
                    canRun: store.triggering == nil
                ) { confirming = job }
                RunResultRow(store: connection.tracker.runs[job.id])
            }
        }
        .overlay {
            ResourcePlaceholder(
                resource: store.resource, isEmpty: store.resource.value?.isEmpty == true,
                title: "No Scheduled Jobs", symbol: "calendar",
                message: "Containers labelled cd.doco.job.schedule appear here.")
        }
        .navigationTitle("Jobs")
        .runDestination(connection)
        .refreshable { await store.load() }
        .autoRefresh(every: { .seconds(15) }) { await store.load() }
        .confirm(
            $confirming, title: { "Run \($0.name) now?" },
            message: { _ in "This runs it once and leaves its schedule as it is." }, button: { _ in "Run" }
        ) { job in
            if let id = await store.trigger(job) { connection.tracker.follow(id, for: job.id) }
        }
        .errorAlert("Couldn’t Run Job", Bindable(store).actionError)
    }
}

private struct JobRow: View {
    let job: ScheduledJob
    let isRunning: Bool
    let canRun: Bool
    let run: @MainActor () -> Void

    var body: some View {
        StatusRow(
            color: job.lastRun?.status.color ?? .secondary, status: job.lastRun?.status.label ?? "No known runs",
            title: job.name
        ) {
            if let error = job.scheduleError, !error.isEmpty {
                Text(error).foregroundStyle(.red)
            } else {
                HStack(spacing: 5) {
                    Text(job.schedule ?? "No schedule").monospaced()
                    Text(verbatim: "·")
                    if !job.enabled {
                        Text("disabled")
                    } else if let next = job.nextRunAt {
                        RelativeDate(date: next)
                    }
                }
            }
        } trailing: {
            if isRunning {
                ProgressView()
            } else {
                Button("Run", action: run)
                    .buttonStyle(RowButtonStyle())
                    .disabled(!job.enabled || !canRun)
                    .accessibilityLabel("Run \(job.name)")
            }
        }
    }
}
