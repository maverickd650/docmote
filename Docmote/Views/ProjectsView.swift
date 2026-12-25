import DocmoteKit
import SwiftUI

struct ProjectsView: View {
    let connection: Connection
    @State private var search = ""

    private var store: ProjectsStore { connection.projects }

    private var visible: [ComposeProject] {
        let projects = store.resource.value ?? []
        return search.isEmpty ? projects : projects.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        ThemedList {
            StaleNotice(resource: store.resource)
            section("Needs attention") { $0 == .bad || $0 == .warning }
            section("Running") { $0 == .good }
            section("Not running") { $0 == .idle }
        }
        .overlay {
            if !search.isEmpty, visible.isEmpty, store.resource.value?.isEmpty == false {
                ContentUnavailableView.search(text: search)
            } else {
                ResourcePlaceholder(
                    resource: store.resource, isEmpty: store.resource.value?.isEmpty == true,
                    title: "No Projects", symbol: "square.stack.3d.up.slash",
                    message: "doco-cd isn’t running any Compose projects on this host.")
            }
        }
        .navigationTitle("Projects")
        .searchable(text: $search)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .navigationDestination(for: ComposeProject.self) { project in
            ProjectDetailView(name: project.name, connection: connection)
        }
        .runDestination(connection)
        .refreshable { await store.load() }
        .autoRefresh(every: { .seconds(15) }) { await store.load() }
    }

    @ViewBuilder
    private func section(_ title: String, where matches: (HealthLevel) -> Bool) -> some View {
        let projects = visible.filter { matches($0.health) }
        if !projects.isEmpty {
            Section {
                ForEach(projects) { project in
                    NavigationLink(value: project) {
                        StatusRow(color: project.health.color, status: project.health.label, title: project.name) {
                            Text(project.summary)
                        } trailing: {
                            EmptyView()
                        }
                    }
                }
            } header: {
                SectionTitle("\(title) · \(projects.count)")
            }
        }
    }
}
