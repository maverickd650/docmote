import DocmoteKit
import SwiftUI

struct ProjectDetailView: View {
    let connection: Connection
    @State private var store: ProjectStore
    @State private var confirming: PendingWrite?
    @State private var followed: FollowedRun?
    @State private var reconcileError: DocoError?

    init(name: String, connection: Connection) {
        self.connection = connection
        _store = State(initialValue: ProjectStore(name: name, client: connection.client))
    }

    private var isBusy: Bool { store.runningAction != nil || connection.sources.triggering != nil }

    var body: some View {
        List {
            StaleNotice(resource: store.resource)
            if !store.containers.isEmpty {
                if let provenance = store.provenance {
                    provenanceSection(provenance)
                }
                containersSection
                actionsSection
            }
        }
        .overlay {
            ResourcePlaceholder(
                resource: store.resource, isEmpty: store.containers.isEmpty,
                title: "No Containers", symbol: "shippingbox", message: "This project has no containers.")
        }
        .navigationTitle(store.name)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await store.load() }
        .autoRefresh(every: { .seconds(10) }) {
            // The action reloads when it finishes.
            if store.runningAction == nil { await store.load() }
        }
        .confirmationDialog(
            confirming.map { "\($0.label) \($0.service ?? store.name)?" } ?? "",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible,
            presenting: confirming
        ) { write in
            Button(write.label, role: write.isStop ? .destructive : nil) {
                Task { await perform(write) }
            }
        } message: { write in
            Text(explanation(of: write))
        }
        .errorAlert("Action Failed", $store.actionError)
        .errorAlert("Couldn’t Reconcile", $reconcileError)
        .sheet(item: $followed) { FollowedRunSheet(run: $0, connection: connection) }
    }

    private func provenanceSection(_ provenance: Provenance) -> some View {
        Section("Deployed from") {
            if let source = provenance.source {
                LabeledContent("Repository", value: source.displayName)
                if !source.reference.isEmpty { LabeledContent("Reference", value: source.displayReference) }
            } else if let repository = provenance.repository {
                LabeledContent("Repository", value: repository)
            }
            if let commit = provenance.commit {
                LabeledContent("Revision") {
                    Text(commit.prefix(12)).font(.body.monospaced())
                }
                .contextMenu {
                    Button("Copy Full Revision", systemImage: "doc.on.doc") { UIPasteboard.general.string = commit }
                }
            }
            if let date = provenance.deployedAt {
                LabeledContent("Deployed") { RelativeDate(date: date) }
            }
            if let source = provenance.source, source.isComplete {
                Button("Reconcile Now", systemImage: "arrow.triangle.2.circlepath") {
                    confirming = .reconcile(source)
                }
                .disabled(isBusy)
            }
        }
    }

    private var containersSection: some View {
        Section("Containers") {
            ForEach(store.containers) { container in
                HStack(spacing: 12) {
                    HealthIcon(level: container.health)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(container.service)
                        Text(container.status).font(.subheadline).foregroundStyle(.secondary)
                        Text(container.image)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .contextMenu {
                    Button("Recreate \(container.service)", systemImage: "arrow.trianglehead.2.clockwise") {
                        confirming = .action(.recreate, service: container.service)
                    }
                    .disabled(isBusy || container.isDocoCD)
                    Button("Copy Image", systemImage: "doc.on.doc") { UIPasteboard.general.string = container.image }
                }
            }
        }
    }

    private var actionsSection: some View {
        Section {
            ForEach(ProjectAction.allCases, id: \.self) { action in
                Button {
                    confirming = .action(action)
                } label: {
                    HStack {
                        Label(action.label, systemImage: action.symbol)
                        Spacer()
                        if store.runningAction == action { ProgressView() }
                    }
                }
                .tint(action == .stop ? .red : nil)
                .disabled(isBusy)
            }
        } header: {
            Text("Actions")
        } footer: {
            if store.runningAction != nil { Text("Waiting for Docker to finish…") }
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
            followed = FollowedRun(id: id)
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
