import DocmoteKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    let connection: Connection
    @State private var health = ResourceStore<String>()
    @State private var isConfirming = false

    var body: some View {
        List {
            Section("Server") {
                LabeledContent("Address", value: connection.isDemo ? "Sample data" : connection.client.configuration.baseURL.absoluteString)
                LabeledContent("Docker context", value: connection.client.configuration.context ?? "default")
                LabeledContent("Access", value: connection.client.configuration.writeKey == nil ? "Read only" : "Read and write")
                LabeledContent("Health") {
                    if let error = health.error {
                        Text(error.localizedDescription).foregroundStyle(.red)
                    } else if let value = health.value {
                        Text(value.capitalized).foregroundStyle(.green)
                    } else {
                        ProgressView()
                    }
                }
            }
            Section {
                Button(connection.isDemo ? "Leave Sample Data" : "Disconnect", role: .destructive) {
                    if connection.isDemo { model.disconnect() } else { isConfirming = true }
                }
            } footer: {
                if !connection.isDemo { Text("Removes the API keys from this device. To change a key or the address, disconnect and connect again.") }
            }
        }
        .navigationTitle("Settings")
        .refreshable { await check() }
        .autoRefresh(every: { .seconds(30) }) { await check() }
        .confirmationDialog("Disconnect from this server?", isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Disconnect", role: .destructive) { model.disconnect() }
        }
    }

    private func check() async {
        let client = connection.client
        await health.load { try await client.health() }
    }
}
