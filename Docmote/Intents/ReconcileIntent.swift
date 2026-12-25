import AppIntents
import DocmoteKit

/// "Reconcile" for Siri, Shortcuts and Spotlight.
struct ReconcileIntent: AppIntent {
    static let title: LocalizedStringResource = "Reconcile Source"
    static let description: IntentDescription? = IntentDescription(
        "Tells doco-cd to fetch a source and deploy whatever changed. Always asks you to confirm first.")

    /// This changes the server, and the keys can't be read while the device is locked.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Source", description: "One of the sources on Docmote’s Reconcile tab.")
    var source: SourceEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Reconcile \(\.$source)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let configuration = SavedServer.configuration() else {
            throw IntentFailure("Open Docmote and connect to doco-cd first.")
        }
        // Checked before asking, so nobody confirms something that can't work.
        guard configuration.writeKey != nil else { throw IntentFailure(DocoError.missingWriteKey) }

        let source = source.source
        try await requestConfirmation(
            actionName: .custom(
                acceptLabel: "Reconcile", acceptAlternatives: [], denyLabel: "Cancel", denyAlternatives: [],
                destructive: false),
            dialog: "Reconcile \(source.displayName)? doco-cd will deploy whatever changed.")

        let outcome: ReconcileOutcome
        do {
            // The system stops intents that take much longer than this.
            outcome = try await DocoClient(configuration: configuration).reconcile(source, waitingUpTo: .seconds(20))
        } catch {
            throw IntentFailure(error)
        }

        let summary = outcome.summary(of: source)
        // An error, so a shortcut doesn't carry on as if it had deployed.
        if outcome.isFailure { throw IntentFailure(summary) }
        return .result(dialog: "\(summary)")
    }
}

/// Siri and Shortcuts only show an error's own words if it conforms to this protocol.
struct IntentFailure: Error, CustomLocalizedStringResourceConvertible {
    let message: String

    init(_ message: String) { self.message = message }
    init(_ error: any Error) { message = error.localizedDescription }

    var localizedStringResource: LocalizedStringResource { "\(message)" }
}

struct DocmoteShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ReconcileIntent(),
            phrases: [
                "Reconcile with \(.applicationName)",
                "Reconcile \(\.$source) with \(.applicationName)",
            ],
            shortTitle: "Reconcile",
            systemImageName: "arrow.triangle.2.circlepath")
    }
}
