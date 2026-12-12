import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData
import Testing
@testable import AI_Hanlin

/// Uses the original app context, saved agent/profile, standalone workflow Host,
/// controller, projection and persistence. The deterministic assign workflow
/// makes no provider request. These are source candidates until native execution.
@MainActor
@Suite("Original workflow displayed lifetime", .serialized)
struct HanlinWorkflowDisplayedLifetimeTests {
    @MainActor private final class Source {
        var current = true
        var onValidate: (@MainActor () throws -> Void)?
        func validate() throws {
            try onValidate?()
            guard current else { throw HanlinHostError.staleContext }
        }
    }
    @MainActor private final class Signal {
        private var fired = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        func wait() async {
            if fired { return }
            await withCheckedContinuation { waiters.append($0) }
        }
        func fire() {
            fired = true
            let originals = waiters
            waiters.removeAll()
            for waiter in originals { waiter.resume() }
        }
    }

    @MainActor private final class Fixture {
        let application: HanlinApplicationContext
        let source = Source()
        let displayedOwner = HanlinAppAgentSessionOwner()
        let root: ChatRecords
        let provider: APIKeys
        let baseModel: AllModels
        let agent: AllModels
        let definition: HanlinAgentWorkflowDefinition
        let profile: HanlinAgentProfile
        var lifetimes: [HanlinConversationLifetime] = []
        var children: [ChatRecords] = []
        var controllers: [HanlinConversationController] = []

        var context: ModelContext { application.modelContainer.mainContext }
        var command: HanlinAgentWorkflowCommand {
            .init(operation: .run, workflowID: definition.id, inputs: .object([:]),
                  expectedRevision: definition.revision)
        }

        init() throws {
            application = try #require(HanlinApplicationContextRegistry.soleContext())
            let identifier = "WORKFLOW_LIFETIME_" + UUID().uuidString
            provider = APIKeys(name: "Original workflow lifetime fixture", company: identifier,
                requestURL: "https://workflow-lifetime.invalid/v1/chat/completions",
                isHidden: false, autoProbeCapabilities: false)
            baseModel = AllModels(name: "workflow-lifetime-model", displayName: "Original workflow model",
                position: 0, company: identifier, systemProvision: false)
            definition = HanlinAgentWorkflowDefinition(title: "Original deterministic lifetime workflow",
                steps: [.init(id: "value", kind: .assign, variable: "value",
                              value: .literal(.integer(1)))])
            profile = HanlinAgentProfile(name: "Original displayed workflow fixture",
                model: .init(provider: identifier, modelID: "workflow-lifetime-model"),
                workflows: [definition])
            agent = AllModels(id: profile.id,
                name: "workflow-lifetime-model_agent_" + profile.id.uuidString,
                displayName: profile.name, identity: "agent", position: 1, company: identifier)
            root = ChatRecords(id: UUID(), name: "Original displayed source", type: "chat")
            let context = application.modelContainer.mainContext
            context.insert(provider)
            context.insert(baseModel)
            try agent.setAgentProfile(profile, in: context)
            context.insert(agent)
            context.insert(root)
            try context.save()
            try #require(try agent.agentProfileSnapshot() == profile)
        }

        func makeLifetime(bind: Bool = true) throws -> HanlinConversationLifetime {
            let sceneID = UUID(), source = source
            let lifetime = try HanlinConversationLifetime(context: application,
                conversationID: #require(root.id), executionSceneID: sceneID,
                validateSource: {
                    try source.validate()
                })
            if bind {
                try lifetime.bind(owner: displayedOwner, sourceID: sceneID, record: root,
                    modelContext: context, sceneID: sceneID, validate: {
                        try source.validate()
                    }, retire: { {} })
            }
            lifetimes.append(lifetime)
            return lifetime
        }

        func makeController() throws -> HanlinConversationController {
            let id = try application.createAgentConversation(profileID: profile.id,
                title: definition.title, requiresProvider: false)
            children.append(try application.record(id))
            let controller = try application.conversationController(id)
            controllers.append(controller)
            return controller
        }

        func cleanup() async {
            for controller in controllers {
                if let token = controller.lastRequestID { controller.stop(ifCurrent: token) }
            }
            for lifetime in lifetimes { try? await lifetime.invalidateAndDrain() }
            for row in children { context.delete(row) }
            context.delete(root)
            context.delete(agent)
            context.delete(baseModel)
            context.delete(provider)
            do { try context.save() }
            catch { Issue.record("Original fixture cleanup failed: \(error)") }
        }
    }

    private func withFixture(_ operation: (Fixture) async throws -> Void) async throws {
        let fixture = try Fixture()
        do { try await operation(fixture) }
        catch {
            let original = error
            await fixture.cleanup()
            throw original
        }
        await fixture.cleanup()
    }

    private func collect(_ stream: AsyncThrowingStream<HanlinConversationUpdate, Error>) async throws
        -> [HanlinConversationUpdate] {
        var result: [HanlinConversationUpdate] = []
        for try await value in stream { result.append(value) }
        return result
    }

    @Test(.timeLimit(.minutes(1)))
    func unmountedOrRetiredSourceCannotCreateAStandaloneConversation() async throws {
        try await withFixture { f in
            let lifetime = try f.makeLifetime(bind: false)
            let center = HanlinWorkflowRunCenter(profileID: f.profile.id,
                application: f.application, lifetime: lifetime)
            let before = Set(try f.application.conversations().map(\.id))
            #expect(throws: HanlinHostError.staleContext) {
                try center.start(f.definition, profile: f.profile, inputs: .object([:]))
            }
            lifetime.invalidate()
            #expect(throws: HanlinHostError.staleContext) {
                try center.start(f.definition, profile: f.profile, inputs: .object([:]))
            }
            #expect(Set(try f.application.conversations().map(\.id)) == before)
            #expect(center.controllers.isEmpty && center.preparingRequests.isEmpty)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func originalChildTargetKeepsItsOwnConversationAndCanonicalWorkflow() async throws {
        try await withFixture { f in
            let lifetime = try f.makeLifetime(), controller = try f.makeController()
            let originalTarget = controller.conversationID
            #expect(originalTarget != f.root.id)
            let values = try await collect(controller.sendWorkflow(f.command,
                profileID: f.profile.id, userInitiated: false, lifetime: lifetime))
            let admissions = values.compactMap { value -> HanlinConversationRunAdmission? in
                if case .admitted(let admission) = value { return admission }
                return nil
            }
            #expect(admissions.count == 1 && admissions.first?.conversationID == originalTarget)
            #expect(values.contains { if case .workflowResult = $0 { return true }; return false })
            try await lifetime.invalidateAndDrain()
            let record = try f.application.record(originalTarget)
            let originals = try HanlinAppAgentSessionOwner.workflowRuns(
                conversation: record, modelContext: f.context, temporary: false)
            #expect(originals.contains {
                $0.definition.id == f.definition.id && $0.state == .completed &&
                $0.parentSession.conversationID == originalTarget
            })
            #expect(f.root.agentChildSDKRecordsData == nil)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func oldRequestRetirementCannotCancelAReplacementOnTheSameController() async throws {
        try await withFixture { f in
            let oldLifetime = try f.makeLifetime(), newLifetime = try f.makeLifetime()
            let controller = try f.makeController(), oldAdmitted = Signal()
            var oldToken: UUID?
            var replacementToken: UUID?
            var replacement: AsyncThrowingStream<HanlinConversationUpdate, Error>?
            var replacementAdmitted = false
            let original = try controller.sendWorkflow(f.command, profileID: f.profile.id,
                userInitiated: false, lifetime: oldLifetime, onAdmission: { _ in
                    oldLifetime.invalidate() // Synchronous exact-token stop before replacement.
                    replacement = try controller.sendWorkflow(f.command, profileID: f.profile.id,
                        userInitiated: false, lifetime: newLifetime, onAdmission: { admission in
                            #expect(admission.conversationID == controller.conversationID)
                            let retained = try #require(oldToken)
                            controller.stop(ifCurrent: retained) // A genuine late old callback.
                            #expect(controller.isRunning)
                            #expect(controller.lastRequestID == replacementToken)
                            replacementAdmitted = true
                        })
                    replacementToken = controller.lastRequestID
                    oldAdmitted.fire()
                })
            oldToken = try #require(controller.lastRequestID)
            let originalConsumer = Task { @MainActor in
                defer { oldAdmitted.fire() }
                return try await collect(original)
            }
            await oldAdmitted.wait()
            #expect(oldToken != replacementToken)
            let joining = Task { @MainActor in try await oldLifetime.invalidateAndDrain() }
            let next = try #require(replacement)
            let newValues = try await collect(next)
            try await joining.value
            do {
                _ = try await originalConsumer.value
                Issue.record("The synchronously retired original request completed as live.")
            } catch { #expect(error is CancellationError || error as? HanlinHostError == .cancelled) }
            #expect(replacementAdmitted)
            #expect(newValues.contains { if case .workflowResult = $0 { return true }; return false })
            #expect(controller.lastRequestID == replacementToken && controller.state == .completed)
            try await newLifetime.invalidateAndDrain()
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func reentrantCenterRegistrationFailureStopsOnlyItsCapturedOriginalToken() async throws {
        try await withFixture { f in
            let originalLifetime = try f.makeLifetime(), replacementLifetime = try f.makeLifetime()
            let center = HanlinWorkflowRunCenter(profileID: f.profile.id,
                application: f.application, lifetime: originalLifetime)
            var originalToken: UUID?
            var replacementToken: UUID?
            var replacement: AsyncThrowingStream<HanlinConversationUpdate, Error>?
            f.source.onValidate = {
                guard originalToken == nil, let controller = center.controllers.values.first,
                      let token = controller.lastRequestID else { return }
                // This is the original validator's real reentrancy seam, after
                // begin() but before the center registers its stream consumer.
                f.source.onValidate = nil
                originalToken = token
                f.controllers.append(controller)
                f.children.append(try f.application.record(controller.conversationID))
                originalLifetime.invalidate()
                replacement = try controller.sendWorkflow(f.command, profileID: f.profile.id,
                    userInitiated: false, lifetime: replacementLifetime)
                replacementToken = controller.lastRequestID
            }
            do {
                try center.start(f.definition, profile: f.profile, inputs: .object([:]))
                Issue.record("The retired center registration was accepted.")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            f.source.onValidate = nil
            let controller = try #require(f.controllers.first)
            #expect(originalToken != nil && originalToken != replacementToken)
            #expect(controller.lastRequestID == replacementToken && controller.isRunning)
            let values = try await collect(#require(replacement))
            try await originalLifetime.invalidateAndDrain()
            #expect(values.contains { if case .workflowResult = $0 { return true }; return false })
            #expect(controller.lastRequestID == replacementToken && controller.state == .completed)
            #expect(center.preparingRequests.isEmpty)
            try await replacementLifetime.invalidateAndDrain()
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func actualOriginalProjectionWriteFailureSurvivesCompletionAndTerminalDrain() async throws {
        try await withFixture { f in
            let lifetime = try f.makeLifetime(), controller = try f.makeController()
            var reachedOriginalAdmission = false
            let stream = try controller.sendWorkflow(f.command, profileID: f.profile.id,
                userInitiated: false, lifetime: lifetime, onAdmission: { _ in
                    reachedOriginalAdmission = true
                    let projection = try #require(controller.projection)
                    let assistant = projection.assistantMessage
                    let originalRecord = assistant.record
                    // Exercise the actual original conditional writer. A changed
                    // inverse cannot authorize a write to this other owned row.
                    assistant.record = f.root
                    defer { assistant.record = originalRecord }
                    try projection.finish(hasCanonicalParts: false, hasStructuredContent: false)
                })
            do { _ = try await collect(stream); Issue.record("Original writer refusal was swallowed.") }
            catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(reachedOriginalAdmission)
            do {
                try await lifetime.invalidateAndDrain()
                Issue.record("The actual projection write failure was lost after stream completion.")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            do {
                try await lifetime.invalidateAndDrain()
                Issue.record("A repeated join changed the retained write failure into success.")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func ordinaryAdmissionRefusalDoesNotBecomeATerminalWriteFailure() async throws {
        try await withFixture { f in
            let lifetime = try f.makeLifetime(), controller = try f.makeController()
            var reachedOriginalAdmission = false
            let stream = try controller.sendWorkflow(f.command, profileID: f.profile.id,
                userInitiated: false, lifetime: lifetime, onAdmission: { _ in
                    reachedOriginalAdmission = true
                    throw HanlinHostError.invalidArguments
                })
            do { _ = try await collect(stream); Issue.record("Original admission refusal disappeared.") }
            catch { #expect(error as? HanlinHostError == .invalidArguments) }
            #expect(reachedOriginalAdmission)
            try await lifetime.invalidateAndDrain()
            try await lifetime.invalidateAndDrain()
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func terminalBeforeOriginalTaskEntryStillJoinsThatTaskAndDoesNotDispatch() async throws {
        try await withFixture { f in
            let lifetime = try f.makeLifetime(), controller = try f.makeController()
            var admitted = false
            let stream = try controller.sendWorkflow(f.command, profileID: f.profile.id,
                userInitiated: false, lifetime: lifetime, onAdmission: { _ in admitted = true })
            lifetime.invalidate() // Same actor turn, before the original task can enter.
            #expect(controller.state == .cancelled)
            try await lifetime.invalidateAndDrain()
            #expect(!admitted && controller.lastWorkflowResult == nil)
            #expect(controller.sessionOwner.session == nil)
            do { _ = try await collect(stream); Issue.record("Cancelled original stream was successful.") }
            catch { #expect(error is CancellationError || error as? HanlinHostError == .cancelled) }
            #expect(try f.application.record(controller.conversationID).messages?.isEmpty != false)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func closedPanelRejectsControlAndExportWithoutRewritingOriginalReceipts() async throws {
        try await withFixture { f in
            let lifetime = try f.makeLifetime(), controller = try f.makeController()
            _ = try await collect(controller.sendWorkflow(f.command, profileID: f.profile.id,
                userInitiated: false, lifetime: lifetime))
            let center = HanlinWorkflowRunCenter(profileID: f.profile.id,
                application: f.application, lifetime: lifetime)
            center.refresh()
            let entry = try #require(center.runs.first { $0.conversationID == controller.conversationID })
            let row = try f.application.record(controller.conversationID)
            let originalBytes = row.agentChildSDKRecordsData
            try await lifetime.invalidateAndDrain()
            #expect(throws: HanlinHostError.staleContext) { _ = try center.exportReceipt(for: entry) }
            do {
                try await center.control(.cancel, entry: entry)
                Issue.record("Terminal panel admitted a new workflow control.")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(row.agentChildSDKRecordsData == originalBytes)
            #expect(center.lastResults.isEmpty && center.cancellationRequests.isEmpty)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func rootOwnerCheckDoesNotRetargetARecordedWorkflowChild() async throws {
        try await withFixture { f in
            let lifetime = try f.makeLifetime(), child = try f.makeController()
            let root = HanlinWorkflowRunCenter(profileID: f.profile.id, application: f.application,
                liveOwner: f.displayedOwner, conversationID: f.root.id, lifetime: lifetime)
            try root.requireSource()
            let foreignOwnerForRoot = HanlinWorkflowRunCenter(profileID: f.profile.id,
                application: f.application, liveOwner: child.sessionOwner,
                conversationID: f.root.id, lifetime: lifetime)
            #expect(throws: HanlinHostError.staleContext) { try foreignOwnerForRoot.requireSource() }
            let wrongConversationForLiveOwner = HanlinWorkflowRunCenter(profileID: f.profile.id,
                application: f.application, liveOwner: f.displayedOwner,
                conversationID: child.conversationID, lifetime: lifetime)
            #expect(throws: HanlinHostError.staleContext) { try wrongConversationForLiveOwner.requireSource() }
            let recordedChild = HanlinWorkflowRunCenter(profileID: f.profile.id,
                application: f.application, conversationID: child.conversationID, lifetime: lifetime)
            try recordedChild.requireSource()
            #expect(child.conversationID != lifetime.conversationID)
            lifetime.invalidate()
            #expect(throws: HanlinHostError.staleContext) { try recordedChild.requireSource() }
        }
    }

}
