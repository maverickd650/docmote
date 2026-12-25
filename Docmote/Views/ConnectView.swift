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

    @FocusState private var focus: Field?

    private enum Field { case address, apiKey, writeKey, context }

    private var canConnect: Bool { !address.isEmpty && !apiKey.isEmpty && !isConnecting }

    var body: some View {
        Form {
            Section {
                FieldRow(title: "Address", prompt: "cd.example.com", text: $address, field: .address, focus: $focus)
                    .submitLabel(.next)
                FieldRow(
                    title: "Browsing key", prompt: "Required", text: $apiKey, field: .apiKey, focus: $focus, isSecret: true)
                    .submitLabel(.next)
                FieldRow(
                    title: "Write key", prompt: "Optional", text: $writeKey, field: .writeKey, focus: $focus, isSecret: true)
                    .submitLabel(.next)
            } header: {
                Text("Server")
            } footer: {
                Text("Uses HTTPS unless you type http://. Both keys come from API_KEYS. Browsing needs the “inspect” role. The write key needs “write”, and is only sent when you confirm an action.")
            }
            .disabled(isConnecting)

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }

            Section {
                FieldRow(title: "Docker context", prompt: "default", text: $context, field: .context, focus: $focus)
                    .submitLabel(.go)
            } footer: {
                Text("Leave empty unless doco-cd manages more than one Docker host.")
            }
            .disabled(isConnecting)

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
        .scrollDismissesKeyboard(.interactively)
        .onSubmit(advance)
        .navigationTitle("Docmote")
    }

    /// What the return key does.
    private func advance() {
        switch focus {
        case .address: focus = .apiKey
        case .apiKey: focus = .writeKey
        case .writeKey: focus = .context
        case .context, nil: if canConnect { connect() }
        }
    }

    private func connect() {
        // Otherwise the keyboard could cover an error.
        focus = nil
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
