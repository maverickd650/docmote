import Foundation
import Testing
@testable import DocmoteKit

/// Replays responses captured from doco-cd v0.145.0.
struct CapturedResponseTests {
    private func client(_ name: String, status: Int = 200) throws -> DocoClient {
        try makeClient(StubTransport(status: status, fixture(name)))
    }

    @Test func projects() async throws {
        let projects = try await client("projects_all").projects()
        #expect(projects.map(\.name) == ["homelab-backup", "homelab-web"])
        #expect(projects.map(\.health) == [.idle, .good])
    }

    @Test func provenanceComesFromLabels() async throws {
        let containers = try await client("project_detail").containers(in: "homelab-web")
        #expect(Set(containers.map(\.service)) == ["web", "worker"])
        #expect(containers.allSatisfy { $0.health == .good })
        #expect(containers.allSatisfy { ($0.labels ?? [:]).keys.allSatisfy { $0.hasPrefix("cd.doco.") } })

        let provenance = try #require(Provenance(labels: containers[0].labels ?? [:]))
        #expect(provenance.commit?.count == 40)
        #expect(provenance.deployedAt != nil)
        #expect(provenance.source?.kind == .git)
        #expect(provenance.source?.reference == "main")
        #expect(provenance.source?.target == nil)
    }

    @Test func runs() async throws {
        let runs = try await client("runs").runs()
        #expect(!runs.isEmpty)
        #expect(runs.allSatisfy { Run.Status.known.contains($0.status) && Run.Trigger.known.contains($0.trigger) })
        #expect(runs.allSatisfy { $0.status.isActive || $0.finishedAt != nil })
    }

    @Test func failedRunHasDiagnostics() async throws {
        let run = try await client("run_failed").run(id: "x")
        let diagnostic = try #require(run.deployments?.first?.diagnostics?.first)
        #expect(run.status == .failed && run.title == "homelab-broken")
        #expect(diagnostic.health == "unhealthy" && diagnostic.restartCount == 0 && diagnostic.exitCode == nil)
        #expect((1...10).contains(run.duration() ?? 0))
    }

    @Test func skippedRunSaysWhy() async throws {
        let run = try await client("run_skipped").run(id: "x")
        #expect(run.status == .skipped && run.message?.contains("paused") == true)
    }

    @Test func jobs() async throws {
        let jobs = try await client("jobs_after_runs").jobs()
        #expect(jobs.count == 2)
        #expect(jobs.allSatisfy { $0.enabled && $0.valid && $0.nextRunAt != nil })
        #expect(jobs.contains { $0.lastRun != nil })
    }

    @Test func syncWindows() async throws {
        let report = try await client("sync_windows").syncWindows()
        #expect(report.windows.map(\.kind) == [.allow, .deny])
        #expect(report.windows.first?.scope == ["homelab-*"])
    }

    @Test func startingAPollReturnsItsRun() async throws {
        let id = try await client("poll_run_nowait", status: 202).reconcile(DeploymentSource(url: "https://x/y.git"))
        #expect(!id.isEmpty)
    }

    @Test func errors() async throws {
        await #expect(throws: DocoError.unauthorized) { try await client("unauthorized_bad_key", status: 401).runs() }
        await #expect(throws: DocoError.forbidden(permission: "projects:inspect", role: "inspect")) {
            try await client("forbidden_read_projects", status: 403).projects()
        }
        await #expect(throws: DocoError.notFound("project not found: nope")) {
            try await client("project_not_found", status: 404).containers(in: "nope")
        }
    }
}
