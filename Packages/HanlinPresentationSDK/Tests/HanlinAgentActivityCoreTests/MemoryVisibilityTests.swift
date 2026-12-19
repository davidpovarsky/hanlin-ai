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

    @Test
    func recallUsesExecutionIdentityAcrossPersistence() throws {
        let name = "retrieve_memory"
        let profile = ToolPresentationProfileRegistry.resolve(toolName: name)
        let presentation = ToolPresentationRegistry.presentation(for: name, profile: profile)
        #expect(presentation.activityKind == .sourceRead)
        var step = AgentActivityStep(externalID: "execution:1:execution", sequence: 1,
            kind: presentation.activityKind, presentationProfile: profile,
            title: presentation.title, subtitle: name, output: "private")

        for status in [AgentActivityStatus.running, .completed] {
            step.status = status
            let restored = try JSONDecoder().decode(AgentActivityStep.self, from: JSONEncoder().encode(step))
            for recall in [step, restored] {
                let run = AgentRun(groupID: UUID(), steps: [recall])
                #expect(AgentActivityComposer.compose(run).activities.isEmpty)
                #expect(AgentActivityToolProjection.projectToolEntries(from: run).isEmpty)
            }
        }

        for status in [AgentActivityStatus.pending, .failed, .cancelled] {
            step.status = status
            #expect(AgentActivityCompositionPolicy.isVisibleActivity(step))
        }
        step.status = .completed
        step.errorDescription = "failed"
        #expect(AgentActivityCompositionPolicy.isVisibleActivity(step))
        step.errorDescription = nil
        step.presentationProfile?.identity = "mcp.fixture.retrieve_memory"
        let external = AgentRun(groupID: UUID(), steps: [step])
        #expect(!AgentActivityComposer.compose(external).activities.isEmpty)
        #expect(!AgentActivityToolProjection.projectToolEntries(from: external).isEmpty)
        step.presentationProfile = profile
        step.presentationProfile?.canonicalExecutionPresentation = nil
        #expect(AgentActivityCompositionPolicy.isVisibleActivity(step))
        step.presentationProfile = profile
        step.externalID = "source:1"
        #expect(AgentActivityCompositionPolicy.isVisibleActivity(step))
    }
}
