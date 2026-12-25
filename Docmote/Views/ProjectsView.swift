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
        List {
            StaleNotice(resource: store.resource)
            ForEach(visible) { project in
                NavigationLink(value: project) {
                    HStack(spacing: 12) {
                        HealthIcon(level: project.health)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(project.name)
                            Text(project.states.map { "\($0.count) \($0.state)" }.joined(separator: ", "))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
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
        .navigationDestination(for: ComposeProject.self) { project in
            ProjectDetailView(name: project.name, connection: connection)
        }
        .refreshable { await store.load() }
        .autoRefresh(every: { .seconds(15) }) { await store.load() }
    }
}
