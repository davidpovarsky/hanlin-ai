import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData

/// Read-only projection of the ORIGINAL model, provider and capability catalogs.
/// The existing child factory and tool dispatcher still perform live admission.
@MainActor
enum HanlinAgentTeamHostAvailability {
    static func snapshot(profile: HanlinAgentProfile, context: ModelContext,
                         catalog: [HanlinComposerCapabilityDescriptor]) throws -> HanlinAgentRoutingAvailability {
        let rows = try context.fetch(FetchDescriptor<AllModels>())
        let matches = rows.filter { $0.identity == "model" && !$0.isDeleted
            && $0.company == profile.model.provider
            && restoreBaseModelName(from: $0.name ?? "") == profile.model.modelID }
        guard matches.count == 1, let model = matches.first else {
            return .init(modelFeatures: [], declaredCapabilities: [],
                unavailabilityReason: "The configured base model is unavailable or ambiguous.")
        }
        let native = HanlinAppleModelCatalogAdapter.isNative(model)
        let coreAI = HanlinCoreAIModelCatalogAdapter.isNative(model)
        var features = Set<HanlinAgentModelFeature>()
        if model.supportsTextGen { features.insert(.text) }
        if model.supportsMultimodal { features.insert(.imageInput) }
        if model.supportsReasoning { features.insert(.reasoning) }
        if model.hasVerifiedImageOutput { features.insert(.imageOutput) }
        if model.supportsVoiceGen { features.insert(.audioOutput) }
        if model.agentCapabilities.supportsNativeToolCalling && !native { features.insert(.toolUse) }
        if model.agentCapabilities.supportsStructuredOutput && !native { features.insert(.structuredOutput) }
        let declared = catalog.flatMap { descriptor in
            [descriptor.makeAttachment()] + descriptor.actions.map { descriptor.makeAttachment(actionID: $0.id) }
        }
        let reason: String?
        if !features.contains(.text) {
            reason = "The configured model does not support this agent's text run."
        } else if native && !HanlinAppleModelCatalogAdapter.isAvailable {
            reason = "The Apple on-device model is not available on this device."
        } else if coreAI && (!HanlinCoreAIModelCatalogAdapter.runtimeAvailable
            || (try? HanlinCoreAIModelCatalogAdapter.configuration(for: model)) == nil) {
            reason = "The local Core AI model resources or runtime are unavailable on this device."
        } else if !features.contains(.toolUse)
            && (profile.defaultToolExposure == .direct || profile.tools.contains { $0.exposure == .direct }) {
            reason = "The configured model cannot receive the agent's directly exposed tools."
        } else {
            // Credential resolution and provider admission remain in the original child factory.
            // No network request, credential export or inferred OS permission happens here.
            reason = nil
        }
        return .init(modelFeatures: features, declaredCapabilities: declared, unavailabilityReason: reason)
    }
}
