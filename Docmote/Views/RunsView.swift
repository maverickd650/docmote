import DocmoteKit
import SwiftUI

struct RunsView: View {
    let connection: Connection

    private var store: RunsStore { connection.runs }

    var body: some View {
        List {
            StaleNotice(resource: store.resource)
            ForEach(store.resource.value ?? []) { run in
                NavigationLink(value: run.id) { RunRow(run: run) }
            }
        }
        .overlay {
            ResourcePlaceholder(
                resource: store.resource, isEmpty: store.resource.value?.isEmpty == true,
                title: "No Runs", symbol: "clock.arrow.circlepath",
                message: store.isFiltered
                    ? "No runs match the filter."
                    : "Runs appear here when doco-cd polls, receives a webhook or starts a job. It forgets them when it restarts.")
        }
        .navigationTitle("Runs")
        .navigationDestination(for: String.self) { id in
            RunDetailView(id: id, connection: connection)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Status", selection: Bindable(store).filter) {
                        Text("All").tag(Run.Status?.none)
                        ForEach(Run.Status.known, id: \.self) { status in
                            Label(status.label, systemImage: status.symbol).tag(Run.Status?.some(status))
                        }
                    }
                    .pickerStyle(.menu)
                    Picker("Trigger", selection: Bindable(store).trigger) {
                        Text("All").tag(Run.Trigger?.none)
                        ForEach(Run.Trigger.known, id: \.self) { trigger in
                            Text(trigger.label).tag(Run.Trigger?.some(trigger))
                        }
                    }
                    .pickerStyle(.menu)
                } label: {
                    Label("Filter", systemImage: store.isFiltered
                        ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
            }
        }
        .refreshable { await store.load() }
        .autoRefresh(id: "\(store.filter?.rawValue ?? "") \(store.trigger?.rawValue ?? "")", every: { store.refreshInterval }) { await store.load() }
    }
}

struct RunRow: View {
    let run: Run

    var body: some View {
        HStack(spacing: 12) {
            RunStatusIcon(status: run.status)
            VStack(alignment: .leading, spacing: 2) {
                Text(run.title).lineLimit(1)
                HStack(spacing: 4) {
                    Text(run.trigger.label)
                    Text(verbatim: "·")
                    RelativeDate(date: run.createdAt)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                if run.status == .failed || run.status == .skipped, let message = run.message {
                    Text(message).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
    }
}
