import Foundation
import HanlinAgentActivityCore
import Testing

struct MemoryVisibilityTests {
    @Test(arguments: ["save_memory", "retrieve_memory", "update_memory"])
    func routineMemoryRequiresBuiltInProvenance(name: String) {
        for kind in [AgentActivityKind.toolCall, .toolExecution] {
            var step = AgentActivityStep(externalID: "call:1", sequence: 1, kind: kind,
                presentationProfile: ToolPresentationProfileRegistry.resolve(toolName: name),
                title: name, subtitle: name, output: "private")
            for status in [AgentActivityStatus.running, .completed] {
                step.status = status
                #expect(!AgentActivityCompositionPolicy.isVisibleActivity(step))
                #expect(AgentActivityToolProjection.projectToolEntries(
                    from: AgentRun(groupID: UUID(), steps: [step])).isEmpty)
            }
            for status in [AgentActivityStatus.failed, .pending, .cancelled] {
                step.status = status
                #expect(AgentActivityCompositionPolicy.isVisibleActivity(step))
            }
            step.status = .completed
            step.errorDescription = "failed"
            #expect(AgentActivityCompositionPolicy.isVisibleActivity(step))
            step.errorDescription = nil
            step.presentationProfile?.identity = "mcp.fixture.\(name)"
            #expect(AgentActivityCompositionPolicy.isVisibleActivity(step))
            #expect(!AgentActivityToolProjection.projectToolEntries(
                from: AgentRun(groupID: UUID(), steps: [step])).isEmpty)
            step.presentationProfile = nil
            #expect(AgentActivityCompositionPolicy.isVisibleActivity(step))
        }
    }
}
