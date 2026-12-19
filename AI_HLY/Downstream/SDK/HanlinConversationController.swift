import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import Observation
import SwiftData
import UIKit

public struct HanlinConversationRequest: Sendable {
    public var text: String
    public var modelRecordID: UUID?
    public var images: [Data]
    public var documents: [URL]
    public var urls: [URL]
    public var prompts: [PromptCard]
    public var capabilityAttachments: [HanlinCapabilityAttachment]
    /// An optional upper bound for this turn. nil keeps the original policy;
    /// an explicit empty array permits no tools or Skills.
    public var capabilityRestriction: [HanlinCapabilityAttachment]?
    public var search: Bool
    public var knowledge: Bool
    public var tools: Bool
    public var reasoning: Bool
    public var audio: Bool
    public var planning: Bool
    public var thinkingLength: Int
    public var temperature: Double?
    public var topP: Double?
    public var maxTokens: Int?
    public var historyLimit: Int?
    public var systemMessage: String?
    public var imageSize: String
    public var imageReversePrompt: String
    public var observation: Bool
    /// False for actual event/background admission; no user-initiated OS continuation is requested.
    public var userInitiated: Bool
    /// An original admitted host action. Session validation is unchanged.
    public var interaction: HanlinHostInteractionRequest?

    public init(text: String, modelRecordID: UUID? = nil, images: [Data] = [],
                documents: [URL] = [], urls: [URL] = [], prompts: [PromptCard] = [],
                search: Bool = false, knowledge: Bool = false, tools: Bool = true,
                reasoning: Bool = false, audio: Bool = false, planning: Bool = false,
                thinkingLength: Int = 0, temperature: Double? = nil, topP: Double? = nil,
                maxTokens: Int? = nil, historyLimit: Int? = nil, systemMessage: String? = nil,
                imageSize: String = "square", imageReversePrompt: String = "",
                observation: Bool = false, interaction: HanlinHostInteractionRequest? = nil,
                capabilityAttachments: [HanlinCapabilityAttachment] = [], userInitiated: Bool = true,
                capabilityRestriction: [HanlinCapabilityAttachment]? = nil) {
        self.text = text
        self.modelRecordID = modelRecordID
        self.images = images
        self.documents = documents
        self.urls = urls
        self.prompts = prompts
        self.capabilityAttachments = capabilityAttachments
        self.capabilityRestriction = capabilityRestriction
        self.search = search
        self.knowledge = knowledge
        self.tools = tools
        self.reasoning = reasoning
        self.audio = audio
        self.planning = planning
        self.thinkingLength = thinkingLength
        self.temperature = temperature
        self.topP = topP
        self.maxTokens = maxTokens
        self.historyLimit = historyLimit
        self.systemMessage = systemMessage
        self.imageSize = imageSize
        self.imageReversePrompt = imageReversePrompt
        self.observation = observation
        self.userInitiated = userInitiated
        self.interaction = interaction
    }
}

public struct HanlinConversationApproval: Identifiable, Sendable {
    public let id: UUID
    public let toolName: String
    public let reviewText: String
    public let remembersDecision: Bool

    @MainActor
    init(_ request: HanlinAppToolConsent.Request) {
        id = request.id
        toolName = request.tool
        reviewText = AgentDiagnosticsRedactor.sanitize(
            request.originalArgumentsJSON.map { String(decoding: $0, as: UTF8.self) } ?? "{}")
        remembersDecision = request.remembersDecision
    }
}

public enum HanlinConversationControllerState: Equatable, Sendable {
    case idle, preparing, streaming, completed, cancelled
    case failed(String)
}

/// Actual row and UI activity identifiers, admitted before provider or tool dispatch.
/// Saved conversations persist them; an explicit temporary owner retains them in memory.
public struct HanlinConversationRunAdmission: Codable, Hashable, Sendable {
    public let conversationID: UUID
    public let responseRowID: UUID
    public let uiRunID: UUID
    public let profileID: UUID?
}

/// The selected value for the existing standalone Host admission. This carries
/// no Session, store or execution authority; the owner revalidates the profile.
@MainActor
enum HanlinStandaloneAgentHostCommand: Sendable {
    case workflow(HanlinAgentWorkflowCommand)
    case team(id: UUID, revision: Int, inputs: HanlinJSONValue, assignments: [UUID: UUID])

    var toolAlias: String {
        switch self {
        case .workflow: HanlinAgentWorkflowTools.managementName
        case .team: HanlinAgentAssistantToolExports.delegationName
        }
    }
    var teamAssignmentSource: HanlinAgentTeamAssignmentSource {
        switch self { case .workflow: .parent; case .team: .user }
    }
    var workEventID: String {
        switch self { case .workflow: "workflow:admitted"; case .team: "team:admitted" }
    }
    var cancellationDescription: String {
        switch self {
        case .workflow: "The workflow operation was cancelled."
        case .team: "The team operation was cancelled."
        }
    }
    func validate(profile: HanlinAgentProfile) throws {
        if case .team(let id, let revision, let inputs, let assignments) = self {
            guard revision > 0, case .object = inputs,
                  let definition = profile.teams.first(where: { $0.id == id }),
                  definition.revision == revision else { throw HanlinHostError.staleContext }
            try definition.validate(ownerAgentID: profile.id)
            try HanlinHostSchemaValidation(schemaJSON: definition.inputSchema.canonicalJSONData(limits: .unbounded))
                .validate(argumentsJSON: inputs.canonicalJSONData(limits: .unbounded))
            let candidates = Dictionary(uniqueKeysWithValues: definition.members.compactMap { member in
                member.routing.map { (member.id, Set($0.candidates.map(\.agentID))) }
            })
            guard assignments.allSatisfy({ candidates[$0.key]?.contains($0.value) == true }) else {
                throw HanlinHostError.invalidArguments
            }
        }
    }
    func arguments() throws -> HanlinJSONValue {
        switch self {
        case .workflow(let command): try HanlinAgentWorkflowTools.json(command)
        case .team(let id, let revision, let inputs, let assignments):
            .object(["operation": .string("run"), "team_id": .string(id.uuidString.lowercased()),
                "expected_revision": .integer(Int64(revision)), "inputs": inputs,
                "assignments": .array(assignments.sorted { $0.key.uuidString < $1.key.uuidString }.map { member in
                    .object(["member_id": .string(member.key.uuidString.lowercased()),
                             "agent_id": .string(member.value.uuidString.lowercased())]) })])
        }
    }
}

public enum HanlinConversationUpdate: Sendable {
    case state(HanlinConversationControllerState)
    case admitted(HanlinConversationRunAdmission)
    case workflowResult(HanlinJSONValue)
    case teamResult(HanlinJSONValue)
    case message(HanlinConversationMessageSnapshot)
    case agentEvent(HanlinAgentEvent)
    case approval(HanlinConversationApproval?)
}

enum HanlinConversationTurnOutcome: Equatable, Sendable {
    case completed(text: String)
    case failed
    case cancelled

    static func resolve(persistedReply: String?, status: String?, stillCurrent: Bool) -> Self {
        guard stillCurrent, status != "cancelled" else { return .cancelled }
        guard status == "completed", let persistedReply,
              !persistedReply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .failed }
        return .completed(text: persistedReply)
    }
}

enum HanlinConversationTurnEvent: Equatable, Sendable {
    case admitted(groupID: UUID)
    case finished(groupID: UUID, outcome: HanlinConversationTurnOutcome)
}

/// Observes one submission on the original ChatView send path. The host
/// publishes only after its real admission and terminal projection steps.
@MainActor
final class HanlinConversationTurnEvents {
    private(set) var admittedGroupID: UUID?
    private var onEvent: (@MainActor (HanlinConversationTurnEvent) -> Void)?

    let isLive: Bool
    weak var livePresentation: HanlinLivePresentation?
    private var onPartial: (@MainActor (UUID, String) -> Void)?
    private var revokeLiveLease: (@MainActor () -> Void)?
    var onApprovalFocus: (@MainActor () -> Void)?

    init(isLive: Bool = false, onPartial: (@MainActor (UUID, String) -> Void)? = nil,
         onEvent: @escaping @MainActor (HanlinConversationTurnEvent) -> Void) {
        self.isLive = isLive
        self.onPartial = onPartial
        self.onEvent = onEvent
    }

    @discardableResult
    func admit(groupID: UUID, revoke: (@MainActor () -> Void)? = nil) -> Bool {
        guard admittedGroupID == nil, let onEvent else { return false }
        admittedGroupID = groupID
        if isLive { revokeLiveLease = revoke }
        onEvent(.admitted(groupID: groupID))
        return true
    }

    /// End only the originally admitted live producer, even if its composer
    /// has been replaced. Close callbacks before revocation can reenter.
    func cancelLive(groupID: UUID) -> Bool {
        guard isLive, admittedGroupID == groupID, let revokeLiveLease else { return false }
        invalidate()
        revokeLiveLease()
        return true
    }

    func focusApproval(groupID: UUID) {
        guard isLive, admittedGroupID == groupID, let onApprovalFocus else { return }
        invalidate()
        onApprovalFocus()
    }

    /// Display-only, from the admitted assistant row. Never use partials for TTS.
    func update(groupID: UUID, visibleReply: String) {
        guard isLive, admittedGroupID == groupID, onEvent != nil else { return }
        onPartial?(groupID, visibleReply)
    }

    @discardableResult
    func finish(groupID: UUID, outcome: HanlinConversationTurnOutcome) -> Bool {
        guard admittedGroupID == groupID, let onEvent else { return false }
        // Close before calling the host so reentrant or late work cannot emit twice.
        invalidate()
        onEvent(.finished(groupID: groupID, outcome: outcome))
        return true
    }

    /// Close observation without cancelling or otherwise altering the original turn.
    func invalidate() {
        revokeLiveLease = nil
        onApprovalFocus = nil
        onPartial = nil
        onEvent = nil
    }
}

public enum HanlinConversationControllerError: LocalizedError {
    case invalidImage, unavailableModel, emptyResponse

    public var errorDescription: String? {
        switch self {
        case .invalidImage: "An attached image could not be decoded."
        case .unavailableModel: "The selected original model is unavailable in this application context."
        case .emptyResponse: "The model returned no visible content."
        }
    }
}

/// Runs the original APIManager and HanlinAppAgentSessionOwner without mounting
/// any SwiftUI view. Its stream projection is the same implementation ChatView
/// uses, including tools, MCP, skills, reasoning, sources and rich message data.
@MainActor @Observable
public final class HanlinConversationController {
    public let conversationID: UUID
    public private(set) var state: HanlinConversationControllerState = .idle
    public private(set) var messages: [HanlinConversationMessageSnapshot] = []
    public private(set) var pendingApproval: HanlinConversationApproval?
    public private(set) var operationalState = ""
    public private(set) var operationalDescription = ""
    public private(set) var lastAdmission: HanlinConversationRunAdmission?
    public private(set) var lastWorkflowResult: HanlinJSONValue?
    public private(set) var lastTeamResult: HanlinJSONValue?
    public var isRunning: Bool { state == .preparing || state == .streaming }
    public var isTemporary: Bool { temporaryOwner != nil }

    @ObservationIgnored let application: HanlinApplicationContext
    @ObservationIgnored fileprivate let temporaryOwner: HanlinTemporaryConversationOwner?
    @ObservationIgnored let sessionOwner: HanlinAppAgentSessionOwner
    @ObservationIgnored private let sceneID: UUID
    @ObservationIgnored private let runLifecycle: AgentRunLifecycleCoordinator
    @ObservationIgnored private let richPresentation: HanlinAppRichPresentation
    @ObservationIgnored private let chatEngineFactory: (() -> HanlinChatEngine)?
    #if HANLIN_A2UI_POC
    @ObservationIgnored let nativePresentation: HanlinA2UIAppPresentation
    #endif
    @ObservationIgnored private var conversationWasDeleted = false
    @ObservationIgnored private var activeToken: UUID?
    /// Original begin identity survives completion. Late host cleanup can
    /// distinguish a newer request even before that request reaches admission.
    @ObservationIgnored private(set) var lastRequestID: UUID?
    /// The exact weak source survives normal EOF with this original begin token.
    /// Removing a drained DisplayedRequest must not turn supplied provenance into nil.
    @ObservationIgnored private var lastRequestSource:
        (beginToken: UUID, binding: HanlinWorkspaceLifetimeBinding)?
    @ObservationIgnored private var activeLease: HanlinConversationRunLease?
    @ObservationIgnored private var activeTask: Task<Void, Never>?
    @ObservationIgnored private var continuation: AsyncThrowingStream<HanlinConversationUpdate, Error>.Continuation?
    @ObservationIgnored private var apiManager: APIManager?
    @ObservationIgnored var projection: HanlinConversationStreamProjection?

    /// References to one actual request, never a second controller or producer.
    /// A later request may use this controller while this predecessor's tails drain.
    @MainActor
    private final class DisplayedRequest {
        let token: UUID
        weak var lifetime: HanlinConversationLifetime?
        let displayedSource: HanlinWorkspaceLifetimeBinding
        var task: Task<Void, Never>?
        var manager: APIManager?
        var projection: HanlinConversationStreamProjection?
        var invalidation: Task<Void, Error>?
        var producer: Task<Void, Never>?
        var diagnostics: [Task<Void, Never>] = []
        var metadata: [Task<Void, Never>] = []
        var snapshotDrains: [HanlinConversationLifetime.TerminalDrain] = []
        var failure: (any Error)?
        var finished = false

        init(token: UUID, lifetime: HanlinConversationLifetime) {
            self.token = token
            self.lifetime = lifetime
            displayedSource = HanlinWorkspaceLifetimeBinding(lifetime)
        }

        func requireSource(in application: HanlinApplicationContext) throws {
            guard let lifetime, lifetime.context === application else {
                throw HanlinHostError.staleContext
            }
            try lifetime.validateMountedSource()
        }

        func rememberFailure(_ error: any Error) {
            failure = failure ?? error
        }

        func join() async throws {
            let original = task
            if let original { await original.value }
            guard finished else { throw HanlinHostError.unresolvedWrite }
            if let failure { throw failure }
        }
    }

    @ObservationIgnored private var displayedRequests: [UUID: DisplayedRequest] = [:]

    init(application: HanlinApplicationContext, conversationID: UUID,
         temporaryOwner: HanlinTemporaryConversationOwner? = nil,
         chatEngineFactory: (() -> HanlinChatEngine)? = nil) throws {
        self.application = application
        self.conversationID = conversationID
        self.temporaryOwner = temporaryOwner
        self.chatEngineFactory = chatEngineFactory
        let record: ChatRecords
        if let temporaryOwner {
            try temporaryOwner.requireCurrent(in: application)
            guard temporaryOwner.conversationID == conversationID else { throw HanlinHostError.staleContext }
            record = temporaryOwner.record
        } else {
            record = try application.record(conversationID)
        }
        sessionOwner = temporaryOwner?.sessionOwner ?? HanlinAppAgentSessionOwner()
        sceneID = temporaryOwner?.sceneID ?? UUID()
        runLifecycle = temporaryOwner?.runLifecycle ?? AgentRunLifecycleCoordinator()
        richPresentation = temporaryOwner?.richPresentation ?? HanlinAppRichPresentation()
        messages = (record.messages ?? []).sorted { $0.timestamp < $1.timestamp }
            .map(HanlinConversationMessageSnapshot.init)
        #if HANLIN_A2UI_POC
        nativePresentation = temporaryOwner?.nativePresentation ?? HanlinA2UIAppPresentation()
        sessionOwner.presentation = nativePresentation
        #endif
        sessionOwner.onAgentEvent = { [weak self] event in
            self?.continuation?.yield(.agentEvent(event))
        }
        sessionOwner.onApprovalEvent = { [weak self] rowID, approval in
            guard let self, let projection, activeToken != nil,
                  rowID == projection.groupBeginMessage.id else { return }
            do { try self.temporaryOwner?.requireCurrent(in: self.application) }
            catch { return }
            projection.agentCoordinator.consume([.toolApprovalChanged(approval)])
            projection.groupBeginMessage.agentRun = projection.agentCoordinator.run
            pendingApproval = approval.disposition == .awaiting || approval.disposition == .providerRequired
                ? sessionOwner.consent.pending.map(HanlinConversationApproval.init) : nil
            continuation?.yield(.approval(pendingApproval))
            publish(projection)
        }
    }

    /// Consume the returned stream. Cancellation of that consumer stops only
    /// this admitted run; late work cannot cancel a later send.
    public func send(_ request: HanlinConversationRequest,
                     onAdmission: (@MainActor (HanlinConversationRunAdmission) throws -> Void)? = nil) throws
        -> AsyncThrowingStream<HanlinConversationUpdate, Error> {
        try begin(request, hostOperation: nil, onAdmission: onAdmission)
    }

    /// Executes the original workflow Host tool using the same owner, projection and rows.
    /// A deterministic workflow does not need a provider/model request.
    public func sendWorkflow(_ command: HanlinAgentWorkflowCommand, profileID: UUID,
                             userInitiated: Bool = true,
                             lifetime: HanlinConversationLifetime? = nil,
                             onAdmission: (@MainActor (HanlinConversationRunAdmission) throws -> Void)? = nil) throws
        -> AsyncThrowingStream<HanlinConversationUpdate, Error> {
        try begin(.init(text: "", modelRecordID: profileID, observation: true, userInitiated: userInitiated),
                  hostOperation: .workflow(command), onAdmission: onAdmission, lifetime: lifetime)
    }

    /// Starts the user's selected saved team through the existing Host tool. The
    /// immutable assignment source belongs only to this standalone parent; each
    /// real child keeps its separate model-origin capability session.
    public func sendTeam(teamID: UUID, expectedRevision: Int, profileID: UUID,
                         inputs: HanlinJSONValue = .object([:]), assignments: [UUID: UUID] = [:],
                         userInitiated: Bool = true,
                         onAdmission: (@MainActor (HanlinConversationRunAdmission) throws -> Void)? = nil) throws
        -> AsyncThrowingStream<HanlinConversationUpdate, Error> {
        guard expectedRevision > 0, case .object = inputs else { throw HanlinHostError.invalidArguments }
        return try begin(.init(text: "", modelRecordID: profileID, observation: true, userInitiated: userInitiated),
            hostOperation: .team(id: teamID, revision: expectedRevision, inputs: inputs, assignments: assignments),
            onAdmission: onAdmission)
    }

    private func begin(_ request: HanlinConversationRequest, hostOperation: HanlinStandaloneAgentHostCommand?,
                       onAdmission: (@MainActor (HanlinConversationRunAdmission) throws -> Void)?,
                       lifetime: HanlinConversationLifetime? = nil) throws
        -> AsyncThrowingStream<HanlinConversationUpdate, Error> {
        if let lifetime {
            guard lifetime.context === application else { throw HanlinHostError.staleContext }
            try lifetime.validateMountedSource()
        }
        guard !conversationWasDeleted else { throw HanlinApplicationError.conversationNotFound(conversationID) }
        guard activeToken == nil else { throw HanlinHostError.duplicateInvocation }
        _ = try currentRecord()
        let lease = try HanlinConversationRunLease.acquire(container: application.modelContainer,
            conversationID: conversationID)
        let token = UUID()
        let displayed = lifetime.map { DisplayedRequest(token: token, lifetime: $0) }
        if let lifetime, let displayed {
            do {
                try lifetime.retainOriginalRetirement(id: token) { [weak self, displayed] in
                    self?.retireDisplayedRequest(displayed)
                    return { try await displayed.join() }
                }
            } catch {
                lease.release()
                throw error
            }
            displayedRequests[token] = displayed
        }
        activeLease = lease
        activeToken = token
        lastRequestID = token
        lastRequestSource = (token, displayed?.displayedSource ?? HanlinWorkspaceLifetimeBinding(nil))
        temporaryOwner?.recordRequest(token)
        activeLease?.onRevoke { [weak self] in self?.stop(ifCurrent: token) }
        state = .preparing
        lastAdmission = nil; lastWorkflowResult = nil; lastTeamResult = nil
        return AsyncThrowingStream { continuation in
            self.continuation = continuation
            continuation.yield(.state(.preparing))
            continuation.onTermination = { [weak self] termination in
                if case .cancelled = termination {
                    Task { @MainActor in self?.stop(ifCurrent: token) }
                }
            }
            let original = Task { [self] in
                await HanlinConversationLifetime.withOriginalExecution(lifetime: lifetime) {
                    await perform(request, hostOperation: hostOperation, onAdmission: onAdmission,
                        token: token, continuation: continuation)
                    if let displayed { await finishDisplayedRequest(displayed) }
                }
            }
            activeTask = original
            displayed?.task = original
        }
    }

    public func stop() {
        guard let token = activeToken else { return }
        stop(ifCurrent: token)
    }

    /// Answers the original pending consent, preserving remembered-vs-once
    /// semantics and its original deadline/current-session checks.
    public func answerApproval(id: UUID, allowed: Bool) throws {
        try temporaryOwner?.requireCurrent(in: application)
        if let token = activeToken { try displayedRequests[token]?.requireSource(in: application) }
        guard activeToken != nil, sessionOwner.consent.pending?.id == id else {
            throw HanlinHostError.staleContext
        }
        sessionOwner.consent.answer(id: id, allowed: allowed)
    }


    /// Captures an existing canonical run. An optional target must be this
    /// owner's original root or one of its already admitted child Sessions.
    public func interventionScope(for session: HanlinHostSession? = nil) throws -> HanlinAgentInterventionScope {
        let captured = try interventionRequest()
        return try sessionOwner.interventionScope(target: session, request: captured.request,
                                                   modelContext: application.modelContainer.mainContext)
    }

    /// Forwards the original UUID, payload and sequence unchanged. The returned
    /// receipt records original queue admission, not provider output or a tool effect.
    /// Cancelling this caller does not withdraw an already submitted request.
    public func submitIntervention(_ intervention: HanlinAgentInterventionRequest) async throws
        -> HanlinAgentInterventionEvent {
        let captured = try interventionRequest()
        let receipt = try await sessionOwner.submitIntervention(intervention, request: captured.request,
                                                                modelContext: application.modelContainer.mainContext)
        try requireInterventionRequest(captured)
        return receipt
    }

    /// Reads the original ordered receipts without resuming or recreating a run.
    public func interventionEvents(in scope: HanlinAgentInterventionScope) async throws
        -> [HanlinAgentInterventionEvent] {
        let captured = try interventionRequest()
        let events = try await sessionOwner.interventionEvents(in: scope, request: captured.request,
                                                               modelContext: application.modelContainer.mainContext)
        try requireInterventionRequest(captured)
        return events
    }

    private func interventionRequest() throws
        -> (request: HanlinAppAgentSessionOwner.Request, beginToken: UUID) {
        try Task.checkCancellation()
        guard !conversationWasDeleted, let admission = lastAdmission, let beginToken = lastRequestID,
              let source = lastRequestSource, source.beginToken == beginToken,
              admission.conversationID == conversationID else { throw HanlinHostError.staleContext }
        _ = try source.binding.requireCurrent(application: application)
        let record = try currentRecord()
        // The controller's begin token and the coordinator's UI run are distinct
        // original identities. Capture both; neither can stand in for the other.
        return (.init(conversation: record, conversationID: conversationID, sceneID: sceneID,
                      rowID: admission.responseRowID, uiRunID: admission.uiRunID,
                      temporary: isTemporary, interaction: nil, displayedSource: source.binding), beginToken)
    }

    private func requireInterventionRequest(
        _ captured: (request: HanlinAppAgentSessionOwner.Request, beginToken: UUID)) throws {
        let current = try interventionRequest(), request = captured.request
        guard current.beginToken == captured.beginToken,
              current.request.conversation === request.conversation,
              current.request.uiRunID == request.uiRunID, current.request.rowID == request.rowID,
              current.request.sceneID == request.sceneID, current.request.temporary == request.temporary,
              current.request.displayedSource.matches(request.displayedSource) else {
            throw HanlinHostError.staleContext
        }
    }

    public func refreshHistory() throws {
        guard !conversationWasDeleted else { throw HanlinApplicationError.conversationNotFound(conversationID) }
        guard activeToken == nil else { throw HanlinHostError.duplicateInvocation }
        let record = try currentRecord()
        messages = (record.messages ?? []).sorted { $0.timestamp < $1.timestamp }
            .map(HanlinConversationMessageSnapshot.init)
    }

    func conversationDidChange(_ change: HanlinConversationMutation.Change) {
        switch change.kind {
        case .deleted:
            stop()
            conversationWasDeleted = true
            messages = []
            pendingApproval = nil
        case .historyCleared:
            // The writer already revoked the old turn synchronously.
            try? refreshHistory()
        case .metadata:
            guard let messageID = change.messageID,
                  let row = try? currentRecord(),
                  let announcement = row.messages?.first(where: { $0.id == messageID }) else { return }
            if let projection {
                if !projection.messages.contains(where: { $0.id == messageID }) {
                    projection.messages.append(announcement)
                }
                publish(projection)
            } else { try? refreshHistory() }
        }
    }

    /// Internal callers retain the original begin token; never select a new send.
    func stop(ifCurrent token: UUID) {
        guard activeToken == token else { return }
        let displayed = displayedRequests[token]
        displayed?.manager = apiManager
        displayed?.projection = projection
        activeToken = nil
        activeLease?.release()
        activeLease = nil
        sessionOwner.cancel()
        let manager = apiManager
        manager?.cancelCurrentRequest()
        // Capture this exact tail NOW, after synchronous cancellation. A later
        // invalidateAndDrain on the shared owner could cancel a newer request.
        displayed?.invalidation = sessionOwner.retainedInvalidationTail
        displayed?.producer = manager?.retainedAgentProducerTail
        retainTemporaryProducerTail(manager)
        activeTask?.cancel()
        if let activeTask { temporaryOwner?.trackRetirement(activeTask) }
        if let projection {
            projection.cancel()
            synchronizePresentation(projection)
            publish(projection)
        }
        pendingApproval = nil
        state = .cancelled
        continuation?.yield(.approval(nil))
        continuation?.yield(.state(.cancelled))
        continuation?.finish(throwing: CancellationError())
        if let displayed {
            // Include the original synchronous cancellation/projection updates,
            // before this controller can admit a successor request.
            captureSnapshotWrites(for: displayed)
        }
        continuation = nil
        activeTask = nil
        apiManager = nil
        projection = nil
        let diagnostics = Task { _ = await manager?.completeAgentDiagnostics(status: "cancelled") }
        temporaryOwner?.trackRetirement(diagnostics)
        displayed?.diagnostics.append(diagnostics)
    }

    private func captureSnapshotWrites(for original: DisplayedRequest) {
        guard let projection = original.projection else { return }
        // state(for:) is called for this exact original group-begin message.
        // assistantMessage can advance; it is not the initialization's identity.
        original.snapshotDrains.append(richPresentation.captureSnapshotWritesForDrain(
            for: projection.groupBeginMessage, conversation: projection.chatRecord))
    }

    private func retireDisplayedRequest(_ original: DisplayedRequest) {
        // Only this token may synchronously close the controller's current owner.
        // Completed predecessors keep their captured tails, never a new selection.
        stop(ifCurrent: original.token)
        original.task?.cancel()
        original.producer?.cancel()
        for task in original.metadata { task.cancel() }
    }

    private func finishDisplayedRequest(_ original: DisplayedRequest) async {
        if let invalidation = original.invalidation {
            do { try await invalidation.value }
            catch { original.rememberFailure(error) }
        }
        let producer = original.producer ?? original.manager?.retainedAgentProducerTail
        if let producer { await producer.value }
        for task in original.diagnostics { await task.value }
        for task in original.metadata { await task.value }
        for drain in original.snapshotDrains {
            do { try await drain() }
            catch { original.rememberFailure(error) }
        }
        do { try original.projection?.requireNoPersistenceFailure() }
        catch { original.rememberFailure(error) }
        original.finished = true
        if let failure = original.failure { original.lifetime?.rememberWriteFailure(failure) }
        original.lifetime?.originalRetirementFinished(original.token)
        if displayedRequests[original.token] === original {
            displayedRequests.removeValue(forKey: original.token)
        }
        original.task = nil
        original.manager = nil
        original.projection = nil
        original.invalidation = nil
        original.producer = nil
        original.diagnostics.removeAll()
        original.metadata.removeAll()
        original.snapshotDrains.removeAll()
    }

    private func perform(_ request: HanlinConversationRequest, hostOperation: HanlinStandaloneAgentHostCommand?,
                         onAdmission: (@MainActor (HanlinConversationRunAdmission) throws -> Void)?, token: UUID,
                         continuation: AsyncThrowingStream<HanlinConversationUpdate, Error>.Continuation) async {
        defer {
            if activeToken == token {
                if let displayed = displayedRequests[token] {
                    displayed.manager = apiManager
                    displayed.projection = projection
                    displayed.invalidation = sessionOwner.retainedInvalidationTail
                    displayed.producer = apiManager?.retainedAgentProducerTail
                    captureSnapshotWrites(for: displayed)
                }
                activeLease?.release()
                activeLease = nil
                activeToken = nil
                activeTask = nil
                apiManager = nil
                projection = nil
                self.continuation = nil
                pendingApproval = nil
            }
        }
        do {
            if displayedRequests[token] != nil { try requireCurrent(token) }
            await application.prepareApplication()
            try requireCurrent(token)
            let context = application.modelContainer.mainContext
            let record = try currentRecord()
            let models = try context.fetch(FetchDescriptor<AllModels>(
                sortBy: [SortDescriptor(\AllModels.position, order: .forward)]))
            let model: AllModels
            let access = HanlinApplicationModelAccess(context: context)
            if let requested = request.modelRecordID ?? record.selectedModelID {
                model = try access.model(requested)
            } else {
                let selected = record.useModel ?? -1
                let index = models.indices.contains(selected) && !models[selected].isHidden
                    ? selected : HanlinDefaultChatPolicy.defaultModelIndex(in: models)
                guard let index, models.indices.contains(index) else {
                    throw HanlinConversationControllerError.unavailableModel
                }
                model = models[index]
            }
            try access.requireSelectable(model)
            guard let modelName = model.name else { throw HanlinConversationControllerError.unavailableModel }
            let admittedProfile = try model.agentProfileSnapshot()
            let capabilityCatalog = HanlinComposerCapabilities.catalog(agentModels: models)
            try HanlinComposerCapabilities.validate(request.capabilityAttachments, catalog: capabilityCatalog)
            if let restriction = request.capabilityRestriction {
                try HanlinComposerCapabilities.validate(restriction, catalog: capabilityCatalog)
            }
            if !request.capabilityAttachments.isEmpty && !model.supportsToolUse {
                throw HanlinComposerCapabilityError.toolsUnsupported
            }
            let capabilityData = request.capabilityAttachments.isEmpty ? nil : try JSONEncoder().encode(request.capabilityAttachments)
            let images = try request.images.map { data in
                guard let image = UIImage(data: data) else { throw HanlinConversationControllerError.invalidImage }
                return image
            }
            if sessionOwner.session == nil {
                try await sessionOwner.restoreHistory(conversation: record, conversationID: conversationID,
                    sceneID: sceneID, temporary: isTemporary, modelContext: context)
            }
            try requireCurrent(token)
            var rows = (record.messages ?? []).sorted { $0.timestamp < $1.timestamp }
            if !request.observation {
                let user = ChatMessages(role: "user", text: request.text, images: images,
                    reasoning: "", documents: request.documents.map(\.absoluteString),
                    modelName: model.name, modelDisplayName: model.displayName,
                    timestamp: Date(), record: record)
                user.promptUse = request.prompts.isEmpty ? nil : request.prompts
                user.capabilityAttachmentsData = capabilityData
                try insert(user)
                rows.append(user)
            }
            let input = HanlinConversationStreamProjection.requestMessages(
                from: rows, limit: request.historyLimit ?? record.maxMessagesNum)
            let groupID = UUID()
            let assistant = ChatMessages(role: "assistant", text: "", reasoning: "",
                modelName: model.name, modelDisplayName: model.displayName,
                groupID: groupID, timestamp: Date(), record: record)
            try insert(assistant)
            rows.append(assistant)
            let coordinator = AgentRunCoordinator(groupID: groupID,
                providerID: model.company, modelID: modelName)
            assistant.agentRun = coordinator.run
            let projection = HanlinConversationStreamProjection(record: record, context: context,
                messages: rows, assistant: assistant, coordinator: coordinator, lease: activeLease,
                temporaryOwner: temporaryOwner)
            self.projection = projection
            displayedRequests[token]?.projection = projection
            let manager = APIManager(context: context, chatEngineFactory: chatEngineFactory, agentSessionOwner: sessionOwner,
                runLifecycle: runLifecycle, userInitiated: request.userInitiated, expectedAgentProfile: admittedProfile)
            manager.presentationInstructions = richPresentation.instructions(
                conversation: record, conversationID: conversationID)
            _ = richPresentation.state(for: assistant, conversation: record,
                conversationID: conversationID, context: context, temporary: isTemporary)
            if let displayed = displayedRequests[token] {
                // Capture the exact initial queue object before its dispatch can
                // finish; later global presentation failures belong to other turns.
                captureSnapshotWrites(for: displayed)
            }
            apiManager = manager
            displayedRequests[token]?.manager = manager
            let originalRequest = HanlinAppAgentSessionOwner.Request(
                conversation: record, conversationID: conversationID, sceneID: sceneID,
                rowID: assistant.id, uiRunID: coordinator.runID, temporary: isTemporary,
                interaction: request.interaction, displayedSource: displayedRequests[token]?.displayedSource)
            var originalToolScope = await MCPRuntimeProvider.shared.requestScope(chatID: conversationID, temporary: isTemporary)
            originalToolScope.capabilityRestriction = request.capabilityRestriction
            let toolScope = try HanlinComposerCapabilities.scope(originalToolScope,
                attachments: request.capabilityAttachments, catalog: capabilityCatalog)
            try requireCurrent(token)
            state = .streaming
            continuation.yield(.state(.streaming))
            publish(projection)
            try requireCurrent(token)
            let buffer = HanlinChatStreamBuffer { [weak self] chunk in
                guard let self, activeToken == token else { return }
                projection.consume(chunk, hasCanonicalParts: hasCanonicalParts(projection))
                synchronizePresentation(projection)
                publish(projection)
            }
            do {
                let admission = HanlinConversationRunAdmission(conversationID: conversationID,
                    responseRowID: assistant.id, uiRunID: coordinator.runID,
                    profileID: model.identity == "agent" ? model.id : nil)
                // A host queue can persist these real IDs atomically before dispatch.
                do {
                    if let temporaryOwner { try temporaryOwner.replaceProjection(rows) }
                    else { try context.save() }
                } catch {
                    displayedRequests[token]?.rememberFailure(error)
                    throw error
                }
                try onAdmission?(admission)
                // The original host callback can synchronously retire its source.
                if displayedRequests[token] != nil { try requireCurrent(token) }
                lastAdmission = admission
                continuation.yield(.admitted(admission))
                if let hostOperation {
                    guard model.identity == "agent" else { throw HanlinHostError.invalidArguments }
                    let value = try await manager.executeStandaloneHostOperation(hostOperation, profileID: model.id,
                        request: originalRequest, onStreamData: { chunk in buffer.append(chunk) })
                    try requireCurrent(token)
                    switch hostOperation {
                    case .workflow:
                        lastWorkflowResult = value
                        continuation.yield(.workflowResult(value))
                    case .team:
                        lastTeamResult = value
                        continuation.yield(.teamResult(value))
                    }
                } else {
                    let stream = try await manager.sendStreamRequest(messages: input, modelName: modelName,
                        modelRecordID: model.id, groupID: groupID, runID: coordinator.runID,
                        ifSearch: model.supportsSearch && request.search,
                        ifKnowledge: model.supportsSearch && request.knowledge,
                        ifToolUse: model.supportsToolUse && (request.tools || !request.capabilityAttachments.isEmpty), assistantToolScope: toolScope,
                        ifThink: model.supportsReasoning && request.reasoning,
                        ifAudio: model.supportsVoiceGen && request.audio,
                        ifPlanning: !model.supportsReasoning && request.planning,
                        thinkingLength: request.thinkingLength, isObservation: request.observation,
                        temperature: request.temperature ?? record.temperature,
                        topP: request.topP ?? record.topP, maxTokens: request.maxTokens ?? record.maxTokens,
                        canvasData: record.canvas ?? CanvasData(),
                        selectedURLs: request.interaction == nil ? request.urls.map(\.absoluteString) : [],
                        selectedPromptsContent: request.interaction == nil ? request.prompts.map(\.content) : [],
                        systemMessage: request.systemMessage ?? (record.useSystemMessage ? "Default" : record.systemMessage ?? ""),
                        selectedImageSize: request.imageSize, imageReversePrompt: request.imageReversePrompt,
                        agentSDKRequest: originalRequest)
                    for try await chunk in stream {
                        try requireCurrent(token)
                        buffer.append(chunk)
                    }
                }
                buffer.flush()
                buffer.cancel()
            } catch {
                buffer.flush()
                buffer.cancel()
                throw error
            }
            try requireCurrent(token)
            do {
                try projection.finish(hasCanonicalParts: hasCanonicalParts(projection),
                                      hasStructuredContent: hasStructuredContent(projection))
            } catch {
                projection.appendPersistenceError(error)
                synchronizePresentation(projection)
                publish(projection)
                state = .failed(error.localizedDescription)
                continuation.yield(.state(state))
                retainTemporaryProducerTail(manager)
                let diagnostics = Task { await manager.completeAgentDiagnostics(status: projection.completionStatus) }
                temporaryOwner?.trackRetirement(diagnostics)
                displayedRequests[token]?.diagnostics.append(diagnostics)
                displayedRequests[token]?.rememberFailure(error)
                continuation.finish(throwing: error)
                return
            }
            synchronizePresentation(projection)
            publish(projection)
            state = projection.completionStatus == "completed"
                ? .completed : .failed(HanlinConversationControllerError.emptyResponse.localizedDescription)
            continuation.yield(.state(state))
            retainTemporaryProducerTail(manager)
            let diagnostics = Task { await manager.completeAgentDiagnostics(status: projection.completionStatus) }
            temporaryOwner?.trackRetirement(diagnostics)
            displayedRequests[token]?.diagnostics.append(diagnostics)
            if projection.completionStatus == "completed" {
                activeLease?.release()
                activeLease = nil
                if !request.observation && !isTemporary {
                    let displayed = displayedRequests[token]
                    let metadata = HanlinConversationAutoMetadata.schedule(for: record, messages: projection.messages,
                        in: context, fallbackModelID: model.id, lifetime: displayed?.lifetime)
                    displayed?.metadata.append(metadata) // Original optional failure policy is unchanged.
                }
                continuation.finish()
            }
            else { continuation.finish(throwing: HanlinConversationControllerError.emptyResponse) }
        } catch {
            if Self.retainsDisplayedOperationFailure(error) {
                displayedRequests[token]?.rememberFailure(error)
            }
            guard activeToken == token else { return }
            if error is CancellationError || Task.isCancelled {
                stop(ifCurrent: token)
                return
            }
            if let projection {
                projection.fail(error)
                synchronizePresentation(projection)
                publish(projection)
            }
            state = .failed(error.localizedDescription)
            continuation.yield(.state(state))
            let manager = apiManager
            retainTemporaryProducerTail(manager)
            let diagnostics = Task { _ = await manager?.completeAgentDiagnostics(status: "failed", error: error) }
            temporaryOwner?.trackRetirement(diagnostics)
            displayedRequests[token]?.diagnostics.append(diagnostics)
            continuation.finish(throwing: error)
        }
    }

    /// Called only for the original operation's error, never to erase a captured
    /// writer failure. Projection, snapshot and exact save/drain errors are retained
    /// separately, even when their concrete error is staleContext or cancellation.
    static func retainsDisplayedOperationFailure(_ error: any Error) -> Bool {
        if let failure = error as? HanlinAgentHostOperationFailure {
            return failure.effectState == .uncertain || failure.effectState == .confirmedCommitted
        }
        if error is CancellationError || error is HanlinAgentProfileError ||
            error is HanlinConversationControllerError { return false }
        if let original = error as? HanlinHostError {
            switch original {
            case .unresolvedWrite, .storeConflict, .invalidRecord, .storageLimitExceeded: return true
            default: return false // Original admission/refusal/cancellation, no write-failure waiver.
            }
        }
        // An unknown original operation error is not evidence of no effect.
        return true
    }

    private func requireCurrent(_ token: UUID) throws {
        try Task.checkCancellation()
        guard activeToken == token else { throw HanlinHostError.staleContext }
        try displayedRequests[token]?.requireSource(in: application)
        try temporaryOwner?.requireCurrent(in: application)
    }

    private func currentRecord() throws -> ChatRecords {
        if let temporaryOwner {
            try temporaryOwner.requireCurrent(in: application)
            guard temporaryOwner.conversationID == conversationID else { throw HanlinHostError.staleContext }
            return temporaryOwner.record
        }
        return try application.record(conversationID)
    }

    private func insert(_ message: ChatMessages) throws {
        if let temporaryOwner { try temporaryOwner.admit(message) }
        else { application.modelContainer.mainContext.insert(message) }
    }

    private func retainTemporaryProducerTail(_ manager: APIManager?) {
        guard let temporaryOwner, let original = manager?.retainedAgentProducerTail else { return }
        temporaryOwner.trackRetirement(original)
    }

    private func publish(_ projection: HanlinConversationStreamProjection) {
        messages = projection.messages.map(HanlinConversationMessageSnapshot.init)
        operationalState = projection.operationalState
        operationalDescription = projection.operationalDescription
        continuation?.yield(.message(HanlinConversationMessageSnapshot(projection.assistantMessage)))
    }

    private func synchronizePresentation(_ projection: HanlinConversationStreamProjection) {
        #if HANLIN_A2UI_POC
        nativePresentation.synchronizeTools(projection.agentCoordinator.run, isLive: true)
        #endif
    }

    private func hasCanonicalParts(_ projection: HanlinConversationStreamProjection) -> Bool {
        #if HANLIN_A2UI_POC
        nativePresentation.hasCanonicalParts(uiRunID: projection.agentCoordinator.runID,
                                             rowID: projection.groupBeginMessage.id)
        #else
        false
        #endif
    }

    private func hasStructuredContent(_ projection: HanlinConversationStreamProjection) -> Bool {
        #if HANLIN_A2UI_POC
        nativePresentation.hasStructuredContent(uiRunID: projection.agentCoordinator.runID,
            rowID: projection.groupBeginMessage.id,
            text: (hasCanonicalParts(projection) ? projection.groupBeginMessage : projection.assistantMessage).text ?? "")
        #else
        false
        #endif
    }
}

@MainActor
enum HanlinConversationControllerRegistry {
    private final class Entry {
        weak var value: HanlinConversationController?
        init(_ value: HanlinConversationController) { self.value = value }
    }
    private static var entries: [ObjectIdentifier: [UUID: Entry]] = [:]

    static func conversationDidChange(_ change: HanlinConversationMutation.Change, in container: ModelContainer) {
        let matching = entries.compactMap { key, conversations -> (ObjectIdentifier, HanlinConversationController)? in
            guard let value = conversations[change.conversationID]?.value,
                  value.application.modelContainer === container,
                  value.temporaryOwner == nil else { return nil }
            return (key, value)
        }
        for (key, value) in matching {
            value.conversationDidChange(change)
            if case .deleted = change.kind { entries[key]?.removeValue(forKey: change.conversationID) }
        }
    }

    static func controller(application: HanlinApplicationContext, conversationID: UUID,
                           temporaryOwner: HanlinTemporaryConversationOwner? = nil) throws -> HanlinConversationController {
        entries = entries.mapValues { $0.filter { $0.value.value != nil } }.filter { !$0.value.isEmpty }
        let key = ObjectIdentifier(application)
        if let value = entries[key]?[conversationID]?.value {
            guard value.temporaryOwner === temporaryOwner else { throw HanlinHostError.staleContext }
            try temporaryOwner?.requireCurrent(in: application)
            return value
        }
        let value = try HanlinConversationController(application: application, conversationID: conversationID,
                                                     temporaryOwner: temporaryOwner)
        entries[key, default: [:]][conversationID] = Entry(value)
        return value
    }
}

public extension HanlinApplicationContext {
    /// Repeated requests for the same conversation return its retained headless
    /// owner. Use either this controller or the original ChatView to own sends.
    func conversationController(_ conversationID: UUID) throws -> HanlinConversationController {
        try HanlinConversationControllerRegistry.controller(application: self, conversationID: conversationID)
    }

    func models() throws -> [HanlinApplicationModel] {
        try modelContainer.mainContext.fetch(FetchDescriptor<AllModels>(
            sortBy: [SortDescriptor(\AllModels.position, order: .forward)]))
            .map(HanlinApplicationModel.init)
    }
}
