import DocmoteKit
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let connection = model.connection {
                MainTabs(connection: connection)
                    .id(connection.id)
            } else {
                NavigationStack { ConnectView() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.restore() }
        }
    }
}

struct MainTabs: View {
    let connection: Connection

    var body: some View {
        TabView {
            Tab("Projects", systemImage: "square.stack.3d.up") {
                NavigationStack { ProjectsView(connection: connection) }
            }
            Tab("Runs", systemImage: "clock.arrow.circlepath") {
                NavigationStack { RunsView(connection: connection) }
            }
            Tab("Reconcile", systemImage: "arrow.triangle.2.circlepath") {
                NavigationStack { SourcesView(connection: connection) }
            }
            Tab("Jobs", systemImage: "calendar.badge.clock") {
                NavigationStack { JobsView(connection: connection) }
            }
            Tab("Settings", systemImage: "gearshape") {
                NavigationStack { SettingsView(connection: connection) }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .sensoryFeedback(trigger: connection.tracker.endedCount) { _, _ in
            connection.tracker.lastEndedWell ? .success : .warning
        }
    }
}
