import Foundation
import HanlinPlatformContracts

/// Resolved by the host's existing authority, never persisted as an execution grant.
public struct HanlinAgentToolScope: Sendable {
    public let allowedToolIDs: Set<HanlinLogicalToolID>
    public let directToolIDs: Set<HanlinLogicalToolID>
    public init(allowedToolIDs: Set<HanlinLogicalToolID>, directToolIDs: Set<HanlinLogicalToolID>) throws {
        guard directToolIDs.isSubset(of: allowedToolIDs) else { throw HanlinHostError.invalidArguments }
        self.allowedToolIDs = allowedToolIDs; self.directToolIDs = directToolIDs
    }

    /// SDK hosts with only canonical tool references need no additional registry.
    /// Composite Skill/MiniApp selections are resolved by their original host adapter.
    public init(profile: HanlinAgentProfile, catalog: HanlinHostCatalog) throws {
        guard !profile.tools.contains(where: {
            $0.attachment.reference.kind == .skill || $0.attachment.reference.kind == .miniApp
        }) else { throw HanlinHostError.unsupportedProviderCapability }
        var allowed = Set<HanlinLogicalToolID>()
        var direct = Set<HanlinLogicalToolID>()
        for tool in catalog.tools {
            let id = tool.route.logicalToolID
            let reference = HanlinCapabilityReference(kind: UUID(uuidString: id.providerInstanceID.rawValue) == nil ? .tool : .mcp,
                sourceID: id.providerInstanceID.rawValue, capabilityID: id.localToolID.rawValue)
            let exposure = profile.exposure(for: reference)
            if exposure != .disabled { allowed.insert(id) }
            if exposure == .direct { direct.insert(id) }
        }
        for selection in profile.tools where selection.exposure == .direct {
            let reference = selection.attachment.reference
            guard catalog.tools.contains(where: {
                $0.route.logicalToolID.providerInstanceID.rawValue.lowercased() == reference.sourceID.lowercased()
                    && (reference.capabilityID == "*" || $0.route.logicalToolID.localToolID.rawValue == reference.capabilityID)
            }) else { throw HanlinHostError.unknownTool }
        }
        try self.init(allowedToolIDs: allowed, directToolIDs: direct)
    }
}

public protocol HanlinHostAgentProfileSource: HanlinHostCapabilitySource {
    func prepareAgentProfile(_ profile: HanlinAgentProfile, session: HanlinHostSession) async throws -> HanlinAgentToolScope
}
