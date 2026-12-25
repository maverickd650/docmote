import Foundation
import Observation
import Testing
@testable import DocmoteKit

@MainActor
struct StoreTests {
    let demo = DocoClient(configuration: DemoTransport.configuration, transport: DemoTransport(runLength: 0.3))

    @Test func demoServesEveryScreen() async throws {
        try await demo.verify()
        #expect(try await demo.projects().count == 4)
        #expect(try await demo.runs().count == 4)
        #expect(try await demo.runs(status: .failed).first?.deployments?.first?.diagnostics?.first?.restartCount == 3)
        #expect(try await demo.runs(trigger: .webhook).count == 2)
        #expect(try await demo.jobs().first?.lastRun?.status == .succeeded)
        #expect(try await demo.syncWindows().windows.count == 1)
    }

    @Test func actionsReloadTheProject() async {
        let store = ProjectStore(name: "secrets", client: demo)
        await store.load()
        #expect(store.provenance?.source?.displayName == "github.com/example/stacks")
        await store.perform(.stop)
        #expect(store.containers.allSatisfy { $0.state == "exited" })
        #expect(store.runningAction == nil && store.actionError == nil)
    }

    @Test func discoveryFindsEachSourceOnce() async {
        var saved: [DeploymentSource] = []
        let store = SourcesStore(client: demo) { saved = $0 }
        #expect(await store.discover() == 1)
        #expect(await store.discover() == 0)
        #expect(saved.map(\.displayReference) == ["main"])
    }

    @Test func followStopsWhenTheRunEnds() async throws {
        let store = SourcesStore(client: demo)
        let id = try #require(await store.reconcile(DeploymentSource(url: "https://github.com/example/stacks.git")))
        let run = RunStore(id: id, client: demo, interval: .milliseconds(50))
        await run.load()
        #expect(run.resource.value?.status == .running)
        await run.follow()
        #expect(run.resource.value?.status == .succeeded)
    }

    @Test func followGivesUpOnAForgottenRun() async {
        let run = RunStore(id: "gone", client: demo, interval: .milliseconds(1))
        await run.follow()
        #expect(run.resource.error == .notFound("run not found: gone"))
    }

    @Test func trackerKeepsResultsAndCountsEndings() async throws {
        let tracker = RunTracker(client: demo, interval: .milliseconds(20))
        let source = DeploymentSource(url: "https://github.com/example/stacks.git")
        tracker.follow(try await demo.reconcile(source), for: source.id)
        #expect(tracker.isFollowing(source.id))
        while tracker.endedCount == 0 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!tracker.isFollowing(source.id) && tracker.lastEndedWell)
        #expect(tracker.runs[source.id]?.resource.value?.status == .succeeded)
        #expect(tracker.runs[source.id]?.isTakingLong == true)

        tracker.follow("gone", for: source.id)
        while tracker.endedCount == 1 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(tracker.runs[source.id]?.isLost == true && !tracker.lastEndedWell)
    }

    @Test func trackerIgnoresReplacedRuns() async throws {
        let tracker = RunTracker(client: demo, interval: .milliseconds(20))
        let source = DeploymentSource(url: "https://github.com/example/stacks.git")
        tracker.follow(try await demo.reconcile(source), for: "a")
        let second = try await demo.reconcile(source)
        tracker.follow(second, for: "a")
        try await Task.sleep(for: .milliseconds(600))
        #expect(tracker.endedCount == 1 && tracker.runs["a"]?.id == second)
    }

    @Test func followStopsWhenTheKeyCannotReadRuns() async throws {
        let client = try makeClient(StubTransport(status: 403, #"{"error":"insufficient API key permissions"}"#))
        let run = RunStore(id: "1", client: client, interval: .milliseconds(1))
        await run.follow()
        #expect(run.isLost && run.hasEnded)
    }

    @Test func unchangedRefreshesDoNotRedraw() async {
        final class Flag: @unchecked Sendable { var changed = false }
        let store = ResourceStore<[Int]>(), flag = Flag()
        await store.load { [1] }
        withObservationTracking { _ = (store.value, store.error) } onChange: { flag.changed = true }
        await store.load { [1] }
        #expect(!flag.changed)
        await store.load { [2] }
        #expect(flag.changed)
    }

    @Test func failedRefreshKeepsTheLastValue() async {
        let store = ResourceStore<Int>()
        await store.load { 1 }
        await store.load { throw DocoError.unauthorized }
        #expect(store.value == 1 && store.error == .unauthorized && !store.isLoading)
        await store.load { throw CancellationError() }
        #expect(store.error == .unauthorized)
        await store.load { 2 }
        #expect(store.value == 2 && store.error == nil)
    }

    @Test func slowOldLoadsDoNotOverwriteNewOnes() async {
        let store = ResourceStore<String>()
        async let old: Void = store.load { try await Task.sleep(for: .milliseconds(150)); return "old" }
        try? await Task.sleep(for: .milliseconds(30))
        await store.load { "new" }
        await old
        #expect(store.value == "new" && !store.isLoading)
    }

    @Test func editingASourceCannotCreateADuplicate() {
        let a = DeploymentSource(url: "https://x/a.git"), b = DeploymentSource(url: "https://x/b.git")
        let store = SourcesStore(client: demo, sources: [a, b])
        store.replace(b, with: a)
        #expect(store.sources == [a])
        store.add(a)
        #expect(store.sources == [a])
    }
}

struct ReconcileOutcomeTests {
    let source = DeploymentSource(url: "https://token@github.com/example/stacks.git")

    /// Accepts the poll, then answers each check on the run with `run`.
    private func client(run: String, status: Int = 200) throws -> DocoClient {
        try makeClient(StubTransport { request in
            request.httpMethod == "POST"
                ? (202, #"{"content":"poll jobs started","job_id":"1"}"#, [:])
                : (status, run, [:])
        })
    }

    private func outcome(_ client: DocoClient, limit: Duration = .seconds(5)) async throws -> ReconcileOutcome {
        try await client.reconcile(source, waitingUpTo: limit, checkingEvery: .milliseconds(5))
    }

    @Test func waitsForTheResult() async throws {
        let demo = DocoClient(configuration: DemoTransport.configuration, transport: DemoTransport(runLength: 0.2))
        let outcome = try await outcome(demo)
        #expect(!outcome.isFailure)
        #expect(outcome.summary(of: source) == "Reconciled github.com/example/stacks.")
    }

    @Test func reportsCapturedFailuresAndSkips() async throws {
        let failed = try await outcome(client(run: fixture("run_failed")))
        #expect(failed.isFailure)
        #expect(failed.summary(of: source) == "Reconciling github.com/example/stacks failed: 1/1 poll jobs failed")

        let skipped = try await outcome(client(run: fixture("run_skipped")))
        #expect(!skipped.isFailure)
        #expect(skipped.summary(of: source).hasPrefix("Nothing was deployed from github.com/example/stacks: deployment paused"))
    }

    @Test func slowOrUnreadableRunsArePending() async throws {
        let demo = DocoClient(configuration: DemoTransport.configuration, transport: DemoTransport(runLength: 0.9))
        #expect(try await outcome(demo, limit: .milliseconds(50)) == .pending)
        let lost = try client(run: #"{"error":"run not found: 1"}"#, status: 404)
        #expect(try await outcome(lost, limit: .milliseconds(50)) == .pending)
    }

    @Test func throwsIfItNeverStarted() async throws {
        let client = try makeClient(StubTransport(status: 403, #"{"error":"insufficient API key permissions"}"#))
        await #expect(throws: DocoError.forbidden(permission: "poll:trigger", role: "write")) { try await outcome(client) }
    }
}
