import DocmoteKit
import SwiftUI

struct JobsView: View {
    let connection: Connection
    @State private var confirming: ScheduledJob?
    @State private var followed: FollowedRun?

    private var store: JobsStore { connection.jobs }

    var body: some View {
        ThemedList {
            StaleNotice(resource: store.resource)
            ForEach(store.resource.value ?? []) { job in
                JobRow(job: job, isStarting: store.triggering == job.id, canRun: store.triggering == nil) {
                    confirming = job
                }
            }
        }
        .overlay {
            ResourcePlaceholder(
                resource: store.resource, isEmpty: store.resource.value?.isEmpty == true,
                title: "No Scheduled Jobs", symbol: "calendar",
                message: "Containers labelled cd.doco.job.schedule appear here.")
        }
        .navigationTitle("Jobs")
        .refreshable { await store.load() }
        .autoRefresh(every: { .seconds(15) }) { await store.load() }
        .confirm(
            $confirming, title: { "Run \($0.name) now?" },
            message: { _ in "This runs it once and leaves its schedule as it is." }, button: { _ in "Run" }
        ) { job in
            if let id = await store.trigger(job) { followed = FollowedRun(id: id) }
        }
        .errorAlert("Couldn’t Run Job", Bindable(store).actionError)
        .sheet(item: $followed) { FollowedRunSheet(run: $0, connection: connection) }
    }
}

private struct JobRow: View {
    let job: ScheduledJob
    let isStarting: Bool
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
            if isStarting {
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
