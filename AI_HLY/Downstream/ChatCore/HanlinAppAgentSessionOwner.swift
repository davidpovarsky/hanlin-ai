import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import Observation
import SwiftData

private struct HanlinAppAgentStoredRowReference: Codable {
    let reference: HanlinAppAgentRowReference
    let session: HanlinHostSession
}

/// One conversation owner retained by the existing ChatView state and injected into request
/// APIManagers. It owns one current Session/engine/Host/store; no extra presentation engine runs.
@MainActor @Observable
final class HanlinAppAgentSessionOwner {
    let consent = HanlinAppToolConsent()
    @ObservationIgnored private let splitCoordinator: HanlinAppSplitOriginCoordinator
    private(set) var session: HanlinAgentSession?
    private(set) var bindings: [HanlinAppAgentRowBinding] = []
    private(set) var inlineToolIsRunning = false
    /// Refresh signal only. Workspace access still requires the original stored
    /// Host identity, exact row/run and lineage; this value never grants authority.
    private(set) var lastCommittedHostResultID: UUID?
    @ObservationIgnored weak var presentation: (any HanlinAppAgentPresentationConsumer)? {
        didSet { if let session { presentation?.installed(session: session) } }
    }
    @ObservationIgnored private var host: HanlinAppHostIntegration?
    @ObservationIgnored private var engine: HanlinAISDKAgentEngine?
    @ObservationIgnored private var store: HanlinAppConversationStore?
    @ObservationIgnored private var modelConfiguration: HanlinChatModelConfiguration?
    @ObservationIgnored private var sessionDisplayedSource = HanlinWorkspaceLifetimeBinding(nil)
    @ObservationIgnored private var contextGeneration: UUID?
    private var activeUIRunID: UUID?
    @ObservationIgnored private var activeCanonicalRunID: UUID?
    @ObservationIgnored private var activeReference: HanlinAppAgentRowReference?
    @ObservationIgnored private weak var activeUserOperation: RuntimeUserOperation?
    @ObservationIgnored private var pendingConsentOperation: (requestID: UUID, operation: RuntimeUserOperation)?
    @ObservationIgnored private var completion: HanlinAgentRunCompletion?
    @ObservationIgnored private var starting = false
    @ObservationIgnored private var startingGeneration: UUID?
    @ObservationIgnored private var revocationGeneration = UUID()
    @ObservationIgnored private var pendingInvalidation: Task<Void, Error>?
    @ObservationIgnored private var lastRetiredSession: HanlinHostSession?
    @ObservationIgnored private var historyGeneration: UUID?
    @ObservationIgnored private var dataAccessBinding: DataAccessBinding?
    @ObservationIgnored private var homeBinding: HomeOwnerBinding?
    @ObservationIgnored private var homePreparation: HomePreparationWork?
    @ObservationIgnored private var homeOperation: HomeOperation?
    @TaskLocal private static var homePreparationExecutions: [HomePreparationExecution] = []
    @ObservationIgnored private var inlineOrigins: [String: HanlinHostInteractionOrigin] = [:]
    @ObservationIgnored private var inlineToolTail: Task<Void, Never>?
    @ObservationIgnored private var inlineToolTasks: [UUID: Task<String, Error>] = [:]
    @ObservationIgnored private var inlineToolRowID: UUID?
    @ObservationIgnored private var activeInlineOperationID: UUID?
    @ObservationIgnored private var activeInlineLease: (operationID: UUID, lease: HanlinConversationRunLease)?
    @ObservationIgnored private var restoreInlineCallbacks: (@MainActor () -> Void)?
    @ObservationIgnored var onApprovalEvent: ((UUID?, AgentToolApproval) -> Void)?
    @ObservationIgnored var onAgentEvent: ((HanlinAgentEvent) -> Void)?
    @ObservationIgnored var onDelegationEvent: ((HanlinAgentDelegationEvent) -> Void)?
    @ObservationIgnored var onDelegationActivityEvents: ((UUID, [AgentEvent]) -> Void)?
    @ObservationIgnored private var childSessions: [UUID: HanlinAgentSession] = [:]
    @ObservationIgnored private var childCoordinators: [UUID: HanlinAgentDelegationCoordinator] = [:]
    private struct WorkflowCoordinatorKey: Equatable, Sendable {
        let parent: HanlinHostSession
        let parentRunID: UUID
        let access: DataAccess
        let uiRunID: UUID
        let rowID: UUID?
        let sceneID: UUID
        let conversationID: UUID
        let temporary: Bool
        let modelContext: ObjectIdentifier
        let conversation: ObjectIdentifier
        let generation: UUID?
        let revocationGeneration: UUID
    }
    private struct WorkflowCoordinatorBinding {
        let key: WorkflowCoordinatorKey
        let coordinator: HanlinAgentWorkflowCoordinator
    }
    @ObservationIgnored private var workflowCoordinators: [UUID: WorkflowCoordinatorBinding] = [:]
    @ObservationIgnored var workflowCommandHandler: ((HanlinAgentWorkflowCommand) async throws -> HanlinJSONValue)?
    private(set) var workflowRunSnapshots: [UUID: HanlinAgentWorkflowRun] = [:]

    var pendingApprovalRowID: UUID? {
        consent.pending == nil ? nil : inlineToolRowID ?? activeReference?.messageID
    }

    init(splitCoordinator: HanlinAppSplitOriginCoordinator = .shared) {
        self.splitCoordinator = splitCoordinator
        consent.onChange = { [weak self] request, allowed in
            guard let self else { return }
            // Native Host consent bypasses the adapter's event callback. Bind
            // the original admitted operation, not the TaskLocal of a later
            // user answer or shared Host worker. Retain it across the review.
            if allowed == nil, let operation = activeUserOperation {
                pendingConsentOperation = (request.id, operation)
                operation.updateApproval(id: request.providerCallID, isPending: true)
            } else if allowed != nil, let pending = pendingConsentOperation, pending.requestID == request.id {
                pending.operation.updateApproval(id: request.providerCallID, isPending: false)
            }
            let review = request.originalArgumentsJSON.map { String(decoding: $0, as: UTF8.self) } ?? "{}"
            onApprovalEvent?(pendingApprovalRowID, .init(id: request.activityID,
                canonicalRunID: request.canonicalRunID, callID: request.providerCallID,
                toolName: request.tool, reviewText: AgentDiagnosticsRedactor.sanitize(review),
                disposition: allowed.map { $0 ? (request.remembersDecision ? .allowedAlways : .allowedOnce) : .notApproved } ?? .awaiting))
            if allowed != nil, pendingConsentOperation?.requestID == request.id {
                pendingConsentOperation = nil
            }
        }
    }

    func inlineInteraction(rowID: UUID, partID: String, actionID: String,
                           arguments: HanlinJSONValue) throws -> HanlinHostInteractionRequest {
        guard let session, contextGeneration == session.identity.context.generation,
              let binding = bindings.first(where: { $0.session == session.identity && $0.reference.messageID == rowID }) else {
            throw HanlinHostError.staleContext
        }
        let key = rowID.uuidString + "/" + partID
        let origin = inlineOrigins[key] ?? .init(session: session.identity, runID: binding.canonicalRunID,
            messageID: rowID, partID: UUID())
        try session.admitInlinePresentation(origin)
        inlineOrigins[key] = origin
        return .init(origin: origin, actionID: actionID, arguments: arguments)
    }

    func executeInlineTool(rowID: UUID, partID: String, alias: String, arguments: HanlinJSONValue,
                           onEvent: @escaping @MainActor (AgentEvent) -> Void) async throws -> String {
        // A program may declare several independent Query blocks. Serialize them
        // through the one existing Session; each obtains fresh Host admission.
        let previous = inlineToolTail
        let userOperation = RuntimeUserOperation.current
        let id = UUID()
        let work = Task { @MainActor [weak self] in
            await previous?.value
            try Task.checkCancellation()
            guard let self else { throw HanlinHostError.cancelled }
            let request = try inlineInteraction(rowID: rowID, partID: partID, actionID: alias, arguments: arguments)
            guard let session, let adapter = host?.toolAdapter,
                  let binding = bindings.first(where: { $0.session == session.identity && $0.reference.messageID == rowID }) else { throw HanlinHostError.staleContext }
            let turnLease = try HanlinConversationRunLease.acquire(owner: self)
            defer { turnLease.release() }
            activeInlineOperationID = id
            activeInlineLease = (id, turnLease)
            inlineToolRowID = rowID
            inlineToolIsRunning = true
            activeUIRunID = binding.reference.uiRunID; activeCanonicalRunID = nil
            activeReference = binding.reference; completion = nil
            activeUserOperation = userOperation
            let previousCallbacks = adapter.callbacks
            let previousApproval = onApprovalEvent
            restoreInlineCallbacks = { [weak self] in
                adapter.callbacks = previousCallbacks
                self?.onApprovalEvent = previousApproval
            }
            let emit: @MainActor (AgentEvent) -> Void = { [weak self] event in
                guard !turnLease.isRevoked, self?.activeInlineOperationID == id,
                      self?.session?.identity == session.identity else { return }
                onEvent(event)
            }
            adapter.callbacks.onAgentEvent = emit
            adapter.callbacks.onStreamData = { data in for event in data.agentEvents { emit(event) } }
            adapter.callbacks.onProgressMessage = nil
            onApprovalEvent = { _, approval in emit(.toolApprovalChanged(approval)) }
            defer {
                // A cancelled old inline task may drain after a new turn starts.
                // Its cleanup must not reset that newer owner's callbacks/state.
                finishInlineOperation(ifCurrent: id)
            }
            let reference = "hanlin.app.row.v1:" + (try JSONEncoder().encode(HanlinAppAgentStoredRowReference(reference: binding.reference, session: session.identity))).base64EncodedString()
            let output = try await session.executePresentationTool(request, alias: alias,
                argumentsJSON: String(decoding: arguments.canonicalJSONData(), as: UTF8.self),
                presentationReference: reference, onStarted: { [weak self] event in
                    guard let self else { throw HanlinHostError.cancelled }
                    try receive(event, uiRunID: binding.reference.uiRunID)
                    emit(.modelRoundStarted(id: event.runID.uuidString))
                })
            try producerStreamDrained(uiRunID: binding.reference.uiRunID)
            guard !output.isError else { throw HanlinInlineToolError(message: output.modelText) }
            return output.modelText
        }
        inlineToolTasks[id] = work
        inlineToolTail = Task { _ = try? await work.value }
        defer { inlineToolTasks.removeValue(forKey: id) }
        return try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
    }

    private func finishInlineOperation(ifCurrent id: UUID, revoke: Bool = false) {
        guard activeInlineOperationID == id else { return }
        let lease = activeInlineLease?.operationID == id ? activeInlineLease?.lease : nil
        activeInlineOperationID = nil
        activeInlineLease = nil
        if revoke { lease?.revoke() } else { lease?.release() }
        let restore = restoreInlineCallbacks
        restoreInlineCallbacks = nil
        restore?()
        inlineToolRowID = nil; inlineToolIsRunning = false
        activeUIRunID = nil; activeCanonicalRunID = nil; activeReference = nil
        activeUserOperation = nil
    }

    /// Read-only history on conversation open. No engine, Host, Session or interaction admission
    /// is created. The caller supplies its original row/context, never a current-selection lookup.
    func restoreHistory(conversation: ChatRecords, conversationID: UUID, sceneID: UUID,
                        temporary: Bool, modelContext: ModelContext) async throws {
        try Task.checkCancellation()
        guard !starting, activeUIRunID == nil else { throw HanlinHostError.staleContext }
        let namespace = try Self.namespace(conversationID: conversationID, temporary: temporary, modelContext: modelContext)
        if let session {
            guard session.identity.conversationID == conversationID,
                  session.identity.context.namespace == namespace,
                  session.identity.context.sceneID == sceneID else { throw HanlinHostError.staleContext }
        }
        let originalSession = session?.identity
        let originalGeneration = contextGeneration
        let token = UUID()
        historyGeneration = token
        let originalStore: HanlinAppConversationStore
        if let store, store.namespace == namespace,
           store.belongsTo(context: modelContext, conversation: conversation, temporary: temporary) {
            originalStore = store
        } else {
            guard session == nil else { throw HanlinHostError.staleContext }
            originalStore = HanlinAppConversationStore(context: modelContext, conversation: conversation,
                namespace: namespace, conversationID: conversationID, temporary: temporary)
            store = originalStore
        }
        _ = try originalStore.requireOriginalConversation()
        let registration = HanlinConversationRunLease.register(owner: self,
            container: modelContext.container, conversationID: conversationID)
        let record = try await originalStore.load(conversationID, namespace: namespace)
        try Task.checkCancellation()
        guard !registration.isRevoked, historyGeneration == token, !starting, activeUIRunID == nil,
              session?.identity == originalSession, contextGeneration == originalGeneration,
              store === originalStore else { throw HanlinHostError.staleContext }
        _ = try originalStore.requireOriginalConversation()
        guard let record else { return }
        let restored = try Self.restoredBindings(record)
        try presentation?.replay(record, bindings: restored)
        bindings = restored
    }

    /// Reads the same store, including its private transient root record, without
    /// constructing another Session or restoring execution authority.
    func canonicalPresentationSnapshot(conversation: ChatRecords, conversationID: UUID,
                                       modelContext: ModelContext, temporary: Bool) throws -> HanlinConversationRecord? {
        let namespace = try Self.namespace(conversationID: conversationID, temporary: temporary, modelContext: modelContext)
        _ = try HanlinAppConversationStore.requireOriginalConversation(context: modelContext,
            conversation: conversation, conversationID: conversationID, temporary: temporary)
        guard let store else { return nil }
        guard store.namespace == namespace, store.conversationID == conversationID,
              store.belongsTo(context: modelContext, conversation: conversation, temporary: temporary) else {
            throw HanlinHostError.staleContext
        }
        return try store.canonicalHistorySnapshot()
    }

    /// Read-only children from the same original store, including transient child rows.
    /// Consumers must still verify the child's canonical lineage and actual call identity.
    func canonicalPresentationChildSnapshots(conversation: ChatRecords, conversationID: UUID,
                                            modelContext: ModelContext, temporary: Bool) throws -> [HanlinConversationRecord] {
        _ = try canonicalPresentationSnapshot(conversation: conversation, conversationID: conversationID,
            modelContext: modelContext, temporary: temporary)
        guard let store else { return [] }
        return try store.childRecordSnapshots()
    }

    private static func namespace(conversationID: UUID, temporary: Bool,
                                  modelContext: ModelContext) throws -> HanlinConversationNamespace {
        try HanlinApplicationContextRegistry.configuration(for: modelContext.container)
            .namespace(conversationID: conversationID, temporary: temporary)
    }

    /// Called with the already-created original response row, real conversation and scene.
    /// The UI must keep this owner for that conversation instead of recreating it each request.
    struct Request {
        let conversation: ChatRecords
        let conversationID: UUID
        let sceneID: UUID
        let rowID: UUID
        let uiRunID: UUID
        let temporary: Bool
        let interaction: HanlinHostInteractionRequest?
        let displayedSource: HanlinWorkspaceLifetimeBinding

        @MainActor
        init(conversation: ChatRecords, conversationID: UUID, sceneID: UUID, rowID: UUID,
             uiRunID: UUID, temporary: Bool, interaction: HanlinHostInteractionRequest?,
             displayedSource: HanlinWorkspaceLifetimeBinding? = nil) {
            self.conversation = conversation; self.conversationID = conversationID
            self.sceneID = sceneID; self.rowID = rowID; self.uiRunID = uiRunID
            self.temporary = temporary; self.interaction = interaction
            self.displayedSource = displayedSource ?? HanlinWorkspaceLifetimeBinding(nil)
        }
    }

    /// Chat keeps its required real row. Home shares admission without minting one.
    struct RequestScope {
        let conversation: ChatRecords
        let conversationID: UUID
        let sceneID: UUID
        let rowID: UUID?
        let uiRunID: UUID
        let temporary: Bool
        let interaction: HanlinHostInteractionRequest?
        let homeBindingID: UUID?
        let displayedSource: HanlinWorkspaceLifetimeBinding

        init(_ request: Request) {
            conversation = request.conversation; conversationID = request.conversationID
            sceneID = request.sceneID; rowID = request.rowID; uiRunID = request.uiRunID
            temporary = request.temporary; interaction = request.interaction; homeBindingID = nil
            displayedSource = request.displayedSource
        }

        @MainActor
        fileprivate init(conversation: ChatRecords, conversationID: UUID, sceneID: UUID, temporary: Bool,
             homeBindingID: UUID, uiRunID: UUID) {
            self.conversation = conversation; self.conversationID = conversationID; self.sceneID = sceneID
            self.temporary = temporary; self.homeBindingID = homeBindingID; self.uiRunID = uiRunID
            rowID = nil; interaction = nil
            displayedSource = HanlinWorkspaceLifetimeBinding(nil)
        }

        @MainActor
        func requireDisplayedSource(modelContext: ModelContext) throws {
            if let lifetime = try displayedSource.requireCurrent(),
               lifetime.context.modelContainer !== modelContext.container {
                throw HanlinHostError.staleContext
            }
        }
    }

    struct DataAccess: Equatable, Sendable {
        let epoch: UUID
        let namespace: HanlinConversationNamespace
    }

    /// A waiting manager request is tied to this owner's original row and revocation epoch.
    /// It is not a Session and never grants authority to a retired producer.
    struct RequestAdmission {
        fileprivate let generation: UUID
        fileprivate let request: RequestScope?
        fileprivate let namespace: HanlinConversationNamespace?
        fileprivate let modelContext: ModelContext
        fileprivate let registration: HanlinConversationRunLease.OwnerRegistration?
    }

    func beginRequestAdmission(replacing original: Request?, request: Request?,
                               modelContext: ModelContext) throws -> RequestAdmission {
        try beginRequestAdmission(replacing: original.map(RequestScope.init), request: request.map(RequestScope.init),
                                  modelContext: modelContext)
    }

    private func beginRequestAdmission(replacing original: RequestScope?, request: RequestScope?,
                                       modelContext: ModelContext) throws -> RequestAdmission {
        try Task.checkCancellation()
        let namespace = try request.map {
            try Self.namespace(conversationID: $0.conversationID, temporary: $0.temporary, modelContext: modelContext)
        }
        if let request {
            try request.requireDisplayedSource(modelContext: modelContext)
            _ = try HanlinAppConversationStore.requireOriginalConversation(context: modelContext,
                conversation: request.conversation, conversationID: request.conversationID, temporary: request.temporary)
        }
        let hasLiveWork = (starting && startingGeneration == revocationGeneration)
            || homePreparation != nil || activeUIRunID != nil || session?.isRunning == true || !inlineToolTasks.isEmpty
        if hasLiveWork {
            // A manager can retire only its captured original request. Another owner/request
            // remains protected by the original admission and canonical-writer checks.
            guard let original, let binding = dataAccessBinding,
                  binding.context === modelContext, binding.request.conversation === original.conversation,
                  binding.request.conversationID == original.conversationID,
                  binding.request.sceneID == original.sceneID, binding.request.rowID == original.rowID,
                  binding.request.homeBindingID == original.homeBindingID,
                  binding.request.uiRunID == original.uiRunID, binding.request.temporary == original.temporary,
                  binding.request.displayedSource.matches(original.displayedSource),
                  activeUIRunID == nil || activeUIRunID == original.uiRunID else {
                throw HanlinHostError.duplicateInvocation
            }
            cancel()
        } else {
            // A completed producer handle is not live Session work. Keep the idle Session
            // and its interaction/context authority while superseding any waiting admission.
            revocationGeneration = UUID()
            if let binding = dataAccessBinding { finishAttachmentRequest(uiRunID: binding.request.uiRunID) }
            dataAccessBinding = nil
        }
        if request?.homeBindingID == nil { homeBinding = nil }
        let registration = request.map {
            HanlinConversationRunLease.register(owner: self, container: modelContext.container,
                conversationID: $0.conversationID)
        }
        return .init(generation: revocationGeneration, request: request, namespace: namespace,
                     modelContext: modelContext, registration: registration)
    }

    func requireRequestAdmission(_ admission: RequestAdmission) throws {
        try Task.checkCancellation()
        guard revocationGeneration == admission.generation,
              admission.registration?.isRevoked != true else { throw HanlinHostError.staleContext }
        if let request = admission.request {
            try request.requireDisplayedSource(modelContext: admission.modelContext)
            guard admission.namespace == (try Self.namespace(conversationID: request.conversationID,
                temporary: request.temporary, modelContext: admission.modelContext)) else { throw HanlinHostError.staleContext }
            _ = try HanlinAppConversationStore.requireOriginalConversation(context: admission.modelContext,
                conversation: request.conversation, conversationID: request.conversationID, temporary: request.temporary)
        }
    }

    func drainRequestAdmission(_ admission: RequestAdmission) async throws {
        try requireRequestAdmission(admission)
        try requireExternalPreparationDrain()
        try await pendingInvalidation?.value
        try requireRequestAdmission(admission)
    }

    func isCurrentRequest(_ uiRunID: UUID) -> Bool {
        guard activeUIRunID == uiRunID, let session else { return false }
        return contextGeneration == session.identity.context.generation
    }

    private struct DataAccessBinding {
        let access: DataAccess
        let request: RequestScope
        let context: ModelContext
        let storageOwner: ModelContainer
        var attachmentsOpen = true
    }

    /// The existing request owner admits data preparation before constructing its engine.
    /// This is a revocable request lease, not a fabricated HostSession or a new data store.
    func prepareDataAccess(request: Request, modelContext: ModelContext) throws -> DataAccess {
        try prepareDataAccess(request: RequestScope(request), modelContext: modelContext)
    }

    private func prepareDataAccess(request: RequestScope, modelContext: ModelContext) throws -> DataAccess {
        try Task.checkCancellation()
        try request.requireDisplayedSource(modelContext: modelContext)
        guard homePreparation == nil, !starting, activeUIRunID == nil else { throw HanlinHostError.duplicateInvocation }
        if request.homeBindingID == nil { homeBinding = nil }
        let namespace = try Self.namespace(conversationID: request.conversationID, temporary: request.temporary, modelContext: modelContext)
        if let session {
            guard contextGeneration == session.identity.context.generation,
                  session.identity.conversationID == request.conversationID,
                  session.identity.context.namespace == namespace,
                  session.identity.context.sceneID == request.sceneID else { throw HanlinHostError.staleContext }
        }
        _ = try HanlinAppConversationStore.requireOriginalConversation(context: modelContext,
            conversation: request.conversation, conversationID: request.conversationID, temporary: request.temporary)
        HanlinConversationRunLease.register(owner: self, container: modelContext.container,
            conversationID: request.conversationID)
        if let previous = dataAccessBinding { finishAttachmentRequest(uiRunID: previous.request.uiRunID) }
        let access = DataAccess(epoch: UUID(), namespace: namespace)
        dataAccessBinding = .init(access: access, request: request, context: modelContext,
            storageOwner: modelContext.container, attachmentsOpen: request.rowID != nil)
        return access
    }

    func requireDataAccess(_ access: DataAccess, request: Request, modelContext: ModelContext) throws {
        try requireDataAccess(access, request: RequestScope(request), modelContext: modelContext)
    }

    func requireDataAccess(_ access: DataAccess, request: RequestScope, modelContext: ModelContext) throws {
        try Task.checkCancellation()
        try request.requireDisplayedSource(modelContext: modelContext)
        guard let binding = dataAccessBinding, binding.access == access,
              binding.context === modelContext, binding.request.conversation === request.conversation,
              binding.request.conversationID == request.conversationID,
              binding.request.sceneID == request.sceneID, binding.request.rowID == request.rowID,
              binding.request.homeBindingID == request.homeBindingID,
              binding.request.uiRunID == request.uiRunID, binding.request.temporary == request.temporary,
              binding.request.displayedSource.matches(request.displayedSource),
              access.namespace == (try Self.namespace(conversationID: request.conversationID, temporary: request.temporary, modelContext: modelContext)) else {
            throw HanlinHostError.staleContext
        }
        _ = try withExtendedLifetime(binding.storageOwner) {
            try HanlinAppConversationStore.requireOriginalConversation(context: modelContext,
                conversation: request.conversation, conversationID: request.conversationID, temporary: request.temporary)
        }
    }


    /// A local fence over the existing request and original Session. Capturing
    /// it does not admit an intervention or create a new execution identity.
    private struct InterventionAccess {
        let generation: UUID
        let binding: DataAccessBinding
        let parent: HanlinAgentSession
        let target: HanlinAgentSession
    }

    /// Exposes only an already running root or an actually registered child.
    /// The original Session remains responsible for step/sequence admission.
    func interventionScope(target identity: HanlinHostSession? = nil, request: Request,
                           modelContext: ModelContext) throws -> HanlinAgentInterventionScope {
        let access = try captureInterventionAccess(target: identity, request: request, modelContext: modelContext)
        guard activeUIRunID == request.uiRunID, let runID = access.target.currentRunID,
              access.target !== access.parent || activeCanonicalRunID == runID else {
            throw HanlinHostError.staleContext
        }
        return .init(session: access.target.identity, runID: runID)
    }

    func submitIntervention(_ intervention: HanlinAgentInterventionRequest, request: Request,
                            modelContext: ModelContext) async throws -> HanlinAgentInterventionEvent {
        let access = try captureInterventionAccess(target: intervention.scope.session,
            request: request, modelContext: modelContext)
        let receipt = try await access.target.submitIntervention(intervention)
        try requireInterventionAccess(access)
        return receipt
    }

    func interventionEvents(in scope: HanlinAgentInterventionScope, request: Request,
                            modelContext: ModelContext) async throws -> [HanlinAgentInterventionEvent] {
        let access = try captureInterventionAccess(target: scope.session, request: request, modelContext: modelContext)
        let events = try await access.target.interventionEvents(runID: scope.runID)
        try requireInterventionAccess(access)
        return events
    }

    private func captureInterventionAccess(target identity: HanlinHostSession?, request: Request,
                                          modelContext: ModelContext) throws -> InterventionAccess {
        guard let binding = dataAccessBinding, let parent = session else { throw HanlinHostError.staleContext }
        try requireDataAccess(binding.access, request: request, modelContext: modelContext)
        let target: HanlinAgentSession
        if let identity, identity != parent.identity {
            guard let child = childSessions[identity.id], child.identity == identity else {
                throw HanlinHostError.staleContext
            }
            target = child
        } else { target = parent }
        let access = InterventionAccess(generation: revocationGeneration, binding: binding,
                                        parent: parent, target: target)
        try requireInterventionAccess(access)
        return access
    }

    private func requireInterventionAccess(_ access: InterventionAccess) throws {
        try requireDataAccess(access.binding.access, request: access.binding.request,
                              modelContext: access.binding.context)
        guard revocationGeneration == access.generation, session === access.parent,
              !access.parent.isInvalidated, !access.target.isInvalidated,
              contextGeneration == access.parent.identity.context.generation,
              access.parent.identity.conversationID == access.binding.request.conversationID,
              access.parent.identity.context.sceneID == access.binding.request.sceneID,
              access.target.identity.context.namespace == access.binding.access.namespace,
              access.target.identity.context.sceneID == access.binding.request.sceneID else {
            throw HanlinHostError.staleContext
        }
        if access.target !== access.parent {
            guard childSessions[access.target.identity.id] === access.target else { throw HanlinHostError.staleContext }
            try requireDelegationParent(access.parent, request: access.binding.request,
                                        modelContext: access.binding.context, access: access.binding.access)
        }
        // Normal root EOF keeps this exact owner available for original receipt
        // reads/retries. Stop, replacement and a lost child's parent stay revoked.
    }

    private func requireAttachmentDataAccess(_ access: DataAccess, uiRunID: UUID) throws {
        guard let binding = dataAccessBinding, binding.access == access, binding.attachmentsOpen,
              binding.request.uiRunID == uiRunID else { throw HanlinHostError.staleContext }
        try requireDataAccess(access, request: binding.request, modelContext: binding.context)
    }

    /// A selected native importer URL is staged under the existing request lease,
    /// before the original engine creates its Session. No HostSession is fabricated.
    func registerAttachmentFile(_ source: URL, mediaType: String? = nil,
                                access: DataAccess, uiRunID: UUID) async throws -> AuthorizedAttachmentRegistry.Metadata {
        try requireAttachmentDataAccess(access, uiRunID: uiRunID)
        guard let binding = dataAccessBinding else { throw HanlinHostError.staleContext }
        let original = binding.request
        let namespace = access.namespace
        let workspace = HanlinAgentWorkspaceIdentity(app: namespace.app, account: namespace.account,
            workspace: namespace.workspace, space: namespace.space, conversationID: original.conversationID,
            profileID: nil, isTemporary: original.temporary)
        let context = HanlinHostCallContext(
            subject: .provider(try HanlinProviderInstanceID(validating: "hanlin-assistant")),
            origin: .assistantModel, appID: nil, installedPackageID: nil,
            appSessionID: try HanlinAppSessionID(validating: original.uiRunID.uuidString.lowercased()),
            runtimeSessionID: try HanlinRuntimeSessionID(validating: access.epoch.uuidString.lowercased()),
            effectiveCapabilities: ["files"], storageScope: .agent,
            runtimeWorkspaceIdentifier: workspace.storageIdentifier, userGesturePresent: false,
            canPresentUI: false, agentWorkspace: workspace)
        let result = try await AuthorizedAttachmentRegistry.shared.registerFile(source, mediaType: mediaType,
            chatID: original.conversationID.uuidString, requestID: uiRunID.uuidString, context: context,
            validateAuthority: { [weak self] in
                guard let self else { throw HanlinHostError.staleContext }
                try await self.requireAttachmentDataAccess(access, uiRunID: uiRunID)
            })
        try requireAttachmentDataAccess(access, uiRunID: uiRunID)
        return result
    }

    func registerAttachmentData(_ data: Data, mediaType: String,
                                access: DataAccess, uiRunID: UUID) async throws -> AuthorizedAttachmentRegistry.Metadata {
        try requireAttachmentDataAccess(access, uiRunID: uiRunID)
        guard let binding = dataAccessBinding else { throw HanlinHostError.staleContext }
        let handle = try await AuthorizedAttachmentRegistry.shared.register(data: data, mimeType: mediaType,
            chatID: binding.request.conversationID.uuidString, requestID: uiRunID.uuidString,
            namespace: access.namespace, validateAuthority: { [weak self] in
                guard let self else { throw HanlinHostError.staleContext }
                try await self.requireAttachmentDataAccess(access, uiRunID: uiRunID)
            })
        try requireAttachmentDataAccess(access, uiRunID: uiRunID)
        return .init(handle: handle, mediaType: mediaType, byteCount: data.count, fileName: nil)
    }

    /// End the captured request only. Resource callbacks already in progress retain
    /// their file until returning an actual receipt; new reads lose authority now.
    func finishAttachmentRequest(uiRunID: UUID) {
        if let binding = dataAccessBinding, binding.request.uiRunID == uiRunID {
            dataAccessBinding?.attachmentsOpen = false
            let chatID = binding.request.conversationID.uuidString, namespace = binding.access.namespace
            Task { await AuthorizedAttachmentRegistry.shared.clearRequest(chatID: chatID,
                requestID: uiRunID.uuidString, namespace: namespace) }
        } else if activeUIRunID == uiRunID, let identity = session?.identity {
            Task { await AuthorizedAttachmentRegistry.shared.clearRequest(chatID: identity.conversationID.uuidString,
                requestID: uiRunID.uuidString, namespace: identity.context.namespace) }
        }
    }

    /// Prepare a typed reference for an actual live Session without loading its
    /// bytes or granting another Session access to the original root resource.
    func attachmentReference(handle: String, identity: HanlinHostSession) async throws -> HanlinAttachmentReference {
        let origin = try attachmentRootOrigin(for: identity)
        let reference = try await AuthorizedAttachmentRegistry.shared.reference(forLegacyHandle: handle,
            session: origin.session, requestID: origin.uiRunID.uuidString)
        let current = try attachmentRootOrigin(for: identity)
        guard current.session == origin.session, current.uiRunID == origin.uiRunID else { throw HanlinHostError.staleContext }
        return reference
    }

    /// Reuse the original request-bound FileAccess path, then require the exact
    /// typed metadata. A reference bound to the same Session but imported for a
    /// different request cannot borrow the current Owner's resource authority.
    func attachmentFileAccess(reference: HanlinAttachmentReference,
                              identity: HanlinHostSession) async throws -> AuthorizedAttachmentRegistry.FileAccess {
        guard reference.namespace == identity.context.namespace else { throw HanlinHostError.staleContext }
        let handle = AuthorizedAttachmentRegistry.handle(for: reference.handle)
        let access = try await attachmentFileAccess(handle: handle, identity: identity)
        guard access.metadata.handle.utf8.elementsEqual(handle.utf8),
              access.metadata.mediaType.utf8.elementsEqual(reference.mediaType.utf8),
              access.metadata.byteCount == reference.byteCount else { throw HanlinHostError.staleContext }
        return access
    }

    @MainActor
    private final class InterventionAttachmentReader: HanlinAttachmentStore {
        private weak var owner: HanlinAppAgentSessionOwner?
        private let identity: HanlinHostSession
        init(owner: HanlinAppAgentSessionOwner, identity: HanlinHostSession) {
            self.owner = owner; self.identity = identity
        }
        func read(_ reference: HanlinAttachmentReference, session: HanlinHostSession) async throws -> Data {
            guard session == identity, let owner else { throw HanlinHostError.staleContext }
            let access = try await owner.attachmentFileAccess(reference: reference, identity: identity)
            return try await access.read()
        }
        // This Session receives read authority only. Imports and removal stay
        // with the original Owner's DataAccess/user-selected resource lifecycle.
        func importData(_ data: Data, mediaType: String, session: HanlinHostSession) async throws -> HanlinAttachmentReference {
            throw HanlinHostError.denied
        }
        func remove(_ reference: HanlinAttachmentReference, session: HanlinHostSession) async throws {
            throw HanlinHostError.denied
        }
    }

    /// Issue the same registry resource to an actual root or live child Session.
    /// A child's own conversation ID never impersonates the original attachment owner.
    func attachmentFileAccess(handle: String, identity: HanlinHostSession) async throws -> AuthorizedAttachmentRegistry.FileAccess {
        let origin = try attachmentRootOrigin(for: identity)
        let registry = AuthorizedAttachmentRegistry.shared
        let reference = try await registry.reference(forLegacyHandle: handle, session: origin.session,
            requestID: origin.uiRunID.uuidString)
        let current = try attachmentRootOrigin(for: identity)
        guard current.session == origin.session, current.uiRunID == origin.uiRunID else { throw HanlinHostError.staleContext }
        return try await registry.fileAccess(reference: reference, session: origin.session,
            validateAuthority: { [weak self] in
                guard let self else { throw HanlinHostError.staleContext }
                let current = try await self.attachmentRootOrigin(for: identity)
                guard current.session == origin.session, current.uiRunID == origin.uiRunID else { throw HanlinHostError.staleContext }
            })
    }

    private func attachmentRootOrigin(for identity: HanlinHostSession) throws -> (session: HanlinHostSession, uiRunID: UUID) {
        guard let root = session, !root.isInvalidated else { throw HanlinHostError.staleContext }
        let uiRunID = try requireAttachmentOrigin(identity: root.identity)
        if identity != root.identity {
            guard let child = childSessions[identity.id], child.identity == identity,
                  !child.isInvalidated, child.isRunning,
                  child.identity.context.namespace == root.identity.context.namespace else { throw HanlinHostError.staleContext }
        }
        return (root.identity, uiRunID)
    }

    /// Bind the actual tool adapter after the original HostSession exists. The row currently
    /// admitted by the owner supplies the turn, including a legitimate inline action on an
    /// older row. Diagnostics round IDs are never attachment authorization identities.
    private func bindAttachments(to adapter: HanlinAISDKToolAdapter?, identity: HanlinHostSession) {
        adapter?.sdkAttachmentFileResolver = { [weak self] handle in
            guard let self else { throw HanlinHostError.staleContext }
            return try await self.attachmentFileAccess(handle: handle, identity: identity)
        }
        adapter?.sdkAttachmentResolver = { [weak self] handle in
            guard let self else { throw HanlinHostError.staleContext }
            let file = try await self.attachmentFileAccess(handle: handle, identity: identity)
            return try await file.read()
        }
    }

    private func requireAttachmentOrigin(identity: HanlinHostSession) throws -> UUID {
        try Task.checkCancellation()
        guard session?.identity == identity, contextGeneration == identity.context.generation,
              let activeUIRunID, activeReference?.uiRunID == activeUIRunID,
              let store, store.namespace == identity.context.namespace else { throw HanlinHostError.staleContext }
        _ = try store.requireOriginalConversation()
        return activeUIRunID
    }

    func canRequestNativeStructured(_ configuration: HanlinChatModelConfiguration) -> Bool {
        guard presentation != nil else { return false }
        let descriptor = HanlinAISDKProviderFactory.descriptor(for: configuration)
        return HanlinNativeStructuredResponse.supports(descriptor)
            || (descriptor.kind == .openAI && descriptor.modelID == HanlinNativeStructuredResponse.modelID
                && descriptor.baseURL.absoluteString == "https://api.openai.com/v1")
    }

    /// Select the real Responses adapter for the already-selected eligible model when the
    /// application has explicitly installed structured presentation. No model is substituted.
    func configurationForPresentation(_ original: HanlinChatModelConfiguration) -> HanlinChatModelConfiguration {
        guard canRequestNativeStructured(original) else { return original }
        return .init(modelID: original.modelID, baseModelID: original.baseModelID, displayName: original.displayName,
            company: original.company, apiType: "openai-responses", endpoint: original.endpoint, apiKey: original.apiKey,
            temperature: original.temperature, topP: original.topP, maxTokens: original.maxTokens,
            supportsReasoning: original.supportsReasoning, supportReasoningChange: original.supportReasoningChange,
            thinkingLength: original.thinkingLength, reasoningEffort: original.reasoningEffort,
            supportsToolUse: original.supportsToolUse, supportsTextGen: original.supportsTextGen,
            systemPrompt: original.systemPrompt, promptCachePolicy: original.promptCachePolicy,
            updatedAt: original.updatedAt)
    }

    func stream(request: Request, modelContext: ModelContext, configuration: HanlinChatModelConfiguration,
                engineFactory: @escaping @MainActor () async throws -> HanlinAISDKAgentEngine, toolAdapter: HanlinAISDKToolAdapter?,
                messages: [HanlinAISDKMessage], systemPrompt: String?, dataAccess: DataAccess? = nil,
                transport: HanlinAISDKTurnTransport? = nil,
                agentProfile: HanlinAgentProfile? = nil,
                fallbackResolver: HanlinAgentFallbackResolver? = nil,
                recreateEngine: Bool = false) async throws -> AsyncThrowingStream<HanlinAgentEvent, Error> {
        // A profile belongs to the run even when no tools are selected. Freeze
        // both inputs before admission can suspend; never broaden a mismatched scope.
        let adapterProfile = toolAdapter?.session.agentProfile
        if let agentProfile, let adapterProfile, agentProfile != adapterProfile {
            throw HanlinHostError.staleContext
        }
        let selectedProfile = agentProfile ?? adapterProfile
        try selectedProfile?.validate()
        let primaryReference: HanlinModelReference
        if let selectedProfile {
            guard configuration.company == selectedProfile.model.provider,
                  configuration.baseModelID == selectedProfile.model.modelID else {
                throw HanlinHostError.resultMismatch
            }
            primaryReference = selectedProfile.model
        } else {
            // Keep the legacy fallback only for callers without a configured
            // provider identity. A shared wire dialect is not a configured provider.
            let descriptor = HanlinAISDKProviderFactory.descriptor(for: configuration)
            primaryReference = .init(provider: configuration.company ?? descriptor.kind.rawValue,
                                     modelID: configuration.baseModelID)
        }
        let prepared = try await prepareRun(request: request, modelContext: modelContext,
            configuration: configuration, engineFactory: engineFactory, toolAdapter: toolAdapter, dataAccess: dataAccess,
            recreateEngine: recreateEngine)
        let session = prepared.session, referenceData = prepared.presentationReference
        guard let engine = prepared.engine, let reference = prepared.reference else {
            releasePreparedRun(prepared, request: request)
            throw HanlinHostError.unsupportedProviderCapability
        }
        let originalPresentation = presentation
        do {
            try requirePreparedRun(prepared, request: request, modelContext: modelContext, dataAccess: dataAccess)
            try originalPresentation?.preparePresentation(session: session.identity,
                reference: reference, profile: selectedProfile)
            let descriptor = await engine.providerDescriptor
            try requirePreparedRun(prepared, request: request, modelContext: modelContext, dataAccess: dataAccess)
            guard presentation === originalPresentation else { throw HanlinHostError.staleContext }
            let native: HanlinNativeStructuredResponse?
            if originalPresentation != nil, HanlinNativeStructuredResponse.supports(descriptor) {
                native = .init(messageID: reference.messageID,
                    validateCompleteParts: { [weak self, weak originalPresentation] parts in
                        guard let self, let originalPresentation,
                              self.presentation === originalPresentation,
                              self.session?.identity == session.identity,
                              self.activeReference == reference,
                              self.activeUIRunID == reference.uiRunID else { throw HanlinHostError.staleContext }
                        try originalPresentation.validateCompleteParts(parts)
                    })
            } else { native = nil }
            var effectiveSystemPrompt = systemPrompt
            if let instructions = originalPresentation?.modelInstructions, !instructions.isEmpty {
                effectiveSystemPrompt = [systemPrompt, instructions].compactMap { $0 }.joined(separator: "\n\n")
            }
            try requirePreparedRun(prepared, request: request, modelContext: modelContext, dataAccess: dataAccess)
            if let interaction = request.interaction {
                guard bindings.contains(where: { $0.session == interaction.origin.session && $0.canonicalRunID == interaction.origin.runID
                    && $0.reference.messageID == interaction.origin.messageID }) else { throw HanlinHostError.staleContext }
                return try await session.continueInteraction(interaction, messages: messages,
                    modelReference: primaryReference,
                    systemPrompt: effectiveSystemPrompt, structuredResponse: native, presentationReference: referenceData, transport: transport,
                    agentProfile: selectedProfile, fallbackResolver: fallbackResolver)
            }
            return try await session.stream(messages: messages, systemPrompt: effectiveSystemPrompt,
                modelReference: primaryReference,
                structuredResponse: native, presentationReference: referenceData, transport: transport,
                agentProfile: selectedProfile, fallbackResolver: fallbackResolver)
        } catch {
            originalPresentation?.discardPreparedPresentation(session: session.identity, reference: reference)
            releasePreparedRun(prepared, request: request)
            throw error
        }
    }


    private struct PreparedRun {
        let session: HanlinAgentSession
        let engine: HanlinAISDKAgentEngine?
        let reference: HanlinAppAgentRowReference?
        let presentationReference: String?
    }

    /// Issued only for a real original conversation and scene. Its private token
    /// is neither a presentation row nor a serialized execution grant.
    struct HomeBinding: Sendable {
        let session: HanlinHostSession
        let stateKey: HanlinAgentHomeStateKey
        fileprivate let id: UUID
        fileprivate init(session: HanlinHostSession, stateKey: HanlinAgentHomeStateKey, id: UUID) {
            self.session = session; self.stateKey = stateKey; self.id = id
        }
    }

    /// A view of this owner's admitted preparation. It expires before installation
    /// and cannot authorize a later Host call or manufacture a chat response row.
    @MainActor
    struct HomePreparation {
        let request: RequestScope
        let access: DataAccess
        let profile: HanlinAgentProfile
        private let validate: @MainActor () throws -> Void

        fileprivate init(request: RequestScope, access: DataAccess, profile: HanlinAgentProfile,
                         validate: @escaping @MainActor () throws -> Void) {
            self.request = request; self.access = access; self.profile = profile; self.validate = validate
        }

        func requireCurrent() throws { try validate() }
    }

    /// Captured only inside the original Host's actual callback. Every later use
    /// revalidates this exact call and epoch instead of adopting the next operation.
    @MainActor
    struct HomeOperationScope {
        let request: RequestScope
        let access: DataAccess
        let profile: HanlinAgentProfile
        let call: HanlinHostCallIdentity
        fileprivate let binding: HomeBinding
        fileprivate let operationID: UUID
        fileprivate let modelContext: ModelContext

        fileprivate init(request: RequestScope, access: DataAccess, profile: HanlinAgentProfile,
                         call: HanlinHostCallIdentity, binding: HomeBinding, operationID: UUID,
                         modelContext: ModelContext) {
            self.request = request; self.access = access; self.profile = profile; self.call = call
            self.binding = binding; self.operationID = operationID; self.modelContext = modelContext
        }
    }

    private struct HomePreparationWork {
        let id: UUID
        let lease: HanlinConversationRunLease
        let task: Task<HanlinAISDKToolAdapter, Error>
    }

    @MainActor
    private final class HomePreparationExecution {
        let owner: ObjectIdentifier
        var isExecuting = false
        init(owner: ObjectIdentifier) { self.owner = owner }
    }

    private struct HomeOwnerBinding {
        let binding: HomeBinding
        let conversation: ChatRecords
        let context: ModelContext
        let temporary: Bool
        let profile: HanlinAgentProfile
        let adapter: HanlinAISDKToolAdapter
        let requireCurrentProfile: @MainActor () throws -> Void
    }

    private struct HomeOperation {
        let id: UUID
        let bindingID: UUID
        let invocationID: UUID
        let uiRunID: UUID
        let task: Task<HanlinAgentHostOperationResult, Error>
        var lease: HanlinConversationRunLease?
    }

    func prepareAgentHome(conversation: ChatRecords, conversationID: UUID, sceneID: UUID,
                          temporary: Bool, modelContext: ModelContext, profile: HanlinAgentProfile,
                          toolAdapter: HanlinAISDKToolAdapter,
                          requireCurrentProfile: @escaping @MainActor () throws -> Void) async throws -> HomeBinding {
        try await prepareAgentHome(conversation: conversation, conversationID: conversationID, sceneID: sceneID,
            temporary: temporary, modelContext: modelContext, profile: profile,
            prepareToolAdapter: { _ in toolAdapter }, requireCurrentProfile: requireCurrentProfile)
    }

    func prepareAgentHome(conversation: ChatRecords, conversationID: UUID, sceneID: UUID,
                          temporary: Bool, modelContext: ModelContext, profile: HanlinAgentProfile,
                          prepareToolAdapter: @escaping @MainActor (HomePreparation) async throws -> HanlinAISDKToolAdapter,
                          requireCurrentProfile: @escaping @MainActor () throws -> Void) async throws -> HomeBinding {
        try profile.validate()
        try requireCurrentProfile()
        guard homePreparation == nil, homeOperation == nil, !starting,
              activeUIRunID == nil, session?.isRunning != true else {
            throw HanlinHostError.duplicateInvocation
        }
        homeBinding = nil
        let id = UUID()
        let scope = RequestScope(conversation: conversation, conversationID: conversationID, sceneID: sceneID,
            temporary: temporary, homeBindingID: id, uiRunID: UUID())
        let admission = try beginRequestAdmission(replacing: nil, request: scope, modelContext: modelContext)
        try await drainRequestAdmission(admission)
        try requireCurrentProfile()
        let access = try prepareDataAccess(request: scope, modelContext: modelContext)
        let lease: HanlinConversationRunLease
        do { lease = try HanlinConversationRunLease.acquire(owner: self) }
        catch {
            if dataAccessBinding?.access == access {
                finishAttachmentRequest(uiRunID: scope.uiRunID)
                dataAccessBinding = nil
            }
            throw error
        }
        defer {
            if homePreparation?.id == id { homePreparation = nil }
            lease.release()
        }
        let preparation = HomePreparation(request: scope, access: access, profile: profile, validate: { [weak self] in
            guard let self, self.homePreparation?.id == id, !lease.isRevoked else { throw HanlinHostError.staleContext }
            try self.requireRequestAdmission(admission)
            try self.requireDataAccess(access, request: scope, modelContext: modelContext)
            try requireCurrentProfile()
            guard self.homePreparation?.id == id, !lease.isRevoked else { throw HanlinHostError.staleContext }
            try self.requireRequestAdmission(admission)
            try self.requireDataAccess(access, request: scope, modelContext: modelContext)
        })
        let execution = HomePreparationExecution(owner: ObjectIdentifier(self))
        let executions = Self.homePreparationExecutions + [execution]
        let builder = Task { @MainActor in
            execution.isExecuting = true
            defer { execution.isExecuting = false }
            return try await Self.$homePreparationExecutions.withValue(executions) {
                try preparation.requireCurrent()
                return try await prepareToolAdapter(preparation)
            }
        }
        homePreparation = .init(id: id, lease: lease, task: builder)
        lease.onRevoke { [weak self] in
            guard self?.homePreparation?.id == id else { return }
            self?.homePreparation?.task.cancel()
        }
        do {
            let toolAdapter = try await withTaskCancellationHandler {
                try await builder.value
            } onCancel: { [weak self] in
                builder.cancel()
                Task { @MainActor in
                    guard self?.homePreparation?.id == id else { return }
                    self?.cancel()
                }
            }
            try preparation.requireCurrent()
            guard toolAdapter.session.agentProfile == nil || toolAdapter.session.agentProfile == profile else {
                throw HanlinHostError.staleContext
            }
            // The builder has joined. Internal Session replacement may now rotate
            // the revocation generation without cancelling its own preparation.
            homePreparation = nil
            let prepared = try await prepareRun(request: scope, modelContext: modelContext,
                configuration: nil, engineFactory: nil, toolAdapter: toolAdapter, dataAccess: access)
            defer { releasePreparedRun(prepared, request: scope) }
            guard !lease.isRevoked else { throw HanlinHostError.staleContext }
            try requirePreparedRun(prepared, request: scope, modelContext: modelContext, dataAccess: access)
            try requireCurrentProfile()
            guard !lease.isRevoked else { throw HanlinHostError.staleContext }
            try requirePreparedRun(prepared, request: scope, modelContext: modelContext, dataAccess: access)
            let binding = HomeBinding(session: prepared.session.identity,
                stateKey: .init(profileID: profile.id, profileRevision: profile.revision,
                                conversationID: conversationID, sceneID: sceneID), id: id)
            homeBinding = .init(binding: binding, conversation: conversation, context: modelContext,
                temporary: temporary, profile: profile, adapter: toolAdapter, requireCurrentProfile: requireCurrentProfile)
            // Each actual Home operation obtains a fresh epoch. Never retain the
            // preparation's data grant as authority for an executable callback.
            if dataAccessBinding?.access == access {
                finishAttachmentRequest(uiRunID: scope.uiRunID)
                dataAccessBinding = nil
            }
            return binding
        } catch {
            let failure = error
            if homePreparation?.id == id { homePreparation = nil }
            // A late failed builder cannot retire a newer operation or its epoch.
            if dataAccessBinding?.access == access { try await invalidateAndDrain() }
            throw failure
        }
    }

    func agentHomeProfile(_ binding: HomeBinding) throws -> HanlinAgentProfile {
        try requireAgentHome(binding)
        guard let original = homeBinding, original.binding.id == binding.id else { throw HanlinHostError.staleContext }
        return original.profile
    }

    func captureAgentHomeOperation(_ binding: HomeBinding, capabilitySession: AssistantCapabilitySession,
                                   callID: String, modelContext: ModelContext) throws -> HomeOperationScope {
        try requireAgentHome(binding)
        guard let original = homeBinding, original.context === modelContext,
              original.adapter.session === capabilitySession, capabilitySession.hostSession == binding.session,
              let invocation = HanlinAISDKToolAdapter.originalHostInvocation,
              invocation.providerCallID == callID, invocation.session == binding.session,
              let call = capabilitySession.hostCallIdentities[callID],
              call == HanlinHostCallIdentity(session: invocation.session, runID: invocation.runID,
                  step: invocation.step, providerCallID: invocation.providerCallID,
                  invocationID: invocation.request.id, logicalToolID: invocation.request.logicalToolID),
              let operation = homeOperation, operation.bindingID == binding.id,
              let current = dataAccessBinding, current.request.homeBindingID == binding.id,
              current.request.rowID == nil, current.request.uiRunID == operation.uiRunID else {
            throw HanlinHostError.staleContext
        }
        let scope = HomeOperationScope(request: current.request, access: current.access, profile: original.profile,
            call: call, binding: binding, operationID: operation.id, modelContext: modelContext)
        try requireAgentHomeOperation(scope)
        return scope
    }

    func requireAgentHomeOperation(_ scope: HomeOperationScope) throws {
        try requireAgentHome(scope.binding)
        guard let original = homeBinding, original.profile == scope.profile,
              original.context === scope.modelContext,
              let operation = homeOperation, operation.id == scope.operationID,
              operation.bindingID == scope.binding.id, operation.uiRunID == scope.request.uiRunID,
              !operation.task.isCancelled, operation.lease?.isRevoked == false,
              scope.request.homeBindingID == scope.binding.id, scope.request.rowID == nil,
              activeUIRunID == scope.request.uiRunID, activeCanonicalRunID == scope.call.runID,
              session?.identity == scope.call.session, session?.currentRunID == scope.call.runID,
              scope.call.session == scope.binding.session,
              scope.call.providerCallID == "workflow:" + operation.invocationID.uuidString.lowercased(),
              original.adapter.session.hostCallIdentities[scope.call.providerCallID] == scope.call else {
            throw HanlinHostError.staleContext
        }
        try requireDataAccess(scope.access, request: scope.request, modelContext: scope.modelContext)
    }

    func requireAgentHome(_ binding: HomeBinding) throws {
        try Task.checkCancellation()
        guard let original = homeBinding, original.binding.id == binding.id,
              original.binding.session == binding.session, original.binding.stateKey == binding.stateKey,
              let session, session.identity == binding.session, !session.isInvalidated,
              contextGeneration == binding.session.context.generation,
              original.profile.id == binding.stateKey.profileID,
              original.profile.revision == binding.stateKey.profileRevision,
              binding.session.conversationID == binding.stateKey.conversationID,
              binding.session.context.sceneID == binding.stateKey.sceneID,
              let store, store.namespace == binding.session.context.namespace,
              store.belongsTo(context: original.context, conversation: original.conversation,
                              temporary: original.temporary),
              binding.session.context.namespace == (try Self.namespace(conversationID: binding.session.conversationID,
                  temporary: original.temporary, modelContext: original.context)) else {
            throw HanlinHostError.staleContext
        }
        _ = try store.requireOriginalConversation()
        try original.requireCurrentProfile()
        guard homeBinding?.binding.id == binding.id, session.identity == binding.session,
              contextGeneration == binding.session.context.generation, !session.isInvalidated else {
            throw HanlinHostError.staleContext
        }
    }

    func agentHomeCatalog(_ binding: HomeBinding) async throws -> HanlinHostCatalog {
        try requireAgentHome(binding)
        guard let original = homeBinding, let session else { throw HanlinHostError.staleContext }
        let catalog = try await session.hostCatalog(for: original.profile)
        try requireAgentHome(binding)
        return catalog
    }

    /// Read-only recovery of the original Host acknowledgment. None of these
    /// values is a live invocation, retry permission, or a new result identity.
    struct HomeInvocationReceipt: Sendable {
        enum Status: String, Sendable { case missing, pending, ambiguous, retained }
        let invocationID: UUID
        let recordRevision: UInt64?
        let status: Status
        let result: HanlinHostResultEvent?
        let workflowReceipt: HanlinWorkflowHostReceipt?
        let output: HanlinJSONValue?
        var effectState: HanlinHostEffectState { result?.result.effectState ?? .uncertain }
    }

    func agentHomeInvocationReceipt(_ binding: HomeBinding, invocationID: UUID) async throws -> HomeInvocationReceipt {
        try requireAgentHome(binding)
        // A running operation may still be committing its original acknowledgment.
        // Do not race its writer or describe that intermediate state as no effect.
        guard homeOperation == nil, !starting, activeUIRunID == nil, session?.isRunning == false else {
            throw HanlinHostError.unresolvedWrite
        }
        let catalog = try await agentHomeCatalog(binding)
        try requireAgentHome(binding)
        guard homeOperation == nil, !starting, activeUIRunID == nil, session?.isRunning == false,
              let original = homeBinding, let store else { throw HanlinHostError.unresolvedWrite }
        let record = try store.canonicalHistorySnapshot()
        try requireAgentHome(binding)
        func unresolved(_ status: HomeInvocationReceipt.Status) -> HomeInvocationReceipt {
            .init(invocationID: invocationID, recordRevision: record?.revision, status: status,
                  result: nil, workflowReceipt: nil, output: nil)
        }
        guard let record else { return unresolved(.missing) }
        guard record.namespace == binding.session.context.namespace,
              record.conversationID == binding.session.conversationID, record.workflowRun == nil else {
            throw HanlinHostError.invalidRecord
        }
        let providerCallID = "workflow:" + invocationID.uuidString.lowercased()
        var calls: [HanlinTranscriptEntry] = []
        var identities: [(entry: HanlinTranscriptEntry, resultID: UUID, call: HanlinHostCallIdentity)] = []
        var receipts: [(entry: HanlinTranscriptEntry, receipt: HanlinHostExecutionResult)] = []
        var acknowledgments: [(entry: HanlinTranscriptEntry, receipt: HanlinWorkflowHostReceipt)] = []
        for entry in record.entries {
            switch entry.payload {
            case .toolCall(let id, _, _) where id == providerCallID: calls.append(entry)
            case .hostResultIdentity(let id, let call) where call.providerCallID == providerCallID:
                identities.append((entry, id, call))
            case .toolResult(let id, let receipt) where id == providerCallID:
                receipts.append((entry, receipt))
            case .workflowHostReceipt(let receipt) where receipt.invocationID == invocationID:
                acknowledgments.append((entry, receipt))
            default: break
            }
        }
        let runs = Set(calls.map(\.runID) + identities.map(\.entry.runID)
            + receipts.map(\.entry.runID) + acknowledgments.map(\.entry.runID))
        guard !runs.isEmpty else { return unresolved(.missing) }
        guard runs.count == 1, let run = runs.first, calls.count == 1,
              identities.count <= 1, receipts.count <= 1, acknowledgments.count <= 1 else {
            return unresolved(.ambiguous)
        }
        // Full frozen profile and current catalog permission authorize the read.
        // Historical Session/scene provenance is preserved, never relabeled on reopen.
        guard record.agentProfileSnapshots?[run] == original.profile else { throw HanlinHostError.denied }
        guard let identity = identities.first, let receipt = receipts.first else {
            return unresolved(acknowledgments.isEmpty ? .pending : .ambiguous)
        }
        let call = identity.call
        guard call.runID == run, call.session.context.namespace == record.namespace,
              call.session.conversationID == record.conversationID,
              calls[0].step == call.step, identity.entry.step == call.step, receipt.entry.step == call.step,
              receipt.receipt.context == call.session.context,
              receipt.receipt.result.invocationID == call.invocationID,
              receipt.receipt.result.logicalToolID == call.logicalToolID else { return unresolved(.ambiguous) }
        guard catalog.tools.filter({ $0.route.logicalToolID == call.logicalToolID }).count == 1 else {
            throw HanlinHostError.denied
        }
        let result = try HanlinHostResultEvent(resultID: identity.resultID, call: call, result: receipt.receipt)
        var output: HanlinJSONValue?
        let acknowledgment = acknowledgments.first?.receipt
        if let acknowledgment {
            guard acknowledgment.session == call.session, acknowledgment.runID == run,
                  acknowledgment.operationID == call.logicalToolID.providerInstanceID.rawValue + ":" + call.logicalToolID.localToolID.rawValue,
                  acknowledgment.effectState == receipt.receipt.effectState,
                  case .completed = receipt.receipt.result.outcome else { return unresolved(.ambiguous) }
            output = acknowledgment.output
        } else if receipt.receipt.effectState == .confirmedCommitted || receipt.receipt.effectState == .confirmedNoEffect,
                  case .completed = receipt.receipt.result.outcome,
                  let reference = receipt.receipt.reconciliationReference {
            // This is the original scoped result-store lookup also used by workflow
            // reconciliation. No caller path/URL or new live Host call is accepted.
            let workspace = HanlinHostCallContext.forAgent(session: call.session,
                profileID: original.profile.id, temporary: original.temporary).agentWorkspace
            if let workspace, let retained = ToolResultStore(workspace: workspace).fullPayload(for: reference) {
                output = (try? HanlinJSONValue.decodeCanonicalJSON(Data(retained.utf8), limits: .unbounded)) ?? .string(retained)
            }
        }
        try requireAgentHome(binding)
        return .init(invocationID: invocationID, recordRevision: record.revision, status: .retained,
                     result: result, workflowReceipt: acknowledgment, output: output)
    }

    /// Resolves one authored attachment/action through the existing prepared
    /// authority. A title, first alias, wildcard ambiguity or stale revision
    /// cannot select a different tool. This projection never dispatches it.
    func agentHomeCatalog(_ binding: HomeBinding,
                          resolving attachment: HanlinCapabilityAttachment) async throws -> HanlinHostCatalog {
        try requireAgentHome(binding)
        guard let original = homeBinding else { throw HanlinHostError.staleContext }
        let generation = original.adapter.catalogGeneration
        let prepared = original.adapter.preparedTools
        let declarations = prepared.capabilityCatalog.filter { $0.id == attachment.reference.id }
        guard declarations.count == 1 else {
            throw declarations.isEmpty ? HanlinHostError.unknownTool : .duplicateAlias
        }
        let declaration = declarations[0]
        if let actionID = attachment.actionID {
            guard declaration.actions.filter({ $0.id == actionID }).count == 1 else {
                throw HanlinHostError.unknownTool
            }
        }
        try HanlinComposerCapabilities.validate([attachment], catalog: declarations)
        let aliases = original.adapter.session.resolvedAliases(for: attachment, using: prepared)
        guard aliases.count == 1 else {
            throw aliases.isEmpty ? HanlinHostError.unknownTool : .duplicateAlias
        }
        let catalog = try await agentHomeCatalog(binding)
        try requireAgentHome(binding)
        guard original.adapter.catalogGeneration == generation else { throw HanlinHostError.staleContext }
        let current = original.adapter.preparedTools.capabilityCatalog.filter { $0.id == attachment.reference.id }
        guard current.count == 1, current[0] == declaration else { throw HanlinHostError.staleContext }
        let tools = catalog.tools.filter { aliases.contains($0.route.alias) }
        guard tools.count == 1 else { throw HanlinHostError.denied }
        return .init(apiVersion: catalog.apiVersion, revision: catalog.revision,
                     context: catalog.context, tools: tools)
    }

    func agentHomeState(_ binding: HomeBinding) throws -> HanlinAgentHomeStateSnapshot {
        try requireAgentHome(binding)
        guard let store else { throw HanlinHostError.staleContext }
        return try store.homeState(binding.stateKey)
    }

    func saveAgentHomeState(_ value: HanlinJSONValue, binding: HomeBinding,
                            replacing recordRevision: UInt64?) throws -> HanlinAgentHomeStateSnapshot {
        try requireAgentHome(binding)
        guard homeOperation == nil, !starting, activeUIRunID == nil, session?.isRunning == false,
              childSessions.values.allSatisfy({ !$0.isRunning }),
              workflowCoordinators.values.allSatisfy({ !$0.coordinator.isRunning }), let store else {
            throw HanlinHostError.duplicateInvocation
        }
        let lease = try HanlinConversationRunLease.acquire(owner: self)
        defer { lease.release() }
        try requireAgentHome(binding)
        return try store.saveHomeState(.init(key: binding.stateKey, value: value), replacing: recordRevision)
    }

    func readHomeQuery(_ binding: HomeBinding, logicalToolID: HanlinLogicalToolID,
                       catalogRevision: HanlinCatalogRevision, arguments: HanlinJSONValue,
                       invocationID: UUID) async throws -> HanlinAgentHostOperationResult {
        try await executeAgentHome(binding, logicalToolID: logicalToolID, catalogRevision: catalogRevision,
            arguments: arguments, invocationID: invocationID, purpose: .query)
    }

    func executeHomeAction(_ binding: HomeBinding, logicalToolID: HanlinLogicalToolID,
                           catalogRevision: HanlinCatalogRevision, arguments: HanlinJSONValue,
                           invocationID: UUID) async throws -> HanlinAgentHostOperationResult {
        try await executeAgentHome(binding, logicalToolID: logicalToolID, catalogRevision: catalogRevision,
            arguments: arguments, invocationID: invocationID, purpose: .explicitAction)
    }

    private func executeAgentHome(_ binding: HomeBinding, logicalToolID: HanlinLogicalToolID,
                                  catalogRevision: HanlinCatalogRevision, arguments: HanlinJSONValue,
                                  invocationID: UUID, purpose: HanlinAgentHostOperationPurpose) async throws -> HanlinAgentHostOperationResult {
        try requireAgentHome(binding)
        guard homeOperation == nil, !starting, activeUIRunID == nil, session?.isRunning == false,
              let original = homeBinding else { throw HanlinHostError.duplicateInvocation }
        let id = UUID(), uiRunID = UUID()
        let work = Task { @MainActor [weak self] in
            guard let self else { throw HanlinHostError.staleContext }
            defer { if self.homeOperation?.id == id { self.homeOperation = nil } }
            try self.requireAgentHome(binding)
            let scope = RequestScope(conversation: original.conversation,
                conversationID: binding.session.conversationID, sceneID: binding.session.context.sceneID,
                temporary: original.temporary, homeBindingID: binding.id, uiRunID: uiRunID)
            let admission = try self.beginRequestAdmission(replacing: nil, request: scope, modelContext: original.context)
            try await self.drainRequestAdmission(admission)
            try self.requireAgentHome(binding)
            let access = try self.prepareDataAccess(request: scope, modelContext: original.context)
            let lease = try HanlinConversationRunLease.acquire(owner: self)
            defer { lease.release() }
            guard self.homeOperation?.id == id else { throw HanlinHostError.staleContext }
            self.homeOperation?.lease = lease
            lease.onRevoke { [weak self] in
                guard self?.homeOperation?.id == id else { return }
                self?.homeOperation?.task.cancel()
            }
            let prepared = try await self.prepareRun(request: scope, modelContext: original.context,
                configuration: nil, engineFactory: nil, toolAdapter: original.adapter, dataAccess: access)
            defer { self.releasePreparedRun(prepared, request: scope) }
            try self.requireAgentHome(binding)
            try self.requirePreparedRun(prepared, request: scope, modelContext: original.context, dataAccess: access)
            guard !lease.isRevoked, self.homeOperation?.id == id else { throw HanlinHostError.staleContext }
            let result = try await prepared.session.executeHostOperation(logicalToolID: logicalToolID,
                arguments: arguments, invocationID: invocationID, profile: original.profile,
                presentationReference: nil, purpose: purpose, expectedCatalogRevision: catalogRevision,
                validateAdmission: { [weak self] in
                    guard let self else { throw HanlinHostError.staleContext }
                    try self.requireAgentHome(binding)
                    guard !lease.isRevoked, self.homeOperation?.id == id else { throw HanlinHostError.staleContext }
                },
                onStarted: { [weak self] event in
                    guard let self else { throw HanlinHostError.staleContext }
                    try self.requireAgentHome(binding)
                    guard !lease.isRevoked, self.homeOperation?.id == id else { throw HanlinHostError.staleContext }
                    try self.receive(event, uiRunID: uiRunID)
                })
            try self.requireAgentHome(binding)
            guard !lease.isRevoked, self.homeOperation?.id == id else { throw HanlinHostError.staleContext }
            try self.producerStreamDrained(uiRunID: uiRunID)
            return result
        }
        homeOperation = .init(id: id, bindingID: binding.id, invocationID: invocationID, uiRunID: uiRunID,
                              task: work, lease: nil)
        return try await withTaskCancellationHandler { try await work.value } onCancel: { [weak self] in
            work.cancel()
            Task { @MainActor in try? await self?.cancelAgentHomeInvocation(binding, invocationID: invocationID) }
        }
    }

    func cancelAgentHomeInvocation(_ binding: HomeBinding, invocationID: UUID) async throws {
        guard let operation = homeOperation, operation.bindingID == binding.id,
              operation.invocationID == invocationID else { return }
        operation.task.cancel()
        let original = session
        let run = activeCanonicalRunID
        var drainFailure: Error?
        if original?.identity == binding.session, activeUIRunID == operation.uiRunID,
           let run, original?.currentRunID == run {
            do { _ = try await original?.cancelCurrentRun() }
            catch { drainFailure = error }
        }
        // Join this exact preparation/host owner even when no run existed at Stop.
        // No late cleanup reads a replacement Session or cancels its newer run.
        _ = await operation.task.result
        if let drainFailure { throw drainFailure }
    }

    func releaseAgentHome(_ binding: HomeBinding) async throws {
        guard homeBinding?.binding.id == binding.id else { return }
        if let operation = homeOperation, operation.bindingID == binding.id {
            try await cancelAgentHomeInvocation(binding, invocationID: operation.invocationID)
        }
        guard homeBinding?.binding.id == binding.id else { return }
        homeBinding = nil
    }

    /// Hands the runner the SAME owner-issued idle Session and store used by stream().
    /// This is preparation only; the runner starts and joins the original Session once.
    func prepareAgentTestingSession(request: Request, modelContext: ModelContext,
                                    configuration: HanlinChatModelConfiguration,
                                    engine: HanlinAISDKAgentEngine, toolAdapter: HanlinAISDKToolAdapter?,
                                    dataAccess: DataAccess, profile: HanlinAgentProfile,
                                    configurationID: String, evidence: HanlinAgentTestExecutionEvidence,
                                    localeIdentifier: String, fixtureMessages: [HanlinAISDKMessage],
                                    fallbackResolver: HanlinAgentFallbackResolver? = nil,
                                    retainingProvider: @escaping @MainActor @Sendable () -> Void,
                                    inspectArtifacts: @escaping @MainActor @Sendable (UUID) async throws -> [HanlinAgentTestArtifactObservation]) async throws -> HanlinAgentTestPreparedSession {
        try profile.validate()
        guard request.interaction == nil,
              toolAdapter?.session.agentProfile == nil || toolAdapter?.session.agentProfile == profile else {
            throw HanlinHostError.staleContext
        }
        let prepared = try await prepareRun(request: request, modelContext: modelContext,
            configuration: configuration, engineFactory: { engine }, toolAdapter: toolAdapter,
            dataAccess: dataAccess, localeIdentifier: localeIdentifier)
        try requirePreparedRun(prepared, request: request, modelContext: modelContext, dataAccess: dataAccess)
        guard let store, store.conversationID == prepared.session.identity.conversationID,
              store.namespace == prepared.session.identity.context.namespace,
              store.belongsTo(context: modelContext, conversation: request.conversation, temporary: request.temporary) else {
            throw HanlinHostError.staleContext
        }
        let original = prepared.session
        return .init(session: original, store: store, configuredModel: profile.model,
            configurationID: configurationID, evidence: evidence, fixtureMessages: fixtureMessages,
            presentationReference: prepared.presentationReference, fallbackResolver: fallbackResolver,
            receiveEvent: { [self] event in try receive(event, uiRunID: request.uiRunID) },
            finishAndDrain: { [self] in
                // Retain the exact provider through cleanup, including after an earlier Stop.
                defer { retainingProvider() }
                if session === original, activeUIRunID == request.uiRunID {
                    try await invalidateAndDrain()
                } else if session == nil, lastRetiredSession == original.identity, let pendingInvalidation {
                    try requireExternalPreparationDrain()
                    try await pendingInvalidation.value
                } else {
                    throw HanlinHostError.staleContext
                }
            }, inspectArtifacts: inspectArtifacts)
    }

    /// Admit an actual Host run without constructing a provider or submitting a model request.
    /// The original Session, Host, conditional store and row ownership remain shared.
    func executeHostOperation(request: Request, modelContext: ModelContext,
                              toolAdapter: HanlinAISDKToolAdapter, dataAccess: DataAccess,
                              logicalToolID: HanlinLogicalToolID, arguments: HanlinJSONValue,
                              invocationID: UUID, profile: HanlinAgentProfile) async throws -> HanlinAgentHostOperationResult {
        guard request.interaction == nil else { throw HanlinHostError.invalidArguments }
        let prepared = try await prepareRun(request: request, modelContext: modelContext,
            configuration: nil, engineFactory: nil, toolAdapter: toolAdapter, dataAccess: dataAccess)
        let originalPresentation = presentation
        defer {
            if let reference = prepared.reference {
                originalPresentation?.discardPreparedPresentation(session: prepared.session.identity, reference: reference)
            }
            releasePreparedRun(prepared, request: request)
        }
        try requirePreparedRun(prepared, request: request, modelContext: modelContext, dataAccess: dataAccess)
        if let reference = prepared.reference {
            try originalPresentation?.preparePresentation(session: prepared.session.identity,
                reference: reference, profile: profile)
        }
        guard presentation === originalPresentation else { throw HanlinHostError.staleContext }
        let result = try await prepared.session.executeHostOperation(logicalToolID: logicalToolID,
            arguments: arguments, invocationID: invocationID, profile: profile,
            presentationReference: prepared.presentationReference,
            onStarted: { [weak self, weak originalPresentation] event in
                guard let self, self.presentation === originalPresentation else { throw HanlinHostError.staleContext }
                try self.receive(event, uiRunID: request.uiRunID)
            })
        try producerStreamDrained(uiRunID: request.uiRunID)
        return result
    }

    private func requirePreparedRun(_ prepared: PreparedRun, request: Request,
                                    modelContext: ModelContext, dataAccess: DataAccess?) throws {
        try requirePreparedRun(prepared, request: RequestScope(request), modelContext: modelContext, dataAccess: dataAccess)
    }

    private func requirePreparedRun(_ prepared: PreparedRun, request: RequestScope,
                                    modelContext: ModelContext, dataAccess: DataAccess?) throws {
        try Task.checkCancellation()
        try request.requireDisplayedSource(modelContext: modelContext)
        guard activeUIRunID == request.uiRunID, activeReference == prepared.reference,
              session === prepared.session,
              contextGeneration == prepared.session.identity.context.generation else { throw HanlinHostError.staleContext }
        if let dataAccess { try requireDataAccess(dataAccess, request: request, modelContext: modelContext) }
        guard !splitCoordinator.hasRunningSession(for: request.conversationID) else { throw HanlinHostError.unresolvedWrite }
    }

    private func releasePreparedRun(_ prepared: PreparedRun, request: Request) {
        releasePreparedRun(prepared, request: RequestScope(request))
    }

    private func releasePreparedRun(_ prepared: PreparedRun, request: RequestScope) {
        guard activeUIRunID == request.uiRunID, session === prepared.session else { return }
        if let reference = prepared.reference, activeReference == reference {
            presentation?.discardPreparedPresentation(session: prepared.session.identity, reference: reference)
        }
        finishAttachmentRequest(uiRunID: request.uiRunID)
        activeUIRunID = nil; activeCanonicalRunID = nil; activeReference = nil; activeUserOperation = nil
        childSessions = childSessions.filter { $0.value.isRunning }
        childCoordinators = childCoordinators.filter { !$0.value.runningDelegationIDs.isEmpty }
        workflowCoordinators = workflowCoordinators.filter { $0.value.coordinator.isRunning }
    }

    private func prepareRun(request: Request, modelContext: ModelContext,
                            configuration: HanlinChatModelConfiguration?,
                            engineFactory: (@MainActor () async throws -> HanlinAISDKAgentEngine)?,
                            toolAdapter: HanlinAISDKToolAdapter?, dataAccess: DataAccess?,
                            localeIdentifier: String? = nil, recreateEngine: Bool = false) async throws -> PreparedRun {
        try await prepareRun(request: RequestScope(request), modelContext: modelContext,
            configuration: configuration, engineFactory: engineFactory, toolAdapter: toolAdapter,
            dataAccess: dataAccess, localeIdentifier: localeIdentifier, recreateEngine: recreateEngine)
    }

    private func prepareRun(request: RequestScope, modelContext: ModelContext,
                            configuration: HanlinChatModelConfiguration?,
                            engineFactory: (@MainActor () async throws -> HanlinAISDKAgentEngine)?,
                            toolAdapter: HanlinAISDKToolAdapter?, dataAccess: DataAccess?,
                            localeIdentifier: String? = nil, recreateEngine: Bool = false) async throws -> PreparedRun {
        let userOperation = RuntimeUserOperation.current
        try Task.checkCancellation()
        try requireExternalPreparationDrain()
        guard homePreparation == nil, !starting, activeUIRunID == nil else { throw HanlinHostError.duplicateInvocation }
        if request.homeBindingID == nil { homeBinding = nil }
        guard childSessions.values.allSatisfy({ !$0.isRunning }),
              workflowCoordinators.values.allSatisfy({ !$0.coordinator.isRunning }) else { throw HanlinHostError.unresolvedWrite }
        workflowRunSnapshots.removeAll()
        starting = true
        defer { starting = false; startingGeneration = nil }
        let admissionGeneration = revocationGeneration
        startingGeneration = admissionGeneration
        guard request.conversation.id == request.conversationID else { throw HanlinHostError.staleContext }
        try request.requireDisplayedSource(modelContext: modelContext)
        if let dataAccess { try requireDataAccess(dataAccess, request: request, modelContext: modelContext) }
        _ = try HanlinAppConversationStore.requireOriginalConversation(context: modelContext,
            conversation: request.conversation, conversationID: request.conversationID, temporary: request.temporary)
        let registration = HanlinConversationRunLease.register(owner: self,
            container: modelContext.container, conversationID: request.conversationID)
        try requireExternalPreparationDrain()
        try await pendingInvalidation?.value
        try Task.checkCancellation()
        guard revocationGeneration == admissionGeneration, !registration.isRevoked,
              activeUIRunID == nil else { throw HanlinHostError.staleContext }
        try request.requireDisplayedSource(modelContext: modelContext)
        if let dataAccess { try requireDataAccess(dataAccess, request: request, modelContext: modelContext) }
        _ = try HanlinAppConversationStore.requireOriginalConversation(context: modelContext,
            conversation: request.conversation, conversationID: request.conversationID, temporary: request.temporary)
        // Preserve the existing canonical writer before loading/replaying its
        // record into another owner or constructing another model engine.
        guard !splitCoordinator.hasRunningSession(for: request.conversationID) else {
            throw HanlinHostError.unresolvedWrite
        }
        historyGeneration = nil
        let namespace = try Self.namespace(conversationID: request.conversationID, temporary: request.temporary, modelContext: modelContext)
        let matches = session?.identity.conversationID == request.conversationID
            && session?.identity.context.namespace == namespace && session?.identity.context.sceneID == request.sceneID
            && Self.sameEngineConfiguration(modelConfiguration, configuration)
            && sessionDisplayedSource.matches(request.displayedSource)
        // Request-bound providers retain the admitted DataAccess epoch. Replacing
        // their engine uses the same retirement and canonical-store replay path
        // as a configuration change, even when the model itself is unchanged.
        if !matches || recreateEngine {
            guard request.interaction == nil else { throw HanlinHostError.staleContext }
            let invalidationGeneration = await invalidate(preservingDataAccess: dataAccess, preservingStart: admissionGeneration)
            try requireExternalPreparationDrain()
            try await pendingInvalidation?.value
            try Task.checkCancellation()
            guard revocationGeneration == invalidationGeneration, !registration.isRevoked else { throw HanlinHostError.staleContext }
            try request.requireDisplayedSource(modelContext: modelContext)
            if let dataAccess { try requireDataAccess(dataAccess, request: request, modelContext: modelContext) }
            _ = try HanlinAppConversationStore.requireOriginalConversation(context: modelContext,
                conversation: request.conversation, conversationID: request.conversationID, temporary: request.temporary)
            let generation = UUID()
            contextGeneration = generation
            let originalEngine = try await engineFactory?()
            try request.requireDisplayedSource(modelContext: modelContext)
            guard !registration.isRevoked, contextGeneration == generation else { throw HanlinHostError.staleContext }
            let context = HanlinHostContext(namespace: namespace, sceneID: request.sceneID, generation: generation,
                objectReference: request.conversationID.uuidString, localeIdentifier: localeIdentifier ?? Locale.current.identifier)
            let identity = HanlinHostSession(conversationID: request.conversationID, context: context)
            let originalStore: HanlinAppConversationStore
            if let store, store.namespace == namespace,
               store.belongsTo(context: modelContext, conversation: request.conversation, temporary: request.temporary) {
                originalStore = store
            } else {
                originalStore = HanlinAppConversationStore(context: modelContext, conversation: request.conversation,
                    namespace: namespace, conversationID: request.conversationID, temporary: request.temporary)
                bindings = []
            }
            let applicationConfiguration = HanlinApplicationContextRegistry.configuration(for: modelContext.container)
            let originalHost = HanlinAppHostIntegration(identity: identity, store: originalStore,
                toolPreparation: applicationConfiguration.toolPreparation, isCurrent: { [weak self] in
                guard let self, self.contextGeneration == generation else { return false }
                if self.homeOperation != nil {
                    guard let binding = self.homeBinding?.binding else { return false }
                    return (try? self.requireAgentHome(binding)) != nil
                }
                return true
            })
            originalHost.confirmInvocation = { [weak self] invocation, approvalScope in
                guard let self, self.contextGeneration == generation else { return false }
                return await self.consent.request(invocation, approvalScope: approvalScope)
            }
            originalHost.toolAdapter = toolAdapter
            let originalServices = HanlinApplicationHostServices(host: originalHost,
                capabilities: originalHost, interactions: originalHost)
                .bindingOriginalDisplayedSource(request.displayedSource, for: identity)
            let services = try await applicationConfiguration.hostServices?(identity, originalServices) ?? originalServices
            try request.requireDisplayedSource(modelContext: modelContext)
            guard contextGeneration == generation else { throw HanlinHostError.staleContext }
            let originalSession = HanlinAgentSession(identity: identity, host: services.host, engine: originalEngine,
                store: originalStore, capabilities: services.capabilities, interactions: services.interactions,
                attachmentStore: InterventionAttachmentReader(owner: self, identity: identity))
            try splitCoordinator.register(session: originalSession, modelContext: modelContext)
            store = originalStore; host = originalHost; session = originalSession; engine = originalEngine; modelConfiguration = configuration
            sessionDisplayedSource = request.displayedSource
            originalHost.splitCoordinator = splitCoordinator
            originalHost.splitSession = originalSession
            originalHost.splitRowReference = { [weak self] in
                guard self?.session?.identity == identity, self?.contextGeneration == generation else { return nil }
                return self?.activeReference
            }
            originalSession.onProviderToolApproval = { [weak self] approval in
                guard let self, self.contextGeneration == generation,
                      self.session?.identity == approval.session else { return false }
                let allowed = await self.consent.request(approval)
                return allowed && self.contextGeneration == generation
                    && self.session?.identity == approval.session && !Task.isCancelled
            }
            originalSession.onRunStarted = { [weak self] original, runID in
                guard let self, self.session?.identity == original,
                      self.contextGeneration == generation, self.activeUIRunID != nil else { return }
                self.activeCanonicalRunID = runID
                self.completion = nil
            }
            let priorCompletion = originalSession.onRunCompletion
            originalSession.onRunCompletion = { [weak self] value in
                priorCompletion?(value)
                if let self, self.session?.identity == value.session,
                   self.activeCanonicalRunID == value.runID {
                    self.completion = value
                    switch value.outcome {
                    case .completed: break // Buffered events still own this preparation until drain.
                    case .cancelled, .failed:
                        if let reference = self.activeReference,
                           self.activeUIRunID == reference.uiRunID {
                            self.presentation?.discardPreparedPresentation(session: value.session, reference: reference)
                        }
                    }
                }
                self?.presentation?.completed(value)
                services.onRunCompletion?(value)
            }
            let priorInvalidation = originalSession.onSessionInvalidated
            originalSession.onSessionInvalidated = { [weak self] value in
                priorInvalidation?(value)
                self?.presentation?.invalidated(value)
                services.onSessionInvalidated?(value)
            }
            let priorResult = originalSession.onHostResult
            originalSession.onHostResult = { [weak self] value in
                priorResult?(value)
                if let self, self.contextGeneration == generation,
                   self.session?.identity == value.call.session,
                   self.session?.currentRunID == value.call.runID,
                   let uiRunID = self.activeUIRunID, self.activeReference?.uiRunID == uiRunID {
                    self.lastCommittedHostResultID = value.resultID
                }
                self?.splitCoordinator.receiptCommitted(value)
                self?.presentation?.hostResult(value)
                services.onHostResult?(value)
            }
            let priorProgress = originalSession.onHostProgress
            originalSession.onHostProgress = { [weak self] value in
                priorProgress?(value); self?.presentation?.hostProgress(value)
                services.onHostProgress?(value)
            }
            presentation?.installed(session: originalSession)
            if let record = try await originalStore.load(request.conversationID, namespace: namespace) {
                try request.requireDisplayedSource(modelContext: modelContext)
                guard contextGeneration == generation else { throw HanlinHostError.staleContext }
                let restored = try Self.restoredBindings(record)
                bindings = restored
                try presentation?.replay(record, bindings: restored)
            }
        }
        guard let session, let host, contextGeneration == session.identity.context.generation else { throw HanlinHostError.staleContext }
        try request.requireDisplayedSource(modelContext: modelContext)
        if let dataAccess { try requireDataAccess(dataAccess, request: request, modelContext: modelContext) }
        try toolAdapter?.session.bindHostSession(session.identity)
        host.toolAdapter = toolAdapter
        bindAttachments(to: toolAdapter, identity: session.identity)
        let reference = request.rowID.map { HanlinAppAgentRowReference(rowID: $0, uiRunID: request.uiRunID, messageID: $0) }
        let referenceData = try reference.map {
            "hanlin.app.row.v1:" + (try JSONEncoder().encode(HanlinAppAgentStoredRowReference(reference: $0, session: session.identity))).base64EncodedString()
        }
        // Engine preparation and history loading can suspend. Recheck the
        // original coordinator and destructive-mutation generation before admission.
        guard !registration.isRevoked else { throw HanlinHostError.staleContext }
        guard !splitCoordinator.hasRunningSession(for: request.conversationID) else {
            throw HanlinHostError.unresolvedWrite
        }
        try request.requireDisplayedSource(modelContext: modelContext)
        if let dataAccess { try requireDataAccess(dataAccess, request: request, modelContext: modelContext) }
        activeUIRunID = request.uiRunID; activeCanonicalRunID = nil; activeReference = reference; completion = nil
        activeUserOperation = userOperation
        return .init(session: session, engine: engine, reference: reference, presentationReference: referenceData)
    }


    func isCurrentDelegation(_ id: UUID, uiRunID: UUID) -> Bool {
        guard (try? delegationParent(uiRunID: uiRunID)) != nil else { return false }
        return childCoordinators.values.contains { $0.runningDelegationIDs.contains(id) }
            || workflowCoordinators.values.contains { $0.coordinator.snapshot?.checkpoints.values.contains { $0.invocationID == id && $0.state == .running } == true }
    }

    func cancelDelegation(_ id: UUID, uiRunID: UUID) async throws {
        _ = try delegationParent(uiRunID: uiRunID)
        let owners = childCoordinators.values.filter { $0.runningDelegationIDs.contains(id) }
        if owners.count == 1, let owner = owners.first { await owner.cancel(id); return }
        let workflowChildren = childSessions.values.filter { $0.identity.conversationID == id && $0.isRunning }
        guard owners.isEmpty, isCurrentDelegation(id, uiRunID: uiRunID), workflowChildren.count == 1,
              let child = workflowChildren.first else { throw HanlinHostError.invalidArguments }
        await child.invalidate()
    }

    /// Resolves the already admitted parent; a child never borrows the mutable parent engine.
    func delegationParent(uiRunID: UUID) throws -> HanlinAgentSession {
        guard activeUIRunID == uiRunID, let session,
              contextGeneration == session.identity.context.generation,
              session.currentRunID != nil else { throw HanlinHostError.staleContext }
        return session
    }

    private func requireDelegationParent(_ parent: HanlinAgentSession, request: RequestScope,
                                         modelContext: ModelContext, access: DataAccess) throws {
        try requireDataAccess(access, request: request, modelContext: modelContext)
        guard activeUIRunID == request.uiRunID, contextGeneration != nil,
              parent.currentRunID != nil,
              (session === parent || childSessions[parent.identity.id] === parent),
              parent.identity.context.namespace == access.namespace else { throw HanlinHostError.staleContext }
    }

    /// Fallback resolution and the candidate's later HTTP/native admission retain
    /// the same original request. A delegated child uses its actual owned Session,
    /// while its data lease remains tied to the parent conversation and scene.
    func requireModelResolution(_ resolution: HanlinAgentFallbackRequest, request: Request,
                                access: DataAccess, modelContext: ModelContext) throws {
        try requireModelResolution(resolution, request: RequestScope(request), access: access, modelContext: modelContext)
    }

    func requireModelResolution(_ resolution: HanlinAgentFallbackRequest, request: RequestScope,
                                access: DataAccess, modelContext: ModelContext) throws {
        try requireDataAccess(access, request: request, modelContext: modelContext)
        guard activeUIRunID == request.uiRunID, let root = session, !root.isInvalidated,
              contextGeneration == root.identity.context.generation,
              root.identity.conversationID == request.conversationID,
              root.identity.context.namespace == access.namespace,
              root.identity.context.sceneID == request.sceneID,
              resolution.session.context.namespace == access.namespace,
              resolution.session.context.sceneID == request.sceneID,
              resolution.profile.runtime.fallbackModel == resolution.model else {
            throw HanlinHostError.staleContext
        }
        let original = resolution.session == root.identity ? root : childSessions[resolution.session.id]
        guard let original, original.identity == resolution.session, !original.isInvalidated,
              original.currentRunID == resolution.runID else { throw HanlinHostError.staleContext }
        if original !== root {
            guard root.currentRunID != nil else { throw HanlinHostError.staleContext }
        }
    }

    func delegationCoordinator(parent: HanlinAgentSession, profile: HanlinAgentProfile,
                               authorizedToolAgentIDs: Set<UUID>, coordinationID: UUID? = nil,
                               request: Request, modelContext: ModelContext, access: DataAccess,
                               factory: @escaping HanlinAgentDelegationCoordinator.SessionFactory) throws -> HanlinAgentDelegationCoordinator {
        try delegationCoordinator(parent: parent, profile: profile, authorizedToolAgentIDs: authorizedToolAgentIDs,
            coordinationID: coordinationID, request: RequestScope(request), modelContext: modelContext,
            access: access, factory: factory)
    }

    func delegationCoordinator(parent: HanlinAgentSession, profile: HanlinAgentProfile,
                               authorizedToolAgentIDs: Set<UUID>, coordinationID: UUID? = nil,
                               request: RequestScope, modelContext: ModelContext, access: DataAccess,
                               factory: @escaping HanlinAgentDelegationCoordinator.SessionFactory) throws -> HanlinAgentDelegationCoordinator {
        try requireDelegationParent(parent, request: request, modelContext: modelContext, access: access)
        guard let runID = parent.currentRunID else { throw HanlinHostError.staleContext }
        let coordinationKey = coordinationID ?? runID
        if let existing = childCoordinators[coordinationKey] {
            guard existing.parent == parent.identity, existing.parentProfile == profile else { throw HanlinHostError.staleContext }
            return existing
        }
        let value = HanlinAgentDelegationCoordinator(parent: parent.identity, parentRunID: runID,
            parentProfile: profile, authorizedToolAgentIDs: authorizedToolAgentIDs, factory: factory)
        value.onEvent = { [weak self] event in self?.onDelegationEvent?(event) }
        childCoordinators[coordinationKey] = value
        return value
    }

    var workflowControlRunID: UUID? { activeUIRunID }

    func controlWorkflow(_ command: HanlinAgentWorkflowCommand, uiRunID: UUID) async throws -> HanlinJSONValue {
        guard activeUIRunID == uiRunID, let handler = workflowCommandHandler else { throw HanlinHostError.staleContext }
        _ = try delegationParent(uiRunID: uiRunID)
        return try await handler(command)
    }

    static func workflowRuns(conversation: ChatRecords, modelContext: ModelContext,
                             temporary: Bool) throws -> [HanlinAgentWorkflowRun] {
        guard let id = conversation.id else { throw HanlinHostError.invalidContext }
        let namespace = try namespace(conversationID: id, temporary: temporary, modelContext: modelContext)
        let store = HanlinAppConversationStore(context: modelContext, conversation: conversation,
            namespace: namespace, conversationID: id, temporary: temporary)
        return try store.childRecordSnapshots().compactMap(\.workflowRun).sorted { $0.updatedAt > $1.updatedAt }
    }

    func workflowStore(id: UUID, parent: HanlinAgentSession, request: Request,
                       modelContext: ModelContext, access: DataAccess) throws -> HanlinAppConversationStore {
        try workflowStore(id: id, parent: parent, request: RequestScope(request), modelContext: modelContext, access: access)
    }

    func workflowStore(id: UUID, parent: HanlinAgentSession, request: RequestScope,
                       modelContext: ModelContext, access: DataAccess) throws -> HanlinAppConversationStore {
        try requireDelegationParent(parent, request: request, modelContext: modelContext, access: access)
        guard id != request.conversationID, id != parent.identity.conversationID else { throw HanlinHostError.invalidContext }
        return HanlinAppConversationStore(context: modelContext, conversation: request.conversation,
            namespace: access.namespace, conversationID: request.conversationID, temporary: request.temporary,
            childConversationID: id)
    }

    func workflowCoordinator(id: UUID, parent: HanlinAgentSession, request: Request,
                             modelContext: ModelContext, access: DataAccess,
                             valueProtection: HanlinWorkflowValueProtection? = nil,
                             performer: @escaping HanlinAgentWorkflowCoordinator.Performer) throws -> HanlinAgentWorkflowCoordinator {
        try workflowCoordinator(id: id, parent: parent, request: RequestScope(request), modelContext: modelContext,
            access: access, valueProtection: valueProtection, performer: performer)
    }

    func workflowCoordinator(id: UUID, parent: HanlinAgentSession, request: RequestScope,
                             modelContext: ModelContext, access: DataAccess,
                             valueProtection: HanlinWorkflowValueProtection? = nil,
                             performer: @escaping HanlinAgentWorkflowCoordinator.Performer) throws -> HanlinAgentWorkflowCoordinator {
        try requireDelegationParent(parent, request: request, modelContext: modelContext, access: access)
        guard let parentRunID = parent.currentRunID else { throw HanlinHostError.staleContext }
        let key = WorkflowCoordinatorKey(parent: parent.identity, parentRunID: parentRunID, access: access,
            uiRunID: request.uiRunID, rowID: request.rowID, sceneID: request.sceneID,
            conversationID: request.conversationID, temporary: request.temporary,
            modelContext: ObjectIdentifier(modelContext), conversation: ObjectIdentifier(request.conversation),
            generation: contextGeneration, revocationGeneration: revocationGeneration)
        if let existing = workflowCoordinators[id] {
            if existing.key == key { return existing.coordinator }
            guard !existing.coordinator.isRunning else { throw HanlinHostError.unresolvedWrite }
            workflowCoordinators.removeValue(forKey: id)
        }
        let store = try workflowStore(id: id, parent: parent, request: request, modelContext: modelContext, access: access)
        let value = HanlinAgentWorkflowCoordinator(namespace: access.namespace, store: store,
            admission: { [weak self, weak parent] _ in
                guard let self, let parent else { throw HanlinHostError.staleContext }
                try self.requireDelegationParent(parent, request: request, modelContext: modelContext, access: access)
            }, performer: performer, valueProtection: valueProtection)
        let generation = contextGeneration
        value.onChange = { [weak self] snapshot in
            guard let self, self.contextGeneration == generation, self.activeUIRunID == request.uiRunID,
                  self.workflowCoordinators[id]?.key == key else { return }
            self.workflowRunSnapshots[snapshot.id] = snapshot
        }
        workflowCoordinators[id] = .init(key: key, coordinator: value)
        return value
    }

    /// Live controls follow the actual coordinator/request binding, never the presence
    /// of a historical snapshot under a different parent run.
    func isCurrentWorkflow(_ id: UUID, uiRunID: UUID) -> Bool {
        guard activeUIRunID == uiRunID, let binding = workflowCoordinators[id],
              binding.key.uiRunID == uiRunID, binding.key.generation == contextGeneration,
              binding.key.revocationGeneration == revocationGeneration,
              binding.key.access == dataAccessBinding?.access else { return false }
        let parent = session?.identity.id == binding.key.parent.id ? session : childSessions[binding.key.parent.id]
        return parent?.identity == binding.key.parent && parent?.currentRunID == binding.key.parentRunID
    }

    func isWorkflowExecuting(_ id: UUID, uiRunID: UUID) -> Bool {
        isCurrentWorkflow(id, uiRunID: uiRunID) && workflowCoordinators[id]?.coordinator.isRunning == true
    }

    func workflowRuns(parent: HanlinAgentSession, request: Request,
                      modelContext: ModelContext, access: DataAccess) throws -> [HanlinAgentWorkflowRun] {
        try workflowRuns(parent: parent, request: RequestScope(request), modelContext: modelContext, access: access)
    }

    func workflowRuns(parent: HanlinAgentSession, request: RequestScope,
                      modelContext: ModelContext, access: DataAccess) throws -> [HanlinAgentWorkflowRun] {
        try requireDelegationParent(parent, request: request, modelContext: modelContext, access: access)
        let store = HanlinAppConversationStore(context: modelContext, conversation: request.conversation,
            namespace: access.namespace, conversationID: request.conversationID, temporary: request.temporary)
        return try store.childRecordSnapshots().compactMap(\.workflowRun).sorted { $0.updatedAt > $1.updatedAt }
    }

    func makeDelegatedSession(parent: HanlinAgentSession, request: Request, modelContext: ModelContext,
                              access: DataAccess, engine: HanlinAISDKAgentEngine?,
                              childConversationID: UUID, adapter: HanlinAISDKToolAdapter?,
                              fallbackResolver: HanlinAgentFallbackResolver? = nil) async throws -> HanlinAgentSession {
        try await makeDelegatedSession(parent: parent, request: RequestScope(request), modelContext: modelContext,
            access: access, engine: engine, childConversationID: childConversationID,
            adapter: adapter, fallbackResolver: fallbackResolver)
    }

    func makeDelegatedSession(parent: HanlinAgentSession, request: RequestScope, modelContext: ModelContext,
                              access: DataAccess, engine: HanlinAISDKAgentEngine?,
                              childConversationID: UUID, adapter: HanlinAISDKToolAdapter?,
                              fallbackResolver: HanlinAgentFallbackResolver? = nil) async throws -> HanlinAgentSession {
        try requireDelegationParent(parent, request: request, modelContext: modelContext, access: access)
        let generation = contextGeneration
        guard childConversationID != request.conversationID, childConversationID != parent.identity.conversationID else {
            throw HanlinHostError.invalidContext
        }
        let identity = HanlinHostSession(conversationID: childConversationID,
            context: .init(namespace: access.namespace, sceneID: request.sceneID, generation: UUID(),
                           objectReference: parent.identity.context.objectReference))
        let childStore = HanlinAppConversationStore(context: modelContext, conversation: request.conversation,
            namespace: access.namespace, conversationID: request.conversationID, temporary: request.temporary,
            childConversationID: identity.conversationID)
        guard try await childStore.load(identity.conversationID, namespace: access.namespace) == nil else {
            throw HanlinHostError.duplicateInvocation
        }
        try requireDelegationParent(parent, request: request, modelContext: modelContext, access: access)
        let configuration = HanlinApplicationContextRegistry.configuration(for: modelContext.container)
        let childHost = HanlinAppHostIntegration(identity: identity, store: childStore,
            toolPreparation: configuration.toolPreparation, isCurrent: { [weak self, weak parent] in
            guard let self, let parent, self.contextGeneration == generation,
                  self.activeUIRunID == request.uiRunID else { return false }
            return (try? self.requireDelegationParent(parent, request: request, modelContext: modelContext, access: access)) != nil
        })
        try adapter?.session.bindHostSession(identity)
        childHost.toolAdapter = adapter
        childHost.confirmInvocation = { [weak self] invocation, scope in
            guard let self, self.contextGeneration == generation else { return false }
            return await self.consent.request(invocation, approvalScope: scope)
        }
        let original = HanlinApplicationHostServices(host: childHost, capabilities: childHost, interactions: childHost)
            .bindingOriginalDisplayedSource(request.displayedSource, for: identity)
        let services = try await configuration.hostServices?(identity, original) ?? original
        try requireDelegationParent(parent, request: request, modelContext: modelContext, access: access)
        let child = HanlinAgentSession(identity: identity, host: services.host, engine: engine, store: childStore,
            capabilities: services.capabilities, interactions: services.interactions, fallbackResolver: fallbackResolver,
            attachmentStore: InterventionAttachmentReader(owner: self, identity: identity))
        childHost.splitSession = child
        childSessions[identity.id] = child
        child.onProviderToolApproval = { [weak self] approval in
            guard let self, self.contextGeneration == generation, self.childSessions[identity.id]?.identity == identity else { return false }
            return await self.consent.request(approval)
        }
        child.onHostProgress = { value in services.onHostProgress?(value) }
        child.onHostResult = { [weak self, weak parent] value in
            if let self, let parent, self.contextGeneration == generation,
               self.activeUIRunID == request.uiRunID,
               self.childSessions[identity.id]?.identity == value.call.session,
               self.childSessions[identity.id]?.currentRunID == value.call.runID,
               (try? self.requireDelegationParent(parent, request: request,
                    modelContext: modelContext, access: access)) != nil {
                self.lastCommittedHostResultID = value.resultID
            }
            services.onHostResult?(value)
        }
        child.onRunCompletion = { value in services.onRunCompletion?(value) }
        child.onSessionInvalidated = { [weak self] value in
            services.onSessionInvalidated?(value)
            guard let self else { return }
            let descendants = self.childCoordinators.values.filter { $0.parent == value }
            for coordinator in descendants { Task { @MainActor in await coordinator.cancelAll() } }
        }
        // Existing opaque attachment authorization is delegated by the original owner.
        // No global lookup or synthetic handle can cross into another conversation.
        bindAttachments(to: adapter, identity: identity)
        return child
    }

    func receive(_ event: HanlinAgentEvent, uiRunID: UUID) throws {
        guard activeUIRunID == uiRunID, activeCanonicalRunID == event.runID,
              event.session == session?.identity, contextGeneration == event.session.context.generation else { throw HanlinHostError.staleContext }
        guard let reference = activeReference else {
            guard homeOperation?.uiRunID == uiRunID, homeOperation?.bindingID == homeBinding?.binding.id else {
                throw HanlinHostError.staleContext
            }
            // The original Host run has no chat projection. Its typed receipt is
            // returned to the bound Home caller and remains in the canonical store.
            onAgentEvent?(event)
            return
        }
        let binding: HanlinAppAgentRowBinding
        if let existing = bindings.first(where: { $0.session == event.session && $0.canonicalRunID == event.runID }) {
            guard existing.reference == reference else { throw HanlinHostError.resultMismatch }
            binding = existing
        } else {
            binding = .init(reference: reference, session: event.session, canonicalRunID: event.runID)
            bindings.append(binding)
        }
        if case .structuredPart(let part) = event.event {
            guard part.messageID == binding.reference.messageID else { throw HanlinHostError.resultMismatch }
        }
        try presentation?.receive(event, binding: binding)
        onAgentEvent?(event)
    }

    /// This is a receipt query for the event just consumed, never a current-selection
    /// lookup. Empty, rejected, repeated and historical structured parts cannot end
    /// a different request's waiting/reasoning status.
    func hasVisibleModelOutput(_ event: HanlinAgentEvent, uiRunID: UUID) -> Bool {
        guard activeUIRunID == uiRunID, let reference = activeReference,
              event.session == session?.identity,
              contextGeneration == event.session.context.generation,
              let binding = bindings.first(where: {
                  $0.session == event.session && $0.canonicalRunID == event.runID
              }), binding.reference == reference else { return false }
        return presentation?.hasVisibleModelOutput(event) == true
    }

    func producerStreamDrained(uiRunID: UUID) throws {
        guard activeUIRunID == uiRunID, let completion, completion.session == session?.identity,
              activeCanonicalRunID == completion.runID else { throw HanlinHostError.staleContext }
        guard case .completed = completion.outcome else { throw HanlinHostError.cancelled }
        if let reference = activeReference {
            presentation?.producerStreamDrained(runID: completion.runID)
            // Completion can precede every UI event, so no presentation row need exist.
            presentation?.discardPreparedPresentation(session: completion.session, reference: reference)
        }
        finishAttachmentRequest(uiRunID: uiRunID)
        // Completed child sessions are durable in the original row; release only idle owners.
        childSessions = childSessions.filter { $0.value.isRunning }
        childCoordinators = childCoordinators.filter { !$0.value.runningDelegationIDs.isEmpty }
        workflowCoordinators = workflowCoordinators.filter { $0.value.coordinator.isRunning }
        activeUIRunID = nil; activeCanonicalRunID = nil; activeReference = nil
        activeUserOperation = nil
    }

    /// User-requested clear history uses the same original store and revision chain.
    /// Revoke synchronously before any visible or canonical mutation; queued old writes
    /// still have to pass the store's CAS after the empty replacement revision is saved.
    func clearHistory(conversation: ChatRecords, conversationID: UUID, modelContext: ModelContext,
                      temporary: Bool, replacementText: String) throws -> ChatMessages {
        let namespace = try Self.namespace(conversationID: conversationID, temporary: temporary, modelContext: modelContext)
        let originalStore: HanlinAppConversationStore
        if let store, store.namespace == namespace,
           store.belongsTo(context: modelContext, conversation: conversation, temporary: temporary) {
            originalStore = store
        } else {
            originalStore = HanlinAppConversationStore(context: modelContext, conversation: conversation,
                namespace: namespace, conversationID: conversationID, temporary: temporary)
        }
        let retiringSession = session
        let retiringChildren = Array(childSessions.values)
        let ownsRetiringWriter = store === originalStore && (retiringSession?.isRunning == true || retiringChildren.contains(where: \.isRunning))
            && retiringSession?.identity.conversationID == conversationID
            && retiringSession?.identity.context.namespace == namespace
        cancel()
        let originalInvalidation = pendingInvalidation
        let replacement = try HanlinConversationMutation.clearHistory(conversation, in: modelContext,
            temporary: temporary, replacementText: replacementText, originalStore: originalStore)
        store = originalStore
        if ownsRetiringWriter, let retiringSession, let originalInvalidation {
            // This successful original clear, not cancellation alone, authorizes the empty CAS barrier.
            guard let cleared = try originalStore.canonicalHistorySnapshot(), cleared.entries.isEmpty,
                  cleared.model == nil, cleared.draft.isEmpty,
                  conversation.messages?.count == 1, conversation.messages?.first === replacement,
                  replacement.record === conversation else { throw HanlinHostError.storeConflict }
            let retiredIdentity = retiringSession.identity
            pendingInvalidation = Task { @MainActor [weak self] in
                do { try await originalInvalidation.value }
                catch {
                    guard error as? HanlinHostError == .storeConflict || error as? HanlinHostError == .staleContext,
                          let self, self.store === originalStore, self.session == nil,
                          retiringSession.identity == retiredIdentity, !retiringSession.isRunning,
                          retiringChildren.allSatisfy({ !$0.isRunning }),
                          originalStore.belongsTo(context: modelContext, conversation: conversation, temporary: temporary)
                    else { throw error }
                    guard try originalStore.canonicalHistorySnapshot() == cleared,
                          conversation.messages?.count == 1, conversation.messages?.first === replacement,
                          replacement.record === conversation else { throw error }
                    // The original Session still retains its failed CAS task. Only this exact
                    // owner's successful clear receipt permits a new writer of the new revision.
                }
            }
        }
        bindings = []
        workflowRunSnapshots = [:]
        inlineToolRowID = nil
        inlineToolIsRunning = false
        return replacement
    }

    /// Synchronous authority revocation precedes any asynchronous cancellation/host cleanup.
    func revoke() {
        if let binding = dataAccessBinding { finishAttachmentRequest(uiRunID: binding.request.uiRunID) }
        dataAccessBinding = nil
        revokeSessionAuthority()
    }

    @discardableResult
    private func revokeSessionAuthority() -> UUID {
        if let activeUIRunID { finishAttachmentRequest(uiRunID: activeUIRunID) }
        cancelHomePreparation()
        let generation = UUID()
        revocationGeneration = generation
        consent.revoke()
        homeBinding = nil
        homeOperation?.task.cancel()
        inlineOrigins.removeAll()
        for task in inlineToolTasks.values { task.cancel() }
        inlineToolTasks.removeAll(); inlineToolTail = nil
        if let id = activeInlineOperationID { finishInlineOperation(ifCurrent: id, revoke: true) }
        historyGeneration = nil
        contextGeneration = nil
        lastCommittedHostResultID = nil
        if let session { splitCoordinator.invalidate(session: session.identity) }
        if let session { presentation?.invalidated(session.identity) }
        activeUIRunID = nil; activeCanonicalRunID = nil; activeReference = nil
        activeUserOperation = nil
        return generation
    }

    private func cancelHomePreparation() {
        guard let original = homePreparation else { return }
        homePreparation = nil
        original.task.cancel()
        original.lease.revoke()
        let previous = pendingInvalidation
        pendingInvalidation = Task { @MainActor in
            let previousResult = await previous?.result
            // Preparation has no tool/model dispatch. Its caller observes its
            // own error, while retirement still joins the exact cancelled builder.
            _ = await original.task.result
            try previousResult?.get()
        }
    }

    func invalidate() async { _ = await invalidate(preservingDataAccess: nil) }

    private var isExecutingOwnHomePreparation: Bool {
        Self.homePreparationExecutions.contains { $0.owner == ObjectIdentifier(self) && $0.isExecuting }
    }

    // The original displayed-owner lifetime performs this SAME preflight before
    // creating its retained join, so a Home builder can never join itself.
    func requireExternalPreparationDrain() throws {
        guard !isExecutingOwnHomePreparation else { throw HanlinHostError.unresolvedWrite }
    }

    /// A token-qualified original caller captures this tail immediately AFTER
    /// its synchronous cancellation. Awaiting it never cancels a newer request.
    var retainedInvalidationTail: Task<Void, any Error>? { pendingInvalidation }

    /// Destructive cleanup and terminal reporting must observe the retained original
    /// writer result. Capture the exact cancellation chain before the first suspension.
    func invalidateAndDrain() async throws {
        let reentrantPreparation = isExecutingOwnHomePreparation
        cancel()
        let retirement = pendingInvalidation
        // Revocation and the external join are retained. An active builder cannot
        // await a retirement task whose original dependency is that same builder.
        guard !reentrantPreparation else { throw HanlinHostError.unresolvedWrite }
        try await retirement?.value
    }

    private func invalidate(preservingDataAccess access: DataAccess?, preservingStart: UUID? = nil) async -> UUID {
        // Replacing the model engine does not replace the already admitted request.
        // Any external revoke/cancel still clears the lease synchronously, and stream
        // checks its exact epoch again after this suspension.
        let originalSession = session
        let reentrantPreparation = isExecutingOwnHomePreparation
        if dataAccessBinding?.access != access {
            if let binding = dataAccessBinding { finishAttachmentRequest(uiRunID: binding.request.uiRunID) }
            dataAccessBinding = nil
        }
        let preservesStartingRequest = preservingStart != nil
            && preservingStart == startingGeneration && startingGeneration == revocationGeneration
        let generation = revokeSessionAuthority()
        // Only this same stream's internal engine replacement preserves its starting authority.
        // External Stop/replacement leaves the old starting generation revoked while it drains.
        if preservesStartingRequest { startingGeneration = generation }
        session = nil; host = nil; engine = nil; modelConfiguration = nil; completion = nil
        enqueueInvalidation(originalSession)
        // Keep any failure on the task so a subsequent stream cannot admit it.
        // The nonthrowing invalidation API still revokes and queues all retirement.
        // Only its own active builder must leave that exact join to an external caller.
        if !reentrantPreparation { _ = await pendingInvalidation?.result }
        return generation
    }

    private func enqueueInvalidation(_ originalSession: HanlinAgentSession?) {
        let children = Array(childSessions.values)
        let coordinators = Array(childCoordinators.values)
        let workflows = workflowCoordinators.values.map(\.coordinator)
        childSessions.removeAll(); childCoordinators.removeAll(); workflowCoordinators.removeAll()
        guard originalSession != nil || !children.isEmpty || !coordinators.isEmpty || !workflows.isEmpty else { return }
        if let originalSession { lastRetiredSession = originalSession.identity }
        let previous = pendingInvalidation
        pendingInvalidation = Task { @MainActor in
            let previousResult = await previous?.result
            var failure: Error?
            for workflow in workflows {
                do { try await workflow.cancel() }
                catch { if failure == nil { failure = error } }
            }
            for coordinator in coordinators { await coordinator.cancelAll() }
            for child in children {
                do { try await child.invalidateAndDrain() }
                catch { if failure == nil { failure = error } }
            }
            do { try await originalSession?.invalidateAndDrain() }
            catch { if failure == nil { failure = error } }
            // An earlier failure must not skip cleanup of this actual Session.
            try previousResult?.get()
            if let failure { throw failure }
        }
    }

    func invalidate(uiRunID: UUID) async {
        guard activeUIRunID == uiRunID else { return }
        await invalidate()
    }

    func cancel() {
        let originalSession = session
        revoke()
        session = nil; host = nil; engine = nil; modelConfiguration = nil; completion = nil
        enqueueInvalidation(originalSession)
    }

    /// Reuses the one original private decoder for cold read-only correlation, never admission.
    static func historicalBindings(in record: HanlinConversationRecord) throws -> [HanlinAppAgentRowBinding] {
        try restoredBindings(record)
    }

    private static func restoredBindings(_ record: HanlinConversationRecord) throws -> [HanlinAppAgentRowBinding] {
        try record.validate()
        var result = [HanlinAppAgentRowBinding]()
        for entry in record.entries {
            guard case .presentationReference(let version, let opaque) = entry.payload, version == 1,
                  opaque.hasPrefix("hanlin.app.row.v1:"),
                  let data = Data(base64Encoded: String(opaque.dropFirst("hanlin.app.row.v1:".count))), data.count <= 4096 else { continue }
            // Historical session/context must come from the original canonical parts, never the
            // newly installed session. This binding is for read-only replay, not live authority.
            let stored = try JSONDecoder().decode(HanlinAppAgentStoredRowReference.self, from: data)
            let reference = stored.reference
            guard reference.messageID == reference.rowID, stored.session.conversationID == record.conversationID,
                  stored.session.context.namespace == record.namespace else { throw HanlinHostError.invalidRecord }
            let binding = HanlinAppAgentRowBinding(reference: reference, session: stored.session, canonicalRunID: entry.runID)
            guard !result.contains(where: { $0.canonicalRunID == entry.runID }) else { throw HanlinHostError.invalidRecord }
            result.append(binding)
        }
        return result
    }

    private static func sameEngineConfiguration(_ one: HanlinChatModelConfiguration?, _ two: HanlinChatModelConfiguration?) -> Bool {
        guard let one, let two else { return one == nil && two == nil }
        // updatedAt is bookkeeping, not an engine input. Compare the complete real input closure.
        return one.modelID == two.modelID && one.baseModelID == two.baseModelID && one.company == two.company
            && one.apiType == two.apiType && one.endpoint == two.endpoint && one.apiKey.utf8.elementsEqual(two.apiKey.utf8)
            && one.temperature == two.temperature && one.topP == two.topP && one.maxTokens == two.maxTokens
            && one.supportsReasoning == two.supportsReasoning && one.supportReasoningChange == two.supportReasoningChange
            && one.thinkingLength == two.thinkingLength && one.reasoningEffort == two.reasoningEffort
            && one.supportsToolUse == two.supportsToolUse && one.supportsTextGen == two.supportsTextGen
            && one.systemPrompt == two.systemPrompt && one.promptCachePolicy == two.promptCachePolicy
    }
}
