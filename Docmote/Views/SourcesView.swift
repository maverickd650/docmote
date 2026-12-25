import DocmoteKit
import SwiftUI

struct SourcesView: View {
    let connection: Connection
    @State private var windows = ResourceStore<SyncWindowReport>()
    @State private var editing: EditedSource?
    @State private var confirming: DeploymentSource?
    @State private var followed: FollowedRun?
    @State private var discoveryResult: String?

    var body: some View {
        @Bindable var store = connection.sources
        List {
            Section {
                ForEach(store.sources) { source in
                    row(source, store: store)
                }
                Button {
                    Task { await discover() }
                } label: {
                    HStack {
                        Label("Find Deployed Sources", systemImage: "sparkle.magnifyingglass")
                        Spacer()
                        if store.isDiscovering { ProgressView() }
                    }
                }
                .disabled(store.isDiscovering)
            } header: {
                Text("Sources")
            } footer: {
                Text(discoveryResult ?? "Reconciling fetches the source and deploys whatever changed. The list is kept on this device, because doco-cd’s API doesn’t share the polls set up on the server.")
            }

            if let report = windows.value, !report.windows.isEmpty {
                Section("Sync windows") {
                    ForEach(report.windows) { SyncWindowRow(window: $0) }
                }
            }
        }
        .navigationTitle("Reconcile")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add Source", systemImage: "plus") { editing = EditedSource(original: nil) }
            }
        }
        .refreshable { await loadWindows() }
        .autoRefresh(every: { .seconds(60) }) { await loadWindows() }
        .confirmationDialog(
            confirming.map { "Reconcile \($0.displayName)?" } ?? "",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible,
            presenting: confirming
        ) { source in
            Button("Reconcile") {
                Task {
                    if let id = await connection.sources.reconcile(source) { followed = FollowedRun(id: id) }
                }
            }
        } message: { _ in
            Text("doco-cd fetches the source and deploys whatever changed.")
        }
        .errorAlert("Something Went Wrong", $store.actionError)
        .sheet(item: $editing) { edited in
            SourceEditor(original: edited.original) { source in
                if let original = edited.original {
                    store.replace(original, with: source)
                } else {
                    store.add(source)
                }
            }
        }
        .sheet(item: $followed) { FollowedRunSheet(run: $0, connection: connection) }
    }

    private func row(_ source: DeploymentSource, store: SourcesStore) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(source.displayName).lineLimit(2)
                Text([source.displayReference, source.target ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if store.triggering == source.id {
                ProgressView()
            } else {
                Button("Reconcile \(source.displayName)", systemImage: "arrow.triangle.2.circlepath.circle") {
                    confirming = source
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .imageScale(.large)
                .disabled(store.triggering != nil)
            }
        }
        .swipeActions {
            Button("Remove", systemImage: "trash", role: .destructive) { store.remove(source) }
            Button("Edit", systemImage: "pencil") { editing = EditedSource(original: source) }
        }
    }

    private func discover() async {
        let found = await connection.sources.discover()
        guard connection.sources.actionError == nil else { return }
        discoveryResult = found == 0 ? "No new sources found." : "Added \(found) from the projects running now."
    }

    private func loadWindows() async {
        let client = connection.client
        await windows.load { try await client.syncWindows() }
    }
}

private struct EditedSource: Identifiable {
    let id = UUID()
    let original: DeploymentSource?
}

private struct SyncWindowRow: View {
    let window: SyncWindow

    private var summary: String {
        switch (window.kind, window.active) {
        case (.deny, true): "Blocking deployments now"
        case (.deny, false): "Not blocking"
        case (.allow, true): "Allowing deployments now"
        case (.allow, false): "Closed"
        default: window.active ? "Active" : "Inactive"
        }
    }

    private var isBlocking: Bool {
        (window.kind == .deny && window.active) || (window.kind == .allow && !window.active)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(window.name)
            HStack(spacing: 4) {
                Text(summary).foregroundStyle(isBlocking ? .orange : .secondary)
                if let change = window.active ? window.activeUntil : window.nextStart {
                    Text(window.active ? "· ends" : "· starts").foregroundStyle(.secondary)
                    RelativeDate(date: change).foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)
            Text(window.scope.isEmpty ? "All deployments" : window.scope.joined(separator: ", "))
                .font(.footnote)
                .foregroundStyle(.secondary)
            if isBlocking, window.manualSync {
                Text("Reconciling from Docmote is still allowed").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

private struct SourceEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var kind: DeploymentSource.Kind
    @State private var url: String
    @State private var reference: String
    @State private var target: String
    private let isNew: Bool
    private let save: (DeploymentSource) -> Void

    init(original: DeploymentSource?, save: @escaping (DeploymentSource) -> Void) {
        isNew = original == nil
        self.save = save
        _kind = State(initialValue: original?.kind ?? .git)
        _url = State(initialValue: original?.url ?? "")
        _reference = State(initialValue: original?.reference ?? "main")
        _target = State(initialValue: original?.target ?? "")
    }

    private var source: DeploymentSource {
        DeploymentSource(kind: kind, url: url, reference: kind == .oci ? "" : reference, target: target)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $kind) {
                        Text("Git").tag(DeploymentSource.Kind.git)
                        Text("OCI artifact").tag(DeploymentSource.Kind.oci)
                    }
                    TextField(kind == .oci ? "ghcr.io/me/stacks:latest" : "https://github.com/me/stacks.git", text: $url)
                        .keyboardType(.URL)
                        .accessibilityLabel("URL")
                    if kind != .oci {
                        LabeledContent("Reference") {
                            TextField("main", text: $reference).multilineTextAlignment(.trailing)
                        }
                    }
                } footer: {
                    Text("Use the same address as in the server’s poll config, so doco-cd recognises what it already deployed.")
                }
                Section {
                    LabeledContent("Custom target") {
                        TextField("None", text: $target).multilineTextAlignment(.trailing)
                    }
                } footer: {
                    Text("Only needed if the repository has a .doco-cd.<target>.yml file.")
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .navigationTitle(isNew ? "Add Source" : "Edit Source")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save(source)
                        dismiss()
                    }
                    .disabled(!source.isComplete)
                }
            }
        }
    }
}
