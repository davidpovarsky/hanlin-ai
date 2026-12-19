import Foundation
import HanlinHostContracts
import SwiftData
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Original conversation projection")
struct HanlinConversationProjectionTests {
    private func container() throws -> ModelContainer {
        try ModelContainer(for: ChatRecords.self, ChatMessages.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    @Test
    func originalRichPayloadsAndFailureTextPersistInTheSameRows() throws {
        let container = try container()
        let context = container.mainContext
        let record = ChatRecords(name: "Projection fixture", type: "chat")
        let assistant = ChatMessages(role: "assistant", text: "", reasoning: "", record: record)
        context.insert(record)
        context.insert(assistant)
        let coordinator = AgentRunCoordinator(groupID: assistant.groupID, providerID: "fixture", modelID: "fixture")
        let projection = HanlinConversationStreamProjection(record: record, context: context,
            messages: [assistant], assistant: assistant, coordinator: coordinator)
        let event = EventItem(type: "calendar", title: "Original calendar result")
        let code = CodeBlock(codeType: "python", code: "1 + 1", output: "2")
        let source = Resource(icon: "link", title: "Original source", link: "https://example.org/source")
        projection.consume(StreamData(content: "Original answer", reasoning: "<think>Visible reasoning</think>",
            resources: [source], events: [event], code_info: [code]))
        try projection.finish()

        let verification = ModelContext(container)
        let id = assistant.id
        let stored = try #require(verification.fetch(
            FetchDescriptor<ChatMessages>(predicate: #Predicate { $0.id == id })).first)
        #expect(stored.text == "Original answer")
        #expect(stored.reasoning?.contains("Visible reasoning") == true)
        #expect(stored.reasoning?.contains("<think>") == false)
        #expect(stored.events?.first?.title == "Original calendar result")
        #expect(stored.codeBlockData?.first?.output == "2")
        #expect(stored.resources?.first?.link == source.link)

        struct FixtureFailure: LocalizedError {
            var errorDescription: String? { "Synthetic original failure" }
        }
        let failedAssistant = ChatMessages(role: "assistant", text: "", reasoning: "", record: record)
        context.insert(failedAssistant)
        let failingCoordinator = AgentRunCoordinator(groupID: failedAssistant.groupID,
            providerID: "fixture", modelID: "fixture")
        let failingProjection = HanlinConversationStreamProjection(record: record, context: context,
            messages: [assistant, failedAssistant], assistant: failedAssistant, coordinator: failingCoordinator)
        failingProjection.fail(FixtureFailure())
        let afterFailure = ModelContext(container)
        let failedID = failedAssistant.id
        let failed = try #require(afterFailure.fetch(
            FetchDescriptor<ChatMessages>(predicate: #Predicate { $0.id == failedID })).first)
        #expect(failed.role == "error")
        #expect(failed.text?.contains("Synthetic original failure") == true)
        #expect(failed.agentRun?.status == .failed)
    }

    @Test
    func staleRunLeaseCannotReleaseANewerUIOrHeadlessOwner() throws {
        let container = try container()
        let conversationID = UUID()
        let first = try HanlinConversationRunLease.acquire(container: container, conversationID: conversationID)
        #expect(throws: HanlinHostError.self) {
            try HanlinConversationRunLease.acquire(container: container, conversationID: conversationID)
        }
        first.release()
        let second = try HanlinConversationRunLease.acquire(container: container, conversationID: conversationID)
        defer { second.release() }
        first.release()
        #expect(throws: HanlinHostError.self) {
            try HanlinConversationRunLease.acquire(container: container, conversationID: conversationID)
        }
    }
}

@MainActor
@Suite("Exact conversation turn events")
struct HanlinConversationTurnEventsTests {
    @Test
    func speakingRequiresTheCurrentSuccessfulPersistedReply() {
        typealias Outcome = HanlinConversationTurnOutcome
        let reply = "תשובה 42 – Hello"
        #expect(Outcome.resolve(persistedReply: reply, status: "completed", stillCurrent: true) == .completed(text: reply))
        #expect(Outcome.resolve(persistedReply: reply, status: "completed", stillCurrent: false) == .cancelled)
        #expect(Outcome.resolve(persistedReply: reply, status: "cancelled", stillCurrent: true) == .cancelled)
        #expect(Outcome.resolve(persistedReply: nil, status: "completed", stillCurrent: true) == .failed)
        #expect(Outcome.resolve(persistedReply: "  ", status: "completed", stillCurrent: true) == .failed)
        #expect(Outcome.resolve(persistedReply: reply, status: "failed", stillCurrent: true) == .failed)
        #expect(Outcome.resolve(persistedReply: reply, status: nil, stillCurrent: true) == .failed)
    }

    @Test(arguments: [HanlinConversationTurnOutcome.completed(text: "Final reply"), .failed, .cancelled])
    func deliversOneTerminalForOnlyTheAdmittedGroup(outcome: HanlinConversationTurnOutcome) {
        let groupID = UUID()
        let otherGroupID = UUID()
        var events: [HanlinConversationTurnEvent] = []
        let turn = HanlinConversationTurnEvents { events.append($0) }

        #expect(turn.admittedGroupID == nil)
        #expect(!turn.finish(groupID: groupID, outcome: outcome))
        #expect(turn.admit(groupID: groupID))
        #expect(turn.admittedGroupID == groupID)
        #expect(!turn.admit(groupID: groupID))
        #expect(!turn.admit(groupID: otherGroupID))
        #expect(!turn.finish(groupID: otherGroupID, outcome: outcome))
        #expect(turn.finish(groupID: groupID, outcome: outcome))
        #expect(!turn.finish(groupID: groupID, outcome: .cancelled))
        #expect(!turn.admit(groupID: otherGroupID))
        #expect(events == [.admitted(groupID: groupID), .finished(groupID: groupID, outcome: outcome)])
    }

    @Test
    func invalidationSilencesBothAnUnadmittedAndAnAdmittedSubmission() {
        let groupID = UUID()
        var events: [HanlinConversationTurnEvent] = []
        let beforeAdmission = HanlinConversationTurnEvents { events.append($0) }
        beforeAdmission.invalidate()
        #expect(!beforeAdmission.admit(groupID: groupID))
        #expect(beforeAdmission.admittedGroupID == nil)
        #expect(events.isEmpty)

        let afterAdmission = HanlinConversationTurnEvents { events.append($0) }
        #expect(afterAdmission.admit(groupID: groupID))
        afterAdmission.invalidate()
        #expect(afterAdmission.admittedGroupID == groupID)
        #expect(!afterAdmission.finish(groupID: groupID, outcome: .completed(text: "Late reply")))
        #expect(events == [.admitted(groupID: groupID)])
    }

    @Test
    func synchronousReadbackAndReentrantTerminalObserveClosedState() {
        let groupID = UUID()
        var readback: UUID?
        var repeatedTerminal: Bool?
        var turn: HanlinConversationTurnEvents?
        let observation = HanlinConversationTurnEvents { event in
            switch event {
            case .admitted:
                readback = turn?.admittedGroupID
            case .finished:
                repeatedTerminal = turn?.finish(groupID: groupID, outcome: .failed)
            }
        }
        turn = observation

        #expect(observation.admit(groupID: groupID))
        #expect(readback == groupID)
        #expect(observation.finish(groupID: groupID, outcome: .cancelled))
        #expect(repeatedTerminal == false)
    }
}

@MainActor
struct HanlinLiveVoiceEventsTests {
    @Test func leaseRevocationAndApprovalFocusAreMutuallyExclusive() {
        var revoked = 0, focused = 0
        let group = UUID()
        for wantsFocus in [true, false] {
            let events = HanlinConversationTurnEvents(isLive: true) { _ in }
            events.onApprovalFocus = { focused += 1 }
            events.admit(groupID: group, revoke: { revoked += 1 })
            events.focusApproval(groupID: UUID())
            #expect(!events.cancelLive(groupID: UUID()))
            if wantsFocus { events.focusApproval(groupID: group) }
            #expect(events.cancelLive(groupID: group) == !wantsFocus)
            events.focusApproval(groupID: group)
            #expect(!events.cancelLive(groupID: group))
            #expect(!events.finish(groupID: group, outcome: .completed(text: "late")))
        }
        #expect(revoked == 1)
        #expect(focused == 1)
    }

    @Test func onlyTheCurrentLiveGroupMayPublishVisiblePartials() {
        let group = UUID()
        var seen: [String] = []
        let events = HanlinConversationTurnEvents(isLive: true, onPartial: { _, text in
            seen.append(text)
        }) { _ in }
        events.update(groupID: group, visibleReply: "before")
        events.admit(groupID: group)
        events.update(groupID: UUID(), visibleReply: "foreign")
        events.update(groupID: group, visibleReply: "visible")
        events.finish(groupID: group, outcome: .cancelled)
        events.update(groupID: group, visibleReply: "late")
        let detached = HanlinConversationTurnEvents(isLive: true, onPartial: { _, text in
            seen.append(text)
        }) { _ in }
        detached.admit(groupID: group)
        detached.invalidate()
        detached.update(groupID: group, visibleReply: "detached")
        #expect(seen == ["visible"])
    }
}

struct HanlinVoicePlacementTests {
    @Test func sheetAndInlineNeverMountTogetherAndOnlyForTheAdmittedRow() {
        let session = UUID(), token = UUID(), group = UUID(), row = UUID()
        var route = HanlinVoicePlacement(session: session, registration: token)
        route.minimize()
        #expect(route.mode == .sheet)
        route.admit(group: group, row: row)
        route.minimize()
        #expect(route.mode == .minimizing)
        #expect(!route.matches(session: session, registration: token, group: group, row: row, role: "assistant"))
        route.dismissed()
        #expect(route.mode != .sheet)
        #expect(route.matches(session: session, registration: token, group: group, row: row, role: "assistant"))
        #expect(!route.matches(session: UUID(), registration: token, group: group, row: row, role: "assistant"))
        #expect(!route.matches(session: session, registration: UUID(), group: group, row: row, role: "assistant"))
        #expect(!route.matches(session: session, registration: token, group: UUID(), row: row, role: "assistant"))
        #expect(!route.matches(session: session, registration: token, group: group, row: UUID(), role: "assistant"))
        route.admit(group: UUID(), row: UUID())
        #expect(!route.matches(session: session, registration: token, group: group, row: row, role: "assistant"))
        route.expand()
        route.dismissed()
        #expect(route.mode == .sheet)
    }

    @Test func failedAssistantRowKeepsControlsAndOnlySheetOwnsTheOrb() {
        let session = UUID(), token = UUID(), group = UUID(), row = UUID()
        var route = HanlinVoicePlacement(session: session, registration: token)
        route.admit(group: group, row: row)
        #expect(route.showsVoiceOrb(session: session, registration: token))
        #expect(!route.showsVoiceOrb(session: session, registration: UUID()))
        route.minimize()
        #expect(route.showsVoiceOrb(session: session, registration: token))
        route.dismissed()
        #expect(!route.showsVoiceOrb(session: session, registration: token))
        #expect(route.matches(session: session, registration: token, group: group, row: row, role: "error"))
        #expect(!route.matches(session: session, registration: token, group: group, row: UUID(), role: "error"))
        #expect(!route.matches(session: session, registration: token, group: group, row: row, role: "user"))
        route.expand()
        #expect(route.showsVoiceOrb(session: session, registration: token))
        route.end()
        #expect(!route.showsVoiceOrb(session: session, registration: token))
    }

    @Test func expandingVoiceDuringAnotherTextTurnOnlySuppressesTheCurrentRegistrationOrb() {
        let session = UUID(), token = UUID(), voiceGroup = UUID(), row = UUID()
        let textGroup = UUID()
        var route = HanlinVoicePlacement(session: session, registration: token)
        route.admit(group: voiceGroup, row: row)
        route.minimize()
        route.dismissed()
        #expect(!route.showsVoiceOrb(session: session, registration: token))
        #expect(!route.matches(session: session, registration: token, group: textGroup, row: row, role: "assistant"))
        route.expand()
        #expect(route.showsVoiceOrb(session: session, registration: token))
        #expect(route.group == voiceGroup && route.row == row)
        #expect(!route.showsVoiceOrb(session: session, registration: UUID()))
        #expect(!route.showsVoiceOrb(session: UUID(), registration: token))
    }

    @Test func lateDismissalAndDuplicateTerminalCannotReviveTheOwner() {
        let session = UUID(), token = UUID()
        var route = HanlinVoicePlacement(session: session, registration: token)
        route.admit(group: UUID(), row: UUID())
        route.minimize()
        let firstEnd = route.end()
        let secondEnd = route.end()
        #expect(firstEnd && !secondEnd)
        route.dismissed()
        route.admit(group: UUID(), row: UUID())
        route.expand()
        #expect(route.mode == .ended)
        #expect(route.group == nil && route.row == nil)
    }
}
