import Foundation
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
