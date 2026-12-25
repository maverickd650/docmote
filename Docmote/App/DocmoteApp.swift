import DocmoteKit
import SwiftUI

@main
struct DocmoteApp: App {
    @State private var model = AppModel()
    @AppStorage(Appearance.key) private var appearance = Appearance.dark

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(appearance.colorScheme)
        }
    }
}
