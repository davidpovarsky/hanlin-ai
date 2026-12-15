import Foundation

import HanlinPlatformContracts

/// Projects NativeAgentExtensions discovery state into a read-only canonical
/// tool snapshot. `NativeToolCatalog` remains the executor and settings owner.
///
/// Legacy sources: `NativeToolCatalogEntry`, `NativeTool.openAIToolSchema()`.
/// Canonical targets: `HanlinToolDescriptor` and `HanlinToolCatalogSnapshot`.
/// Missing/malformed function schemas fail. Optional output schemas come from the
/// original catalog entry; missing schemas and rich presentation profiles remain
/// findings, never fabricated. Delete after native tools
/// publish canonical descriptors directly.
struct NativeToolCanonicalShadowProjection: Sendable {
  let descriptor: HanlinToolDescriptor
  let findings: [HanlinShadowFinding]
}
@MainActor
enum NativeToolCanonicalShadowAdapter {
  static func projectCatalog(
    revision: HanlinCatalogRevision,
    descriptorRevision: HanlinDescriptorRevision
  ) throws -> (HanlinToolCatalogSnapshot, [HanlinShadowFinding]) {
    let catalog = NativeToolCatalog.shared
    let entries = catalog.allEntries()
    var findings: [HanlinShadowFinding] = []
    let projected = try entries.map { entry -> HanlinToolCatalogEntry in
      guard let tool = catalog.tool(named: entry.name, enabledOnly: false) else {
        throw HanlinContractError.invalidSchema(
          reason: "native catalog entry '\(entry.name)' has no executable source"
        )
      }
      let projection = try project(
        tool: tool,
        entry: entry,
        descriptorRevision: descriptorRevision
      )
      findings.append(contentsOf: projection.findings)
      return HanlinToolCatalogEntry(
        descriptor: projection.descriptor,
        availability: catalog.isEffectivelyEnabled(entry) ? .available : .disabled,
        modelAlias: entry.name
      )
    }
    return (
      HanlinToolCatalogSnapshot(
        revision: revision,
        generatedAt: .now,
        entries: projected
      ),
      findings
    )
  }

  static func project(
    tool: NativeTool,
    entry: NativeToolCatalogEntry,
    descriptorRevision: HanlinDescriptorRevision
  ) throws -> NativeToolCanonicalShadowProjection {
    try project(
      schema: tool.openAIToolSchema(),
      entry: entry,
      descriptorRevision: descriptorRevision
    )
  }

  static func project(
    schema: [String: Any],
    entry: NativeToolCatalogEntry,
    descriptorRevision: HanlinDescriptorRevision
  ) throws -> NativeToolCanonicalShadowProjection {
    guard let function = schema["function"] as? [String: Any],
      let name = function["name"] as? String,
      name == entry.name,
      let parameters = function["parameters"]
    else {
      throw HanlinContractError.invalidSchema(
        reason: "native tool '\(entry.name)' has an invalid function schema"
      )
    }
    let providerInstanceID = try providerInstanceID(for: entry)
    let owner: HanlinToolOwner
    if let sourceAppID = entry.sourceAppID {
      let appID = try HanlinAppID(validating: sourceAppID)
      owner = .app(appID)
    } else {
      owner = .system
    }
    let root = try HanlinFoundationJSONShadowAdapter.project(parameters)
    let document = try HanlinJSONSchemaDocument(
      dialect: .draft2020_12,
      root: root,
      sourceProviderInstanceID: providerInstanceID
    )
    var findings: [HanlinShadowFinding] = []
    if entry.outputSchema == nil {
      findings.append(.init(
        severity: .information,
        path: "tools/\(entry.name)/outputSchema",
        message: "NativeTool has no declared output schema; no output schema was synthesized."
      ))
    }
    findings.append(.init(
      severity: .information,
      path: "tools/\(entry.name)/presentation",
      message:
        "The live ToolPresentationProfile remains authoritative and is represented only as an automatic hint."
    ))
    let descriptor = HanlinToolDescriptor(
      logicalID: HanlinLogicalToolID(
        providerInstanceID: providerInstanceID,
        localToolID: try HanlinToolID(validating: entry.name)
      ),
      descriptorRevision: descriptorRevision,
      owner: owner,
      title: try LocalizedValue(["en": entry.title]),
      summary: try LocalizedValue(["en": entry.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? entry.title : entry.summary]),
      inputSchema: document,
      outputSchema: entry.outputSchema,
      capabilities: try entry.requiredCapabilities.map { try HanlinCapabilityID(validating: $0) },
      risk: entry.declaredRisk ?? (entry.isSensitive ? .sensitiveRead : .read),
      presentation: .init(
        compactStyle: .automatic,
        executionPresentation: entry.presentationProfile.resolvedExecutionPresentation,
        embeddedPresentation: entry.presentationProfile.canonicalEmbeddedPresentation
      ),
      approval: entry.approval
    )
    return .init(descriptor: descriptor, findings: findings)
  }

  static func providerInstanceID(
    for entry: NativeToolCatalogEntry
  ) throws -> HanlinProviderInstanceID {
    if let sourceAppID = entry.sourceAppID {
      return try HanlinProviderInstanceID(
        validating: "native.app.\(sourceAppID)"
      )
    }
    return try HanlinProviderInstanceID(validating: "native.system")
  }
}
