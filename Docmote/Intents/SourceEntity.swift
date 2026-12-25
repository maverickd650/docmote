import AppIntents
import DocmoteKit

struct SourceEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Source"
    static let defaultQuery = SourceQuery()

    let source: DeploymentSource

    var id: String { source.id }

    var displayRepresentation: DisplayRepresentation {
        let details = [source.displayReference, source.target ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        return DisplayRepresentation(title: "\(source.displayName)", subtitle: "\(details)")
    }
}

struct SourceQuery: EntityQuery {
    /// Leaves out sources that have since been edited or removed, and the system asks again.
    func entities(for identifiers: [SourceEntity.ID]) async throws -> [SourceEntity] {
        SavedServer.sources().filter { identifiers.contains($0.id) }.map(SourceEntity.init)
    }

    func suggestedEntities() async throws -> [SourceEntity] {
        SavedServer.sources().map(SourceEntity.init)
    }
}
