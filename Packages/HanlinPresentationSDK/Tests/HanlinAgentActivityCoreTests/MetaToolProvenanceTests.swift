import Foundation
import HanlinAgentActivityCore
import Testing

struct MetaToolProvenanceTests {
    private static let helperNames = ["load_skill", "read_skill_resource", "tool_search", "report_progress"]

    @Test(arguments: MetaToolProvenanceTests.helperNames)
    func externalToolRemainsVisibleAfterRestore(name: String) throws {
        var profile = ToolPresentationProfileRegistry.resolve(toolName: name)
        profile.identity = "mcp.1f832949-1637-4b42-90fd-4aba5908345d.\(name)"
        let output = "Task details\n### Instructions\nReview the agenda."
        let step = activity(name: name, profile: profile, output: output)
        let run = AgentRun(groupID: UUID(), steps: [step])

        let restored = try JSONDecoder().decode(AgentRun.self, from: JSONEncoder().encode(run))
        let restoredStep = try #require(restored.steps.first)
        #expect(!AgentActivityVisibilityPolicy.isInternalTool(name, profile: profile))
        #expect(AgentActivityCompositionPolicy.isVisibleActivity(step))
        #expect(AgentActivityCompositionPolicy.isVisibleActivity(restoredStep))
        let entry = try #require(AgentActivityToolProjection.projectToolEntries(from: restored).first)
        #expect(!entry.isMetaSkillOrDiscoveryTool)
        #expect(entry.output == output)
    }

    @Test(arguments: MetaToolProvenanceTests.helperNames)
    func originalHelperAndHistoricalAliasStayQuiet(name: String) throws {
        let profile = ToolPresentationProfileRegistry.resolve(toolName: name)
        let alias = " \(name.uppercased())\n"
        let original = activity(name: name, profile: profile, output: "Internal")
        let historical = activity(name: alias, profile: nil, output: "Internal")
        let stampedHistory = activity(name: alias, profile: profile, output: "Internal")
        let run = AgentRun(groupID: UUID(), steps: [original, historical, stampedHistory])
        let restored = try JSONDecoder().decode(AgentRun.self, from: JSONEncoder().encode(run))

        #expect(AgentActivityVisibilityPolicy.isInternalTool(name, profile: profile))
        for step in restored.steps {
            #expect(!AgentActivityCompositionPolicy.isVisibleActivity(step))
        }
    }

    private func activity(name: String, profile: ToolPresentationProfile?, output: String) -> AgentActivityStep {
        AgentActivityStep(externalID: "execution:helper:receipt", sequence: 1, kind: .toolExecution,
            presentationProfile: profile, title: name, subtitle: name, status: .completed, output: output)
    }
}
