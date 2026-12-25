import DocmoteKit
import SwiftUI

struct ProjectDetailView: View {
    let connection: Connection
    @State private var store: ProjectStore
    @State private var confirming: PendingWrite?
    @State private var reconcileError: DocoError?

    init(name: String, connection: Connection) {
        self.connection = connection
        _store = State(initialValue: ProjectStore(name: name, client: connection.client))
    }

    private var isReconciling: Bool {
        guard let source = store.provenance?.source else { return false }
        return connection.sources.triggering == source.id || connection.tracker.isFollowing(source.id)
    }

    private var isBusy: Bool {
        store.runningAction != nil || connection.sources.triggering != nil || isReconciling
    }

    var body: some View {
        ThemedList {
            StaleNotice(resource: store.resource)
            if !store.containers.isEmpty {
                actions
                containersSection
                if let provenance = store.provenance { provenanceSection(provenance) }
            }
        }
        .overlay {
            ResourcePlaceholder(
                resource: store.resource, isEmpty: store.containers.isEmpty,
                title: "No Containers", symbol: "shippingbox", message: "This project has no containers.")
        }
        .navigationTitle(store.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    // Some containers are up and others aren't, so the main button only offers Stop.
                    if isRunning { menuItem(.start) }
                    menuItem(.recreate)
                } label: {
                    Label("More Actions", systemImage: "ellipsis")
                }
                .disabled(isBusy || store.containers.isEmpty)
            }
        }
        .refreshable { await store.load() }
        .autoRefresh(every: { .seconds(10) }) {
            // The action reloads when it finishes.
            if store.runningAction == nil { await store.load() }
        }
        // A finished reconcile may have replaced the containers.
        .onChange(of: isReconciling) { _, isReconciling in
            if !isReconciling { Task { await store.load() } }
        }
        .confirm(
            $confirming, title: { "\($0.label) \($0.service ?? store.name)?" }, message: { explanation(of: $0) },
            button: \.label, isDestructive: \.isStop, action: perform)
        .errorAlert("Action Failed", $store.actionError)
        .errorAlert("Couldn’t Reconcile", $reconcileError)
    }

    private var isRunning: Bool { store.containers.contains { $0.state == "running" } }

    private var actions: some View {
        Section {
            HStack(spacing: 10) {
                if let source = store.provenance?.source, source.isComplete {
                    actionButton(.reconcile(source), isWorking: isReconciling)
                }
                if isRunning { actionButton(.action(.restart)) }
                actionButton(.action(isRunning ? .stop : .start))
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            if let source = store.provenance?.source {
                RunResultRow(store: connection.tracker.runs[source.id])
            }
        } footer: {
            if let action = store.runningAction, action == .recreate || (action == .start && isRunning) {
                Text("\(action.label) in progress…")
            }
        }
    }

    private func actionButton(_ write: PendingWrite, isWorking: Bool? = nil) -> some View {
        Button {
            confirming = write
        } label: {
            VStack(spacing: 6) {
                if isWorking ?? (store.runningAction == write.action) {
                    ProgressView().frame(height: 20)
                } else {
                    Image(systemName: write.symbol).font(.body.weight(.medium)).frame(height: 20)
                }
                Text(write.label)
            }
            .foregroundStyle(write.isStop ? Color.red : Color.primary)
        }
        .buttonStyle(ActionButtonStyle())
        .disabled(isBusy)
    }

    private func menuItem(_ action: ProjectAction) -> some View {
        Button("\(action.label) All", systemImage: action.symbol) { confirming = .action(action) }
    }

    private var containersSection: some View {
        Section {
            ForEach(store.containers) { container in
                StatusRow(color: container.health.color, status: container.health.label, title: container.service) {
                    Text(container.shortImage).monospaced()
                } trailing: {
                    Text(container.status)
                }
                .contextMenu {
                    Button("Recreate \(container.service)", systemImage: "arrow.trianglehead.2.clockwise") {
                        confirming = .action(.recreate, service: container.service)
                    }
                    .disabled(isBusy || container.isDocoCD)
                    Button("Copy Image", systemImage: "doc.on.doc") { UIPasteboard.general.string = container.image }
                }
            }
        } header: {
            SectionTitle("Containers")
        }
    }

    private func provenanceSection(_ provenance: Provenance) -> some View {
        Section {
            if let repository = provenance.source?.displayName ?? provenance.repository {
                DetailRow("Repository", repository)
            }
            if let source = provenance.source, !source.reference.isEmpty {
                DetailRow("Reference", source.displayReference)
            }
            if let commit = provenance.commit {
                DetailRow("Revision", String(commit.prefix(7)), monospaced: true)
                    .contextMenu {
                        Button("Copy Full Revision", systemImage: "doc.on.doc") { UIPasteboard.general.string = commit }
                    }
            }
            if let date = provenance.deployedAt {
                DetailRow("Deployed") { RelativeDate(date: date) }
            }
        } header: {
            SectionTitle("Source")
        }
    }

    private func perform(_ write: PendingWrite) async {
        switch write {
        case .action(let action, let service): await store.perform(action, service: service)
        case .reconcile(let source): await reconcile(source)
        }
    }

    private func reconcile(_ source: DeploymentSource) async {
        let sources = connection.sources
        if let id = await sources.reconcile(source) {
            connection.tracker.follow(id, for: source.id)
        } else {
            // Taken from the store, or the Reconcile tab would try to show it too.
            reconcileError = sources.actionError
            sources.actionError = nil
        }
    }

    private func explanation(of write: PendingWrite) -> String {
        guard case .action(let action, _) = write else {
            return "doco-cd fetches the repository and deploys whatever changed, including other projects in it."
        }
        if store.hostsDocoCD {
            return action == .stop
                ? "This project runs doco-cd itself. Docmote will lose its connection, and can’t start it again."
                : "This project runs doco-cd itself. Docmote will lose its connection until it comes back."
        }
        return switch action {
        case .start: "Its existing containers are started again."
        case .stop: "Its containers stay stopped until you start them or doco-cd next deploys the project."
        case .restart: "Its containers will be briefly unavailable."
        case .recreate: "Its containers are replaced using the revision already deployed. This doesn’t fetch new commits."
        }
    }
}

/// Something that changes the server, waiting for a yes.
private enum PendingWrite {
    case action(ProjectAction, service: String? = nil)
    case reconcile(DeploymentSource)

    var action: ProjectAction? {
        if case .action(let action, _) = self { action } else { nil }
    }

    var symbol: String { action?.symbol ?? "arrow.triangle.2.circlepath" }

    var label: String {
        switch self {
        case .action(let action, _): action.label
        case .reconcile: "Reconcile"
        }
    }

    var service: String? {
        if case .action(_, let service) = self { service } else { nil }
    }

    var isStop: Bool {
        if case .action(.stop, _) = self { true } else { false }
    }
}

extension ProjectAction {
    var label: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .start: "play.fill"
        case .stop: "stop.fill"
        case .restart: "arrow.clockwise"
        case .recreate: "arrow.trianglehead.2.clockwise"
        }
    }
}
