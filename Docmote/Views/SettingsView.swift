import DocmoteKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    let connection: Connection
    @State private var health = ResourceStore<String>()
    @State private var isConfirming = false
    @AppStorage(Appearance.key) private var appearance = Appearance.dark

    var body: some View {
        ThemedList {
            Section {
                DetailRow("Address", connection.isDemo ? "Sample data" : connection.client.configuration.baseURL.absoluteString)
                if !connection.isDemo, connection.client.configuration.baseURL.scheme == "http" {
                    DetailRow("Encryption") { Text("None").foregroundStyle(.orange) }
                }
                DetailRow("Docker context", connection.client.configuration.context ?? "default")
                DetailRow("Access", connection.client.configuration.writeKey == nil ? "Read only" : "Read and write")
                DetailRow("Health") {
                    if health.error != nil {
                        Text("Problem").foregroundStyle(.red)
                    } else if let value = health.value {
                        Text(value.capitalized).foregroundStyle(.green)
                    } else {
                        ProgressView()
                    }
                }
            } header: {
                SectionTitle("Server")
            } footer: {
                if let error = health.error {
                    Text(error.localizedDescription)
                } else if !connection.isDemo, connection.client.configuration.baseURL.scheme == "http" {
                    Text("Anyone on the same network could read your keys. Use HTTPS if you can.")
                }
            }

            Section {
                Picker("Appearance", selection: $appearance) {
                    ForEach(Appearance.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } header: {
                SectionTitle("Appearance")
            }

            Section {
                Button(connection.isDemo ? "Leave Sample Data" : "Disconnect", role: .destructive) {
                    if connection.isDemo { model.disconnect() } else { isConfirming = true }
                }
                .font(.subheadline)
            } footer: {
                if !connection.isDemo { Text("Removes the keys from this device. Do this to change a key or the address.") }
            }
        }
        .navigationTitle("Settings")
        .refreshable { await check() }
        .autoRefresh(every: { .seconds(30) }) { await check() }
        .alert("Disconnect from this server?", isPresented: $isConfirming) {
            Button("Disconnect", role: .destructive) { model.disconnect() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func check() async {
        let client = connection.client
        await health.load { try await client.health() }
    }
}
