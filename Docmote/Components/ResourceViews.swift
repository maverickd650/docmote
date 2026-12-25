import DocmoteKit
import SwiftUI

/// Fills an empty list: a spinner on first load, the error if that failed, otherwise the empty message.
struct ResourcePlaceholder<Value: Sendable & Equatable>: View {
    let resource: ResourceStore<Value>
    let isEmpty: Bool
    let title: String
    let symbol: String
    let message: String

    var body: some View {
        if resource.value == nil {
            if let error = resource.error {
                ContentUnavailableView {
                    Label("Couldn’t Load", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error.localizedDescription)
                }
            } else {
                ProgressView()
            }
        } else if isEmpty {
            ContentUnavailableView(title, systemImage: symbol, description: Text(message))
        }
    }
}

/// Says when the data on screen is older than it looks.
struct StaleNotice<Value: Sendable & Equatable>: View {
    let resource: ResourceStore<Value>

    var body: some View {
        if resource.value != nil, let error = resource.error {
            Section {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Showing the last data received").font(.subheadline.weight(.medium))
                        Text(error.localizedDescription).font(.footnote).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "wifi.exclamationmark").foregroundStyle(.orange)
                }
            }
        }
    }
}

extension View {
    /// Reloads now and then repeatedly while the view is on screen and the app is in the foreground.
    /// A change of `id` restarts it immediately.
    func autoRefresh(
        id: String = "", every interval: @escaping @MainActor () -> Duration,
        _ load: @escaping @MainActor () async -> Void
    ) -> some View {
        modifier(AutoRefresh(id: id, interval: interval, load: load))
    }

    /// Asks before anything that changes the server.
    func confirm<Item>(
        _ item: Binding<Item?>, title: (Item) -> String, message: (Item) -> String, button: (Item) -> String,
        isDestructive: (Item) -> Bool = { _ in false }, action: @escaping @MainActor (Item) async -> Void
    ) -> some View {
        alert(
            item.wrappedValue.map(title) ?? "",
            isPresented: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } }),
            presenting: item.wrappedValue
        ) { value in
            Button(button(value), role: isDestructive(value) ? .destructive : nil) {
                Task { await action(value) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { value in
            Text(message(value))
        }
    }

    func errorAlert(_ title: String, _ error: Binding<DocoError?>) -> some View {
        alert(
            title,
            isPresented: Binding(get: { error.wrappedValue != nil }, set: { if !$0 { error.wrappedValue = nil } }),
            presenting: error.wrappedValue
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { error in
            Text(error.localizedDescription)
        }
    }
}

private struct AutoRefresh: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    let id: String
    let interval: @MainActor () -> Duration
    let load: @MainActor () async -> Void

    private struct Trigger: Equatable {
        var id: String
        var isForeground: Bool
    }

    func body(content: Content) -> some View {
        content.task(id: Trigger(id: id, isForeground: scenePhase != .background)) {
            guard scenePhase != .background else { return }
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: interval())
            }
        }
    }
}
