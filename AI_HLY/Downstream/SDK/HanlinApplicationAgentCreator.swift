import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinMiniAppCore
import HanlinPlatformContracts
import HanlinPresentationKit
import HanlinRichUI
import HanlinScriptDeviceServices
import SwiftData

public typealias HanlinAgentCreationResult = HanlinGeneratedAgentDraftReview

public extension HanlinApplicationContext {
    /// Reading original catalogs neither launches a MiniApp nor connects an MCP
    /// server, executes a tool, requests OS permission or exports a credential.
    func agentAuthoringInventory(excludingAgentID: UUID? = nil) async throws -> HanlinAgentAuthoringInventory {
        try Task.checkCancellation()
        let context = modelContainer.mainContext
        let profiles = try HanlinAgentAssistantToolExports.profiles(in: context)
        let catalog = HanlinComposerCapabilities.catalog()
            + HanlinAgentAssistantToolExports.descriptors(profiles: profiles.filter { $0.id != excludingAgentID })
        let rows = try context.fetch(FetchDescriptor<AllModels>())
        let models: [HanlinAgentAuthoringInventory.Model] = try rows.filter {
            $0.identity == "model" && !$0.isDeleted && !$0.isHidden
        }.map { row in
            let reference = HanlinModelReference(provider: row.company ?? "", modelID: restoreBaseModelName(from: row.name ?? ""))
            let probe = HanlinAgentProfile(name: "Catalog declaration", model: reference)
            let available = try HanlinAgentTeamHostAvailability.snapshot(profile: probe, context: context, catalog: catalog)
            return .init(id: row.id, reference: reference, title: row.presentationName,
                features: available.modelFeatures.sorted { $0.rawValue < $1.rawValue },
                unavailabilityReason: available.unavailabilityReason)
        }
        let presentation = try OpenUICatalogs.host(appID: configuration.appIdentifier, capabilities: ["original-host-actions"], motion: true, motionV2: true)
        // Reuse original discovery providers directly. This does not mount a
        // launch host, register invocation routes or open a runtime.
        BuiltinCanonicalRegistrations.ensureRegistered()
        let discovery = HanlinCompositeMiniAppDiscovery(providers: [HanlinCompiledMiniAppDiscovery(),
            HanlinMiniAppHost.packageDiscovery(installedPackages: HanlinScriptingPlatform.shared.installedPackages)])
        let miniApps = try await HanlinCanonicalMiniAppCatalog(discovery: discovery).items()
        try Task.checkCancellation()
        let knowledge = try context.fetch(FetchDescriptor<KnowledgeRecords>()).filter { !$0.isDeleted }
        return .init(models: models, capabilities: catalog.map(HanlinAgentCreatorPrivacy.catalogDescriptor),
            appleOperations: HanlinAppleCapabilityCatalog.operations.map {
                .init(operationID: $0.operationID, title: $0.title["en"] ?? $0.operationID,
                    frameworks: $0.frameworks, requestSchemaJSON: $0.requestSchemaJSON,
                    implementationStatus: $0.implementationStatus, runtimeAvailability: $0.runtimeAvailability,
                    sourcePath: $0.sourcePath, documentationURLs: $0.documentationURLs)
            }, presentations: presentation.availableProfiles.map {
                .init(id: $0.id, version: $0.version, shellID: $0.shellID, catalogIDs: $0.catalogIDs.map(\.key))
            }, componentLibraries: presentation.catalogProviders.map {
                .init(id: $0.reference.id, version: $0.reference.version,
                    componentNames: $0.componentNames, modelInstructions: $0.modelInstructions)
            },
            miniApps: miniApps.map { .init(id: $0.id.rawValue,
                title: $0.descriptor.name.preferredValue(forLocale: Locale.current.identifier),
                engine: $0.engine.rawValue, appEntrypoints: $0.descriptor.entryPoints.filter { $0.kind == .app }.map(\.handler)) },
            agents: try profiles.filter { $0.id != excludingAgentID }.map { profile in
                let matches = rows.filter { $0.id == profile.id && $0.identity == "agent" && !$0.isDeleted }
                guard matches.count == 1, let row = matches.first,
                      try row.agentProfileSnapshot() == profile else { throw HanlinHostError.staleContext }
                return .init(profile: profile, retainedRevisions: try row.agentVersionHistory().snapshots.map(\.revision))
            },
            knowledge: knowledge.map { .init(reference: $0.id.uuidString, title: $0.name) })
    }

    /// Returns a current declaration report without provider work or any save.
    func validateAgentDraft(_ profile: HanlinAgentProfile) async throws -> HanlinAgentAuthoringReport {
        let inventory = try await agentAuthoringInventory(excludingAgentID: profile.id)
        let report = HanlinAgentAuthoringValidation.report(profile, inventory: inventory)
        return .init(findings: report.findings + (try HanlinAgentCreatorPrivacy.credentialFindings(in: profile)))
    }

    /// A real provider run through the original Controller/Session. The supplied
    /// conversation is the durable authoring transcript; the returned draft is
    /// never substituted with a template when generation or validation fails.
    func generateAgentProfile(goal: String, usingModel modelRecordID: UUID, inConversation conversationID: UUID,
                              editingProfileID: UUID? = nil, newProfileTemplate: HanlinAgentProfile? = nil,
                              onUpdate: (@MainActor (HanlinConversationUpdate) -> Void)? = nil) async throws -> HanlinAgentCreationResult {
        guard !goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw HanlinHostError.invalidArguments }
        try Task.checkCancellation()
        let row = try HanlinApplicationModelAccess(context: modelContainer.mainContext).model(modelRecordID)
        guard row.identity == "model", !row.isDeleted, !row.isHidden, row.supportsTextGen else {
            throw HanlinConversationControllerError.unavailableModel
        }
        let requestedModel = HanlinModelReference(provider: row.company ?? "", modelID: restoreBaseModelName(from: row.name ?? ""))
        let original: HanlinAgentProfile
        if let editingProfileID {
            guard newProfileTemplate == nil else { throw HanlinHostError.invalidArguments }
            original = try agentProfile(editingProfileID)
        } else if let newProfileTemplate {
            guard newProfileTemplate.revision == 1 else { throw HanlinAgentProfileError.revisionConflict }
            original = newProfileTemplate
        } else { original = .init(name: "New agent", model: requestedModel) }
        let inventory = try await agentAuthoringInventory(excludingAgentID: original.id)
        let system = try HanlinAgentCreatorPrompt.system(template: original, inventory: inventory)
        try Task.checkCancellation()
        let controller = try conversationController(conversationID)
        let stream = try controller.send(.init(text: goal, modelRecordID: modelRecordID, tools: false,
            systemMessage: system))
        var admission: HanlinConversationRunAdmission?
        var canonicalRunID: UUID?
        var finalMessage: HanlinConversationMessageSnapshot?
        var completed = false
        for try await update in stream {
            try Task.checkCancellation()
            switch update {
            case .admitted(let value): admission = value
            case .agentEvent(let event):
                if let previous = canonicalRunID, previous != event.runID { throw HanlinHostError.invalidRecord }
                canonicalRunID = event.runID
            case .message(let message):
                if message.role == "assistant", message.id == admission?.responseRowID { finalMessage = message }
            case .state(.completed): completed = true
            case .state(.cancelled): throw CancellationError()
            case .state(.failed(let reason)): throw HanlinAgentProfileError.invalid(AgentDiagnosticsRedactor.sanitize(reason))
            default: break
            }
            onUpdate?(update)
        }
        guard completed, let admission, admission.conversationID == conversationID,
              let finalMessage, finalMessage.id == admission.responseRowID else { throw HanlinHostError.invalidRecord }
        let proposal = try HanlinAgentCreationProposal.decode(Data(finalMessage.text.utf8),
            expectedProfileID: original.id, expectedRevision: original.revision)
        let report = try await validateAgentDraft(proposal.profile)
        let source = HanlinAgentAuthoringSource(conversationID: conversationID,
            responseRowID: admission.responseRowID, uiRunID: admission.uiRunID,
            canonicalRunID: canonicalRunID, model: requestedModel)
        return .init(proposal: proposal, report: report, source: source)
    }

    /// Revalidates against today's originals before the user's explicit save.
    /// A proposal/report is data; it grants no capability or original-row authority.
    @discardableResult
    func saveGeneratedAgent(_ proposal: HanlinAgentCreationProposal, source: HanlinAgentAuthoringSource? = nil,
                            expectedHistoryRevision: UInt64? = nil,
                            expectedDraftRevision: UInt64? = nil) async throws -> HanlinAgentProfile {
        let report = try await validateAgentDraft(proposal.profile)
        guard report.canSave else {
            throw HanlinAgentProfileError.invalid(report.findings.filter(\.blocksSave).map(\.explanation).joined(separator: "\n"))
        }
        let originals = try modelContainer.mainContext.fetch(FetchDescriptor<AllModels>()).filter { $0.id == proposal.profile.id }
        if originals.isEmpty {
            guard expectedHistoryRevision == nil, expectedDraftRevision == nil else { throw HanlinAgentProfileError.revisionConflict }
            return try createAgentProfile(proposal.profile, source: source)
        }
        guard originals.count == 1, let expectedHistoryRevision else { throw HanlinAgentProfileError.revisionConflict }
        let row = try authoringAgentRow(proposal.profile.id)
        return try saveAuthoringMutation(row) {
            try row.applyGeneratedAgentProfile(proposal.profile, source: source,
                expectedHistoryRevision: expectedHistoryRevision, expectedDraftRevision: expectedDraftRevision)
            guard let profile = try row.agentProfileSnapshot() else { throw HanlinHostError.invalidRecord }
            return profile
        }
    }
}

@MainActor
enum HanlinAgentCreatorPrompt {
    static func system(template: HanlinAgentProfile, inventory: HanlinAgentAuthoringInventory) throws -> String {
        let safeTemplate = try HanlinAgentCreatorPrivacy.profileTemplate(template)
        let credentials = try HanlinAgentCreatorPrivacy.configurationCredentials(in: template)
        func projection<Value: Encodable>(_ value: Value) throws -> String {
            let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
            let safe = AgentDiagnosticsRedactor.redactKnownCredentials(in: AgentDiagnosticsRedactor.sanitizeJSONObject(object),
                credentials: credentials.union(AgentDiagnosticsRedactor.credentials(in: object)))
            return String(decoding: try JSONSerialization.data(withJSONObject: safe,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
        }
        let example = try projection(HanlinAgentCreationProposal(profile: safeTemplate))
        let catalog = try projection(inventory)
        return """
        Create a Hanlin agent configuration for the user's goal. Return exactly one JSON object matching the ORIGINAL Codable proposal below; do not return markdown fences or prose outside it. Produce the actual complete draft, not just advice.
        Preserve the template profile.id, profile.revision and schemaVersion exactly. Choose models and stable tool/Skill/MCP/MiniApp/child/knowledge/presentation references only from the supplied current inventory. Invent no installed IDs, permission state, completed installation, test success or provider readiness. Put useful missing components only in missingComponents; do not reference them as available profile capabilities.
        Explain your choices in explanation. Set direct/deferred/disabled exposure explicitly where relevant. Direct means the first actual model request receives those tools. Match the selected model's declared capabilities. Use the complete presentationProfileID and version, not a fabricated chat shell. Use actual child IDs and current revisions. All limits are optional user choices; leave them null/omitted unless the user requests them. Set runtime.fallbackModel only to an actual supplied model reference when the user requests a fallback; otherwise leave it null/omitted. The original Session and host resolver still check target credentials, capabilities and admission after an eligible initial acquisition failure. A configured fallback does not promise replay of completed work or recovery after a stream has opened.
        Preserve the ORIGINAL tagged HanlinJSONValue encoding shown in the example and inventory, including configuration, home.content, schemas and workflow values. HanlinJSONValue has type/value fields; object value is an array of key/value members, integer value is a decimal string, and number value is an exact 16-digit binary64 hexadecimal string. Prefer integers when sufficient. Do not replace these fields with ordinary untagged JSON.
        Never put credentials, access tokens or passwords into a generated profile. Describe user-supplied protected inputs in missingComponents or instructions without secret values. Native API availability and OS permission are checked at execution, not by this creation response.
        ORIGINAL PROPOSAL TEMPLATE:
        \(example)
        CURRENT ORIGINAL CATALOG PROJECTION (declarations, not execution grants):
        \(catalog)
        """
    }
}

/// Adapts values to the ORIGINAL diagnostics redactor at their natural JSON
/// boundary. This defines no second secret classifier or credential store.
@MainActor
enum HanlinAgentCreatorPrivacy {
    static func catalogDescriptor(_ descriptor: HanlinComposerCapabilityDescriptor) -> HanlinComposerCapabilityDescriptor {
        var result = descriptor
        if var configuration = result.configuration {
            for panel in configuration.panels.indices {
                for field in configuration.panels[panel].fields.indices {
                    if AgentDiagnosticsRedactor.isSensitiveField(configuration.panels[panel].fields[field].key) {
                        configuration.panels[panel].fields[field].defaultValue = nil
                    } else if let value = configuration.panels[panel].fields[field].defaultValue {
                        configuration.panels[panel].fields[field].defaultValue = try? safeValue(value)
                    }
                }
            }
            result.configuration = configuration
        }
        return result
    }

    static func safeValue(_ value: HanlinJSONValue) throws -> HanlinJSONValue {
        let input = try value.canonicalJSONData(limits: .unbounded)
        let natural = try JSONSerialization.jsonObject(with: input, options: [.fragmentsAllowed])
        let safe = AgentDiagnosticsRedactor.sanitizeJSONObject(natural)
        if let original = natural as? NSObject, original.isEqual(safe) { return value }
        let bytes = try JSONSerialization.data(withJSONObject: safe, options: [.fragmentsAllowed, .sortedKeys])
        return try .decodeCanonicalJSON(bytes, limits: .unbounded)
    }
    static func profileTemplate(_ profile: HanlinAgentProfile) throws -> HanlinAgentProfile {
        var value = profile
        for index in value.tools.indices { value.tools[index].attachment.configuration = try safeValue(value.tools[index].attachment.configuration) }
        value.home.content = try safeValue(value.home.content)
        for index in value.workflows.indices {
            var workflow = value.workflows[index]
            workflow.defaultInputs = try workflow.defaultInputs.mapValues { try safeValue($0) }
            for (key, input) in workflow.defaultInputs {
                workflow.defaultInputs[key] = try safeValue(input, key: key)
            }
            workflow.steps = try workflow.steps.map(safeStep)
            workflow.outputs = try Dictionary(uniqueKeysWithValues: workflow.outputs.map {
                ($0.key, try safeExpression($0.value, key: $0.key))
            })
            value.workflows[index] = workflow
        }
        for index in value.triggers.indices {
            value.triggers[index].inputs = try safeExpression(value.triggers[index].inputs)
            value.triggers[index].task = try value.triggers[index].task.map(safeExpression)
            value.triggers[index].filter = try value.triggers[index].filter.map(safeCondition)
        }
        for team in value.teams.indices {
            for member in value.teams[team].members.indices {
                var entry = value.teams[team].members[member]
                entry.task = try safeExpression(entry.task)
                entry.dynamicProfile = try entry.dynamicProfile.map(profileTemplate)
                if var routing = entry.routing {
                    for rule in routing.rules.indices { routing.rules[rule].condition = try safeCondition(routing.rules[rule].condition) }
                    for selection in routing.requiredCapabilities.indices {
                        routing.requiredCapabilities[selection].configuration = try safeValue(routing.requiredCapabilities[selection].configuration)
                    }
                    entry.routing = routing
                }
                value.teams[team].members[member] = entry
            }
        }
        return value
    }
    private static func safeValue(_ value: HanlinJSONValue, key: String) throws -> HanlinJSONValue {
        let wrapped = try safeValue(.object(try .init(uniqueMembers: [(key, value)])))
        guard case .object(let fields) = wrapped, let result = fields[key] else { throw HanlinHostError.invalidRecord }
        return result
    }
    private static func safeExpression(_ value: HanlinWorkflowValue) throws -> HanlinWorkflowValue {
        switch value {
        case .literal(let value): return .literal(try safeValue(value))
        case .reference: return value
        case .template(let text): return .template(AgentDiagnosticsRedactor.sanitize(text))
        case .array(let values): return .array(try values.map(safeExpression))
        case .object(let fields):
            var result: [String: HanlinWorkflowValue] = [:]
            for (key, expression) in fields {
                result[key] = try safeExpression(expression, key: key)
            }
            return .object(result)
        }
    }
    private static func safeExpression(_ value: HanlinWorkflowValue, key: String) throws -> HanlinWorkflowValue {
        if AgentDiagnosticsRedactor.isSensitiveField(key) {
            if case .reference = value { return value }
            return .literal(.string("<redacted>"))
        }
        return try safeExpression(value)
    }
    private static func safeCondition(_ value: HanlinWorkflowCondition) throws -> HanlinWorkflowCondition {
        switch value {
        case .equals(let left, let right): return .equals(try safeExpression(left), try safeExpression(right))
        case .exists: return value
        case .all(let values): return .all(try values.map(safeCondition))
        case .any(let values): return .any(try values.map(safeCondition))
        case .not(let value): return .not(try safeCondition(value))
        }
    }
    private static func safeStep(_ original: HanlinWorkflowStep) throws -> HanlinWorkflowStep {
        var value = original
        value.arguments = try safeExpression(value.arguments)
        value.value = try original.value.map { bound in
            if let variable = original.variable { return try safeExpression(bound, key: variable) }
            return try safeExpression(bound)
        }
        value.condition = try value.condition.map(safeCondition)
        value.steps = try value.steps.map(safeStep); value.otherwise = try value.otherwise.map(safeStep)
        value.onFailure = try value.onFailure.map(safeStep)
        return value
    }
    static func configurationCredentials(in profile: HanlinAgentProfile) throws -> Set<String> {
        var credentials = Set<String>()
        for value in profile.tools.map({ $0.attachment.configuration }) + [profile.home.content] {
            let object = try JSONSerialization.jsonObject(with: value.canonicalJSONData(limits: .unbounded), options: [.fragmentsAllowed])
            credentials.formUnion(AgentDiagnosticsRedactor.credentials(in: object))
        }
        for team in profile.teams {
            for member in team.members {
                if let dynamic = member.dynamicProfile { credentials.formUnion(try configurationCredentials(in: dynamic)) }
            }
        }
        return credentials
    }

    static func credentialFindings(in profile: HanlinAgentProfile) throws -> [HanlinAgentAuthoringReport.Finding] {
        var findings: [HanlinAgentAuthoringReport.Finding] = []
        let values = profile.tools.enumerated().map { ("tools[\($0.offset)].configuration", $0.element.attachment.configuration) }
            + [("home.content", profile.home.content)]
        for (field, value) in values {
            let object = try JSONSerialization.jsonObject(with: value.canonicalJSONData(limits: .unbounded), options: [.fragmentsAllowed])
            if !AgentDiagnosticsRedactor.credentials(in: object).isEmpty {
                findings.append(.init(field: field, reference: profile.id.uuidString, source: "AgentDiagnosticsRedactor",
                    state: .invalid, explanation: "Supply this credential through the original protected input path; generated profiles must not contain secret values."))
            }
        }
        let freeText = [("name", profile.name), ("instructions", profile.instructions), ("summary", profile.summary)]
            + profile.roles.map { ("roles", $0) } + profile.suggestedStarters.map { ("suggestedStarters", $0) }
            + profile.toolExports.map { ("toolExports.instructions", $0.instructions) }
        for (field, text) in freeText {
            let sanitized = AgentDiagnosticsRedactor.sanitize(text)
            if sanitized != text, (sanitized.removingPercentEncoding ?? sanitized).contains("<redacted>") {
                findings.append(.init(field: field, reference: profile.id.uuidString, source: "AgentDiagnosticsRedactor",
                    state: .invalid, explanation: "Remove the credential from the profile text before saving."))
            }
        }
        let safe = try profileTemplate(profile)
        for (field, changed) in [("workflows", profile.workflows != safe.workflows),
                                 ("triggers", profile.triggers != safe.triggers),
                                 ("teams", profile.teams != safe.teams)] where changed {
            findings.append(.init(field: field, reference: profile.id.uuidString, source: "AgentDiagnosticsRedactor",
                state: .invalid, explanation: "Replace the embedded credential with a protected input reference."))
        }
        return findings
    }
}
