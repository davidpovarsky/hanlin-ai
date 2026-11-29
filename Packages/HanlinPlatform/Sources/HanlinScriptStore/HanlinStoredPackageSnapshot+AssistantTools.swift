import CryptoKit
import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts

/// A request-scoped identity. Updating, replacing or disabling an installation
/// invalidates a previously selected tool without registering a legacy runtime.
public struct HanlinPreparedAssistantTool: Hashable, Sendable {
    public let installedPackageID: HanlinInstalledPackageID
    public let packageID: HanlinPackageID
    public let generation: UInt64
    public let sourceDigest: String
    public let artifactDigest: String
    public let entrypoint: HanlinPackageEntrypointDescriptor
    public let actionID: HanlinActionID
    public let exportedSymbol: String
    public let embeddedResultID: String?
    public let providerInstanceID: HanlinProviderInstanceID
    public let tool: HanlinScriptExportedTool

    fileprivate init(package: HanlinStoredPackageSnapshot,
                     entrypoint: HanlinPackageEntrypointDescriptor,
                     declaration: HanlinPreparedAssistantToolDeclaration) throws {
        installedPackageID = package.record.installedPackageID
        packageID = package.record.packageID
        generation = package.record.activeGeneration
        sourceDigest = package.record.sourceDigest
        artifactDigest = package.record.artifactDigest
        self.entrypoint = entrypoint
        actionID = declaration.action.id
        exportedSymbol = declaration.exportedSymbol
        embeddedResultID = declaration.embeddedResultID
        let identity = try JSONEncoder().encode([
            installedPackageID.rawValue, packageID.rawValue, String(generation),
            entrypoint.id, entrypoint.sourcePath, actionID.rawValue, sourceDigest, artifactDigest,
            exportedSymbol, embeddedResultID ?? ""
        ])
        let digest = SHA256.hash(data: identity).map { String(format: "%02x", $0) }.joined()
        providerInstanceID = try HanlinProviderInstanceID(validating: "prepared-miniapp." + digest)
        // Canonical tool IDs are lowercase. The separate actionID retains the
        // exact JavaScript spelling; provider identity prevents case collisions.
        tool = HanlinScriptExportedTool(
            id: try HanlinToolID(validating: actionID.rawValue.lowercased()),
            title: declaration.action.title, summary: declaration.summary,
            inputSchema: declaration.action.inputSchema, outputSchema: declaration.action.outputSchema,
            requiredCapabilities: declaration.action.capabilities, risk: declaration.action.risk)
    }
}

extension HanlinStoredPackageSnapshot {
    public func preparedAssistantTools() throws -> [HanlinPreparedAssistantTool] {
        guard enabled else { return [] }
        let entries = entrypoints.filter {
            $0.kind == .assistantTool && $0.runtimePolicyID == "prepared-assistant-tool-v1" &&
                [.hanlinExpo, .hanlinNativeScript].contains($0.runtimeProfile)
        }
        guard !entries.isEmpty else { return [] }
        guard let manifest else { throw HanlinPreparedAssistantToolError.invalidDeclaration }
        return try entries.flatMap { entrypoint in
            guard let metadata = entrypoint.assistantTool else {
                throw HanlinPreparedAssistantToolError.invalidDeclaration
            }
            do { try metadata.validateDefinition() }
            catch { throw HanlinPreparedAssistantToolError.invalidDeclaration }
            return try metadata.actions.map { action in
                let declaration = try HanlinPreparedAssistantToolDeclaration(
                    manifest: manifest, entrypoint: entrypoint, entrypoints: entrypoints,
                    actionID: HanlinActionID(validating: action.id))
                return try HanlinPreparedAssistantTool(package: self, entrypoint: entrypoint, declaration: declaration)
            }
        }
    }
}
