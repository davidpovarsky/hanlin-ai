import CryptoKit

import Foundation

import HanlinPlatformContracts
import HanlinHostContracts

/// The process-local backend route selected by the canonical catalog.
/// Executable objects and runtime sessions never enter portable contracts.

enum HanlinCanonicalToolAuthorityError: LocalizedError {
  case duplicateLogicalTool(String)
  case invalidAlias(String)
  case invalidModelSchema(String)
  case routeInvariant(String)

  var errorDescription: String? {
    switch self {
    case .duplicateLogicalTool(let identity):
      "Duplicate canonical logical tool: \(identity)"
    case .invalidAlias(let alias):
      "Invalid model-facing tool alias: \(alias)"
    case .invalidModelSchema(let identity):
      "Invalid model schema for canonical tool: \(identity)"
    case .routeInvariant(let reason):
      "Canonical tool route invariant failed: \(reason)"
    }
  }
}
enum HanlinCanonicalToolBackendRoute: Hashable, Sendable {
  case native(providerInstanceID: HanlinProviderInstanceID, toolName: String)
  case mcp(serverID: UUID, toolName: String)
  case scripting(HanlinScriptBackendRoute)
  case legacy(toolName: String)
  /// Declaration only. The actual original Host owns contributor execution.
  case declaredContribution(providerInstanceID: HanlinProviderInstanceID, declaration: Data)

  var isDeclaredContribution: Bool {
    if case .declaredContribution = self { return true }
    return false
  }

  var providerIdentity: String {
    switch self {
    case .native(let providerInstanceID, _):
      providerInstanceID.rawValue
    case .mcp(let serverID, _):
      serverID.uuidString.lowercased()
    case .scripting(let route):
      route.providerInstanceID.rawValue
    case .legacy:
      "hanlin-legacy"
    case .declaredContribution(let provider, _):
      provider.rawValue
    }
  }
}
struct HanlinCanonicalToolBackendTarget: Hashable, Sendable {
  let backend: HanlinCanonicalToolBackendRoute
  let presentationProfile: ToolPresentationProfile
  let resultTitle: String?
  let toolPresentation: HanlinToolPresentationDescriptor
}
struct HanlinCanonicalToolBackendRecord: Hashable, Sendable {
  let logicalToolID: HanlinLogicalToolID
  let target: HanlinCanonicalToolBackendTarget
}
struct HanlinCanonicalToolBackendRouteIndex: Sendable {
  let revision: HanlinCatalogRevision
  let records: [HanlinCanonicalToolBackendRecord]

  private let targetsByLogicalID: [HanlinLogicalToolID: HanlinCanonicalToolBackendTarget]

  init(
    revision: HanlinCatalogRevision,
    catalog: HanlinToolCatalogSnapshot,
    records: [HanlinCanonicalToolBackendRecord]
  ) throws {
    guard revision == catalog.revision else {
      throw HanlinCanonicalToolAuthorityError.routeInvariant(
        "backend route generation does not match the catalog"
      )
    }
    let grouped = Dictionary(grouping: records, by: \.logicalToolID)
    guard grouped.values.allSatisfy({ $0.count == 1 }) else {
      throw HanlinCanonicalToolAuthorityError.routeInvariant(
        "duplicate backend route"
      )
    }
    let catalogIDs = Set(catalog.entries.map { $0.descriptor.logicalID })
    let backendIDs = Set(grouped.keys)
    guard catalogIDs.count == catalog.entries.count,
      catalogIDs == backendIDs
    else {
      throw HanlinCanonicalToolAuthorityError.routeInvariant(
        "backend routes are missing or orphaned"
      )
    }
    for record in records
    where record.target.backend.providerIdentity
      != record.logicalToolID.providerInstanceID.rawValue
    {
      throw HanlinCanonicalToolAuthorityError.routeInvariant(
        "backend provider does not match \(Self.identity(record.logicalToolID))"
      )
    }

    self.revision = revision
    self.records = records.sorted {
      Self.identity($0.logicalToolID) < Self.identity($1.logicalToolID)
    }
    targetsByLogicalID = Dictionary(
      uniqueKeysWithValues: records.map {
        ($0.logicalToolID, $0.target)
      })
  }

  func target(
    logicalToolID: HanlinLogicalToolID
  ) -> HanlinCanonicalToolBackendTarget? {
    targetsByLogicalID[logicalToolID]
  }

  private static func identity(_ logicalID: HanlinLogicalToolID) -> String {
    "\(logicalID.providerInstanceID.rawValue)|\(logicalID.localToolID.rawValue)"
  }
}

@MainActor
struct HanlinCanonicalToolAuthority {
  struct NativeSource {
    let entry: NativeToolCatalogEntry
    let canonicalSchema: [String: Any]
    let modelSchema: [String: Any]
    let preferredAlias: String

    init(
      entry: NativeToolCatalogEntry,
      canonicalSchema: [String: Any],
      modelSchema: [String: Any],
      preferredAlias: String? = nil
    ) {
      self.entry = entry
      self.canonicalSchema = canonicalSchema
      self.modelSchema = modelSchema
      self.preferredAlias = preferredAlias ?? entry.name
    }
  }

  struct ScriptSource {
    let descriptor: HanlinToolDescriptor
    let preferredAlias: String
    let modelSchema: [String: Any]
    let backendRoute: HanlinScriptBackendRoute
    let presentationProfile: ToolPresentationProfile
    let resultTitle: String?
  }

  struct LegacySource {
    let descriptor: HanlinToolDescriptor
    let preferredAlias: String
    let modelSchema: [String: Any]
    let toolName: String
    let presentationProfile: ToolPresentationProfile
    let resultTitle: String?

    init(
      descriptor: HanlinToolDescriptor,
      preferredAlias: String,
      modelSchema: [String: Any],
      toolName: String,
      presentationProfile: ToolPresentationProfile,
      resultTitle: String? = nil
    ) {
      self.descriptor = descriptor
      self.preferredAlias = preferredAlias
      self.modelSchema = modelSchema
      self.toolName = toolName
      self.presentationProfile = presentationProfile
      self.resultTitle = resultTitle
    }
  }

  struct Resolution {
    let route: HanlinToolRoute
    let backend: HanlinCanonicalToolBackendRoute
    let presentationProfile: ToolPresentationProfile
    let resultTitle: String?
    let toolPresentation: HanlinToolPresentationDescriptor
  }

  struct BackendRouteEntry: Hashable, Sendable {
    let route: HanlinToolRoute
    let backend: HanlinCanonicalToolBackendRoute
  }

  let catalog: HanlinToolCatalogSnapshot
  let routingTable: HanlinToolRoutingTable
  let backendRouteIndex: HanlinCanonicalToolBackendRouteIndex
  let modelSchemas: [[String: Any]]
  let schemasByAlias: [String: [String: Any]]
  var originalInputSchemasByAlias: [String: Data] = [:]

  var backendRoutes: [BackendRouteEntry] {
    routingTable.routes.compactMap { route in
      backendRouteIndex.target(logicalToolID: route.logicalToolID).map {
        BackendRouteEntry(route: route, backend: $0.backend)
      }
    }
  }

  func resolution(alias: String) -> Resolution? {
    guard let route = routingTable.route(alias: alias),
      let target = backendRouteIndex.target(
        logicalToolID: route.logicalToolID
      )
    else {
      return nil
    }
    return Resolution(
      route: route,
      backend: target.backend,
      presentationProfile: target.presentationProfile,
      resultTitle: target.resultTitle,
      toolPresentation: target.toolPresentation
    )
  }

  func toolDescriptor(for alias: String) -> HanlinToolDescriptor? {
    guard let route = routingTable.route(alias: alias) else { return nil }
    return catalog.entries.first(where: { $0.descriptor.logicalID == route.logicalToolID })?
      .descriptor
  }

  func schemas(forAliases aliases: Set<String>) -> [[String: Any]] {
    routingTable.routes
      .filter { aliases.contains($0.alias) }
      .compactMap { schemasByAlias[$0.alias] }
  }

  func searchableMetadata() -> [CanonicalToolSearchRecord] {
    routingTable.routes.compactMap { route in
      guard let entry = catalog.entries.first(where: { $0.descriptor.logicalID == route.logicalToolID }) else {
        return nil
      }
      let descriptor = entry.descriptor
      let schema = schemasByAlias[route.alias]
      let schemaBytes: Int = {
        if let schema, let data = try? JSONSerialization.data(withJSONObject: schema) {
          return data.count
        }
        return 400
      }()
      let target = backendRouteIndex.target(logicalToolID: route.logicalToolID)
      let sourceName: String = {
        guard let target else { return "unknown" }
        switch target.backend {
        case .native: return "native"
        case .mcp: return "mcp"
        case .scripting: return "script"
        case .legacy: return "legacy"
        case .declaredContribution: return "host-contribution"
        }
      }()
      let titleStr = descriptor.title.preferredValue()
      let summaryStr = descriptor.summary.preferredValue()
      let toolName = route.logicalToolID.localToolID.rawValue
      var allKeywords = [route.alias, titleStr, summaryStr]
      var category: String? = nil
      var owner: String? = route.logicalToolID.providerInstanceID.rawValue

      if case .legacy = target?.backend {
        allKeywords += LegacyToolCanonicalAdapter.keywords(for: toolName)
        category = LegacyToolCanonicalAdapter.category(for: toolName)
        owner = "legacy"
      } else {
        allKeywords += descriptor.capabilities.map(\.rawValue)
        category = sourceName
      }

      return CanonicalToolSearchRecord(
        alias: route.alias,
        title: titleStr,
        summary: summaryStr,
        source: sourceName,
        keywords: Array(Set(allKeywords)),
        schemaSizeBytes: schemaBytes,
        category: category,
        owner: owner
      )
    }
  }

  static func build(
    nativeSources: [NativeSource],
    mcpTools: [MCPToolDescriptor],
    scriptSources: [ScriptSource] = [],
    legacySources: [LegacySource] = [],
    toolPreparation: HanlinApplicationToolPreparation? = nil,
    generatedAt: Date = .now
  ) throws -> Self {
    let descriptorRevision = try HanlinDescriptorRevision(1)
    var candidates: [Candidate] = []

    for source in nativeSources.sorted(by: { $0.entry.name < $1.entry.name }) {
      if let toolPreparation {
        let nativeID = try HanlinLogicalToolID(
          providerInstanceID: NativeToolCanonicalShadowAdapter.providerInstanceID(for: source.entry),
          localToolID: HanlinToolID(validating: source.entry.name))
        if toolPreparation.replacingNativeToolIDs.contains(nativeID) { continue }
      }
      let projection = try NativeToolCanonicalShadowAdapter.project(
        schema: source.canonicalSchema,
        entry: source.entry,
        descriptorRevision: descriptorRevision
      )
      let provider = projection.descriptor.logicalID.providerInstanceID
      var profile = source.entry.presentationProfile
      if profile.canonicalExecutionPresentation == nil {
        profile.canonicalExecutionPresentation =
          projection.descriptor.presentation.executionPresentation
      }
      if profile.canonicalEmbeddedPresentation == nil {
        profile.canonicalEmbeddedPresentation =
          projection.descriptor.presentation.embeddedPresentation
      }
      if profile.result == nil && projection.descriptor.presentation.embeddedPresentation != nil {
        profile.result = ToolResultPresentationDescriptor(
          rendererKind: .modernNative, supportsCard: true)
        if profile.resultDisplayPolicy == .never {
          profile.resultDisplayPolicy = .modelControlled
        }
      }
      candidates.append(
        Candidate(
          descriptor: projection.descriptor,
          preferredAlias: source.preferredAlias,
          modelSchema: source.modelSchema,
          backend: .native(
            providerInstanceID: provider,
            toolName: source.entry.name
          ),
          presentationProfile: profile,
          resultTitle: nil,
          precedence: 0,
          discriminator: source.entry.name
        ))
    }

    for tool in mcpTools {
      let descriptor = try MCPCanonicalShadowAdapter.projectTool(
        tool,
        descriptorRevision: descriptorRevision
      )
      let discriminator = "\(tool.serverID.uuidString):\(tool.originalName)"
      let preferredAlias = MCPToolNameCodec.exposedName(
        serverSlug: tool.serverSlug,
        toolName: tool.originalName,
        discriminator: discriminator
      )
      var profile = MCPToolBridge.presentationProfile(descriptor: tool)
      if profile.canonicalExecutionPresentation == nil {
        profile.canonicalExecutionPresentation = descriptor.presentation.executionPresentation
      }
      if profile.canonicalEmbeddedPresentation == nil {
        profile.canonicalEmbeddedPresentation = descriptor.presentation.embeddedPresentation
      }
      if profile.result == nil && descriptor.presentation.embeddedPresentation != nil {
        profile.result = ToolResultPresentationDescriptor(
          rendererKind: .modernNative, supportsCard: true)
        if profile.resultDisplayPolicy == .never {
          profile.resultDisplayPolicy = .modelControlled
        }
      }
      candidates.append(
        Candidate(
          descriptor: descriptor,
          preferredAlias: preferredAlias,
          modelSchema: try tool.openAIToolSchema(),
          backend: .mcp(
            serverID: tool.serverID,
            toolName: tool.originalName
          ),
          presentationProfile: profile,
          resultTitle: tool.title ?? tool.originalName,
          precedence: 1,
          discriminator: discriminator
        ))
    }

    for source in scriptSources {
      let logicalID = source.descriptor.logicalID
      var profile = source.presentationProfile
      if profile.canonicalExecutionPresentation == nil {
        profile.canonicalExecutionPresentation =
          source.descriptor.presentation.executionPresentation
      }
      if profile.canonicalEmbeddedPresentation == nil {
        profile.canonicalEmbeddedPresentation = source.descriptor.presentation.embeddedPresentation
      }
      if profile.result == nil && source.descriptor.presentation.embeddedPresentation != nil {
        profile.result = ToolResultPresentationDescriptor(
          rendererKind: .modernNative, supportsCard: true)
        if profile.resultDisplayPolicy == .never {
          profile.resultDisplayPolicy = .modelControlled
        }
      }
      candidates.append(
        Candidate(
          descriptor: source.descriptor,
          preferredAlias: source.preferredAlias,
          modelSchema: source.modelSchema,
          backend: .scripting(source.backendRoute),
          presentationProfile: profile,
          resultTitle: source.resultTitle,
          precedence: 2,
          discriminator: "\(logicalID.providerInstanceID.rawValue):"
            + logicalID.localToolID.rawValue
        ))
    }

    for source in legacySources {
      let discriminator = "legacy:\(source.toolName)"
      var profile = source.presentationProfile
      if profile.canonicalExecutionPresentation == nil {
        profile.canonicalExecutionPresentation = source.descriptor.presentation.executionPresentation
      }
      if profile.canonicalEmbeddedPresentation == nil {
        profile.canonicalEmbeddedPresentation = source.descriptor.presentation.embeddedPresentation
      }
      candidates.append(
        Candidate(
          descriptor: source.descriptor,
          preferredAlias: source.preferredAlias,
          modelSchema: source.modelSchema,
          backend: .legacy(toolName: source.toolName),
          presentationProfile: profile,
          resultTitle: source.resultTitle,
          precedence: 3,
          discriminator: discriminator
        )
      )
    }

    for tool in toolPreparation?.declarations ?? [] {
      let input = try tool.originalInputSchemaJSON ?? tool.descriptor.inputSchema.canonicalJSONData()
      let parameters = try JSONSerialization.jsonObject(with: input)
      let modelSchema: [String: Any] = ["type": "function", "function": [
        "name": tool.route.alias, "description": tool.descriptor.summary.preferredValue(),
        "parameters": parameters
      ]]
      candidates.append(Candidate(
        descriptor: tool.descriptor, preferredAlias: tool.route.alias, modelSchema: modelSchema,
        backend: .declaredContribution(providerInstanceID: tool.route.logicalToolID.providerInstanceID,
          declaration: try HanlinApplicationToolPreparation.declarationBytes(tool)),
        presentationProfile: ToolPresentationProfileRegistry.resolve(toolName: tool.route.alias),
        resultTitle: tool.descriptor.title.preferredValue(),
        precedence: 4, discriminator: tool.route.alias))
    }

    candidates.sort(by: Candidate.precedes)
    try validateLogicalIdentities(candidates)

    var allocatedAliases: Set<String> = []
    var resolved: [ResolvedCandidate] = []
    for candidate in candidates {
      let alias = try allocateAlias(
        for: candidate,
        allocatedAliases: &allocatedAliases
      )
      resolved.append(
        ResolvedCandidate(
          candidate: candidate,
          alias: alias,
          modelSchema: try schema(candidate.modelSchema, replacingNameWith: alias)
        ))
    }

    let revision = try catalogRevision(for: resolved)
    let entries = resolved.map {
      HanlinToolCatalogEntry(
        descriptor: $0.candidate.descriptor,
        availability: .available,
        modelAlias: $0.alias
      )
    }
    let routes = resolved.map {
      HanlinToolRoute(
        alias: $0.alias,
        logicalToolID: $0.candidate.descriptor.logicalID,
        descriptorRevision: $0.candidate.descriptor.descriptorRevision
      )
    }
    let routingTable = try HanlinToolRoutingTable(
      revision: revision,
      routes: routes
    )
    let catalog = HanlinToolCatalogSnapshot(
      revision: revision,
      generatedAt: generatedAt,
      entries: entries
    )
    let backendRouteIndex = try HanlinCanonicalToolBackendRouteIndex(
      revision: revision,
      catalog: catalog,
      records: resolved.map {
        HanlinCanonicalToolBackendRecord(
          logicalToolID: $0.candidate.descriptor.logicalID,
          target: HanlinCanonicalToolBackendTarget(
            backend: $0.candidate.backend,
            presentationProfile: $0.candidate.presentationProfile,
            resultTitle: $0.candidate.resultTitle,
            toolPresentation: $0.candidate.descriptor.presentation
          )
        )
      }
    )
    guard routes.count == entries.count,
      Set(routes.map(\.logicalToolID))
        == Set(entries.map { $0.descriptor.logicalID })
    else {
      throw HanlinCanonicalToolAuthorityError.routeInvariant(
        "canonical alias routes do not close over the catalog"
      )
    }
    var schemasByAlias: [String: [String: Any]] = [:]
    for item in resolved {
      schemasByAlias[item.alias] = item.modelSchema
    }
    var authority = Self(
      catalog: catalog,
      routingTable: routingTable,
      backendRouteIndex: backendRouteIndex,
      modelSchemas: resolved.map(\.modelSchema),
      schemasByAlias: schemasByAlias
    )
    for item in resolved {
      if case .mcp(let serverID, let name) = item.candidate.backend,
         let original = mcpTools.first(where: { $0.serverID == serverID && $0.originalName == name && $0.originalInputSchemaVerified == true }) {
        authority.originalInputSchemasByAlias[item.alias] = original.inputSchemaJSON
      }
    }
    for tool in toolPreparation?.declarations ?? [] {
      authority.originalInputSchemasByAlias[tool.route.alias] =
        try tool.originalInputSchemaJSON ?? tool.descriptor.inputSchema.canonicalJSONData()
    }
    return authority
  }

  private struct Candidate {
    let descriptor: HanlinToolDescriptor
    let preferredAlias: String
    let modelSchema: [String: Any]
    let backend: HanlinCanonicalToolBackendRoute
    let presentationProfile: ToolPresentationProfile
    let resultTitle: String?
    let precedence: Int
    let discriminator: String

    static func precedes(_ left: Self, _ right: Self) -> Bool {
      if left.precedence != right.precedence {
        return left.precedence < right.precedence
      }
      if left.preferredAlias != right.preferredAlias {
        return left.preferredAlias < right.preferredAlias
      }
      let leftIdentity =
        "\(left.descriptor.logicalID.providerInstanceID.rawValue)"
        + "|\(left.descriptor.logicalID.localToolID.rawValue)"
      let rightIdentity =
        "\(right.descriptor.logicalID.providerInstanceID.rawValue)"
        + "|\(right.descriptor.logicalID.localToolID.rawValue)"
      return leftIdentity < rightIdentity
    }
  }

  private struct ResolvedCandidate {
    let candidate: Candidate
    let alias: String
    let modelSchema: [String: Any]
  }

  private static func allocateAlias(
    for candidate: Candidate,
    allocatedAliases: inout Set<String>
  ) throws -> String {
    try validateAlias(candidate.preferredAlias)
    if allocatedAliases.insert(candidate.preferredAlias).inserted {
      return candidate.preferredAlias
    }
    if case .declaredContribution = candidate.backend {
      throw HanlinCanonicalToolAuthorityError.routeInvariant(
        "declared contribution alias collision at \(candidate.preferredAlias)")
    }
    guard case .native = candidate.backend else {
      var attempt = 0
      while true {
        let discriminator =
          attempt == 0
          ? candidate.discriminator
          : "\(candidate.discriminator):\(attempt)"
        let alias = collisionName(
          candidate.preferredAlias,
          discriminator: discriminator
        )
        try validateAlias(alias)
        if allocatedAliases.insert(alias).inserted {
          return alias
        }
        attempt += 1
      }
    }
    throw HanlinCanonicalToolAuthorityError.routeInvariant(
      "native alias collision at \(candidate.preferredAlias)"
    )
  }

  private static func collisionName(
    _ name: String,
    discriminator: String
  ) -> String {
    let suffix = SHA256.hash(data: Data(discriminator.utf8)).prefix(4)
      .map { String(format: "%02x", $0) }
      .joined()
    return "\(name.prefix(55))_\(suffix)"
  }

  private static func validateLogicalIdentities(_ candidates: [Candidate]) throws {
    let grouped = Dictionary(grouping: candidates) {
      identity($0.descriptor.logicalID)
    }
    if let duplicate = grouped.first(where: { $0.value.count != 1 })?.key {
      throw HanlinCanonicalToolAuthorityError.duplicateLogicalTool(duplicate)
    }
  }

  private static func schema(
    _ schema: [String: Any],
    replacingNameWith alias: String
  ) throws -> [String: Any] {
    var result = schema
    guard var function = result["function"] as? [String: Any],
      function["name"] is String,
      function["parameters"] != nil
    else {
      throw HanlinCanonicalToolAuthorityError.invalidModelSchema(alias)
    }
    function["name"] = alias
    result["function"] = function
    guard JSONSerialization.isValidJSONObject(result) else {
      throw HanlinCanonicalToolAuthorityError.invalidModelSchema(alias)
    }
    return result
  }

  private static func validateAlias(_ alias: String) throws {
    guard
      alias.range(
        of: #"^[A-Za-z0-9_-]{1,64}$"#,
        options: .regularExpression
      ) != nil
    else {
      throw HanlinCanonicalToolAuthorityError.invalidAlias(alias)
    }
  }

  private static func catalogRevision(
    for candidates: [ResolvedCandidate]
  ) throws -> HanlinCatalogRevision {
    var material = Data()
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    for candidate in candidates {
      let descriptor = candidate.candidate.descriptor
      material.append(Data(identity(descriptor.logicalID).utf8))
      material.append(0)
      material.append(Data(candidate.alias.utf8))
      material.append(0)
      material.append(try encoder.encode(descriptor))
      material.append(0)
      if case .declaredContribution(_, let declaration) = candidate.candidate.backend {
        // Exact original schema and effect policy are part of this selection.
        material.append(declaration)
        material.append(0)
      }
      material.append(
        try JSONSerialization.data(
          withJSONObject: candidate.modelSchema,
          options: [.sortedKeys]
        ))
      material.append(0)
    }
    var value: UInt64 = 0
    for byte in SHA256.hash(data: material).prefix(8) {
      value = (value << 8) | UInt64(byte)
    }
    return HanlinCatalogRevision(value == 0 ? 1 : value)
  }

  private static func identity(_ logicalID: HanlinLogicalToolID) -> String {
    "\(logicalID.providerInstanceID.rawValue)|\(logicalID.localToolID.rawValue)"
  }
}
