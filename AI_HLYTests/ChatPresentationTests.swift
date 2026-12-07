import CryptoKit
import SwiftData
import SwiftUI
import Testing
import UIKit
import SwiftStreamingMarkdown
@testable import AI_Hanlin

@MainActor
@Suite("Original chat presentation", .serialized)
struct ChatPresentationTests {
    @Test func searchInstructionsStayOutOfHistoryAndExpandedActivity() throws {
        let material = "[1] Mir\nSource URL: https://example.org/mir"
        let raw = "Search keywords: Mir ישיבה\n\nWeb materials: cite each supported sentence after its punctuation using [source](the exact Source URL):\n" + material
        let search = ChatMessages(id: UUID(), role: "search", text: raw)
        let preview = String(raw.replacingOccurrences(of: "\n", with: " ").prefix(80))
        let record = ChatRecords(name: "History", type: "chat", description: preview, messages: [search])
        #expect(HanlinConversationHistory.preview(for: record) == "Mir ישיבה")
        #expect(HanlinConversationHistory.searchText(for: search) == "Mir ישיבה\n" + material)
        #expect(AgentActivityComposer.searchDisplayOutput(raw, showsSources: true).isEmpty)
        #expect(AgentActivityComposer.searchDisplayOutput(raw, showsSources: false) == "Mir ישיבה\n\n" + material)
        #expect(search.text == raw && record.infoDescription == preview)
        search.role = "user"
        #expect(HanlinConversationHistory.preview(for: record) == preview)
        #expect(HanlinConversationHistory.searchText(for: search) == raw)
        let plain = "Search keywords: my notes\n\nWeb materials: my own text"
        #expect(AgentActivityComposer.searchDisplayOutput(plain, showsSources: true) == plain)
        let chinese = "搜索关键词：历史\n\narXiv 文献资料：请在完整句子后的标点后用 [source](原始来源URL) 引用对应来源：\n\n" + material
        #expect(AgentActivityComposer.searchDisplayParts(chinese)?.material == material)
    }

    @Test func permissionReceiptDoesNotClaimExecutionOrBecomeItsTitle() throws {
        let call = AgentToolCall.parse(id: "consented-call", name: "execute_local_python_code",
            argumentsJSON: #"{"source":"print(42)"}"#,
            presentationProfile: ExecuteLocalPythonTool().catalogEntry.presentationProfile)
        var accumulator = AgentEventAccumulator(run: AgentRun(groupID: UUID()))
        accumulator.apply(.toolCallStarted(call))
        accumulator.apply(.toolCallCompleted(call))
        accumulator.apply(.toolApprovalChanged(AgentToolApproval(id: "request", canonicalRunID: nil,
            callID: call.id, toolName: call.name, reviewText: call.sanitizedArgumentsJSON, disposition: .allowedOnce)))
        let waiting = try #require(AgentActivityComposer.compose(accumulator.run).activities.first { $0.id == call.id })
        #expect(waiting.status == .pending)
        #expect(waiting.title != String(localized: "Allowed once"))
        accumulator.apply(.toolExecutionStarted(AgentToolExecution(id: call.id + ":execution", callID: call.id,
            name: call.name, startedAt: .now)))
        accumulator.apply(.toolExecutionFailed(id: call.id + ":execution", error: AgentSafeError(message: "runtime failure")))
        let failed = try #require(AgentActivityComposer.compose(accumulator.run).activities.first { $0.id == call.id })
        #expect(failed.status == .failed)
        #expect(failed.errorDescription == "runtime failure")
    }

    @Test func answerDeltasDoNotDuplicateReasoningOrEncodeEveryRunSnapshot() throws {
        let message = ChatMessages(id: UUID(), role: "assistant", text: "", reasoning: "Approved summary")
        let time = Date(timeIntervalSinceReferenceDate: 100)
        var run = AgentRun(groupID: UUID(), startedAt: time, transcriptItems: [
            AgentTranscriptItem(sequence: 0, kind: .assistantText, text: "First",
                visibilityAfterCompletion: .remainInChat)
        ])
        var projection = ClassicChatAgentProjection(runID: run.id)
        var state = "", description = ""
        _ = projection.applyStreamChunk(StreamData(), agentRun: run, to: message,
            operationalState: &state, operationalDescription: &description, checkpointDate: time)
        let checkpoint = message.agentRunJSON
        run.transcriptItems[0].text = "First שלום 👋🏽"
        _ = projection.applyStreamChunk(StreamData(content: " שלום 👋🏽", reasoning: "Approved summary"),
            agentRun: run, to: message, operationalState: &state, operationalDescription: &description,
            checkpointDate: time.addingTimeInterval(0.1))
        #expect(message.reasoning == "Approved summary")
        #expect(message.agentRunJSON == checkpoint)
        _ = projection.applyStreamChunk(StreamData(), agentRun: run, to: message,
            operationalState: &state, operationalDescription: &description,
            checkpointDate: time.addingTimeInterval(0.5))
        #expect(message.agentRun?.transcriptItems.first?.text == "First שלום 👋🏽")
        run.transcriptItems[0].text = "First שלום 👋🏽 final tail"
        run.status = .completed
        run.completedAt = time.addingTimeInterval(0.6)
        var seen = Set<String>()
        ClassicChatAgentProjection.syncAgentRunProjection(run, into: message, seenToolCallKeys: &seen)
        #expect(message.agentRun?.transcriptItems.first?.text == "First שלום 👋🏽 final tail")
        #expect(message.agentRun?.status == .completed)
    }

    @Test func parallelCallsWithSameToolAndArgumentsKeepTheirOwnIdentity() {
        let time = Date()
        let steps = [
            AgentActivityStep(externalID: "call:first", sequence: 0, kind: .toolCall, title: "Search", subtitle: "search", startedAt: time, input: "same"),
            AgentActivityStep(externalID: "call:second", sequence: 1, kind: .toolCall, title: "Search", subtitle: "search", startedAt: time, input: "same"),
            AgentActivityStep(externalID: "first:execution", sequence: 2, kind: .toolExecution, title: "Search", subtitle: "search", status: .completed, startedAt: time, input: "same", output: "first result"),
            AgentActivityStep(externalID: "second:execution", sequence: 3, kind: .toolExecution, title: "Search", subtitle: "search", status: .failed, startedAt: time, input: "same", errorDescription: "second failed")
        ]
        let timeline = AgentActivityComposer.compose(AgentRun(groupID: UUID(), steps: steps))
        #expect(timeline.activities.count == 2)
        #expect(Set(timeline.activities.map(\.id)) == ["first", "second"])
        #expect(timeline.activities.first(where: { $0.id == "first" })?.outputPreview == "first result")
        #expect(timeline.activities.first(where: { $0.id == "second" })?.errorDescription == "second failed")
    }

    @Test func actualCodeToolLifecycleKeepsOneRowPerCallAndRetainsItsFailureAfterRunCompletion() throws {
        var accumulator = AgentEventAccumulator(run: AgentRun(groupID: UUID()))
        let profile = ExecuteLocalPythonTool().catalogEntry.presentationProfile
        for (id, failed) in [("provider:execution", true), ("recovery", false)] {
            let call = AgentToolCall.parse(id: id, name: "execute_local_python_code",
                argumentsJSON: #"{"source":"print('same')"}"#, presentationProfile: profile)
            accumulator.apply(.toolCallStarted(call))
            accumulator.apply(.toolCallCompleted(call))
            accumulator.apply(.toolExecutionStarted(AgentToolExecution(id: id + ":execution", callID: id,
                name: call.name, startedAt: .now)))
            accumulator.apply(.toolExecutionCompleted(id: id + ":execution", result: AgentToolResult(
                modelText: failed ? "Invalid arguments: unexpected" : "ui-tool-ok", userText: failed ? "Invalid arguments: unexpected" : "ui-tool-ok",
                richResultBlocks: [], hasLegacyPresentationPayload: false, isError: failed,
                semanticOutcome: failed ? .invalidArguments : .succeeded, duration: 0.01)))
        }
        accumulator.apply(.answerSegmentStarted(AgentItemMetadata(id: "answer", title: "Answer", startedAt: .now)))
        accumulator.apply(.answerSegmentDelta(id: "answer", text: "The first tool failed; recovery succeeded."))
        accumulator.apply(.answerSegmentEnded(id: "answer", disposition: .final))
        accumulator.apply(.runCompleted)
        let run = accumulator.run
        let calls = AgentActivityComposer.compose(run).activities.filter { $0.id == "provider:execution" || $0.id == "recovery" }
        #expect(calls.count == 2)
        #expect(calls.first(where: { $0.id == "provider:execution" })?.status == .failed)
        #expect(calls.first(where: { $0.id == "provider:execution" })?.errorDescription?.contains("unexpected") == true)
        #expect(calls.first(where: { $0.id == "recovery" })?.status == .completed)
        let entries = ClassicChatAgentProjection.projectToolEntries(from: run)
        #expect(entries.count == 2)
        let failure = try #require(entries.first(where: { $0.callID == "provider:execution" }))
        #expect(failure.status == .failed && failure.output.contains("unexpected"))
        #expect(entries.first(where: { $0.callID == "recovery" })?.output == "ui-tool-ok")
    }

    @Test func actualStreamProjectionDoesNotLetEventDedupHideCanonicalOutputOrFreezeItsStatus() throws {
        let runID = UUID()
        let message = ChatMessages(id: UUID(), role: "assistant", text: "")
        var coordinator = AgentEventAccumulator(run: AgentRun(id: runID, groupID: UUID()))
        var projection = ClassicChatAgentProjection(runID: runID)
        let call = AgentToolCall.parse(id: "real-call", name: "execute_local_python_code",
            argumentsJSON: #"{"source":"print(42)"}"#, presentationProfile: ExecuteLocalPythonTool().catalogEntry.presentationProfile)
        let events: [AgentEvent] = [.toolCallStarted(call), .toolCallCompleted(call),
            .toolExecutionStarted(AgentToolExecution(id: "real-call:execution", callID: call.id, name: call.name, startedAt: .now))]
        var state = "", description = ""
        for event in events {
            let data = StreamData(agentEvents: [event])
            for filtered in projection.deduplicateEvents(data.agentEvents) { coordinator.apply(filtered) }
            _ = projection.applyStreamChunk(data, agentRun: coordinator.run, to: message,
                operationalState: &state, operationalDescription: &description)
        }
        #expect(projection.orderedToolEntries.count == 1)
        let terminal = AgentEvent.toolExecutionFailed(id: "real-call:execution", error: AgentSafeError(message: "actual failure"))
        for filtered in projection.deduplicateEvents([terminal]) { coordinator.apply(filtered) }
        _ = projection.applyStreamChunk(StreamData(toolContent: "actual failure", toolName: call.name),
            agentRun: coordinator.run, to: message, operationalState: &state, operationalDescription: &description)
        #expect(projection.orderedToolEntries.count == 1)
        #expect(projection.orderedToolEntries.first?.status == .failed)
        #expect(projection.orderedToolEntries.first?.callID == call.id)
        #expect(message.toolContent?.contains("actual failure") == true)
        var seen = Set<String>()
        var snapshot = coordinator.run
        ClassicChatAgentProjection.syncAgentRunProjection(snapshot, into: message, seenToolCallKeys: &seen)
        snapshot.steps[snapshot.steps.count - 1].errorDescription = "updated failure"
        ClassicChatAgentProjection.syncAgentRunProjection(snapshot, into: message, seenToolCallKeys: &seen)
        #expect(message.toolContent?.contains("updated failure") == true)
    }

    @Test func personalSaveUsesSelectedQuoteWithoutAddingKnowledge() throws {
        let container = try ModelContainer(for: ChatSavedExcerpt.self, KnowledgeRecords.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let source = ChatExcerptSource(chatRecordID: UUID(), messageID: UUID(), groupID: UUID(), runID: UUID(), title: "עברית English")
        let body = "Before 👨‍👩‍👧‍👦 שלום עולם after **bold**"
        let saved = try ChatSavedExcerpt.save(source: source, markdown: body, quote: "שלום עולם", in: context)
        #expect(saved.quote == "שלום עולם")
        #expect(saved.sourceMarkdown == body)
        let range = NSRange(location: try #require(saved.utf16Location), length: try #require(saved.utf16Length))
        #expect((body as NSString).substring(with: range) == "שלום עולם")
        #expect(try context.fetchCount(FetchDescriptor<KnowledgeRecords>()) == 0)
        let duplicate = try ChatSavedExcerpt.save(source: source, markdown: body, quote: "שלום עולם", in: context)
        #expect(duplicate.id == saved.id)
        #expect(try context.fetchCount(FetchDescriptor<ChatSavedExcerpt>()) == 1)
    }

    @Test func ambiguousOrFormattedQuotesNeverInventOffsets() {
        let source = ChatExcerptSource(chatRecordID: UUID(), messageID: UUID(), groupID: nil, runID: nil, title: "Source")
        let repeated = ChatSavedExcerpt(source: source, markdown: "hello hello", quote: "hello")
        #expect(repeated.utf16Location == nil)
        let overlapping = ChatSavedExcerpt(source: source, markdown: "banana", quote: "ana")
        #expect(overlapping.utf16Location == nil)
        let splitEmoji = ChatSavedExcerpt(source: source, markdown: "👋🏽", quote: "👋")
        #expect(splitEmoji.utf16Location == nil)
        let formatted = ChatSavedExcerpt(source: source, markdown: "**hello** world", quote: "hello world")
        #expect(formatted.quote == "hello world")
        #expect(formatted.utf16Location == nil)
    }

    @Test func savedSnapshotSurvivesStoreReopenAndSourceDeletion() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "saved.store")
        let source = ChatExcerptSource(chatRecordID: UUID(), messageID: UUID(), groupID: UUID(), runID: nil, title: "Deleted source")
        let snapshot = "# שלום\n\n$E=mc^2$ 👋🏽"
        do {
            let container = try ModelContainer(for: ChatSavedExcerpt.self, configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            try ChatSavedExcerpt.save(source: source, markdown: snapshot, quote: snapshot, in: container.mainContext)
        }
        let reopened = try ModelContainer(for: ChatSavedExcerpt.self, configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        let saved = try #require(reopened.mainContext.fetch(FetchDescriptor<ChatSavedExcerpt>()).first)
        #expect(saved.quote == snapshot)
        #expect(saved.sourceDigest == ChatSavedExcerpt.digest(snapshot))
        #expect(saved.messageID == source.messageID)
        // No relationship/cascade requires the deleted original record to exist.
        reopened.mainContext.delete(saved)
        try reopened.mainContext.save()
        #expect(try reopened.mainContext.fetchCount(FetchDescriptor<ChatSavedExcerpt>()) == 0)
    }

    @Test func contextualSavedQuoteRecoversUnicodeSelectionAfterColdReopen() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "saved.store")
        let source = ChatExcerptSource(chatRecordID: UUID(), messageID: UUID(), groupID: UUID(), runID: UUID(), title: "Saved translation")
        let quote = "שלום 👋🏽"
        let block = "Before " + quote + " after e\u{301}."
        let original = "Introduction. " + String(repeating: "abc.", count: 20) + "\n\n" + block
        let edited = "Revised introduction. " + original
        let selection = ChatTextQuote(text: quote, renderedText: block, range: (block as NSString).range(of: quote), sourceBlockID: "p-1")

        do {
            let container = try ModelContainer(for: ChatSavedExcerpt.self,
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            try ChatSavedExcerpt.save(source: source, markdown: original, quote: quote, selection: selection, in: container.mainContext)
        }
        let reopened = try ModelContainer(for: ChatSavedExcerpt.self,
            configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        let record = try #require(reopened.mainContext.fetch(FetchDescriptor<ChatSavedExcerpt>()).first)
        let destination = try #require(ChatSourceDestination(excerpt: record))
        #expect(!record.isWholeMessage)
        #expect(record.runID == source.runID)
        #expect(record.groupID == source.groupID)
        #expect(destination.selection == selection)
        #expect(destination.matchingSurface(original: "Unrelated English answer", translation: edited) == .translation)
        #expect(destination.permitsStoredSelection(in: edited))
        #expect(destination.matchingSurface(original: edited, translation: edited) == nil)
        #expect(!destination.permitsStoredSelection(in: edited + "\n\n" + original))
        #expect(!destination.permitsStoredSelection(in: edited.replacingOccurrences(of: quote, with: "Other text")))
    }

    @Test func malformedStoredRangesFallBackToTheSavedText() throws {
        let source = ChatExcerptSource(chatRecordID: UUID(), messageID: UUID(), groupID: nil, runID: nil, title: "Source")
        let rendered = "A 👋🏽 B"
        let selection = ChatTextQuote(text: "👋🏽", renderedText: rendered,
            range: (rendered as NSString).range(of: "👋🏽"), sourceBlockID: "p-0")
        let excerpt = ChatSavedExcerpt(source: source, markdown: rendered, quote: selection.text, selection: selection)
        excerpt.renderedLength = 2
        let destination = try #require(ChatSourceDestination(excerpt: excerpt))
        #expect(destination.selection == nil)
        #expect(!destination.permitsStoredSelection(in: rendered))
        #expect(destination.matchingSurface(original: rendered, translation: "") == .original)
        #expect(excerpt.quote == selection.text)
    }

    @Test func addingSavedExcerptsMigratesTheExistingApplicationSchemaWithoutDeletingChat() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "original.store")
        let chatID = UUID()
        let messageID = UUID()
        let legacyTypes: [any PersistentModel.Type] = [ChatMessages.self, APIKeys.self, SearchKeys.self,
            AllModels.self, ChatRecords.self, UserInfo.self, PromptRepo.self, KnowledgeRecords.self,
            KnowledgeChunk.self, MemoryArchive.self, TranslationDic.self, ToolKeys.self]
        do {
            let legacy = try ModelContainer(for: Schema(legacyTypes),
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            let record = ChatRecords(id: chatID, name: "Existing conversation", type: "chat")
            let message = ChatMessages(id: messageID, role: "assistant", text: "Preserved שלום 👋🏽")
            record.messages = [message]
            legacy.mainContext.insert(record)
            try legacy.mainContext.save()
        }
        let migrated = try ModelContainer(for: Schema(legacyTypes + [ChatSavedExcerpt.self]),
            configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        let chats = try migrated.mainContext.fetch(FetchDescriptor<ChatRecords>())
        let record = try #require(chats.first(where: { $0.id == chatID }))
        let message = try #require(record.messages?.first(where: { $0.id == messageID }))
        #expect(message.text == "Preserved שלום 👋🏽")
        let source = ChatExcerptSource(chatRecordID: chatID, messageID: messageID, groupID: nil, runID: nil, title: record.name ?? "")
        try ChatSavedExcerpt.save(source: source, markdown: message.text ?? "", quote: "שלום 👋🏽", in: migrated.mainContext)
        #expect(try migrated.mainContext.fetchCount(FetchDescriptor<ChatSavedExcerpt>()) == 1)
        #expect(try migrated.mainContext.fetchCount(FetchDescriptor<ChatMessages>()) == 1)
        #expect(try migrated.mainContext.fetchCount(FetchDescriptor<KnowledgeRecords>()) == 0)
    }

    @Test func nativeSelectionPausesFollowingEvenWhenTheMessageIsNearTheBottom() {
        let controller = ChatAutoFollowController()
        controller.updateNearBottom(true)
        controller.pauseFollowing(reason: "textSelection")
        #expect(!controller.shouldRequestScrollForVisualUpdate())
        controller.updateNearBottom(true)
        #expect(controller.mode == .pausedByUser)
        controller.resumeFollowing()
        #expect(controller.shouldRequestScrollForVisualUpdate())
    }

    @Test func selectionSheetCallbacksUseUnicodeSelectedRange() {
        var selection: String?
        let text = "before 👋🏽 שלום after"
        let wrapper = TextSelectionTextView(text: text, shouldSelectAll: .constant(false), selectedText: Binding(get: { selection }, set: { selection = $0 }))
        let coordinator = wrapper.makeCoordinator()
        let view = UITextView()
        view.text = text
        view.selectedRange = (text as NSString).range(of: "👋🏽 שלום")
        coordinator.textViewDidChangeSelection(view)
        #expect(selection == "👋🏽 שלום")
        let emoji = (text as NSString).range(of: "👋🏽")
        view.selectedRange = NSRange(location: emoji.location + 1, length: 1)
        coordinator.textViewDidChangeSelection(view)
        #expect(selection == "👋🏽")
        view.selectedRange = NSRange(location: 0, length: 0)
        coordinator.textViewDidChangeSelection(view)
        #expect(selection == nil)
    }

    @Test(arguments: [320.0, 720.0])
    func mixedMarkdownMathAndStreamingHaveFiniteLayout(width: Double) async throws {
        let source = """
        # שלום Markdown
        Mixed **bold** and [a link](https://example.com).

        Inline $E=mc^2$ with English ועברית.

        $$\\int_0^1 x^2 dx = \\frac{1}{3}$$

        | Name | Value |
        | --- | --- |
        | שלום | 42 |

        ```swift
        print("👋🏽")
        ```
        """
        let probe = RenderProbe()
        let controller = UIHostingController(rootView: ChatMarkdownView(text: source, onRendered: { probe.count += 1 }))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: 1000))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for (index, text) in [source, source + "\n\nAn incomplete **stream"].enumerated() {
            controller.rootView = ChatMarkdownView(text: text, onRendered: { probe.count += 1 })
            let deadline = ContinuousClock.now.advanced(by: .seconds(10))
            while probe.count < index + 1 && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(20))
            }
            try #require(probe.count >= index + 1, "The actual Markdown parser must finish before layout is asserted")
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()
            let size = controller.sizeThatFits(in: CGSize(width: width, height: 10_000))
            #expect(size.height.isFinite && size.height > 0 && size.height < 10_000)
            #expect(size.width <= width + 1)
        }
    }

    @Test func rendererSelectionRetainsExactGraphemeAndNativeRange() throws {
        let text = "שלום 👨‍👩‍👧‍👦 e\u{301} end"
        let emoji = (text as NSString).range(of: "👨‍👩‍👧‍👦")
        let selection = MarkdownTextSelection(attributedText: NSAttributedString(string: text),
            selectedRange: NSRange(location: emoji.location + 1, length: 1), sourceBlockID: "2-0")
        #expect(selection.text == "👨‍👩‍👧‍👦")
        #expect(selection.range == emoji)
        #expect(selection.sourceBlockID == "2-0")
        #expect(MarkdownTextSelection(attributedText: NSAttributedString(string: text),
            selectedRange: NSRange(location: NSNotFound, length: 0)).text.isEmpty)
    }

    @Test func renderedRangesDisambiguateIdenticalSavedQuotes() throws {
        let container = try ModelContainer(for: ChatSavedExcerpt.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let source = ChatExcerptSource(chatRecordID: UUID(), messageID: UUID(), groupID: nil, runID: nil, title: "Source")
        let first = ChatTextQuote(text: "hello", renderedText: "hello hello", range: NSRange(location: 0, length: 5), sourceBlockID: "0")
        let second = ChatTextQuote(text: "hello", renderedText: "hello hello", range: NSRange(location: 6, length: 5), sourceBlockID: "0")
        let a = try ChatSavedExcerpt.save(source: source, markdown: "**hello** hello", quote: first.text, selection: first, in: container.mainContext)
        let b = try ChatSavedExcerpt.save(source: source, markdown: "**hello** hello", quote: second.text, selection: second, in: container.mainContext)
        #expect(a.id != b.id)
        #expect(ChatSourceDestination(excerpt: b)?.selection == second)
        #expect(a.utf16Location == nil)
    }

    @Test func internalBrowserAcceptsOnlyRealWebURLs() throws {
        for value in ["https://example.com/path", "http://example.com", "HTTPS://example.com/path"] {
            let url = try #require(URL(string: value))
            #expect(ChatWebLink(url)?.url.scheme == url.scheme?.lowercased())
        }
        for value in ["file:///tmp/test", "mailto:test@example.com", "chavrusachat://open", "relative/path",
                      "https:relative", "https:///path", "javascript:void(0)", "data:text/plain,link",
                      "https://user:password@example.com/", "https://example%20.com/"] {
            #expect(URL(string: value).flatMap(ChatWebLink.init) == nil)
        }
        let base = try #require(URL(string: "https://example.com/"))
        #expect(ChatWebLink(try #require(URL(string: "path", relativeTo: base))) == nil)
    }

    @Test func chromeHandoffPreservesValidatedWebDestination() throws {
        let secure = try #require(URL(string: "https://example.com:8080/a%2Fb?q=a%2Bb#anchor"))
        let plain = try #require(URL(string: "http://example.com/"))
        #expect(ChatWebLink(secure)?.chromeURL?.absoluteString == "googlechromes://example.com:8080/a%2Fb?q=a%2Bb#anchor")
        #expect(ChatWebLink(plain)?.chromeURL?.absoluteString == "googlechrome://example.com/")
    }



    @Test(arguments: [false, true])
    func savedSourceActionPreservesCurrentIdentityAndOriginalUnicodeSnapshot(editSource: Bool) throws {
        try withSavedSourceActionStore { _, context, record, message, excerpt, destination in
            let snapshot = excerpt.sourceMarkdown
            let savedQuote = excerpt.quote
            if editSource {
                message.text = "Edited source: " + snapshot
                try context.save()
            }
            var callbacks = 0
            let opened = try destination.openOriginalSource(
                excerpt: excerpt, record: record, message: message, in: context
            ) { originalRecord, originalDestination in
                callbacks += 1
                #expect(originalRecord === record)
                #expect(originalDestination == destination)
                #expect(Array(originalDestination.quote.utf8) == Array(savedQuote.utf8))
                #expect(originalDestination.selection == destination.selection)
            }
            #expect(opened && callbacks == 1)
            #expect(Array(excerpt.sourceMarkdown.utf8) == Array(snapshot.utf8))
            #expect(Array(excerpt.quote.utf8) == Array(savedQuote.utf8))
            #expect(try context.fetchCount(FetchDescriptor<KnowledgeRecords>()) == 0)
        }
    }

    @Test(arguments: [false, true], [false, true])
    func savedSourceActionRejectsDeletedSourceAtTheOriginalClick(
        deleteConversation: Bool, saveDeletion: Bool
    ) throws {
        try withSavedSourceActionStore { _, context, record, message, excerpt, destination in
            let snapshot = excerpt.sourceMarkdown
            let quote = excerpt.quote
            let savedID = excerpt.persistentModelID
            if deleteConversation { context.delete(record) } else { context.delete(message) }
            if saveDeletion { try context.save() }
            var callbacks = 0
            let opened = try destination.openOriginalSource(
                excerpt: excerpt, record: record, message: message, in: context
            ) { _, _ in callbacks += 1 }
            #expect(!opened && callbacks == 0)
            let retainedRows = try context.fetch(FetchDescriptor<ChatSavedExcerpt>())
            let retained = try #require(retainedRows.first)
            #expect(retainedRows.count == 1 && retained.persistentModelID == savedID)
            #expect(Array(retained.sourceMarkdown.utf8) == Array(snapshot.utf8))
            #expect(Array(retained.quote.utf8) == Array(quote.utf8))
            #expect(try context.fetchCount(FetchDescriptor<KnowledgeRecords>()) == 0)
        }
    }

    @Test(arguments: [false, true])
    func savedSourceActionRejectsDeletedBookmarkAtTheOriginalClick(saveDeletion: Bool) throws {
        try withSavedSourceActionStore { _, context, record, message, excerpt, destination in
            context.delete(excerpt)
            if saveDeletion { try context.save() }
            var callbacks = 0
            let opened = try destination.openOriginalSource(
                excerpt: excerpt, record: record, message: message, in: context
            ) { _, _ in callbacks += 1 }
            #expect(!opened && callbacks == 0)
            #expect(try context.fetchCount(FetchDescriptor<ChatRecords>()) == 1)
            #expect(try context.fetchCount(FetchDescriptor<ChatMessages>()) == 1)
        }
    }

    @Test(arguments: [false, true])
    func savedSourceActionRejectsTheOriginalMessageAfterReparenting(saveChange: Bool) throws {
        try withSavedSourceActionStore { _, context, record, message, excerpt, destination in
            let other = ChatRecords(name: "Different source owner", type: "chat", messages: [])
            context.insert(other)
            message.record = other
            if saveChange { try context.save() }
            try #require(message.record === other)
            try #require(record.messages?.contains(where: { $0 === message }) != true)
            #expect(message.id == destination.messageID && record.id == destination.chatRecordID)
            var callbacks = 0
            let opened = try destination.openOriginalSource(
                excerpt: excerpt, record: record, message: message, in: context
            ) { _, _ in callbacks += 1 }
            #expect(!opened && callbacks == 0)
            #expect(excerpt.chatRecordID == destination.chatRecordID)
            #expect(excerpt.messageID == destination.messageID)
        }
    }

    @Test(arguments: ["message", "conversation", "bookmark"])
    func savedSourceActionCannotAdoptADifferentObjectWithTheSameID(replaced: String) throws {
        try withSavedSourceActionStore { _, context, record, message, excerpt, destination in
            let chatID = destination.chatRecordID
            let messageID = destination.messageID
            let excerptID = excerpt.id
            let source = ChatExcerptSource(chatRecordID: chatID, messageID: messageID,
                groupID: excerpt.groupID, runID: excerpt.runID, title: excerpt.sourceTitle)
            let markdown = excerpt.sourceMarkdown
            let quote = excerpt.quote
            switch replaced {
            case "message":
                context.delete(message)
                try context.save()
                let replacement = ChatMessages(id: messageID, role: "assistant", text: markdown, record: record)
                context.insert(replacement)
                try context.save()
                let rows = try context.fetch(FetchDescriptor<ChatMessages>())
                try #require(rows.count == 1 && rows.first === replacement && replacement !== message)
            case "conversation":
                context.delete(record)
                try context.save()
                let replacementMessage = ChatMessages(id: messageID, role: "assistant", text: markdown)
                let replacement = ChatRecords(id: chatID, name: "Replacement owner", type: "chat",
                    messages: [replacementMessage])
                context.insert(replacement)
                try context.save()
                let rows = try context.fetch(FetchDescriptor<ChatRecords>())
                try #require(rows.count == 1 && rows.first === replacement && replacement !== record)
            case "bookmark":
                context.delete(excerpt)
                try context.save()
                let replacement = ChatSavedExcerpt(source: source, markdown: markdown, quote: quote)
                replacement.id = excerptID
                context.insert(replacement)
                try context.save()
                let rows = try context.fetch(FetchDescriptor<ChatSavedExcerpt>())
                try #require(rows.count == 1 && rows.first === replacement && replacement !== excerpt)
            default:
                Issue.record("Unexpected replacement fixture")
                return
            }
            var callbacks = 0
            let opened = try destination.openOriginalSource(
                excerpt: excerpt, record: record, message: message, in: context
            ) { _, _ in callbacks += 1 }
            #expect(!opened && callbacks == 0)
            #expect(try context.fetchCount(FetchDescriptor<ChatSavedExcerpt>()) == 1)
            #expect(try context.fetchCount(FetchDescriptor<KnowledgeRecords>()) == 0)
        }
    }

    @Test func savedSourceActionRejectsObjectsFromAnotherActualContext() throws {
        try withSavedSourceActionStore { container, context, record, message, excerpt, destination in
            let reader = ModelContext(container)
            reader.autosaveEnabled = false
            let otherRecords = try reader.fetch(FetchDescriptor<ChatRecords>())
            let otherMessages = try reader.fetch(FetchDescriptor<ChatMessages>())
            let otherExcerpts = try reader.fetch(FetchDescriptor<ChatSavedExcerpt>())
            let otherRecord = try #require(otherRecords.first)
            let otherMessage = try #require(otherMessages.first)
            let otherExcerpt = try #require(otherExcerpts.first)
            try #require(otherRecord !== record && otherMessage !== message && otherExcerpt !== excerpt)
            try #require(otherRecord.persistentModelID == record.persistentModelID
                && otherMessage.persistentModelID == message.persistentModelID
                && otherExcerpt.persistentModelID == excerpt.persistentModelID)
            var callbacks = 0
            let wrongContext = try destination.openOriginalSource(
                excerpt: excerpt, record: record, message: message, in: reader
            ) { _, _ in callbacks += 1 }
            let wrongMessage = try destination.openOriginalSource(
                excerpt: excerpt, record: record, message: otherMessage, in: context
            ) { _, _ in callbacks += 1 }
            let wrongBookmark = try destination.openOriginalSource(
                excerpt: otherExcerpt, record: record, message: message, in: context
            ) { _, _ in callbacks += 1 }
            #expect(!wrongContext && !wrongMessage && !wrongBookmark && callbacks == 0)
        }
    }

    @Test(arguments: ["message", "conversation", "bookmark"])
    func savedSourceActionRejectsAmbiguousCurrentIDs(duplicate: String) throws {
        try withSavedSourceActionStore { _, context, record, message, excerpt, destination in
            switch duplicate {
            case "message":
                context.insert(ChatMessages(id: message.id, role: "assistant", text: "Duplicate", record: record))
            case "conversation":
                context.insert(ChatRecords(id: record.id, name: "Duplicate", type: "chat", messages: []))
            case "bookmark":
                let source = ChatExcerptSource(chatRecordID: excerpt.chatRecordID, messageID: message.id,
                    groupID: excerpt.groupID, runID: excerpt.runID, title: excerpt.sourceTitle)
                let replacement = ChatSavedExcerpt(source: source, markdown: excerpt.sourceMarkdown, quote: excerpt.quote)
                replacement.id = excerpt.id
                context.insert(replacement)
            default:
                Issue.record("Unexpected duplicate fixture")
                return
            }
            try context.save()
            let count: Int
            switch duplicate {
            case "message": count = try context.fetchCount(FetchDescriptor<ChatMessages>())
            case "conversation": count = try context.fetchCount(FetchDescriptor<ChatRecords>())
            default: count = try context.fetchCount(FetchDescriptor<ChatSavedExcerpt>())
            }
            try #require(count == 2)
            try #require(message.record === record && record.messages?.contains(where: { $0 === message }) == true)
            var callbacks = 0
            let opened = try destination.openOriginalSource(
                excerpt: excerpt, record: record, message: message, in: context
            ) { _, _ in callbacks += 1 }
            #expect(!opened && callbacks == 0)
        }
    }

    @Test(arguments: ["message", "conversation", "bookmark"])
    func savedSourceActionRejectsChangedCapturedSourceIDs(changed: String) throws {
        try withSavedSourceActionStore { _, context, record, message, excerpt, destination in
            switch changed {
            case "message": message.id = UUID()
            case "conversation": record.id = UUID()
            case "bookmark": excerpt.messageID = UUID()
            default:
                Issue.record("Unexpected identity fixture")
                return
            }
            try context.save()
            var callbacks = 0
            let opened = try destination.openOriginalSource(
                excerpt: excerpt, record: record, message: message, in: context
            ) { _, _ in callbacks += 1 }
            #expect(!opened && callbacks == 0)
            #expect(try context.fetchCount(FetchDescriptor<KnowledgeRecords>()) == 0)
        }
    }

    private func withSavedSourceActionStore(
        _ operation: @MainActor (ModelContainer, ModelContext, ChatRecords, ChatMessages,
            ChatSavedExcerpt, ChatSourceDestination) throws -> Void
    ) throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "hanlin-saved-source-action-" + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = try ModelContainer(for: ChatRecords.self, ChatSavedExcerpt.self, KnowledgeRecords.self,
            configurations: ModelConfiguration(url: directory.appending(path: "OriginalSavedAction.store"),
                cloudKitDatabase: .none))
        let context = container.mainContext
        context.autosaveEnabled = false
        let chatID = UUID(), messageID = UUID()
        let quote = "שלום 👨‍👩‍👧‍👦 e\u{301} 👋🏽"
        let markdown = "Before \(quote) after"
        let message = ChatMessages(id: messageID, role: "assistant", text: markdown)
        let record = ChatRecords(id: chatID, name: "Original Saved action", type: "chat", messages: [message])
        context.insert(record)
        try context.save()
        let source = ChatExcerptSource(chatRecordID: chatID, messageID: messageID,
            groupID: message.groupID, runID: nil, title: "Original Saved action")
        let selection = ChatTextQuote(text: quote, renderedText: markdown,
            range: (markdown as NSString).range(of: quote), sourceBlockID: "original-saved-action")
        let excerpt = try ChatSavedExcerpt.save(source: source, markdown: markdown, quote: quote,
            selection: selection, in: context)
        let destination = try #require(ChatSourceDestination(excerpt: excerpt))
        try #require(record.modelContext === context && message.modelContext === context
            && excerpt.modelContext === context && message.record === record
            && record.messages?.contains(where: { $0 === message }) == true)
        try operation(container, context, record, message, excerpt, destination)
    }

    @Test(arguments: [false, true])
    func mountedSavedDetailKeepsItsSnapshotAfterActualSourceDeletion(deleteConversation: Bool) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "hanlin-saved-source-lifecycle-" + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "OriginalSavedSource.store")
        let chatID = UUID(), messageID = UUID(), groupID = UUID(), runID = UUID()
        let quote = "שלום 👨‍👩‍👧‍👦 e\u{301} 👋🏽"
        let markdown = "Before \(quote) after"
        let title = "Saved source " + chatID.uuidString
        let selection = ChatTextQuote(text: quote, renderedText: markdown,
            range: (markdown as NSString).range(of: quote), sourceBlockID: "saved-source-paragraph")
        let source = ChatExcerptSource(chatRecordID: chatID, messageID: messageID,
            groupID: groupID, runID: runID, title: title)
        let callbacks = SavedSourceCallbacks()
        let missingSource = "The original message is no longer available. Your saved text is kept."

        @MainActor func database() throws -> ModelContainer {
            let container = try ModelContainer(for: ChatRecords.self, ChatSavedExcerpt.self, KnowledgeRecords.self,
                configurations: ModelConfiguration(url: storeURL, cloudKitDatabase: .none))
            container.mainContext.autosaveEnabled = false
            return container
        }

        // Read through a new autosave-disabled context, not the objects displayed by the view.
        @MainActor func requireCommittedSnapshot(_ container: ModelContainer, identity: (UUID, PersistentIdentifier),
            sourceDeleted: Bool) throws {
            let reader = ModelContext(container)
            reader.autosaveEnabled = false
            let excerpts = try reader.fetch(FetchDescriptor<ChatSavedExcerpt>())
            let saved = try #require(excerpts.first)
            try #require(excerpts.count == 1 && saved.id == identity.0
                && saved.persistentModelID == identity.1)
            #expect(Array(saved.quote.utf8) == Array(quote.utf8))
            #expect(Array(saved.sourceMarkdown.utf8) == Array(markdown.utf8))
            #expect(saved.sourceDigest == ChatSavedExcerpt.digest(markdown) && saved.sourceTitle == title)
            #expect(saved.chatRecordID == chatID && saved.messageID == messageID
                && saved.groupID == groupID && saved.runID == runID)
            #expect(!saved.isWholeMessage && ChatSourceDestination(excerpt: saved)?.selection == selection)
            let chats = try reader.fetch(FetchDescriptor<ChatRecords>())
            let messages = try reader.fetch(FetchDescriptor<ChatMessages>())
            if sourceDeleted {
                #expect(messages.isEmpty)
                #expect(deleteConversation ? chats.isEmpty : chats.count == 1 && chats[0].id == chatID)
            } else {
                let chat = try #require(chats.first)
                let message = try #require(messages.first)
                try #require(chats.count == 1 && messages.count == 1
                    && chat.id == chatID && message.id == messageID && message.record?.id == chatID)
                #expect(chat.messages?.contains { $0.id == messageID } == true)
                #expect(Array((message.text ?? "").utf8) == Array(markdown.utf8))
            }
            #expect(try reader.fetchCount(FetchDescriptor<KnowledgeRecords>()) == 0)
            #expect(!reader.hasChanges)
            withExtendedLifetime(reader) {}
        }

        @MainActor func exerciseLiveDetail() async throws -> (UUID, PersistentIdentifier) {
            let container = try database(), context = container.mainContext
            let record = ChatRecords(id: chatID, name: title, type: "chat")
            let message = ChatMessages(id: messageID, role: "assistant", text: markdown,
                groupID: groupID, record: record)
            context.insert(record); context.insert(message); try context.save()
            let saved = try ChatSavedExcerpt.save(source: source, markdown: markdown,
                quote: quote, selection: selection, in: context)
            let identity = (saved.id, saved.persistentModelID)
            try requireCommittedSnapshot(container, identity: identity, sourceDeleted: false)

            let view = ChatSavedExcerptsView()
                .modelContainer(container)
                .environment(\.locale, Locale(identifier: "en_US"))
                .environment(\.layoutDirection, .leftToRight)
                .environment(\.chatOpenSavedSource, { record, destination in
                    callbacks.values.append((record.id, destination.messageID))
                })
            try await withSavedDetailHost(view) { host, window in
                try await openOriginalSavedDetail(quote: quote, in: host.view, window: window,
                    deleteConversation: deleteConversation, phase: "initial")
                try await waitForSavedView {
                    savedDetailShows(quote: quote, in: host.view, window: window)
                        && savedSourceButtons(in: host.view).count == 1
                        && savedSourceButtons(in: host.view).first.map { savedAXVisible($0, in: window) } == true
                }
                let sourceButton = try #require(savedSourceButtons(in: host.view).first)
                try #require(!sourceButton.accessibilityTraits.contains(.notEnabled),
                    "The genuine source action must exist before its actual source is deleted")
                let originalHostedView = try #require(host.view)
                #expect(!savedAXObjects(in: host.view).contains { $0.accessibilityLabel == missingSource })

                if deleteConversation { context.delete(record) }
                else { context.delete(message) }
                try context.save()
                try #require(!context.hasChanges)
                try requireCommittedSnapshot(container, identity: identity, sourceDeleted: true)

                try await waitForSavedView {
                    savedDetailShows(quote: quote, in: host.view, window: window)
                        && savedVisibleLabel(missingSource, in: host.view, window: window)
                        && savedSourceButtons(in: host.view).isEmpty
                }
                #expect(host.view === originalHostedView && originalHostedView.window === window)
                #expect(callbacks.values.isEmpty)
                withExtendedLifetime(sourceButton) {}
            }
            return identity
        }

        let identity = try await exerciseLiveDetail()
        try #require(FileManager.default.fileExists(atPath: storeURL.path))

        @MainActor func exerciseReopenedDetail() async throws {
            let reopened = try database()
            try requireCommittedSnapshot(reopened, identity: identity, sourceDeleted: true)
            let view = ChatSavedExcerptsView()
                .modelContainer(reopened)
                .environment(\.locale, Locale(identifier: "en_US"))
                .environment(\.layoutDirection, .leftToRight)
                .environment(\.chatOpenSavedSource, { record, destination in
                    callbacks.values.append((record.id, destination.messageID))
                })
            try await withSavedDetailHost(view) { host, window in
                try await openOriginalSavedDetail(quote: quote, in: host.view, window: window,
                    deleteConversation: deleteConversation, phase: "reopened")
                try await waitForSavedView {
                    savedDetailShows(quote: quote, in: host.view, window: window)
                        && savedVisibleLabel(missingSource, in: host.view, window: window)
                        && savedSourceButtons(in: host.view).isEmpty
                }
                #expect(callbacks.values.isEmpty)
            }
        }
        try await exerciseReopenedDetail()
    }

    @MainActor private final class SavedSourceCallbacks {
        var values: [(UUID?, UUID)] = []
    }

    private func openOriginalSavedDetail(quote: String, in root: UIView, window: UIWindow,
        deleteConversation: Bool, phase: String) async throws {
        func currentLinks() -> [NSObject] {
            savedAXObjects(in: root).filter {
                ($0.accessibilityTraits.contains(.button) || $0.accessibilityTraits.contains(.link))
                    && !$0.accessibilityTraits.contains(.notEnabled)
                    && $0.accessibilityLabel?.contains(quote) == true
                    && savedAXVisible($0, in: window)
            }
        }
        let beforeWait = savedMountedScalarObservation(in: root, window: window, mayRead: { true })
        do {
            try await waitForSavedView { currentLinks().count == 1 }
        } catch {
            recordSavedMountedRowFailure(quote: quote, in: root, window: window,
                deleteConversation: deleteConversation, phase: phase, beforeWait: beforeWait, error: error)
            throw error
        }
        let link = try #require(currentLinks().first)
        try #require(link.accessibilityActivate(),
            "Open the original Saved NavigationLink through its public native action")
        try await waitForSavedView { savedDetailShows(quote: quote, in: root, window: window) }
    }


    // This is a later, bounded observation, never a replacement for the original wait predicate.
    private func savedMountedScalarObservation(in root: UIView, window: UIWindow,
        mayRead: () -> Bool) -> [String: Any] {
        func rect(_ value: CGRect) -> [String] {
            [value.minX, value.minY, value.width, value.height].map { String(describing: $0) }
        }
        var result: [String: Any] = [
            "systemUptime": String(describing: ProcessInfo.processInfo.systemUptime),
            "rootIdentity": String(describing: ObjectIdentifier(root)),
            "rootType": String(describing: type(of: root)),
            "windowIdentity": String(describing: ObjectIdentifier(window)),
            "windowType": String(describing: type(of: window))
        ]
        if mayRead() { result["rootHasOriginalWindow"] = root.window === window }
        if mayRead() { result["isKeyWindow"] = window.isKeyWindow }
        if mayRead() { result["isHidden"] = window.isHidden }
        if mayRead() { result["alpha"] = String(describing: window.alpha) }
        if mayRead() { result["windowLevel"] = String(describing: window.windowLevel.rawValue) }
        if mayRead() { result["frame"] = rect(window.frame) }
        if mayRead() { result["bounds"] = rect(window.bounds) }
        if mayRead(), let scene = window.windowScene {
            result["sceneIdentity"] = String(describing: ObjectIdentifier(scene))
            if mayRead() { result["sceneActivationState"] = scene.activationState.rawValue }
            if mayRead() {
                let session = scene.session
                if mayRead() {
                    let identifier = session.persistentIdentifier.utf8
                    result["sceneSessionIdentifierPrefixBase64"] = Data(identifier.prefix(512)).base64EncodedString()
                    result["sceneSessionIdentifierUTF8Bytes"] = identifier.count
                    result["sceneSessionIdentifierTruncated"] = identifier.count > 512
                }
            }
            if mayRead() { result["sceneCoordinateBounds"] = rect(scene.coordinateSpace.bounds) }
            if mayRead() { result["screenBounds"] = rect(scene.screen.bounds) }
        }
        return result
    }

    private func recordSavedMountedRowFailure(quote: String, in root: UIView, window: UIWindow,
        deleteConversation: Bool, phase: String, beforeWait: [String: Any], error: any Error) {
        let started = ContinuousClock.now
        let deadline = started.advanced(by: .milliseconds(250))
        let maximumObjects = 96, maximumDepth = 12, maximumChildren = 64
        let maximumTextBytes = 512, maximumReportBytes = 65_536
        var limits = Set<String>()
        func mayRead() -> Bool {
            guard ContinuousClock.now < deadline else { limits.insert("time"); return false }
            return true
        }
        func text(_ value: String) -> [String: Any] {
            let bytes = value.utf8, prefix = Data(bytes.prefix(maximumTextBytes))
            var result: [String: Any] = ["utf8Bytes": bytes.count,
                "prefixBase64": prefix.base64EncodedString(), "truncated": bytes.count > prefix.count]
            if let literalPrefix = String(data: prefix, encoding: .utf8) {
                result["literalPrefix"] = literalPrefix
            } else {
                result["literalPrefixUnavailable"] = "The exact byte prefix ends inside a UTF-8 scalar."
            }
            return result
        }
        func rect(_ value: CGRect) -> [String] {
            [value.minX, value.minY, value.width, value.height].map { String(describing: $0) }
        }
        var report: [String: Any] = [
            "schema": 1,
            "method": "mountedSavedDetailKeepsItsSnapshotAfterActualSourceDeletion(deleteConversation:)",
            "deleteConversation": deleteConversation,
            "phase": phase,
            "originalFailedPredicate": "currentLinks().count == 1",
            "observationTiming": "after the original failed wait; before host cleanup",
            "originalFailureValue": "unknown; this observation does not repeat the predicate",
            "initialSourceDeletionHasStarted": phase != "initial",
            "accessibilityActivationAttemptedInThisOpen": false,
            "beforeWait": beforeWait,
            "originalCommittedSnapshotPrerequisitePassed": true,
            "errorType": String(reflecting: type(of: error)),
            "error": text(String(reflecting: error)),
            "quote": text(quote),
            "limits": ["objects": maximumObjects, "depth": maximumDepth,
                "childrenPerObject": maximumChildren, "textUTF8Bytes": maximumTextBytes,
                "reportBytes": maximumReportBytes, "betweenGetterBudgetMilliseconds": 250],
            "limitations": [
                "Window and object properties are later sequential observations, not an atomic snapshot.",
                "A synchronous public getter cannot be preempted by this between-getter budget.",
                "Omitted properties, children, or objects remain unknown; no missing value proves absence."
            ]
        ]
        report["windowObservedLater"] = savedMountedScalarObservation(in: root, window: window,
            mayRead: mayRead)
        var observedScene: UIWindowScene?
        if mayRead() { observedScene = window.windowScene }
        if mayRead(), let scene = observedScene {
            let windows = scene.windows
            var siblings: [[String: Any]] = []
            if windows.count > 8 { limits.insert("siblingWindows") }
            for sibling in windows.prefix(8) {
                guard mayRead() else { break }
                var row: [String: Any] = ["identity": String(describing: ObjectIdentifier(sibling)),
                    "isOriginalWindow": sibling === window]
                if mayRead() { row["isKeyWindow"] = sibling.isKeyWindow }
                if mayRead() { row["isHidden"] = sibling.isHidden }
                if mayRead() { row["alpha"] = String(describing: sibling.alpha) }
                if mayRead() { row["frame"] = rect(sibling.frame) }
                if mayRead() { row["windowLevel"] = String(describing: sibling.windowLevel.rawValue) }
                siblings.append(row)
            }
            report["sceneWindowsObservedLater"] = siblings
        }

        var queue: [(NSObject, Int)] = [(root, 0)]
        var seen: Set<ObjectIdentifier> = [ObjectIdentifier(root)]
        var rows: [[String: Any]] = []
        var cursor = 0, rowBytes = 0
        while cursor < queue.count, mayRead() {
            let (object, depth) = queue[cursor]
            cursor += 1
            var row: [String: Any] = ["identity": String(describing: ObjectIdentifier(object)),
                "type": String(describing: type(of: object)), "depth": depth]
            if mayRead() { row["isAccessibilityElement"] = object.isAccessibilityElement }
            if mayRead() {
                if let label = object.accessibilityLabel {
                    row["label"] = text(label)
                    row["labelContainsOriginalQuote"] = label.contains(quote)
                } else { row["label"] = NSNull(); row["labelContainsOriginalQuote"] = false }
            }
            if mayRead() {
                let traits = object.accessibilityTraits
                row["traitsRaw"] = String(traits.rawValue)
                row["button"] = traits.contains(.button)
                row["link"] = traits.contains(.link)
                row["notEnabled"] = traits.contains(.notEnabled)
            }
            if mayRead() {
                let identifier = (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier
                row["identifier"] = identifier.map(text) ?? ["isNil": true]
            }
            var frame: CGRect?
            if mayRead() {
                let observedFrame = object.accessibilityFrame
                frame = observedFrame
                row["accessibilityFrame"] = rect(observedFrame)
            }
            if mayRead(), let frame, let scene = observedScene {
                let converted = window.convert(frame, from: scene.screen.coordinateSpace)
                row["frameInOriginalWindow"] = rect(converted)
                row["frameFinite"] = [converted.minX, converted.minY, converted.width,
                    converted.height].allSatisfy { $0.isFinite }
                row["framePositive"] = converted.width > 0 && converted.height > 0
                if mayRead() { row["windowBoundsContainsFrame"] = window.bounds.contains(converted) }
            }
            if let view = object as? UIView {
                if mayRead() { row["viewHasOriginalWindow"] = view.window === window }
                if mayRead() { row["viewHidden"] = view.isHidden }
                if mayRead() { row["viewAlpha"] = String(describing: view.alpha) }
            }
            // Leave room for window state, limits and the wrapper; never emit truncated JSON.
            guard let encoded = try? JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]),
                  rowBytes + encoded.count <= maximumReportBytes - 16_384 else {
                limits.insert("reportBytes"); break
            }
            rows.append(row); rowBytes += encoded.count
            guard depth < maximumDepth else { limits.insert("depth"); continue }
            var childReads = 0
            func enqueue(_ value: Any) {
                guard let child = value as? NSObject else { return }
                let identity = ObjectIdentifier(child)
                guard !seen.contains(identity) else { return }
                guard queue.count < maximumObjects else { limits.insert("objects"); return }
                seen.insert(identity); queue.append((child, depth + 1))
            }
            func appendChildren(_ children: [Any]) {
                let allowed = max(0, maximumChildren - childReads)
                if children.count > allowed { limits.insert("children") }
                for child in children.prefix(allowed) {
                    guard mayRead() else { return }
                    childReads += 1; enqueue(child)
                }
            }
            if let view = object as? UIView, mayRead() { appendChildren(view.subviews) }
            if childReads < maximumChildren, mayRead() {
                appendChildren(object.accessibilityElements ?? [])
            } else { limits.insert("children") }
            if childReads < maximumChildren, mayRead() {
                appendChildren(object.automationElements ?? [])
            } else { limits.insert("children") }
            if childReads < maximumChildren, mayRead() {
                let count = object.accessibilityElementCount()
                rows[rows.count - 1]["indexedAccessibilityElementCount"] = count
                if count > 0 && count < 10_000 {
                    let allowed = min(count, maximumChildren - childReads)
                    if count > allowed { limits.insert("children") }
                    for index in 0..<allowed {
                        guard mayRead() else { break }
                        childReads += 1
                        if let child = object.accessibilityElement(at: index) { enqueue(child) }
                    }
                } else if count != 0 {
                    rows[rows.count - 1]["indexedChildrenObservation"] = "unknown; original traversal skips this count"
                }
            } else { limits.insert("children") }
        }
        report["objectsObservedLater"] = rows
        report["discoveredObjects"] = queue.count
        report["observedObjects"] = rows.count
        report["unobservedDiscoveredObjects"] = queue.count - rows.count
        report["truncated"] = !limits.isEmpty || rows.count < queue.count
        report["limitsReached"] = limits.sorted()
        report["elapsed"] = String(describing: started.duration(to: .now))
        report["nativeAcceptanceCredit"] = false
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]),
           data.count <= maximumReportBytes {
            Attachment.record(data, named: "saved-mounted-row-failure-\(phase)-\(deleteConversation).json")
        } else {
            // Observation failure must never replace or suppress the original thrown failure.
            let fallback = Data("{\"observation\":\"unavailable\",\"truncated\":true,\"originalFailure\":\"preserved\"}".utf8)
            Attachment.record(fallback, named: "saved-mounted-row-failure-unavailable.json")
        }
    }

    private func savedDetailShows(quote: String, in root: UIView, window: UIWindow) -> Bool {
        savedAXObjects(in: root).contains {
            ($0 as? any UIAccessibilityIdentification)?.accessibilityIdentifier == "hanlin-saved-excerpt-detail-text"
                && $0.accessibilityLabel.map { Array($0.utf8) == Array(quote.utf8) } == true
                && savedAXVisible($0, in: window)
        }
    }

    private func savedSourceButtons(in root: UIView) -> [NSObject] {
        savedAXObjects(in: root).filter {
            ($0 as? any UIAccessibilityIdentification)?.accessibilityIdentifier == "hanlin-saved-open-source"
                && $0.accessibilityTraits.contains(.button)
        }
    }

    private func savedVisibleLabel(_ label: String, in root: UIView, window: UIWindow) -> Bool {
        savedAXObjects(in: root).contains {
            $0.accessibilityLabel == label && savedAXVisible($0, in: window)
        }
    }

    private func savedAXVisible(_ element: NSObject, in window: UIWindow) -> Bool {
        guard window.isKeyWindow, !window.isHidden, window.alpha > 0,
              let scene = window.windowScene, scene.activationState == .foregroundActive else { return false }
        let rect = window.convert(element.accessibilityFrame, from: scene.screen.coordinateSpace)
        return [rect.minX, rect.minY, rect.width, rect.height].allSatisfy { $0.isFinite }
            && rect.width > 0 && rect.height > 0 && window.bounds.contains(rect)
    }

    private func savedAXObjects(in root: UIView) -> [NSObject] {
        var visited = Set<ObjectIdentifier>(), result: [NSObject] = []
        func visit(_ object: NSObject) {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return }
            result.append(object)
            if let view = object as? UIView { view.subviews.forEach { visit($0) } }
            for value in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
                if let child = value as? NSObject { visit(child) }
            }
            let count = object.accessibilityElementCount()
            if count > 0 && count < 10_000 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject { visit(child) }
                }
            }
        }
        root.layoutIfNeeded(); visit(root)
        return result
    }

    private func waitForSavedView(_ predicate: @MainActor () throws -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while try !predicate(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(try predicate(), "The original Saved view did not reach the required native state")
    }

    private func withSavedDetailHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>, UIWindow) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive })
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene), host = UIHostingController(rootView: content)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host; window.makeKeyAndVisible()
        host.loadViewIfNeeded(); host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            window.isHidden = true; window.rootViewController = nil
            previous?.makeKey()
        }
        try #require(window.isKeyWindow && !window.isHidden && host.view.window === window,
            "The actual original App foreground window must host the Saved view")
        try await operation(host, window)
    }

    @MainActor private final class RenderProbe { var count = 0 }
}
