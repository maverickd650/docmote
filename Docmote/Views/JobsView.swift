import DocmoteKit
import SwiftUI

struct JobsView: View {
    let connection: Connection
    @State private var confirming: ScheduledJob?
    @State private var followed: FollowedRun?

    private var store: JobsStore { connection.jobs }

    var body: some View {
        List {
            StaleNotice(resource: store.resource)
            ForEach(store.resource.value ?? []) { job in
                HStack(spacing: 12) {
                    JobSummary(job: job)
                    Spacer(minLength: 0)
                    if store.triggering == job.id {
                        ProgressView()
                    } else {
                        Button("Run \(job.name)", systemImage: "play.circle") { confirming = job }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .imageScale(.large)
                            .disabled(!job.enabled || store.triggering != nil)
                    }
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
        .confirmationDialog(
            confirming.map { "Run \($0.name) now?" } ?? "",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible,
            presenting: confirming
        ) { job in
            Button("Run Now") {
                Task {
                    if let id = await store.trigger(job) { followed = FollowedRun(id: id) }
                }
            }
        }
        .errorAlert("Couldn’t Run Job", Bindable(store).actionError)
        .sheet(item: $followed) { FollowedRunSheet(run: $0, connection: connection) }
    }
}

private struct JobSummary: View {
    let job: ScheduledJob

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(job.name)
            HStack(spacing: 4) {
                if let stack = job.stack {
                    Text(stack)
                    Text(verbatim: "·")
                }
                Text(job.schedule ?? "No schedule").monospaced()
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            if let error = job.scheduleError, !error.isEmpty {
                Text(error).font(.footnote).foregroundStyle(.red)
            } else if !job.enabled {
                Text("Disabled").font(.footnote).foregroundStyle(.secondary)
            } else if let next = job.nextRunAt {
                HStack(spacing: 4) {
                    Text("Next")
                    RelativeDate(date: next)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }

            if let run = job.lastRun {
                HStack(spacing: 4) {
                    RunStatusIcon(status: run.status)
                    RelativeDate(date: run.createdAt)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
    }
}
