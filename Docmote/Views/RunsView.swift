import DocmoteKit
import SwiftUI

struct RunsView: View {
    let connection: Connection

    private var store: RunsStore { connection.runs }

    private struct Day: Identifiable {
        let id: Date
        let runs: [Run]
    }

    private var days: [Day] {
        Dictionary(grouping: store.resource.value ?? []) { Calendar.current.startOfDay(for: $0.createdAt) }
            .sorted { $0.key > $1.key }
            .map { Day(id: $0.key, runs: $0.value) }
    }

    var body: some View {
        ThemedList {
            StaleNotice(resource: store.resource)
            ForEach(days) { day in
                Section {
                    ForEach(day.runs) { run in
                        NavigationLink(value: run.id) { RunRow(run: run) }
                    }
                } header: {
                    SectionTitle(Self.name(of: day.id))
                }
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
                            Text(status.label).tag(Run.Status?.some(status))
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
                    Label("Filter", systemImage: "line.3.horizontal.decrease")
                        .foregroundStyle(store.isFiltered ? Color.accentColor : Color.primary)
                }
            }
        }
        .refreshable { await store.load() }
        .autoRefresh(
            id: "\(store.filter?.rawValue ?? "") \(store.trigger?.rawValue ?? "")", every: { store.refreshInterval }
        ) { await store.load() }
    }

    private static func name(of day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}

struct RunRow: View {
    let run: Run

    private var subtitle: String {
        if let message = run.notableMessage { return message }
        return run.projects.count > 1 ? "\(run.trigger.label) · \(run.projects.count) projects" : run.trigger.label
    }

    var body: some View {
        StatusRow(color: run.status.color, status: run.status.label, title: run.title) {
            Text(subtitle)
        } trailing: {
            if run.status.isActive {
                Text(run.status.label)
            } else {
                Text(run.createdAt, format: .dateTime.hour().minute()).monospacedDigit()
            }
        }
    }
}
