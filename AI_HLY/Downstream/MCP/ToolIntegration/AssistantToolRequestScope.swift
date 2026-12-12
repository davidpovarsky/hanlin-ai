import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

struct AssistantToolRequestScope: Hashable, Sendable {
    var chatID: UUID?
    var mcpServerIDs: Set<UUID>
    var mcpGloballyEnabled: Bool
    var isTemporaryChat: Bool = false
    var capabilityAttachments: [HanlinCapabilityAttachment] = []
    /// nil preserves the original request policy; [] grants no capabilities.
    var capabilityRestriction: [HanlinCapabilityAttachment]? = nil
    /// Set only by the original child factory from its parent's admitted scope.
    var capabilityToolCeiling: Set<HanlinLogicalToolID>? = nil
    var capabilitySkillCeiling: Set<HanlinSkillID>? = nil
    var toolPreparation: HanlinApplicationToolPreparation? = nil

    func preparingTools(_ selected: HanlinApplicationToolPreparation?) throws -> Self {
        guard toolPreparation == nil || toolPreparation == selected else { throw HanlinHostError.staleContext }
        var result = self
        result.toolPreparation = selected
        return result
    }

    static let nativeOnly = AssistantToolRequestScope(
        chatID: nil,
        mcpServerIDs: [],
        mcpGloballyEnabled: false,
        isTemporaryChat: false
    )
}
