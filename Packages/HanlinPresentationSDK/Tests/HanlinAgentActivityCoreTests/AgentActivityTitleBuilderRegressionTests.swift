import Foundation
import Testing
import HanlinPresentationKit
import HanlinAgentActivityCore

@MainActor
@Suite("Original activity-title SDK regressions")
struct AgentActivityTitleBuilderRegressionTests {
    @Test func completedToolDoesNotReuseItsEarlierRunningSummary() {
        let stale = "Searching for the requested information"
        let step = AgentActivityStep(sequence: 0, kind: .webSearch,
            title: stale, subtitle: "search_online", userFacingSummary: stale,
            status: .completed)
        let title = AgentActivityTitleBuilder.title(for: [step], kind: .search,
            queries: ["weather"], status: .completed)
        #expect(title == ToolPresentationRegistry.presentation(for: "search_online").completedDescription)
        #expect(!title.contains("weather"), "The query belongs to the original details, not a repeated long title")
        #expect(step.userFacingSummary == stale, "Presentation must not rewrite persisted events")
        #expect(step.status == .completed)
    }

    @Test func failureCancellationAndConsentDoNotImplyLiveWorkOrSuccess() {
        for status in [AgentActivityStatus.failed, .cancelled, .pending] {
            let step = AgentActivityStep(sequence: 0, kind: .toolExecution,
                title: "Searching for the requested information", subtitle: "search_online",
                userFacingSummary: "Allowed once", status: status)
            let title = AgentActivityTitleBuilder.title(for: [step], kind: .search,
                queries: ["weather"], status: status)
            #expect(title == ToolPresentationRegistry.presentation(for: "search_online", profile: nil).title)
            #expect(title != "Allowed once")
        }
    }

    @Test func latestAttributedUpdateWinsRegardlessOfArrayOrder() {
        let first = AgentActivityStep(externalID: "call:one", sequence: 2, kind: .toolCall,
            title: "Searching", subtitle: "search_online", userFacingSummary: "Checking the first source",
            summarySource: .model)
        let latest = AgentActivityStep(externalID: "execution:one:execution", sequence: 7, kind: .toolExecution,
            title: "Searching", subtitle: "search_online", userFacingSummary: "Comparing the returned sources",
            summarySource: .applicationGenerated)
        #expect(AgentActivityTitleBuilder.title(for: [latest, first], kind: .search,
            queries: ["same query"], status: .running) == "Comparing the returned sources")
    }

    @Test func currentRoundSummaryChangesWithoutBorrowingAnotherRoundOrChild() {
        var run = AgentRun(groupID: UUID())
        let first = AgentActivityStep(externalID: "summary-1", sequence: 1, kind: .progress,
            title: "Checking the brief", userFacingSummary: "Checking the brief", summarySource: .model,
            status: .completed)
        run.steps = [first]
        run.transcriptItems = [.init(sequence: 1, kind: .progress, roundID: "round-1", activityStepID: first.id,
            status: .completed, text: first.userFacingSummary, visibilityAfterCompletion: .collapseIntoThinking)]
        #expect(AgentActivityTitleBuilder.activeTitle(for: run, activities: []) == "Checking the brief")
        run.pendingModelRequestID = "round-2"
        #expect(AgentActivityTitleBuilder.activeTitle(for: run, activities: []) == nil)
        let next = AgentActivityStep(externalID: "summary-2", sequence: 5, kind: .progress,
            title: "בודק את המקורות", userFacingSummary: "בודק את המקורות", summarySource: .providerReasoningSummary,
            status: .completed)
        run.steps.insert(next, at: 0)
        run.transcriptItems.append(.init(sequence: 5, kind: .progress, roundID: "round-2", activityStepID: next.id,
            status: .completed, text: next.userFacingSummary, visibilityAfterCompletion: .collapseIntoThinking))
        #expect(AgentActivityTitleBuilder.activeTitle(for: run, activities: []) == "בודק את המקורות")
        let childStep = AgentActivityStep(sequence: 99, kind: .progress,
            title: "A child-only summary", userFacingSummary: "A child-only summary", summarySource: .model)
        run.delegations = [.init(id: UUID(), parentRunID: run.id, parentToolCallID: nil,
            agentID: UUID(), agentRevision: 1, agentName: "Child", agentIcon: "person",
            providerID: "fixture", modelID: "fixture", role: "Fixture",
            run: .init(groupID: UUID(), steps: [childStep]))]
        #expect(AgentActivityTitleBuilder.activeTitle(for: run, activities: []) == "בודק את המקורות")
        run.finalAnswerStartedAt = Date()
        #expect(AgentActivityTitleBuilder.activeTitle(for: run, activities: []) == nil)
        run.status = .cancelled
        #expect(AgentActivityTitleBuilder.activeTitle(for: run, activities: []) == nil)
    }

    @Test func payloadPrivateReasoningConsentAndTransportCannotBecomeProgress() {
        for value in ["I need to analyze the user request", "{\"secret\":\"value\"}",
                      "Allowed once", "Sending request", "<think>private</think>"] {
            let step = AgentActivityStep(sequence: 1, kind: .progress, title: value,
                userFacingSummary: value, summarySource: .model)
            #expect(AgentActivityTitleBuilder.semanticSummary(for: step) == nil)
            #expect(!AgentActivityCompositionPolicy.isVisibleActivity(step))
        }
        let raw = AgentActivityStep(sequence: 2, kind: .reasoning, title: "Thinking",
            userFacingSummary: "A short string with no display provenance", output: "Private provider text")
        #expect(AgentActivityTitleBuilder.semanticSummary(for: raw) == nil)
        #expect(AgentActivityTitleBuilder.activeTitle(for: .init(groupID: UUID(), steps: [raw]), activities: []) == nil)
    }

    @Test func parallelHeaderUsesOnlyAnActuallyRunningAllowedOperation() {
        let active = AgentActivityStep(externalID: "execution:active:execution", sequence: 2, kind: .toolExecution,
            title: "Checking sources", subtitle: "search_online", userFacingSummary: "Checking sources",
            summarySource: .applicationGenerated)
        let ended = AgentActivityStep(externalID: "execution:ended:execution", sequence: 9, kind: .toolExecution,
            title: "Reading a file", subtitle: "read_file", userFacingSummary: "Reading a file",
            summarySource: .applicationGenerated, status: .completed)
        var run = AgentRun(groupID: UUID(), steps: [ended, active])
        #expect(AgentActivityTitleBuilder.activeTitle(for: run, activities: AgentActivityComposer.compose(run).activities)
            == "Checking sources")
        run.steps[1].status = .failed
        #expect(AgentActivityTitleBuilder.activeTitle(for: run, activities: AgentActivityComposer.compose(run).activities) == nil)
    }

    @Test func canonicalCallAssociationJoinsLifecycleWithoutQueryDeduplicationOrPayloadLeak() {
        let source = AgentActivitySource(title: "Original source", url: "https://example.org/article")
        let call = AgentActivityStep(externalID: "call:actual-call", sequence: 1, kind: .toolCall,
            title: "Searching", subtitle: "search_online", status: .completed,
            input: "{\"query\":\"same query\"}", queryItems: ["same query"])
        let result = AgentActivityStep(externalID: "provider-event-7", sequence: 2, kind: .webSearch,
            title: "Search result", subtitle: "search_online", status: .completed,
            output: "Internal tool instructions and raw output", queryItems: ["same query"], sourceItems: [source])
        let retry = AgentActivityStep(externalID: "call:retry-call", sequence: 3, kind: .webSearch,
            title: "Searching", subtitle: "search_online", status: .completed,
            queryItems: ["same query"], sourceItems: [source])
        let transcript = AgentTranscriptItem(sequence: 2, kind: .toolActivity, roundID: "round-1",
            callID: "actual-call", activityStepID: result.id, status: .completed,
            visibilityAfterCompletion: .collapseIntoThinking)
        let run = AgentRun(groupID: UUID(), steps: [result, retry, call], transcriptItems: [transcript])
        let before = run
        let activities = AgentActivityComposer.compose(run).activities
        #expect(activities.count == 2)
        #expect(activities[0].id == "actual-call")
        #expect(activities[0].kind == .search, "The later typed receipt identifies the original generic invocation")
        #expect(Set(activities[0].sourceStepIDs) == Set([call.id, result.id]))
        #expect(activities[0].sources == [source])
        #expect(activities[0].inputPreview == nil && activities[0].outputPreview == nil)
        #expect(activities[1].id == "retry-call")
        #expect(activities[1].sources == [source])
        #expect(run == before, "Display grouping must preserve the canonical events and provider payload")
    }

    @Test func domainGroupsRetainEveryOriginalDestinationAndRejectNonWebURLs() {
        let first = HanlinSourceReference(id: "a", title: "First", url: URL(string: "https://example.org/a"))
        let second = HanlinSourceReference(id: "b", title: "Second", url: URL(string: "https://example.org/b?x=1"))
        let other = HanlinSourceReference(id: "c", title: "Other", url: URL(string: "https://other.example/a"))
        let invalid = HanlinSourceReference(id: "d", title: "Local", url: URL(string: "file:///tmp/private"))
        let sources = [first, other, second, invalid]
        let groups = HanlinSourceDomainGroup.make(from: sources)
        #expect(groups.map(\.id) == ["example.org", "other.example"])
        #expect(groups[0].sources == [first, second])
        #expect(groups[1].sources == [other])
        #expect(groups.flatMap(\.sources).compactMap(\.url) == [first.url, second.url, other.url].compactMap { $0 })
        #expect(sources.count == 4)
    }
}
