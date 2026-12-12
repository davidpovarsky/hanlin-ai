import HanlinLocalization
import Foundation

import HanlinPlatformContracts
import HanlinHostContracts

@MainActor
enum AssistantToolBridge {
  struct Executors {
    let executeNative:
      @MainActor (
        HanlinProviderInstanceID,
        String,
        String,
        NativeToolExecutionContext
      ) async -> NativeToolResult
    let executeMCP:
      @MainActor (
        UUID,
        String,
        String,
        String
      ) async -> NativeToolResult
    let executeScripting:
      @MainActor (
        HanlinScriptBackendRoute,
        String
      ) async -> NativeToolResult
    let executeLegacy:
      @MainActor (
        String,
        String,
        NativeToolExecutionContext
      ) async -> NativeToolResult

    init(
      executeNative: @escaping @MainActor (
        HanlinProviderInstanceID,
        String,
        String,
        NativeToolExecutionContext
      ) async -> NativeToolResult,
      executeMCP: @escaping @MainActor (
        UUID,
        String,
        String,
        String
      ) async -> NativeToolResult = { _, _, _, _ in
        NativeToolResult(modelText: "MCP not configured", outcome: .failed)
      },
      executeScripting: @escaping @MainActor (
        HanlinScriptBackendRoute,
        String
      ) async -> NativeToolResult,
      executeLegacy: (@MainActor (
        String,
        String,
        NativeToolExecutionContext
      ) async -> NativeToolResult)? = nil
    ) {
      self.executeNative = executeNative
      self.executeMCP = executeMCP
      self.executeScripting = executeScripting
      self.executeLegacy = executeLegacy ?? { toolName, _, _ in
        NativeToolResult(
          modelText: "Legacy tool '\(toolName)' executor not configured.",
          userText: "Legacy tool '\(toolName)' is not configured.",
          uiBlocks: [],
          outcome: .failed
        )
      }
    }

    // Nested Executors does not inherit the enclosing bridge's actor isolation.
    @MainActor
    static var live: Self {
      live(scriptingRegistry: .shared)
    }

    @MainActor
    static func live(
      scriptingRegistry: HanlinScriptingProviderRegistry,
      explicitlySelectedNativeNames: Set<String> = [],
      miniAppTools: [NativeTool] = [],
      executeLegacy: (@MainActor (String, String, NativeToolExecutionContext) async -> NativeToolResult)? = nil
    ) -> Self {
      let miniAppsByName = Dictionary(miniAppTools.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
      return Self(
        executeNative: { providerInstanceID, toolName, argumentsJSON, context in
          if let tool = miniAppsByName[toolName] {
            guard (try? NativeToolCanonicalShadowAdapter.providerInstanceID(for: tool.catalogEntry)) == providerInstanceID else {
              return NativeToolResult(modelText: "The selected MiniApp route changed.", outcome: .rejectedByAvailability)
            }
            return await tool.execute(argumentsJSON: argumentsJSON, context: context)
          }
          return await NativeToolBridge.executeCanonical(
            providerInstanceID: providerInstanceID,
            toolName: toolName,
            argumentsJSON: argumentsJSON,
            context: context,
            explicitlySelected: explicitlySelectedNativeNames.contains(toolName)
          )
        },
        executeMCP: { serverID, toolName, resultTitle, argumentsJSON in
          await MCPToolBridge.execute(
            serverID: serverID,
            toolName: toolName,
            resultTitle: resultTitle,
            argumentsJSON: argumentsJSON
          )
        },
        executeScripting: { route, argumentsJSON in
          do {
            let result = try await scriptingRegistry.execute(
              route: route,
              argumentsJSON: argumentsJSON
            )
            if result.isStructured {
              return try nativeResult(for: result)
            }
            let modelText: String
            if let data = result.data {
              let payload = HanlinJSONValue.object([
                "success": .bool(result.success),
                "message": .string(result.message),
                "data": try data.jsonValue(),
              ])
              modelText = String(
                decoding: try payload.canonicalJSONData(),
                as: UTF8.self
              )
            } else {
              modelText = result.message
            }
            return NativeToolResult(
              modelText: modelText,
              userText: result.success ? nil : result.message,
              uiBlocks: result.success
                ? []
                : [
                  .init(
                    type: .error,
                    title: "Script tool failed",
                    body: result.message,
                    systemImage: "exclamationmark.triangle"
                  )
                ],
              outcome: result.success ? .succeeded : .failed
            )
          } catch let error as HanlinScriptingError {
            return NativeToolResult(
              modelText: "Script tool failed (\(error.diagnosticCode)).",
              userText: error.localizedDescription,
              uiBlocks: [
                .init(
                  type: .error,
                  title: "Script tool failed",
                  body: error.localizedDescription,
                  systemImage: "exclamationmark.triangle"
                )
              ],
              outcome: .failed
            )
          } catch {
            return NativeToolResult(
              modelText: "Script tool failed (unexpected_failure).",
              userText: "The Script tool could not complete.",
              uiBlocks: [
                .init(
                  type: .error,
                  title: "Script tool failed",
                  body: "The Script tool could not complete.",
                  systemImage: "exclamationmark.triangle"
                )
              ],
              outcome: .failed
            )
          }
        },
        executeLegacy: executeLegacy
      )
    }

    static func nativeResult(
      for result: HanlinScriptToolExecutionResult
    ) throws -> NativeToolResult {
      let assistantParts = result.assistantParts ?? []
      let assistantPayload = HanlinValue.object([
        "success": .bool(result.success),
        "output": .object([
          "assistantParts": .array(assistantParts.map(\.value))
        ]),
      ])
      let modelText = String(
        decoding: try assistantPayload.canonicalJSONData(),
        as: UTF8.self
      )
      let userParts = result.userParts ?? []
      let userText = userParts.compactMap { part -> String? in
        switch part {
        case .string(let text), .text(let text): text
        case .image: nil
        }
      }.joined(separator: "\n")
      let blocks = userParts.map { part -> NativeUIBlock in
        switch part {
        case .string(let text), .text(let text):
          return NativeUIBlock(type: .markdown, body: text)
        case .image(let base64, let mimeType):
          return NativeUIBlock(
            type: .card,
            title: String(localized: "Image", bundle: HanlinLocalization.bundle),
            systemImage: "photo",
            embeddedImageBase64: base64,
            embeddedImageMIMEType: mimeType
          )
        }
      }
      return NativeToolResult(
        modelText: modelText,
        userText: userText.isEmpty ? nil : userText,
        uiBlocks: blocks,
        outcome: result.success ? .succeeded : .failed
      )
    }
  }

  @MainActor
  struct PreparedTools {
    let authority: HanlinCanonicalToolAuthority
    let executors: Executors
    let legacySources: [HanlinCanonicalToolAuthority.LegacySource]
    let agentProfiles: [HanlinAgentProfile]
    let toolPreparation: HanlinApplicationToolPreparation?
    let capabilityRestriction: [HanlinCapabilityAttachment]?
    let restrictedToolAliases: Set<String>?
    let restrictedSkillIDs: Set<HanlinSkillID>?
    var capabilityCatalog: [HanlinComposerCapabilityDescriptor] {
      AssistantToolBridge.capabilityCatalog(toolPreparation: toolPreparation)
        + HanlinAgentAssistantToolExports.descriptors(profiles: agentProfiles)
    }

    init(
      authority: HanlinCanonicalToolAuthority,
      executors: Executors = .live,
      legacySources: [HanlinCanonicalToolAuthority.LegacySource] = [],
      agentProfiles: [HanlinAgentProfile] = [],
      capabilityRestriction: [HanlinCapabilityAttachment]? = nil,
      restrictedToolAliases: Set<String>? = nil,
      restrictedSkillIDs: Set<HanlinSkillID>? = nil,
      toolPreparation: HanlinApplicationToolPreparation? = nil
    ) {
      self.authority = authority
      self.executors = executors
      self.legacySources = legacySources
      self.agentProfiles = agentProfiles
      self.toolPreparation = toolPreparation
      self.capabilityRestriction = capabilityRestriction
      self.restrictedToolAliases = capabilityRestriction == nil ? nil : (restrictedToolAliases ?? [])
      self.restrictedSkillIDs = capabilityRestriction == nil ? nil : (restrictedSkillIDs ?? [])
    }

    var declaredContributionAliases: Set<String> {
      Set(authority.backendRoutes.filter { $0.backend.isDeclaredContribution }.map(\.route.alias))
    }

    func permitsAlias(_ alias: String) -> Bool {
      restrictedToolAliases?.contains(alias) ?? true
    }

    var restrictedToolRoutes: [String: HanlinLogicalToolID]? {
      guard let restrictedToolAliases else { return nil }
      return Dictionary(uniqueKeysWithValues: restrictedToolAliases.compactMap { alias in
        authority.resolution(alias: alias).map { (alias, $0.route.logicalToolID) }
      })
    }

    func applyingCapabilityRestriction(_ scope: AssistantToolRequestScope,
                                      previousTools: Set<HanlinLogicalToolID>? = nil,
                                      previousSkills: Set<HanlinSkillID>? = nil) async throws -> PreparedTools {
      guard scope.toolPreparation == toolPreparation else { throw HanlinHostError.staleContext }
      guard let restriction = scope.capabilityRestriction else {
        guard capabilityRestriction == nil else { throw HanlinHostError.staleContext }
        return self
      }
      var resolved = try await HanlinComposerCapabilities.resolveRestriction(restriction,
        availableAliases: Set(authority.schemasByAlias.keys),
        resolveAliases: { AssistantCapabilitySession.resolveAliases(for: $0, using: self) },
        capabilityCatalog: capabilityCatalog)
      if let ceiling = scope.capabilityToolCeiling {
        resolved.aliases = resolved.aliases.filter { alias in
          authority.resolution(alias: alias).map { ceiling.contains($0.route.logicalToolID) } == true
        }
      }
      if let ceiling = scope.capabilitySkillCeiling { resolved.skills.formIntersection(ceiling) }
      if let previousTools {
        resolved.aliases = resolved.aliases.filter { alias in
          authority.resolution(alias: alias).map { previousTools.contains($0.route.logicalToolID) } == true
        }
      }
      if let previousSkills { resolved.skills.formIntersection(previousSkills) }
      return PreparedTools(authority: authority, executors: executors,
        legacySources: legacySources, agentProfiles: agentProfiles,
        capabilityRestriction: restriction, restrictedToolAliases: resolved.aliases,
        restrictedSkillIDs: resolved.skills, toolPreparation: toolPreparation)
    }

    var mcpAliases: [String] {
      authority.schemasByAlias.keys.filter { $0.hasPrefix("mcp__") && permitsAlias($0) }.sorted()
    }

    func refreshingMCPTools(
      scope: AssistantToolRequestScope,
      scriptingRegistry: HanlinScriptingProviderRegistry = .shared
    ) async throws -> PreparedTools {
      guard scope.capabilityRestriction == capabilityRestriction,
            scope.toolPreparation == toolPreparation else { throw HanlinHostError.staleContext }
      try HanlinComposerCapabilities.validate(scope.capabilityAttachments, catalog: capabilityCatalog)
      var nativeSources = try NativeToolBridge.canonicalSourcesForRequest(
        explicitToolNames: HanlinComposerCapabilities.explicitNativeNames(in: scope.capabilityAttachments))
      nativeSources += AssistantToolBridge.miniAppSources(HanlinMiniAppAssistantToolExports.tools(attachments: scope.capabilityAttachments))
      nativeSources += AssistantToolBridge.miniAppSources(try HanlinAgentAssistantToolExports.tools(profiles: agentProfiles))
      let mcpTools = await MCPToolBridge.resolveDescriptors(scope: scope)
      let scriptSources = try HanlinScriptCanonicalAdapter.project(
        await scriptingRegistry.snapshots()
      )
      let refreshed = PreparedTools(
        authority: try HanlinCanonicalToolAuthority.build(
          nativeSources: nativeSources,
          mcpTools: mcpTools,
          scriptSources: scriptSources,
          legacySources: legacySources, toolPreparation: toolPreparation
        ),
        executors: executors,
        legacySources: legacySources, agentProfiles: agentProfiles, toolPreparation: toolPreparation
      )
      return try await refreshed.applyingCapabilityRestriction(scope,
        previousTools: restrictedToolRoutes.map { Set($0.values) }, previousSkills: restrictedSkillIDs)
    }

    var schemas: [[String: Any]] {
      guard let restrictedToolAliases else { return authority.modelSchemas }
      return authority.schemas(forAliases: restrictedToolAliases)
    }

    func schemas(for exposedAliases: Set<String>) -> [[String: Any]] {
      authority.schemas(forAliases: Set(exposedAliases.filter(permitsAlias)))
    }

    func schemaSizes() -> [String: Int] {
      var sizes: [String: Int] = [:]
      for (alias, schema) in authority.schemasByAlias where permitsAlias(alias) {
        if let data = try? JSONSerialization.data(withJSONObject: schema) {
          sizes[alias] = data.count
        } else {
          sizes[alias] = 250
        }
      }
      return sizes
    }

    func search(
      query: String,
      limit: Int = 10,
      offset: Int = 0,
      preferredAliases: Set<String> = [],
      allowedAliases: Set<String>? = nil
    ) -> [CanonicalToolSearchRecord] {
      let declared = declaredContributionAliases
      return CanonicalToolSearchRecord.search(
        authority.searchableMetadata().filter {
          permitsAlias($0.alias) && (allowedAliases?.contains($0.alias) ?? !declared.contains($0.alias))
        },
        query: query, limit: limit, offset: offset, preferredAliases: preferredAliases)
    }

    func presentationProfile(for alias: String) -> ToolPresentationProfile? {
      guard let resolution = authority.resolution(alias: alias) else { return nil }
      var profile = resolution.presentationProfile
      if profile.canonicalExecutionPresentation == nil {
        profile.canonicalExecutionPresentation = resolution.toolPresentation.executionPresentation
      }
      if profile.canonicalEmbeddedPresentation == nil {
        profile.canonicalEmbeddedPresentation = resolution.toolPresentation.embeddedPresentation
      }
      return profile
    }

    func toolPresentation(for alias: String) -> HanlinToolPresentationDescriptor? {
      authority.resolution(alias: alias)?.toolPresentation
    }

    func toolDescriptor(for alias: String) -> HanlinToolDescriptor? {
      authority.toolDescriptor(for: alias)
    }

    func execute(
      alias: String,
      argumentsJSON: String,
      context: NativeToolExecutionContext
    ) async -> NativeToolResult? {
      guard let resolution = authority.resolution(alias: alias) else {
        return nil
      }
      if capabilityRestriction != nil || context.capabilitySession?.capabilityRestriction != nil {
        guard let session = context.capabilitySession,
              session.capabilityRestriction == capabilityRestriction, permitsAlias(alias) else {
          return NativeToolResult(modelText: "This tool is outside the original request's selected capabilities. No operation was dispatched.",
                                  outcome: .rejectedByAvailability)
        }
        do { try session.requireCurrentCapabilityRestriction() }
        catch {
          return NativeToolResult(modelText: "The original capability selection is no longer current. No operation was dispatched.",
                                  outcome: .rejectedByAvailability)
        }
      }
      guard context.capabilitySession?.permitsToolAlias(alias) ?? true else {
        return NativeToolResult(modelText: "This tool is disabled in the selected agent profile. No operation was dispatched.",
                                outcome: .rejectedByAvailability)
      }
      return await HanlinAgentProfileContext.$current.withValue(context.capabilitySession?.agentProfile) {
      let originalContext: HanlinHostCallContext?
      do {
        originalContext = try context.capabilitySession?.originalHostCallContext(
          toolCallID: context.toolCallID, modelContext: context.modelContext)
      } catch {
        return NativeToolResult(modelText: "The original Host call is no longer active. No operation was dispatched.",
                                outcome: .rejectedByAvailability)
      }
      return await HanlinHostCallContext.$current.withValue(originalContext) {
      var result: NativeToolResult
      var executionContext = context
      executionContext.composerConfiguration = context.capabilitySession?.composerConfiguration(for: alias)
      switch resolution.backend {
      case .native(let providerInstanceID, let toolName):
        result = await executors.executeNative(
          providerInstanceID,
          toolName,
          argumentsJSON,
          executionContext
        )
      case .mcp(let serverID, let toolName):
        result = await executors.executeMCP(
          serverID,
          toolName,
          resolution.resultTitle ?? toolName,
          argumentsJSON
        )
      case .scripting(let route):
        result = await executors.executeScripting(route, argumentsJSON)
      case .legacy(let toolName):
        result = await executors.executeLegacy(toolName, argumentsJSON, executionContext)
      case .declaredContribution:
        result = NativeToolResult(
          modelText: "A declared contribution requires the original Host invocation. No operation was dispatched.",
          outcome: .rejectedByAvailability)
      }
      let logicalID = resolution.route.logicalToolID
      result.diagnostics.canonicalLogicalToolID =
        "\(logicalID.providerInstanceID.rawValue)|\(logicalID.localToolID.rawValue)"
      result.diagnostics.modelFacingAlias = alias
      result.diagnostics.backendRoute = backendRouteDescription(resolution.backend)
      result.diagnostics.source = backendSource(resolution.backend)
      return result
      }
      }
    }

    private func backendRouteDescription(
      _ backend: HanlinCanonicalToolBackendRoute
    ) -> String {
      switch backend {
      case .native(let providerInstanceID, let toolName):
        "native:\(providerInstanceID.rawValue):\(toolName)"
      case .mcp(let serverID, let toolName):
        "mcp:\(serverID.uuidString.lowercased()):\(toolName)"
      case .scripting(let route):
        "scripting:\(route.providerInstanceID.rawValue)"
      case .legacy(let toolName):
        "legacy:\(toolName)"
      case .declaredContribution(let provider, _):
        "host-contribution:\(provider.rawValue)"
      }
    }

    private func backendSource(_ backend: HanlinCanonicalToolBackendRoute) -> String {
      switch backend {
      case .native: "native"
      case .mcp: "mcp"
      case .scripting: "scripting"
      case .legacy: "legacy"
      case .declaredContribution: "host-contribution"
      }
    }
  }

  static func capabilityCatalog(toolPreparation: HanlinApplicationToolPreparation?) -> [HanlinComposerCapabilityDescriptor] {
    toolPreparation?.capabilityCatalog ?? HanlinComposerCapabilities.catalog()
  }

  static func prepare(
    scope: AssistantToolRequestScope,
    legacySources: [HanlinCanonicalToolAuthority.LegacySource] = [],
    legacyExecutor: (@MainActor (String, String, NativeToolExecutionContext) async -> NativeToolResult)? = nil,
    scriptingRegistry: HanlinScriptingProviderRegistry = .shared,
    agentProfiles: [HanlinAgentProfile] = []
  ) async throws -> PreparedTools {
    do {
      try HanlinComposerCapabilities.validate(scope.capabilityAttachments,
        catalog: capabilityCatalog(toolPreparation: scope.toolPreparation)
          + HanlinAgentAssistantToolExports.descriptors(profiles: agentProfiles))
      let explicitNames = HanlinComposerCapabilities.explicitNativeNames(in: scope.capabilityAttachments)
      var selectedLegacySources = legacySources
      let existingLegacyIDs = Set(legacySources.map { $0.descriptor.logicalID })
      selectedLegacySources += HanlinComposerCapabilities.explicitLegacySources(in: scope.capabilityAttachments)
        .filter { !existingLegacyIDs.contains($0.descriptor.logicalID) }
      let miniAppTools = HanlinMiniAppAssistantToolExports.tools(attachments: scope.capabilityAttachments)
        + (try HanlinAgentAssistantToolExports.tools(profiles: agentProfiles))
      var nativeSources = try NativeToolBridge.canonicalSourcesForRequest(explicitToolNames: explicitNames)
      nativeSources += miniAppSources(miniAppTools)
      let mcpTools = await MCPToolBridge.resolveDescriptors(scope: scope)
      let scriptSources = try HanlinScriptCanonicalAdapter.project(
        await scriptingRegistry.snapshots()
      )
      let executors = Executors.live(
        scriptingRegistry: scriptingRegistry,
        explicitlySelectedNativeNames: explicitNames,
        miniAppTools: miniAppTools,
        executeLegacy: legacyExecutor
      )
      let prepared = PreparedTools(
        authority: try HanlinCanonicalToolAuthority.build(
          nativeSources: nativeSources,
          mcpTools: mcpTools,
          scriptSources: scriptSources,
          legacySources: selectedLegacySources, toolPreparation: scope.toolPreparation
        ),
        executors: executors,
        legacySources: selectedLegacySources, agentProfiles: agentProfiles, toolPreparation: scope.toolPreparation
      )
      return try await prepared.applyingCapabilityRestriction(scope)
    } catch {
      NativeToolTraceLogger.shared.log(
        "canonical_tool_authority_build_failed",
        [
          "errorType": String(describing: type(of: error)),
          "message": error.localizedDescription,
        ]
      )
      throw error
    }
  }

  private static func miniAppSources(_ tools: [NativeTool]) -> [HanlinCanonicalToolAuthority.NativeSource] {
    tools.map { tool in
      .init(entry: tool.catalogEntry, canonicalSchema: tool.openAIToolSchema(),
            modelSchema: ToolSchemaDecorator.decorate(schema: tool.openAIToolSchema(),
              profile: tool.catalogEntry.presentationProfile, progressSummaryRequired: false))
    }
  }
}
