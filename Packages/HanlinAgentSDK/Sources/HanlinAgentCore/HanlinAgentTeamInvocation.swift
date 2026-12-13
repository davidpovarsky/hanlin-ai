import Foundation
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts

/// Current host observations. Declared capabilities are not execution or OS permission grants.
public struct HanlinAgentRoutingAvailability: Sendable {
    public let modelFeatures: Set<HanlinAgentModelFeature>
    public let declaredCapabilities: [HanlinCapabilityAttachment]
    public let unavailabilityReason: String?
    public init(modelFeatures: Set<HanlinAgentModelFeature>, declaredCapabilities: [HanlinCapabilityAttachment],
                unavailabilityReason: String? = nil) {
        self.modelFeatures = modelFeatures; self.declaredCapabilities = declaredCapabilities
        self.unavailabilityReason = unavailabilityReason
    }
}

/// Supplied by the actual host call site, never decoded from model arguments.
public enum HanlinAgentTeamAssignmentSource: String, Sendable { case user, parent, host }

public struct HanlinAgentRoutingDecision: Codable, Hashable, Sendable {
    public let memberID: UUID
    public let agentID: UUID
    public let agentRevision: Int
    public let model: HanlinModelReference
    public let mode: String
    public let reason: String
    public let fallbackUsed: Bool
    public let matchedRuleID: UUID?
    public let assignmentSource: String?
}

/// Prepares immutable requests for the ORIGINAL delegation coordinator.
/// This value does not execute, schedule, retry, store profiles or issue host authority.
public struct HanlinAgentTeamInvocation: Sendable {
    public let id: UUID
    public let definition: HanlinAgentTeamDefinition
    public let requests: [HanlinAgentDelegationRequest]
    public let memberDelegationIDs: [UUID: UUID]
    public let routingDecisions: [HanlinAgentRoutingDecision]

    @MainActor
    public init(id: UUID = UUID(), definition: HanlinAgentTeamDefinition, parentProfile: HanlinAgentProfile,
                availableProfiles: [HanlinAgentProfile], inputs: HanlinJSONValue = .object([:]),
                assignments: [UUID: UUID] = [:], assignmentSource: HanlinAgentTeamAssignmentSource = .host,
                context: [HanlinAISDKMessage] = [],
                parentToolCallID: String? = nil,
                resolveSavedProfile: (@MainActor (HanlinAgentChildReference) throws -> HanlinAgentProfile)? = nil,
                availability: @MainActor (HanlinAgentProfile) throws -> HanlinAgentRoutingAvailability) throws {
        try parentProfile.validate()
        try definition.validate(ownerAgentID: parentProfile.id)
        guard parentProfile.teams.contains(definition),
              Set(availableProfiles.map(\.id)).count == availableProfiles.count,
              Set(assignments.keys).isSubset(of: Set(definition.members.filter { $0.routing != nil }.map(\.id))) else {
            throw HanlinHostError.staleContext
        }
        try HanlinHostSchemaValidation(schemaJSON: definition.inputSchema.canonicalJSONData(limits: .unbounded))
            .validate(argumentsJSON: inputs.canonicalJSONData(limits: .unbounded))
        let environment = HanlinJSONValue.object(["inputs": inputs, "goal": .string(definition.goal)])
        let ids = Dictionary(uniqueKeysWithValues: definition.members.map { ($0.id, UUID()) })
        let graph = definition.effectiveDependencies
        var requests: [HanlinAgentDelegationRequest] = [], decisions: [HanlinAgentRoutingDecision] = []
        for member in definition.members {
            guard case .string(let task) = try member.task.resolve(in: environment),
                  !task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let delegationID = ids[member.id] else { throw HanlinHostError.invalidArguments }
            let selection = try Self.select(member, parent: parentProfile, availableProfiles: availableProfiles,
                environment: environment, query: definition.goal + " " + task,
                assignment: assignments[member.id], assignmentSource: assignmentSource,
                resolveSavedProfile: resolveSavedProfile, availability: availability)
            var taskText = "Shared goal: " + definition.goal + "\n\n" + task
            if !selection.referenceInstructions.isEmpty { taskText += "\n\n" + selection.referenceInstructions }
            if let outputSchema = member.outputSchema {
                _ = try HanlinHostSchemaValidation(schemaJSON: outputSchema.canonicalJSONData(limits: .unbounded))
                taskText += "\n\nReturn a JSON value satisfying this output contract:\n"
                    + String(decoding: try outputSchema.canonicalJSONData(limits: .unbounded), as: UTF8.self)
            }
            var messages = context
            messages.append(.init(role: .user, text: "Team input data:\n"
                + String(decoding: try inputs.canonicalJSONData(limits: .unbounded), as: UTF8.self)))
            let dependencies = try (graph[member.id] ?? []).map { dependency in
                guard let id = ids[dependency] else { throw HanlinHostError.invalidArguments }
                return id
            }
            let request = HanlinAgentDelegationRequest(id: delegationID, profile: selection.profile, task: taskText,
                role: member.roles.isEmpty ? member.title : member.roles.joined(separator: ", "),
                context: messages, dependencies: dependencies, parentToolCallID: parentToolCallID,
                expectedOutputSchema: member.outputSchema)
            requests.append(request.boundToTeam(definition, owner: parentProfile, invocationID: id, memberID: member.id))
            decisions.append(.init(memberID: member.id, agentID: selection.profile.id,
                agentRevision: selection.profile.revision, model: selection.profile.model,
                mode: selection.mode, reason: selection.reason, fallbackUsed: selection.fallback,
                matchedRuleID: selection.ruleID, assignmentSource: selection.assignmentSource))
        }
        self.id = id; self.definition = definition; self.requests = requests
        self.memberDelegationIDs = ids; self.routingDecisions = decisions
    }

    private struct Selection {
        let profile: HanlinAgentProfile
        let referenceInstructions: String
        let mode: String
        let reason: String
        var fallback = false
        var ruleID: UUID?
        var assignmentSource: String?
    }

    @MainActor
    private static func select(_ member: HanlinAgentTeamMember, parent: HanlinAgentProfile,
                               availableProfiles: [HanlinAgentProfile], environment: HanlinJSONValue,
                               query: String, assignment: UUID?, assignmentSource: HanlinAgentTeamAssignmentSource,
                               resolveSavedProfile: (@MainActor (HanlinAgentChildReference) throws -> HanlinAgentProfile)?,
                               availability: @MainActor (HanlinAgentProfile) throws -> HanlinAgentRoutingAvailability) throws -> Selection {
        func saved(_ reference: HanlinAgentChildReference) throws -> HanlinAgentProfile {
            guard let profile = availableProfiles.first(where: { $0.id == reference.agentID }) else {
                throw HanlinAgentProfileError.invalid("A saved team candidate is no longer available.")
            }
            guard let revision = reference.revision, profile.revision != revision else { return profile }
            // Only an explicit saved pin may resolve retained original history.
            // Current/unversioned catalog routes never call the historical resolver.
            guard revision > 0, revision < profile.revision, let resolveSavedProfile else {
                throw HanlinAgentProfileError.missingRevision(revision)
            }
            let retained = try resolveSavedProfile(reference)
            guard retained.id == reference.agentID, retained.revision == revision else {
                throw HanlinHostError.staleContext
            }
            try retained.validate()
            return retained
        }
        @MainActor func requireAvailable(_ profile: HanlinAgentProfile) throws {
            if let reason = try availability(profile).unavailabilityReason {
                throw HanlinAgentProfileError.invalid(reason)
            }
        }
        if let reference = member.agent {
            let profile = try saved(reference)
            try requireAvailable(profile)
            return .init(profile: profile, referenceInstructions: reference.instructions,
                mode: "fixed", reason: "The saved team explicitly assigns this agent.")
        }
        if let template = member.dynamicProfile {
            guard parent.runtime.allowsDynamicChildren else { throw HanlinHostError.denied }
            // A fresh value identity for this real invocation; never insert a model/agent row.
            let profile = template.duplicated()
            try requireAvailable(profile)
            return .init(profile: profile, referenceInstructions: "",
                mode: "dynamic", reason: "Created from the team's explicitly saved dynamic profile template.")
        }
        guard let routing = member.routing else { throw HanlinHostError.invalidArguments }
        var eligible: [UUID: (HanlinAgentProfile, HanlinAgentChildReference, Int)] = [:]
        var rejected: [UUID: String] = [:]
        let queryTerms = terms(query)
        for reference in routing.candidates {
            do {
                let profile = try saved(reference)
                let observed = try availability(profile)
                if let reason = observed.unavailabilityReason { rejected[reference.agentID] = reason; continue }
                guard Set(routing.requiredModelFeatures).isSubset(of: observed.modelFeatures) else {
                    rejected[reference.agentID] = "The host has not established every required model feature."; continue
                }
                let missing = routing.requiredCapabilities.first { required in
                    profile.exposure(for: required.reference, actionID: required.actionID) == .disabled
                        || !observed.declaredCapabilities.contains(where: { declared in
                            declared.reference.kind == required.reference.kind
                                && declared.reference.sourceID.lowercased() == required.reference.sourceID.lowercased()
                                && declared.reference.capabilityID == required.reference.capabilityID
                                && (required.reference.revision == nil || declared.reference.revision == required.reference.revision)
                                && declared.actionID == required.actionID
                        })
                }
                guard missing == nil else {
                    rejected[reference.agentID] = "A required capability is outside the profile scope or current host declarations."; continue
                }
                let description = ([profile.name, profile.summary, reference.role] + profile.roles
                    + profile.tools.filter { $0.exposure != .disabled }.map { $0.attachment.title }).joined(separator: " ")
                eligible[profile.id] = (profile, reference, terms(description).intersection(queryTerms).count)
            } catch { rejected[reference.agentID] = error.localizedDescription }
        }
        func selected(_ id: UUID, reason: String, fallback: Bool = false, ruleID: UUID? = nil) throws -> Selection {
            guard let value = eligible[id] else {
                throw HanlinAgentProfileError.invalid(rejected[id] ?? "The selected agent is not an allowed routing candidate.")
            }
            return .init(profile: value.0, referenceInstructions: value.1.instructions,
                mode: routing.mode.rawValue, reason: reason, fallback: fallback, ruleID: ruleID)
        }
        func explicitFallback(_ reason: String) throws -> Selection {
            guard let fallback = routing.fallbackAgentID else {
                throw HanlinAgentProfileError.invalid(reason + " Choose a candidate or configure an explicit fallback.")
            }
            if let rejection = rejected[fallback] {
                throw HanlinAgentProfileError.invalid(reason + " Fallback unavailable: " + rejection)
            }
            return try selected(fallback, reason: reason + " Used the explicitly configured fallback before any child admission.", fallback: true)
        }
        if let assignment {
            // A model-originated assignment cannot masquerade as a manual user choice
            // or silently override the configured automatic router.
            guard assignmentSource != .parent || routing.mode == .parentManaged else {
                throw HanlinAgentProfileError.invalid("The parent may assign only parent-managed members. Manual members require the user's selection; automatic members use their saved router.")
            }
            var choice = try selected(assignment, reason: "The " + assignmentSource.rawValue + " explicitly assigned this declared candidate.")
            choice.assignmentSource = assignmentSource.rawValue
            return choice
        }
        guard routing.mode == .automatic else {
            throw HanlinAgentProfileError.invalid("This routing mode requires an explicit per-member assignment.")
        }
        for rule in routing.rules where try rule.condition.evaluate(in: environment) {
            if eligible[rule.agentID] != nil {
                return try selected(rule.agentID, reason: "Matched saved routing rule: " + rule.title, ruleID: rule.id)
            }
            return try explicitFallback("The matching saved rule selected an unavailable candidate.")
        }
        if eligible.count == 1, let only = eligible.keys.first {
            return try selected(only, reason: "Only one declared candidate meets the current model and scope requirements.")
        }
        if let maximum = eligible.values.map({ $0.2 }).max(), maximum > 0 {
            let best = eligible.filter { $0.value.2 == maximum }
            if best.count == 1, let match = best.keys.first {
                return try selected(match, reason: "Unique description/capability term match after checking model features and scope (score \(maximum)).")
            }
        }
        return try explicitFallback("No unique eligible description match or saved routing rule selected a candidate.")
    }

    private static func terms(_ text: String) -> Set<String> {
        Set(text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
    }

    /// Keep every real receipt, including partial failures. Output selection is not a fabricated merge.
    public func receiptPayload(results: [HanlinAgentDelegationResult]) -> HanlinJSONValue {
        let outputIDs = Set(definition.effectiveOutputMemberIDs.compactMap { memberDelegationIDs[$0] })
        let outcomes = results.map { result -> HanlinJSONValue in
            .object(["memberID": memberDelegationIDs.first(where: { $0.value == result.delegationID })
                .map { .string($0.key.uuidString.lowercased()) } ?? .null, "result": result.receiptPayload])
        }
        return .object(["teamInvocationID": .string(id.uuidString.lowercased()),
            "teamID": .string(definition.id.uuidString.lowercased()), "teamRevision": .integer(Int64(definition.revision)),
            "title": .string(definition.title), "goal": .string(definition.goal),
            "routing": .array(routingDecisions.map { decision in
                .object(["memberID": .string(decision.memberID.uuidString.lowercased()),
                    "agentID": .string(decision.agentID.uuidString.lowercased()),
                    "agentRevision": .integer(Int64(decision.agentRevision)),
                    "model": .object(["provider": .string(decision.model.provider), "modelID": .string(decision.model.modelID)]),
                    "mode": .string(decision.mode), "reason": .string(decision.reason),
                    "assignmentSource": decision.assignmentSource.map(HanlinJSONValue.string) ?? .null,
                    "fallbackUsed": .bool(decision.fallbackUsed),
                    "matchedRuleID": decision.matchedRuleID.map { .string($0.uuidString.lowercased()) } ?? .null])
            }),
            "results": .array(outcomes),
            "outputs": .array(results.filter { outputIDs.contains($0.delegationID) }.map(\.receiptPayload)),
            "usage": Self.aggregateUsage(results)])
    }

    private static func aggregateUsage(_ results: [HanlinAgentDelegationResult]) -> HanlinJSONValue {
        func total(_ key: KeyPath<HanlinChatTokenUsage, Int?>) -> HanlinJSONValue {
            let values = results.compactMap { $0.usage?[keyPath: key] }
            var sum: Int64 = 0
            for value in values {
                let (next, overflow) = sum.addingReportingOverflow(Int64(value))
                guard !overflow else { return .object(["reportedTotal": .null, "overflow": .bool(true)]) }
                sum = next
            }
            return .object(["reportedTotal": values.isEmpty ? .null : .integer(sum),
                "receiptCount": .integer(Int64(values.count)), "complete": .bool(values.count == results.count)])
        }
        return .object(["inputTokens": total(\.inputTokens), "outputTokens": total(\.outputTokens),
            "totalTokens": total(\.totalTokens), "reasoningTokens": total(\.reasoningTokens),
            "cachedInputTokens": total(\.cachedInputTokens), "cacheWriteTokens": total(\.cacheWriteTokens)])
    }
}
