//
//  NativeToolCatalogEntry.swift
//  AI_HLY
//

import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

struct NativeToolCatalogEntry: Identifiable, Hashable {
    var id: String { name }
    var name: String
    var title: String
    var summary: String
    var categories: [String]
    var keywords: [String]
    var examples: [String]
    var isSensitive: Bool
    var requiredCapabilities: [String]
    var approval: HanlinToolApprovalDescriptor?
    var systemImage: String
    var sourceAppID: String?
    var sourceAppTitle: String?
    var isEnabledByDefault: Bool
    var isVisibleInSettings: Bool
    var presentationProfile: ToolPresentationProfile
    var composerConfiguration: HanlinComposerConfiguration?
    /// Explicit declarations from the original tool owner; absent on legacy tools.
    var outputSchema: HanlinJSONSchemaDocument?
    /// Describes an installed host component; this is not permission or a UI result.
    var nativeUI: HanlinHostNativeUIComponent?
    /// Exact risk declared by the original action owner; nil retains legacy projection.
    var declaredRisk: HanlinRiskLevel?

    init(
        name: String,
        title: String,
        summary: String,
        categories: [String] = [],
        keywords: [String] = [],
        examples: [String] = [],
        isSensitive: Bool = false,
        requiredCapabilities: [String] = [],
        approval: HanlinToolApprovalDescriptor? = nil,
        systemImage: String = "wrench.and.screwdriver",
        sourceAppID: String? = nil,
        sourceAppTitle: String? = nil,
        isEnabledByDefault: Bool = true,
        isVisibleInSettings: Bool = true,
        presentationProfile: ToolPresentationProfile,
        composerConfiguration: HanlinComposerConfiguration? = nil,
        outputSchema: HanlinJSONSchemaDocument? = nil,
        nativeUI: HanlinHostNativeUIComponent? = nil,
        declaredRisk: HanlinRiskLevel? = nil
    ) {
        self.name = name
        self.title = title
        self.summary = summary
        self.categories = categories
        self.keywords = keywords
        self.examples = examples
        self.isSensitive = isSensitive
        self.requiredCapabilities = requiredCapabilities
        self.approval = approval
        self.systemImage = systemImage
        self.sourceAppID = sourceAppID
        self.sourceAppTitle = sourceAppTitle
        self.isEnabledByDefault = isEnabledByDefault
        self.isVisibleInSettings = isVisibleInSettings
        var display = presentationProfile
        display.activity.presentationIconKey = display.activity.presentationIconKey ?? HanlinToolIdentityKey.tool(name)
        self.presentationProfile = display
        self.composerConfiguration = composerConfiguration
        self.outputSchema = outputSchema
        self.nativeUI = nativeUI
        self.declaredRisk = declaredRisk
    }
}
