import Foundation
import HanlinAgentActivityCore
import HanlinHostContracts
import HanlinPlatformContracts

@MainActor
struct HanlinAgentWorkspaceTool: NativeTool {
    static let toolName = "agent_workspace"
    let name = Self.toolName

    static var descriptor: HanlinComposerCapabilityDescriptor {
        .init(reference: .init(kind: .tool, sourceID: HanlinAgentAssistantToolExports.providerID,
            capabilityID: toolName), title: "Agent workspace",
            summary: "Inspect, version, restore, read and export actual retained artifacts in the original workspace.",
            systemImage: "archivebox")
    }
    var catalogEntry: NativeToolCatalogEntry {
        .init(name: name, title: "Agent workspace",
            summary: "Versioned retained artifacts, real provenance and explicit retention in the original store.",
            categories: ["Agents"], systemImage: "archivebox", sourceAppID: "hanlin.agents", sourceAppTitle: "Agents",
            isVisibleInSettings: false, presentationProfile: .init(identity: "hanlin.agent.workspace",
                activity: .init(kind: .execute, systemImage: "archivebox", runningTitle: "Agent workspace",
                    completedTitle: "Agent workspace", failedTitle: "Agent workspace", visibleArgumentKeys: ["operation", "title"]),
                result: .init(rendererKind: .modernNative, supportsCard: true), resultDisplayPolicy: .always))
    }

    func openAIToolSchema() -> [String: Any] {
        NativeToolSchema.function(name: name, description: """
        Access the actual original Session workspace. Owner and provenance are supplied by the Host;
        a caller-supplied file reference never grants another account, Space or agent's files.
        list supports offset/limit pagination (default 50, explicit limits are honored), includeAllVersions and includeRemoved tombstones.
        get returns a recorded artifact; read verifies actual bytes and returns a requested range as text or base64.
        create stores text OR dataBase64 once in the existing tool-result store. To create a new content version,
        provide artifactID and expectedLatestVersion. Dependencies contain exact id/version/sha256 references.
        register verifies and indexes an already-retained NativeUIFileReference without copying its bytes.
        update uses expectedMetadataRevision and changes only title/retention.
        export writes the selected version once through the original Host file service and returns a file reference.
        restore requires reference, expectedLatestVersion and fileName. It copies the selected retained version's verified bytes
        into a new version of the same artifact, preserving its title, MIME type and retention, with the source version as a dependency.
        Removed bytes cannot be restored. Earlier versions and tombstones remain unchanged.
        A registrationError after export or restore means bytes were already saved; repair metadata, never repeat that write automatically.
        forget requires expectedMetadataRevision and removes this index entry plus its owned tool-result payload.
        It preserves externally retained native files and all canonical execution/effect receipts.
        cleanup explicitly removes only cache entries whose expiresAt has passed; durable and unspecified-expiry entries remain.
        Retention defaults to durable with no artificial count/byte cap. expiresAt is an ISO 8601 timestamp.
        """, parameters: NativeToolSchema.object(properties: [
            "operation": NativeToolSchema.string(description: "Workspace operation", enumValues:
                ["list","get","read","create","register","update","export","restore","forget","cleanup"]),
            "reference": ["type": "string"], "artifactID": ["type": "string", "format": "uuid"],
            "expectedLatestVersion": ["type": "integer", "minimum": 1],
            "expectedMetadataRevision": ["type": "integer", "minimum": 1],
            "title": ["type": "string"], "mimeType": ["type": "string"], "text": ["type": "string"],
            "dataBase64": ["type": "string"], "fileName": ["type": "string"],
            "file": ["type": "object", "additionalProperties": true],
            "retention": NativeToolSchema.object(properties: [
                "kind": ["type": "string", "enum": ["durable", "cache"]],
                "expiresAt": ["type": "string", "format": "date-time"]], required: ["kind"]),
            "dependencies": ["type": "array", "items": NativeToolSchema.object(properties: [
                "id": ["type": "string", "format": "uuid"], "version": ["type": "integer", "minimum": 1],
                "sha256": ["type": "string"]], required: ["id","version","sha256"])],
            "includeAllVersions": ["type": "boolean"], "includeRemoved": ["type": "boolean"], "offset": ["type": "integer", "minimum": 0],
            "limit": ["type": "integer", "minimum": 1],
            "encoding": ["type": "string", "enum": ["text","base64"]]
        ], required: ["operation"]))
    }

    func execute(argumentsJSON: String, context: NativeToolExecutionContext) async -> NativeToolResult {
        do {
            guard let capabilities = context.capabilitySession,
                  let callID = context.toolCallID else { throw HanlinHostError.staleContext }
            let access = try capabilities.workspaceAccess(toolCallID: callID,
                modelContext: context.modelContext, requiresFreeAPI: false)
            let output = try await access.executeWorkspace(payloadJSON: argumentsJSON)
            let value = output.response
            let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
            let text = String(decoding: try encoder.encode(value), as: UTF8.self)
            let blocks = output.artifacts.isEmpty
                ? [NativeUIBlock(type: .card, title: "Agent workspace", body: text, systemImage: "archivebox",
                    actions: output.file.map(actions) ?? [], file: output.file)]
                : output.artifacts.map(card)
            // Workspace listings do not recursively create artifacts of their own index.
            return .init(modelText: text, uiBlocks: blocks, outcome: .succeeded, isStoreEligible: false)
        } catch is CancellationError {
            return .init(modelText: "Workspace operation cancelled.", outcome: .cancelled)
        } catch {
            return .init(modelText: error.localizedDescription, userText: error.localizedDescription, outcome: .failed)
        }
    }

    private func actions(_ file: NativeUIFileReference) -> [NativeUIAction] {
        [.init(type: .previewFile, title: "Preview", systemImage: "doc.viewfinder", file: file),
         .init(type: .shareFile, title: "Share", systemImage: "square.and.arrow.up", file: file)]
    }
    private func card(_ artifact: HanlinAgentArtifactDescriptor) -> NativeUIBlock {
        let file = artifact.removedAt == nil ? artifact.source.file : nil
        return .init(id: artifact.referenceID, type: .card, title: artifact.title,
            subtitle: artifact.mimeType, systemImage: "archivebox",
            keyValues: [.init(key: "Version", value: String(artifact.version)),
                        .init(key: "Bytes", value: String(artifact.byteCount)),
                        .init(key: "SHA-256", value: artifact.sha256)],
            actions: file.map(actions) ?? [], file: file)
    }
}
