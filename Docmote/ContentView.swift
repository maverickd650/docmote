import SwiftUI

/// Placeholder shell. Each tab is filled in by its milestone (see the plan).
struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Projects", systemImage: "shippingbox") {
                placeholder("Projects", milestone: 3)
            }
            Tab("Runs", systemImage: "clock.arrow.circlepath") {
                placeholder("Runs", milestone: 4)
            }
            Tab("Settings", systemImage: "gearshape") {
                placeholder("Settings", milestone: 2)
            }
        }
    }

    private func placeholder(_ title: String, milestone: Int) -> some View {
        NavigationStack {
            ContentUnavailableView(
                title,
                systemImage: "hammer",
                description: Text("Coming in milestone \(milestone).")
            )
            .navigationTitle(title)
        }
    }
}

#Preview {
    ContentView()
}
