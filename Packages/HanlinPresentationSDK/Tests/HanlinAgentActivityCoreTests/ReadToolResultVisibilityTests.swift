import Foundation
import HanlinAgentActivityCore
import Testing

struct ReadToolResultVisibilityTests {
    private let name = "read_tool_result"

    private func receipt(_ status: AgentActivityStatus) -> AgentRun {
        var profile = ToolPresentationProfileRegistry.resolve(toolName: name)
        profile.identity = "hanlin.meta.read_tool_result"
        let call = AgentActivityStep(externalID: "call:c", sequence: 1, kind: .toolCall,
            presentationProfile: profile, title: name, subtitle: name, userFacingSummary: "private args",
            status: .completed, input: "private args")
        let execution = AgentActivityStep(externalID: "execution:c:execution", sequence: 2,
            kind: .sourceRead, presentationProfile: profile, title: name, subtitle: name,
            userFacingSummary: "private ref", status: status, input: "private args",
            output: "private slice", queryItems: ["private query"],
            errorDescription: status == .failed ? "private ref" : nil)
        return AgentRun(groupID: UUID(), steps: [call, execution])
    }

    @Test
    func liveAndNestedHistory() throws {
        for status in [AgentActivityStatus.running, .completed, .failed] {
            let child = receipt(status)
            var parent = AgentRun(groupID: UUID())
            parent.applyDelegation(AgentDelegationActivity(id: UUID(), parentRunID: parent.id,
                parentToolCallID: "parent", agentID: UUID(), agentRevision: 1, agentName: "child",
                agentIcon: "doc", providerID: "p", modelID: "m", role: "worker", run: child))
            let restored = try JSONDecoder().decode(AgentRun.self, from: JSONEncoder().encode(parent))
            for run in [child, try #require(restored.delegations.first?.run)] {
                let rows = AgentActivityComposer.compose(run).activities
                let entries = AgentActivityToolProjection.projectToolEntries(from: run)
                #expect(entries == AgentActivityToolProjection.projectToolEntries(from: run, callID: "c"))
                #expect(run.steps.last?.output == "private slice")
                if status != .failed {
                    #expect(rows.isEmpty)
                    #expect(entries.isEmpty)
                    continue
                }
                #expect(rows.count == 1)
                #expect(entries.count == 1)
                let row = try #require(rows.first)
                let entry = try #require(entries.first)
                #expect(row.status == .failed && entry.status == .failed)
                #expect(row.inputPreview == nil && row.outputPreview == nil && row.queries.isEmpty)
                #expect(row.errorDescription == entry.output)
                #expect(!entry.output.isEmpty && !entry.isMetaSkillOrDiscoveryTool)
                #expect(!entry.formattedBlock(includeHeader: true).contains("private"))
                #expect(entry.embeddedResultPayload == nil)
            }
        }
    }

    @Test
    func approvalAndFailureShareOneRow() {
        var run = receipt(.failed)
        run.approvals = [AgentToolApproval(id: "a", canonicalRunID: run.id, callID: "c",
            toolName: name, reviewText: "Review", disposition: .awaiting)]
        #expect(AgentActivityComposer.compose(run).activities.map(\.status) == [.failed])
        run.steps.removeLast()
        #expect(AgentActivityComposer.compose(run).activities.map(\.status) == [.pending])
        #expect(run.approvals.first?.disposition == .awaiting)
    }

    @Test
    func markerRequiresExactName() {
        let run = receipt(.completed)
        var renamed = run.steps[0]
        renamed.subtitle = "READ_TOOL_RESULT"
        #expect(AgentActivityCompositionPolicy.isVisibleActivity(renamed))
        #expect(!AgentActivityVisibilityPolicy.isInternalTool("READ_TOOL_RESULT", profile: renamed.presentationProfile))
    }

    @Test(arguments: ["read_tool_result", "READ_TOOL_RESULT", "  READ_TOOL_RESULT\n", " read_tool_result "])
    func restoredAliasPreservesHistoricalBoundary(alias: String) throws {
        var run = receipt(.completed)
        run.steps[1].kind = .toolExecution
        let profiles: [ToolPresentationProfile?] = [
            nil, ToolPresentationProfileRegistry.resolve(toolName: alias),
            ToolPresentationProfileRegistry.resolve(toolName: name)
        ]
        for profile in profiles {
            for index in run.steps.indices {
                run.steps[index].subtitle = alias
                run.steps[index].presentationProfile = profile
            }
            let restored = try JSONDecoder().decode(AgentRun.self, from: JSONEncoder().encode(run))
            #expect(AgentActivityComposer.compose(restored).activities.isEmpty)
            #expect(AgentActivityToolProjection.projectToolEntries(from: restored).isEmpty)
            #expect(restored.steps.last?.presentationProfile?.identity == profile?.identity)
            #expect(restored.steps.last?.output == "private slice")
        }
        let identity = "mcp.\(UUID().uuidString).\(alias)"
        for index in run.steps.indices {
            run.steps[index].presentationProfile?.identity = identity
        }
        let restored = try JSONDecoder().decode(AgentRun.self, from: JSONEncoder().encode(run))
        #expect(AgentActivityComposer.compose(restored).activities.count == 1)
        let entry = try #require(AgentActivityToolProjection.projectToolEntries(from: restored).first)
        #expect(!entry.isMetaSkillOrDiscoveryTool)
        #expect(entry.output == "private slice")
    }
}
