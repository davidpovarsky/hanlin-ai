import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing

@Suite struct HanlinAgentTeamContractTests {
    @Test
    func profileRoundTripRetainsVersionedTeamsAndOlderProfilesUseEmptyLibraries() throws {
        let ownerID = UUID(), researcherID = UUID(), reviewerID = UUID()
        let first = HanlinAgentTeamMember(title: "Research", roles: ["specialist", "researcher"],
            task: .template("Research ${/inputs/topic}"), agent: .init(agentID: researcherID, revision: 2))
        let review = HanlinAgentTeamMember(title: "Review", roles: ["reviewer"],
            task: .literal(.string("Review the completed research")), agent: .init(agentID: reviewerID),
            dependencies: [first.id])
        let team = HanlinAgentTeamDefinition(revision: 3, title: "Saved team", goal: "Produce a reviewed answer",
            members: [first, review], outputMemberIDs: [review.id])
        let profile = HanlinAgentProfile(id: ownerID, name: "Manager",
            model: .init(provider: "fixture", modelID: "manager"),
            roles: ["manager", "reviewer"], teams: [team])
        let data = try profile.exportedData()
        let reopened = try HanlinAgentProfile.imported(from: data)
        #expect(reopened == profile)
        var old = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        old.removeValue(forKey: "teams"); old.removeValue(forKey: "roles")
        let oldData = try JSONSerialization.data(withJSONObject: old)
        let legacy = try HanlinAgentProfile.imported(from: oldData)
        #expect(legacy.teams.isEmpty && legacy.roles.isEmpty)
        #expect(legacy.id == profile.id && legacy.model == profile.model)
    }

    @Test
    func duplicatedTeamRemapsAllInternalDependencyAndOutputReferences() throws {
        let owner = UUID()
        let first = HanlinAgentTeamMember(title: "First", task: .literal(.string("Inspect")),
            agent: .init(agentID: UUID()))
        let second = HanlinAgentTeamMember(title: "Second", task: .literal(.string("Review")),
            agent: .init(agentID: UUID()), dependencies: [first.id])
        let team = HanlinAgentTeamDefinition(revision: 7, title: "Original", goal: "A reviewed result",
            members: [first, second], outputMemberIDs: [second.id])
        let copy = team.duplicated(title: "Copy")
        try copy.validate(ownerAgentID: owner)
        #expect(copy.id != team.id && copy.revision == 1)
        #expect(copy.members[0].id != first.id && copy.members[1].id != second.id)
        #expect(copy.members[1].dependencies == [copy.members[0].id])
        #expect(copy.outputMemberIDs == [copy.members[1].id])
        #expect(copy.members.map(\.agent) == team.members.map(\.agent))
        var cyclic = team
        cyclic.members[0].dependencies = [second.id]
        do { try cyclic.validate(ownerAgentID: owner); Issue.record("A reusable graph cannot contain a cycle.") }
        catch {}
        var contradictory = team
        contradictory.scheduling = .sequential
        contradictory.members[0].dependencies = [second.id]
        do { try contradictory.validate(ownerAgentID: owner); Issue.record("Implicit sequential edges participate in cycle detection.") }
        catch {}
    }
}
