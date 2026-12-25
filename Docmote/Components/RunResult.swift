import DocmoteKit
import SwiftUI

struct RunLink: Hashable {
    let id: String
}

/// How the last run started here went. Tap for the full run.
struct RunResultRow: View {
    let store: RunStore?

    var body: some View {
        // Short runs go straight from the spinner to their result.
        if let store, store.hasEnded || store.isTakingLong {
            NavigationLink(value: RunLink(id: store.id)) {
                HStack(spacing: 12) {
                    StatusDot(color: color(store), label: "Last run")
                    Text(summary(store)).lineLimit(2)
                    Spacer(minLength: 8)
                    if let date = store.resource.value?.finishedAt {
                        // The server's clock may be slightly ahead.
                        RelativeDate(date: min(date, .now)).foregroundStyle(.secondary)
                    }
                }
                .font(.footnote)
            }
        }
    }

    private func color(_ store: RunStore) -> Color {
        store.isLost ? .secondary : store.resource.value?.status.color ?? .secondary
    }

    private func summary(_ store: RunStore) -> String {
        if store.isLost {
            if case .notFound = store.resource.error { return "Result unknown. doco-cd no longer has this run." }
            return "Started, but this key can’t read the result."
        }
        guard let run = store.resource.value else { return "Waiting for doco-cd" }
        return run.notableMessage.map { "\(run.status.label): \($0)" } ?? run.status.label
    }
}

extension View {
    func runDestination(_ connection: Connection) -> some View {
        navigationDestination(for: RunLink.self) { RunDetailView(id: $0.id, connection: connection) }
    }
}
