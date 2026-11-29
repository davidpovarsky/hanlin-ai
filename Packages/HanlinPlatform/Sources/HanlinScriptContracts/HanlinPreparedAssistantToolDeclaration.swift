import Foundation
import HanlinPlatformContracts

/// One installed prepared action exposed through the normal assistant tool route.
/// This declaration carries metadata only; the original runtime executes its handler.
public struct HanlinPreparedAssistantToolDeclaration: Hashable, Sendable {
    public let action: HanlinActionDescriptor
    public let summary: LocalizedValue
    public let exportedSymbol: String
    public let embeddedResultID: String?

    public init(
        manifest: HanlinScriptingManifest,
        entrypoint: HanlinPackageEntrypointDescriptor,
        entrypoints: [HanlinPackageEntrypointDescriptor],
        actionID: HanlinActionID? = nil
    ) throws {
        guard entrypoint.kind == .assistantTool,
              [.hanlinExpo, .hanlinNativeScript].contains(entrypoint.runtimeProfile),
              entrypoint.runtimePolicyID == "prepared-assistant-tool-v1",
              entrypoint.supportedContexts.contains(.mainApplication),
              entrypoints.filter({ $0.id == entrypoint.id }).count == 1,
              !entrypoints.contains(where: { $0.kind == .app && $0.sourcePath == entrypoint.sourcePath }),
              let metadata = entrypoint.assistantTool else {
            throw HanlinPreparedAssistantToolError.invalidDeclaration
        }
        do { try metadata.validateDefinition() }
        catch { throw HanlinPreparedAssistantToolError.invalidDeclaration }
        let candidates = metadata.actions.filter { actionID == nil || $0.id == actionID?.rawValue }
        guard candidates.count == 1, let declared = candidates.first,
              let id = HanlinActionID(rawValue: declared.id),
              HanlinActionID(rawValue: declared.exportedSymbol ?? declared.id) != nil else {
            throw HanlinPreparedAssistantToolError.invalidDeclaration
        }
        if let resultID = declared.embeddedResultID {
            guard entrypoints.filter({ $0.id == resultID && $0.kind == .embeddedResult &&
                $0.runtimeProfile == entrypoint.runtimeProfile &&
                $0.supportedContexts.contains(.mainApplication) }).count == 1 else {
                throw HanlinPreparedAssistantToolError.invalidDeclaration
            }
        }
        // This is the original generated assistant handler's internal ABI.
        // It is not an external app-sharing grant and never enters appDescriptor().
        // The live prepared caller separately revalidates its selected installation.
        let capability = try HanlinCapabilityID(validating: "assistant-tool")
        action = HanlinActionDescriptor(
            id: id, title: try LocalizedValue(["en": declared.title]),
            inputSchema: declared.inputSchema, outputSchema: declared.outputSchema,
            capabilities: [capability], handler: entrypoint.sourcePath, risk: .read)
        summary = try LocalizedValue(["en": declared.summary])
        exportedSymbol = declared.exportedSymbol ?? declared.id
        embeddedResultID = declared.embeddedResultID
    }
}

public enum HanlinPreparedAssistantToolError: Error, Equatable, LocalizedError, Sendable {
    case invalidDeclaration
    case invalidArguments
    case staleInstallation

    public var errorDescription: String? {
        switch self {
        case .invalidDeclaration:
            "An assistantTool must declare a dedicated prepared program and a unique action with inputSchema.type set to object. Its registered handler and optional embeddedResult must retain their declared identities."
        case .invalidArguments:
            "Mini app tool arguments must be a JSON object matching the declared inputSchema."
        case .staleInstallation:
            "This installed mini app tool has changed or is no longer enabled. Refresh the tool catalog."
        }
    }
}
