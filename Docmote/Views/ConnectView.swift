import DocmoteKit
import SwiftUI

struct ConnectView: View {
    @Environment(AppModel.self) private var model
    @State private var address = ""
    @State private var apiKey = ""
    @State private var writeKey = ""
    @State private var context = ""
    @State private var isConnecting = false
    @State private var errorMessage: String?

    private var canConnect: Bool { !address.isEmpty && !apiKey.isEmpty && !isConnecting }

    var body: some View {
        Form {
            Section {
                TextField("cd.example.com", text: $address)
                    .textContentType(.URL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Server address")
                SecureField("Browsing key", text: $apiKey)
                SecureField("Write key (optional)", text: $writeKey)
            } header: {
                Text("Server")
            } footer: {
                Text("Uses HTTPS unless you type http://. Both keys come from API_KEYS. Browsing needs the “inspect” role. The write key needs “write”, and is only sent when you confirm an action.")
            }

            Section {
                TextField("default", text: $context)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Docker context")
            } header: {
                Text("Docker context")
            } footer: {
                Text("Leave empty unless doco-cd manages more than one Docker host.")
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button(action: connect) {
                    HStack {
                        Text(isConnecting ? "Connecting…" : "Connect")
                        Spacer()
                        if isConnecting { ProgressView() }
                    }
                }
                .disabled(!canConnect)
                Button("Explore with sample data", action: model.startDemo)
                    .disabled(isConnecting)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
        .navigationTitle("Docmote")
    }

    private func connect() {
        isConnecting = true
        errorMessage = nil
        Task {
            do {
                try await model.connect(address: address, apiKey: apiKey, writeKey: writeKey, context: context)
            } catch {
                errorMessage = error.localizedDescription
            }
            isConnecting = false
        }
    }
}
