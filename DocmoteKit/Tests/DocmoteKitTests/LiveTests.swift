import Foundation
import Testing
@testable import DocmoteKit

private let environment = ProcessInfo.processInfo.environment

/// Runs the client against a real doco-cd. Off unless `DOCMOTE_LIVE_URL` and `DOCMOTE_LIVE_KEY` are set.
/// Given `DOCMOTE_LIVE_WRITE_KEY` too, it restarts `DOCMOTE_LIVE_PROJECT` and reconciles its source, so don't point it at anything that matters.
@Suite(.serialized, .enabled(if: environment["DOCMOTE_LIVE_URL"] != nil && environment["DOCMOTE_LIVE_KEY"] != nil))
struct LiveTests {
    let client: DocoClient

    init() throws {
        client = DocoClient(configuration: try ServerConfiguration(
            address: environment["DOCMOTE_LIVE_URL"] ?? "", apiKey: environment["DOCMOTE_LIVE_KEY"] ?? "",
            writeKey: environment["DOCMOTE_LIVE_WRITE_KEY"] ?? ""))
    }

    @Test func readsEverything() async throws {
        try await client.verify()
        for project in try await client.projects() {
            #expect(!project.states.isEmpty)
            #expect(try await !client.containers(in: project.name).isEmpty)
        }
        for run in try await client.runs() {
            #expect(try await client.run(id: run.id).id == run.id)
        }
        _ = try await client.jobs()
        _ = try await client.syncWindows()
    }

    @Test func reportsRealErrors() async throws {
        await #expect(throws: DocoError.notFound("project not found: docmote-nope")) {
            try await client.containers(in: "docmote-nope")
        }
        var wrongKey = client.configuration
        wrongKey.apiKey = "wrong"
        await #expect(throws: DocoError.unauthorized) { try await DocoClient(configuration: wrongKey).verify() }
    }

    @Test(.enabled(if: environment["DOCMOTE_LIVE_PROJECT"] != nil && environment["DOCMOTE_LIVE_WRITE_KEY"] != nil))
    @MainActor func restartsAndReconciles() async throws {
        let store = ProjectStore(name: environment["DOCMOTE_LIVE_PROJECT"] ?? "", client: client)
        await store.load()
        let source = try #require(store.provenance?.source)
        await store.perform(.restart)
        #expect(store.actionError == nil)

        let run = RunStore(id: try await client.reconcile(source), client: client, interval: .milliseconds(200))
        await run.follow()
        #expect(run.resource.value?.status == .succeeded, "\(run.resource.value?.message ?? "no message")")
    }
}
