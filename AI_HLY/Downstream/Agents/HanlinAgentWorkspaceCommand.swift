import Foundation
import HanlinAgentActivityCore
import HanlinHostContracts
import HanlinPlatformContracts

public struct HanlinAgentWorkspaceCommand: Codable, Sendable {
    public enum Operation: String, Codable, Hashable, Sendable { case list, get, read, create, register, update, export, restore, forget, cleanup }
    public var operation: Operation
    public var reference: String? = nil
    public var artifactID: UUID? = nil
    public var expectedLatestVersion: UInt64? = nil
    public var expectedMetadataRevision: UInt64? = nil
    public var title: String? = nil
    public var mimeType: String? = nil
    public var text: String? = nil
    public var dataBase64: String? = nil
    public var file: HanlinAgentActivityCore.NativeUIFileReference? = nil
    public var fileName: String? = nil
    public var retention: HanlinAgentArtifactDescriptor.Retention? = nil
    public var dependencies: [HanlinAgentArtifactDescriptor.VersionReference]? = nil
    public var includeAllVersions: Bool? = nil
    public var includeRemoved: Bool? = nil
    public var offset: Int? = nil
    public var limit: Int? = nil
    public var encoding: String? = nil
    public init(operation: Operation) { self.operation = operation }
}

public struct HanlinAgentWorkspaceResponse: Codable, Hashable, Sendable {
    public let schemaRevision: Int
    public let operation: HanlinAgentWorkspaceCommand.Operation
    public let effectState: HanlinHostEffectState
    public let authorityCurrent: Bool
    public let result: HanlinJSONValue
}

struct HanlinAgentWorkspaceInvocationOutput: Sendable {
    let response: HanlinAgentWorkspaceResponse
    let artifacts: [HanlinAgentArtifactDescriptor]
    let file: NativeUIFileReference?
}
