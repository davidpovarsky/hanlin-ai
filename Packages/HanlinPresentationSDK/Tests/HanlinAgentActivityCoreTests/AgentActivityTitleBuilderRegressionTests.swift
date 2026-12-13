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


    @Test func legacyDecodedSearchDestinationsUseTheActualCompactDisplayProjection() throws {
        let first = "https://example.org/Mir?chapter=A%2FB#First"
        let second = "https://example.org/mir?chapter=a%2Fb#Second"
        let material = "[1] Original title\nSource URL: \(first)\nPrivate tool payload\n\n"
            + "## [2] Other title\n\nSource URL: \(second)\nSource URL: \(first)\n"
            + "Source URL: javascript:alert(1)\nSource URL: file:///tmp/private\n"
            + "Source URL: https://secret:password@example.org/private\nSource URL: https://search.local/placeholder"
        let envelopes = [
            "Search keywords: Mir ישיבה\n\nWeb materials: cite each supported sentence after its punctuation using [source](the exact Source URL):\n",
            "Search keywords: Mir ישיבה\n\narXiv papers: cite each supported sentence after its punctuation using [source](the exact Source URL):\n\n",
            "搜索关键词：历史\n\n网络资料：请在完整句子后的标点后用 [source](原始来源URL) 引用对应来源：\n\n",
            "搜索关键词：历史\n\narXiv 文献资料：请在完整句子后的标点后用 [source](原始来源URL) 引用对应来源：\n\n"
        ]
        for envelope in envelopes {
            let original = AgentActivityStep(externalID: "call:legacy", sequence: 1, kind: .webSearch,
                title: "Search", status: .completed, output: envelope + material)
            var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
            json.removeValue(forKey: "sourceItems")
            let decoded = try JSONDecoder().decode(AgentActivityStep.self,
                from: JSONSerialization.data(withJSONObject: json))
            #expect(decoded.sourceItems.isEmpty, "The original persisted older receipt has no structured links")
            let run = AgentRun(groupID: UUID(), steps: [decoded])
            let before = run
            let activity = try #require(AgentActivityComposer.compose(run).activities.first)
            let state = AgentActivityComposer.searchDisplayState(for: activity, in: run)
            guard case .sources(let sources) = state else {
                Issue.record("The compact search path must retain recognized legacy destinations")
                continue
            }
            #expect(sources.compactMap(\.url) == [first, second], "Exact case, escaping and fragments belong to the destination")
            #expect(sources.map(\.title) == ["example.org", "example.org"], "Raw material and internal instructions are not labels")
            #expect(state == AgentActivityComposer.searchDisplayState(for: activity, in: run), "Cold projection has stable source identity")
            #expect(activity.inputPreview == nil && activity.outputPreview == nil)
            #expect(run == before && run.steps[0].output == envelope + material)
        }
    }

    @Test func compactSearchPrefersStructuredSourcesAndNeverBorrowsAnotherCallsOutput() throws {
        let actual = AgentActivitySource(id: "real", title: "Verified source", url: "https://real.example/a")
        let step = AgentActivityStep(externalID: "call:structured", sequence: 1, kind: .webSearch,
            title: "Search", status: .completed, output: "Private provider payload", sourceItems: [actual])
        let other = AgentActivityStep(externalID: "call:other", sequence: 2, kind: .webSearch,
            title: "Search", status: .completed,
            output: "Search keywords: query\n\nWeb materials: cite each supported sentence after its punctuation using [source](the exact Source URL):\nSource URL: https://other.example/b")
        let run = AgentRun(groupID: UUID(), steps: [step, other])
        let activity = try #require(AgentActivityComposer.compose(run).activities.first { $0.id == "structured" })
        #expect(AgentActivityComposer.searchDisplayState(for: activity, in: run) == .sources([actual]))
        var missing = activity
        missing.sources = []
        #expect(AgentActivityComposer.searchDisplayState(for: missing, in: run) == .unavailable)
        #expect(AgentActivityComposer.searchDisplayState(for: missing, in: nil) == .unavailable)
        for invalidURL in ["https://secret:password@example.org/private", "file:///tmp/private",
                           "javascript:alert(1)", "https://search.local/placeholder"] {
            missing.sources = [.init(title: "Invalid structured source", url: invalidURL)]
            let state = AgentActivityComposer.searchDisplayState(for: missing, in: run)
            #expect(state == .unavailable)
            #expect(state.sourceItems.isEmpty, "The consumed search projection must not reintroduce rejected structured links")
        }
        #expect(AgentActivityComposer.SearchDisplayState.empty.sourceItems.isEmpty)
    }

    @Test func compactSearchDistinguishesExplicitEmptyFromUnavailableOrUnstructuredResults() throws {
        let envelope = "Search keywords: query\n\nWeb materials: cite each supported sentence after its punctuation using [source](the exact Source URL):\n"
        for material in ["No relevant information found.", "No relevant papers found.", "未找到相关信息。", "未找到相关文献。"] {
            let step = AgentActivityStep(externalID: "call:empty-search-result", sequence: 1, kind: .webSearch, title: "Search",
                status: .completed, output: envelope + material)
            let run = AgentRun(groupID: UUID(), steps: [step])
            let activity = try #require(AgentActivityComposer.compose(run).activities.first)
            #expect(AgentActivityComposer.searchDisplayState(for: activity, in: run) == .empty)
            var running = activity
            running.status = .running
            #expect(AgentActivityComposer.searchDisplayState(for: running, in: run) == .unavailable)
        }
        for output in [nil, "", "No results", "{\"count\":0,\"private\":\"payload\"}",
                       "Source URL: https://unrecognized.example/a", envelope,
                       envelope + "Real material whose source is unavailable."] as [String?] {
            let step = AgentActivityStep(externalID: "call:unavailable-search-result", sequence: 1, kind: .webSearch, title: "Search",
                status: .completed, output: output)
            let run = AgentRun(groupID: UUID(), steps: [step])
            let activity = try #require(AgentActivityComposer.compose(run).activities.first)
            #expect(AgentActivityComposer.searchDisplayState(for: activity, in: run) == .unavailable)
            #expect(activity.inputPreview == nil && activity.outputPreview == nil)
        }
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
