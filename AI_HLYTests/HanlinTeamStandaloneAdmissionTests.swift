import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Saved team original standalone admission")
struct HanlinTeamStandaloneAdmissionTests {
    private func fixture() -> (parent: HanlinAgentProfile, child: HanlinAgentProfile, team: HanlinAgentTeamDefinition) {
        var parent = HanlinAgentProfile(name: "Parent", model: .init(provider: "fixture", modelID: "parent"))
        let child = HanlinAgentProfile(name: "Candidate", model: .init(provider: "fixture", modelID: "child"))
        let member = HanlinAgentTeamMember(title: "Research", task: .literal(.string("Inspect the supplied input.")),
            routing: .init(mode: .manual, candidates: [.init(agentID: child.id, revision: child.revision)]))
        let team = HanlinAgentTeamDefinition(title: "Review team", goal: "Produce a reviewed answer.",
            inputSchema: .object(["type": .string("object"), "properties": .object([
                "subject": .object(["type": .string("string")])]),
                "required": .array([.string("subject")])]), members: [member])
        parent.teams = [team]
        return (parent, child, team)
    }

    @Test func originalWorkflowAdmissionPreservesItsWireAndDefaultAssignmentSource() throws {
        let command = HanlinAgentWorkflowCommand(operation: .run, workflowID: UUID(),
            inputs: .object(["value": .integer(3)]), expectedRevision: 2)
        let standalone = HanlinStandaloneAgentHostCommand.workflow(command)
        #expect(standalone.toolAlias == HanlinAgentWorkflowTools.managementName)
        #expect(standalone.teamAssignmentSource == .parent)
        #expect(try standalone.arguments() == HanlinAgentWorkflowTools.json(command))
    }

    @Test func userTeamSelectionIsTypedOutsideModelArguments() throws {
        let value = fixture(), member = try #require(value.team.members.first)
        let command = HanlinStandaloneAgentHostCommand.team(id: value.team.id, revision: value.team.revision,
            inputs: .object(["subject": .string("native APIs")]), assignments: [member.id: value.child.id])
        try command.validate(profile: value.parent)
        #expect(command.toolAlias == HanlinAgentAssistantToolExports.delegationName)
        #expect(command.teamAssignmentSource == .user)
        guard case .object(let wire) = try command.arguments() else { Issue.record("Missing original tool request"); return }
        #expect(wire["team_id"] == .string(value.team.id.uuidString.lowercased()))
        #expect(wire["expected_revision"] == .integer(Int64(value.team.revision)))
        #expect(wire["assignment_source"] == nil)
        #expect(wire["teamAssignmentSource"] == nil)
        #expect(wire["assignments"] == .array([.object([
            "member_id": .string(member.id.uuidString.lowercased()),
            "agent_id": .string(value.child.id.uuidString.lowercased())])]))
    }

    @Test func staleRevisionAndUnknownMemberOrCandidateRejectBeforeHostAdmission() throws {
        let value = fixture(), member = try #require(value.team.members.first)
        let inputs = HanlinJSONValue.object(["subject": .string("current input")])
        #expect(throws: HanlinHostError.staleContext) {
            try HanlinStandaloneAgentHostCommand.team(id: value.team.id, revision: value.team.revision + 1,
                inputs: inputs, assignments: [member.id: value.child.id]).validate(profile: value.parent)
        }
        for assignments in [[UUID(): value.child.id], [member.id: UUID()]] {
            #expect(throws: HanlinHostError.invalidArguments) {
                try HanlinStandaloneAgentHostCommand.team(id: value.team.id, revision: value.team.revision,
                    inputs: inputs, assignments: assignments).validate(profile: value.parent)
            }
        }
    }

    @Test func originalSchemaCompilerRejectsWrongTeamInputs() throws {
        let value = fixture()
        #expect(throws: (any Error).self) {
            try HanlinStandaloneAgentHostCommand.team(id: value.team.id, revision: value.team.revision,
                inputs: .object(["subject": .integer(3)]), assignments: [:]).validate(profile: value.parent)
        }
    }

    @Test func independentlyCreatedChildSessionDoesNotInheritUsersManualAssignment() throws {
        let value = fixture()
        let userParent = AssistantCapabilitySession(isTemporaryChat: true, agentProfile: value.parent,
            availableAgentProfiles: [value.parent, value.child], teamAssignmentSource: .user)
        let child = AssistantCapabilitySession(isTemporaryChat: true, agentProfile: value.child,
            availableAgentProfiles: [value.parent, value.child], agentAncestorIDs: [value.parent.id])
        #expect(userParent.teamAssignmentSource == .user)
        #expect(child.teamAssignmentSource == .parent)
        #expect(AssistantCapabilitySession(isTemporaryChat: true).teamAssignmentSource == .parent)
    }

    @Test func coreRouterAcceptsUserChoiceAndRejectsIdenticalModelArguments() throws {
        let value = fixture(), member = try #require(value.team.members.first)
        let inputs = HanlinJSONValue.object(["subject": .string("comparison")])
        let availability: @MainActor (HanlinAgentProfile) throws -> HanlinAgentRoutingAvailability = { _ in
            .init(modelFeatures: [.text], declaredCapabilities: [])
        }
        #expect(throws: (any Error).self) {
            _ = try HanlinAgentTeamInvocation(definition: value.team, parentProfile: value.parent,
                availableProfiles: [value.parent, value.child], inputs: inputs,
                assignments: [member.id: value.child.id], assignmentSource: .parent, availability: availability)
        }
        let request = try HanlinAgentTeamInvocation(definition: value.team, parentProfile: value.parent,
            availableProfiles: [value.parent, value.child], inputs: inputs,
            assignments: [member.id: value.child.id], assignmentSource: .user, availability: availability)
        #expect(request.requests.count == 1)
        #expect(request.routingDecisions.first?.agentID == value.child.id)
        #expect(request.routingDecisions.first?.assignmentSource == "user")
        // This test prepares the original request only; it does not claim any model ran.
    }

    @Test(arguments: [false, true])
    func recordedTeamWorkspaceLinksKeepCanonicalRootAndNestedParentIdentities(nestedParent: Bool) throws {
        let value = fixture(), member = try #require(value.team.members.first)
        let rootID = UUID(), parentConversationID = nestedParent ? UUID() : rootID
        let invocationID = UUID(), parentRunID = UUID(), childRunID = UUID(), childConversationID = UUID()
        let unissuedRunID = UUID()
        let entry = HanlinTeamRunHistory(id: rootID.uuidString + "/" + invocationID.uuidString,
            invocationID: invocationID, conversationID: rootID, parentRunID: parentRunID,
            parentConversationID: parentConversationID, rowID: nil, profile: value.parent, definition: value.team,
            members: [
                .init(id: childRunID, memberID: member.id, conversationID: childConversationID, profile: value.child, entries: []),
                .init(id: unissuedRunID, memberID: member.id, conversationID: UUID(), profile: value.child, entries: [])
            ], updatedAt: nil)
        let parent = HanlinAgentWorkspaceRun(id: parentRunID, conversationID: parentConversationID,
            profileID: value.parent.id, profileName: value.parent.name, rowID: nil, isDelegated: nestedParent)
        let child = HanlinAgentWorkspaceRun(id: childRunID, conversationID: childConversationID,
            profileID: value.child.id, profileName: value.child.name, rowID: nil, isDelegated: true)
        let other = HanlinAgentWorkspaceRun(id: UUID(), conversationID: UUID(),
            profileID: value.child.id, profileName: "Other team", rowID: nil, isDelegated: true)
        let invocationCollision = HanlinAgentWorkspaceRun(id: invocationID, conversationID: rootID,
            profileID: value.parent.id, profileName: "Invocation is not a run", rowID: nil, isDelegated: false)
        let memberCollision = HanlinAgentWorkspaceRun(id: member.id, conversationID: childConversationID,
            profileID: value.child.id, profileName: "Definition member is not a run", rowID: nil, isDelegated: true)
        let changedChild = HanlinAgentWorkspaceRun(id: childRunID, conversationID: UUID(),
            profileID: value.child.id, profileName: value.child.name, rowID: nil, isDelegated: true)
        let changedParent = HanlinAgentWorkspaceRun(id: parentRunID, conversationID: parentConversationID,
            profileID: UUID(), profileName: value.parent.name, rowID: nil, isDelegated: nestedParent)
        let choices = HanlinTeamHistoryProjection.workspaceRuns(for: entry,
            from: [other, child, invocationCollision, memberCollision, parent, changedChild, changedParent])
        #expect(choices == [child, parent])
        #expect(!choices.contains { $0.id == unissuedRunID })
        #expect(entry.conversationID == rootID)
        #expect(choices.last?.conversationID == parentConversationID)
        #expect(HanlinTeamHistoryProjection.workspaceRuns(for: entry, from: []).isEmpty)
        // Display correlation only: the original browser must still issue and
        // revalidate workspace authority before reading or changing any artifact.
    }
}
