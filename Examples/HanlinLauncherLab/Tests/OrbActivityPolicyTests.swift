import Foundation
import Testing
import HanlinAgentActivityCore
import HanlinAgentActivityUI
import HanlinChatUI
@testable import HanlinLauncherLab

@Suite("Canonical semantic Orb activity policy")
@MainActor
struct OrbActivityPolicyTests {
    private func phase(_ run: AgentRun, header: AgentActivityHeaderPhase = .working,
                       pending: String? = nil) -> HanlinOrbPhase? {
        HanlinOrbActivityPolicy.resolve(run: run, activities: AgentActivityComposer.compose(run).activities,
            headerPhase: header, pendingApprovalCallID: pending)
    }

    @Test func allNineExplicitCurrentRoundReceipts() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        #expect(phase(run) == .breathing)
        for expected in HanlinOrbPhase.allCases {
            LabActivityReceipts.progress("Local typed fixture: " + String(describing: expected),
                family: HanlinOrbActivityPolicy.semanticFamily(for: expected), in: &run)
            #expect(phase(run) == expected)
        }
        run.pendingModelRequestID = "next-round"
        #expect(phase(run) == .breathing, "Do not inherit a prior model round")
    }

    @Test func realProjectedToolFamiliesAndLifecycle() {
        let expected: [(LabDemoTool, HanlinOrbPhase)] = [
            (.search, .scanning), (.file, .gathering), (.terminal, .solving),
            (.audio, .listening), (.draft, .drafting), (.image, .shaping)
        ]
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        for (tool, value) in expected {
            LabActivityReceipts.start(tool, in: &run)
            #expect(phase(run) == value)
            LabActivityReceipts.complete(tool, in: &run)
            #expect(phase(run) == .breathing)
        }
        LabActivityReceipts.answerStarted(in: &run)
        #expect(phase(run, header: .history) == nil)
        LabActivityReceipts.finish(.completed, in: &run)
        #expect(phase(run) == nil)
    }

    @Test func parallelCallsAndChildRunDoNotDoubleCount() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        LabActivityReceipts.start(.search, in: &run)
        LabActivityReceipts.start(.terminal, in: &run)
        #expect(phase(run) == .braiding)
        LabActivityReceipts.complete(.terminal, in: &run)
        #expect(phase(run) == .scanning)
        LabActivityReceipts.complete(.search, in: &run)
        LabActivityReceipts.delegate(in: &run)
        #expect(phase(run) == .linking)
        LabActivityReceipts.completeDelegate(in: &run)
        #expect(phase(run) == .breathing)
    }

    @Test func approvalAndTerminalStatesDoNotAnimate() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        LabActivityReceipts.requestApproval(in: &run)
        #expect(phase(run, header: .awaitingApproval) == nil)
        let receipt = run.approvals[0]
        #expect(phase(run, pending: receipt.callID) == .breathing)
        #expect(LabActivityReceipts.answerApproval(receipt.id, allow: false, in: &run))
        #expect(phase(run) == .breathing)
        LabActivityReceipts.finish(.cancelled, in: &run)
        #expect(phase(run) == nil)
    }

    @Test func toolbarSharesAllNineCanonicalPhasesAndRetires() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        func toolbar(_ active: Bool = true) -> HanlinOrbPhase? {
            HanlinOrbActivityPolicy.toolbarPhase(for: .init(run: run, isActive: active))
        }
        #expect(toolbar() == .breathing)
        for value in HanlinOrbPhase.allCases {
            LabActivityReceipts.progress("Local fixture", family: HanlinOrbActivityPolicy.semanticFamily(for: value), in: &run)
            #expect(toolbar() == value)
        }
        #expect(toolbar(false) == nil)
        LabActivityReceipts.answerStarted(in: &run)
        #expect(toolbar() == nil)
        LabActivityReceipts.finish(.completed, in: &run)
        #expect(toolbar() == nil)
    }

    @Test func toolbarUsesRealToolReceiptsAndDoesNotAnimateApprovalOnly() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        func toolbar() -> HanlinOrbPhase? {
            HanlinOrbActivityPolicy.toolbarPhase(for: .init(run: run, isActive: true))
        }
        LabActivityReceipts.start(.search, in: &run)
        #expect(toolbar() == .scanning)
        LabActivityReceipts.start(.terminal, in: &run)
        #expect(toolbar() == .braiding)
        LabActivityReceipts.complete(.search, in: &run)
        #expect(toolbar() == .solving)
        LabActivityReceipts.complete(.terminal, in: &run)
        LabActivityReceipts.requestApproval(in: &run)
        #expect(toolbar() == nil)
        LabActivityReceipts.finish(.cancelled, in: &run)
        #expect(toolbar() == nil)
    }

    @Test func titlesAndRawOutputAreNotPhaseHints() {
        var run = LabActivityReceipts.begin(groupID: UUID(), startedAt: .now)
        LabActivityReceipts.progress("Searching the web then listening to audio", in: &run)
        #expect(phase(run) == .breathing)
        LabActivityReceipts.start(.terminal, in: &run)
        run.steps[run.steps.count - 1].title = "Searching the web"
        run.steps[run.steps.count - 1].output = "audio-processing"
        #expect(phase(run) == .solving)
    }
}
