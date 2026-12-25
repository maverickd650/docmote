import DocmoteKit
import SwiftUI

struct SourcesView: View {
    let connection: Connection
    @State private var windows = ResourceStore<SyncWindowReport>()
    @State private var editing: EditedSource?
    @State private var confirming: DeploymentSource?
    @State private var discoveryResult: String?

    private var store: SourcesStore { connection.sources }

    var body: some View {
        ThemedList {
            if !store.sources.isEmpty {
                Section {
                    ForEach(store.sources) { source in
                        row(source)
                        RunResultRow(store: connection.tracker.runs[source.id])
                    }
                } header: {
                    SectionTitle("Sources")
                } footer: {
                    if let discoveryResult { Text(discoveryResult) }
                }
            }
            if let report = windows.value, !report.windows.isEmpty {
                Section {
                    ForEach(report.windows) { SyncWindowRow(window: $0) }
                } header: {
                    SectionTitle("Sync windows")
                }
            }
        }
        .overlay {
            if store.sources.isEmpty {
                ContentUnavailableView {
                    Label("No Sources", systemImage: "arrow.triangle.2.circlepath")
                } description: {
                    Text(discoveryResult ?? "Docmote can find the repositories your projects were deployed from.")
                } actions: {
                    if store.isDiscovering {
                        ProgressView()
                    } else {
                        Button("Find Deployed Sources") { Task { await discover() } }
                            .buttonStyle(RowButtonStyle())
                    }
                }
            }
        }
        .navigationTitle("Reconcile")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Find Deployed Sources", systemImage: "magnifyingglass") { Task { await discover() } }
                    Button("Add Manually", systemImage: "plus") { editing = EditedSource(original: nil) }
                } label: {
                    Label("Add Source", systemImage: "plus")
                }
                .disabled(store.isDiscovering)
            }
        }
        .runDestination(connection)
        .refreshable { await loadWindows() }
        .autoRefresh(every: { .seconds(60) }) { await loadWindows() }
        .confirm(
            $confirming, title: { "Reconcile \($0.shortName)?" },
            message: { _ in "doco-cd fetches the source and deploys whatever changed." }, button: { _ in "Reconcile" }
        ) { source in
            if let id = await store.reconcile(source) { connection.tracker.follow(id, for: source.id) }
        }
        .errorAlert("Something Went Wrong", Bindable(store).actionError)
        .sheet(item: $editing) { edited in
            SourceEditor(original: edited.original) { source in
                if let original = edited.original {
                    store.replace(original, with: source)
                } else {
                    store.add(source)
                }
            }
        }
    }

    private func row(_ source: DeploymentSource) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(source.shortName).font(.body.weight(.medium)).lineLimit(1)
                Text([source.owner, source.displayReference, source.target ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if store.triggering == source.id || connection.tracker.isFollowing(source.id) {
                ProgressView()
            } else {
                Button("Reconcile") { confirming = source }
                    .buttonStyle(RowButtonStyle())
                    .disabled(store.triggering != nil)
                    .accessibilityLabel("Reconcile \(source.shortName)")
            }
        }
        .padding(.vertical, 3)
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

    private var isBlocking: Bool {
        (window.kind == .deny && window.active) || (window.kind == .allow && !window.active)
    }

    private var summary: String {
        guard isBlocking else { return "Deployments allowed" }
        return window.manualSync ? "Blocking automatic deployments" : "Blocking deployments"
    }

    var body: some View {
        StatusRow(color: isBlocking ? .orange : .green, status: summary, title: window.name) {
            Text(window.scope.isEmpty ? summary : "\(summary) · \(window.scope.joined(separator: ", "))")
        } trailing: {
            if let change = window.active ? window.activeUntil : window.nextStart {
                HStack(spacing: 4) {
                    Text(window.active ? "ends" : "starts")
                    RelativeDate(date: change)
                }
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
    @FocusState private var focus: Field?
    private let original: DeploymentSource?
    private let save: (DeploymentSource) -> Void

    init(original: DeploymentSource?, save: @escaping (DeploymentSource) -> Void) {
        self.original = original
        self.save = save
        _kind = State(initialValue: original?.kind ?? .git)
        _url = State(initialValue: original?.url ?? "")
        _reference = State(initialValue: original?.reference ?? "main")
        _target = State(initialValue: original?.target ?? "")
    }

    private enum Field { case url, reference, target }

    private var hasChanges: Bool {
        if let original { source != original } else { !url.isEmpty || !target.isEmpty }
    }

    /// What the return key does.
    private func advance() {
        switch focus {
        case .url: focus = kind == .oci ? .target : .reference
        case .reference: focus = .target
        case .target, nil: focus = nil
        }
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
                    FieldRow(
                        title: "Address", prompt: kind == .oci ? "ghcr.io/me/stacks:latest" : "https://github.com/me/stacks.git",
                        text: $url, field: .url, focus: $focus)
                    if kind != .oci {
                        FieldRow(title: "Branch or tag", prompt: "main", text: $reference, field: .reference, focus: $focus)
                    }
                } footer: {
                    Text("Use the same address as in the server’s poll config, so doco-cd recognises what it already deployed. Docmote removes any username or token, because doco-cd uses its own.")
                }
                Section {
                    FieldRow(title: "Custom target", prompt: "None", text: $target, field: .target, focus: $focus)
                } footer: {
                    Text("Only needed if the repository has a .doco-cd.<target>.yml file.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .scrollDismissesKeyboard(.interactively)
            .submitLabel(.next)
            .onSubmit(advance)
            .navigationTitle(original == nil ? "Add Source" : "Edit Source")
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
            // A stray swipe shouldn't throw away what you typed.
            .interactiveDismissDisabled(hasChanges)
        }
    }
}
