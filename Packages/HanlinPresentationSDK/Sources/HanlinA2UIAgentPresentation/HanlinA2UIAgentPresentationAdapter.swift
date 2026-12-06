#if canImport(SwiftUI)
import A2UICore
import Foundation
import HanlinA2UI
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import Observation

/// Consumer of the canonical SDK contract. It owns only bounded, transient presentation.
/// The caller forwards SDK events/completion/invalidation and owns the one conversation store,
/// transport task and action continuation. No callback slot is overwritten by this adapter.
@MainActor
@Observable
public final class HanlinA2UIAgentPresentationAdapter: HanlinA2UIResultEventSink {
    public enum AdmissionError: Error, Equatable { case foreignSession, endedRun, mixedReplay, resourceLimit, changedPartKind }
    private struct Address: Hashable { let runID: UUID; let messageID: UUID }
    private enum Content {
        case text(String)
        case unavailable
        case surface(HanlinA2UIResultKey, nextSequence: UInt64, failed: Bool)
    }
    private struct Message {
        var order: [UUID] = []
        var parts: [UUID: Content] = [:]
        var textBytes = 0
    }
    private enum Mode: Equatable { case live, replay, unavailableReplay }

    public let identity: HanlinHostSession
    public let store = HanlinA2UIResultStore()
    public private(set) var source: HanlinChatContentProjectionSource?
    @ObservationIgnored private weak var session: HanlinAgentSession?
    @ObservationIgnored private let onInteraction: @MainActor @Sendable (HanlinHostInteractionRequest, HanlinA2UIResultKey) -> Void
    @ObservationIgnored private var messages: [Address: Message] = [:]
    @ObservationIgnored private var ordering: [UUID: HanlinChatStructuredPartSequence] = [:]
    @ObservationIgnored private var modes: [UUID: Mode] = [:]
    @ObservationIgnored private var catalogBindings: [UUID: HanlinA2UICatalogConfiguration] = [:]
    @ObservationIgnored private var finishedRuns: Set<UUID> = []
    @ObservationIgnored private var successfulEOF: Set<UUID> = []
    @ObservationIgnored private var runIDs: Set<UUID> = []
    @ObservationIgnored private var routes: [HanlinA2UIResultKey: HanlinHostInteractionOrigin] = [:]
    @ObservationIgnored private var frameCount = 0
    @ObservationIgnored private var wireBytes = 0
    @ObservationIgnored private var invalidated = false
    @ObservationIgnored private var resourceExhausted = false

    public init(session: HanlinAgentSession,
         onInteraction: @escaping @MainActor @Sendable (HanlinHostInteractionRequest, HanlinA2UIResultKey) -> Void) {
        self.session = session
        identity = session.identity
        self.onInteraction = onInteraction
    }

    /// Historical identity is display provenance only. This reader has no native Session,
    /// and therefore can neither receive live events nor admit/continue any interaction.
    public init(readOnly identity: HanlinHostSession) {
        self.identity = identity
        self.onInteraction = { _, _ in }
    }

    /// Host-only preparation, fixed once before any part in this original run. Bound but unused
    /// runs share the original reservation limit; binding neither admits actions nor starts work.
    public func bindCatalogs(_ catalogs: HanlinA2UICatalogConfiguration, forRun runID: UUID) throws {
        guard !resourceExhausted else { throw AdmissionError.resourceLimit }
        guard !invalidated else { throw AdmissionError.foreignSession }
        guard !finishedRuns.contains(runID) else { throw AdmissionError.endedRun }
        guard catalogBindings[runID] == nil, modes[runID] == nil else {
            throw HanlinA2UICatalogConfigurationError.configurationAlreadyBound
        }
        try reserveRun(runID)
        catalogBindings[runID] = catalogs
    }

    /// A missing exact saved profile is visible as unavailable, without registering
    /// a processor or substituting today's configuration for a historical run.
    public func bindUnavailableCatalogsForReplay(runID: UUID) throws {
        guard !resourceExhausted else { throw AdmissionError.resourceLimit }
        guard !invalidated, session == nil else { throw AdmissionError.foreignSession }
        guard !finishedRuns.contains(runID) else { throw AdmissionError.endedRun }
        guard catalogBindings[runID] == nil, modes[runID] == nil else {
            throw HanlinA2UICatalogConfigurationError.configurationAlreadyBound
        }
        try reserveRun(runID)
        modes[runID] = .unavailableReplay
    }

    @discardableResult
    public func receive(_ event: HanlinAgentEvent) throws -> Bool {
        guard !resourceExhausted else { throw AdmissionError.resourceLimit }
        guard !invalidated, event.session == identity, session?.identity == identity else { throw AdmissionError.foreignSession }
        guard !finishedRuns.contains(event.runID) else { throw AdmissionError.endedRun }
        guard modes[event.runID] != .replay, modes[event.runID] != .unavailableReplay else { throw AdmissionError.mixedReplay }
        guard case .structuredPart(let part) = event.event else { return false }
        try reserveRun(event.runID)
        if catalogBindings[event.runID] == nil { catalogBindings[event.runID] = .standard }
        modes[event.runID] = .live
        return try consume(part, runID: event.runID, live: true)
    }

    /// Accepted protocol metadata is not visible answer content. The official
    /// incremental graph can own a surface before its root component arrives.
    public func hasRenderableModelPart(runID: UUID, part: HanlinChatStructuredPart) -> Bool {
        guard !invalidated, session?.identity == identity,
              !finishedRuns.contains(runID), modes[runID] == .live,
              case .a2uiMessage = part.payload,
              let content = messages[Address(runID: runID, messageID: part.messageID)]?.parts[part.partID],
              case .surface(let key, _, let failed) = content,
              !failed, let projection = store.projection(for: key), !projection.isClosed else { return false }
        return projection.surfaceIDs.contains {
            projection.surface($0)?.componentsModel.components["root"] != nil
        }
    }

    /// The SDK record remains the only persisted transcript. A replay is permanently read-only
    /// and cannot mix with live delivery or call admitInteraction for its historical identities.
    public func replay(_ record: HanlinConversationRecord, runID: UUID, messageID: UUID) throws {
        guard !resourceExhausted else { throw AdmissionError.resourceLimit }
        guard !invalidated, record.conversationID == identity.conversationID,
              record.namespace == identity.context.namespace else { throw AdmissionError.foreignSession }
        guard modes[runID] != .live else { throw AdmissionError.mixedReplay }
        let entries = try record.structuredEntries(runID: runID, messageID: messageID)
        guard !entries.isEmpty else { return }
        try reserveRun(runID)
        if modes[runID] != .unavailableReplay {
            if catalogBindings[runID] == nil { catalogBindings[runID] = .standard }
            modes[runID] = .replay
        }
        for entry in entries {
            if case .structuredPart(let part, _) = entry.payload { _ = try consume(part, runID: runID, live: false) }
        }
        if let message = messages[Address(runID: runID, messageID: messageID)] {
            for content in message.parts.values {
                if case .surface(let key, _, _) = content { store.seal(key) }
            }
        }
        publish()
    }

    public func completed(_ completion: HanlinAgentRunCompletion) {
        guard !invalidated, completion.session == identity,
              modes[completion.runID] != .replay, modes[completion.runID] != .unavailableReplay else { return }
        do { try reserveRun(completion.runID) } catch { return }
        switch completion.outcome {
        case .completed:
            // SDK production can finish before AsyncThrowingStream's consumer drains buffered
            // events. Latch EOF; the same consumer calls producerStreamDrained after its loop.
            successfulEOF.insert(completion.runID)
        case .cancelled, .failed:
            finishedRuns.insert(completion.runID)
            revoke(runID: completion.runID)
            store.discardRun(completion.runID)
        }
        publish()
    }

    @discardableResult
    public func producerStreamDrained(runID: UUID) -> Bool {
        guard !invalidated, successfulEOF.remove(runID) != nil, !finishedRuns.contains(runID) else { return false }
        finishedRuns.insert(runID)
        store.finishRun(runID)
        publish()
        return true
    }

    public func invalidate(_ originalSession: HanlinHostSession) {
        guard originalSession == identity, !invalidated else { return }
        invalidated = true
        for origin in routes.values { session?.revokeInteraction(origin) }
        routes.removeAll()
        catalogBindings.removeAll()
        store.discardAll()
        publish()
    }

    /// Recheck this exact key before handing an asynchronously queued action to
    /// Session.continueInteraction. The SDK then checks original host context around await.
    public func isCurrent(_ key: HanlinA2UIResultKey) -> Bool {
        !invalidated && session?.identity == identity && routes[key] != nil
            && store.projection(for: key).map { !$0.isReadOnly } == true
    }

    /// Delete the exact presentation generation and its native admission together. Inline /
    /// expanded views only project this store; their disappearance does not delete authority.
    @discardableResult
    public func discard(_ key: HanlinA2UIResultKey) -> Bool {
        guard store.projection(for: key) != nil else { return false }
        if let origin = routes.removeValue(forKey: key) { session?.revokeInteraction(origin) }
        let removed = store.discard(key)
        publish()
        return removed
    }

    public func receive(_ event: RendererToAgentMessage, for key: HanlinA2UIResultKey) {
        guard isCurrent(key), let origin = routes[key], case .action(let action) = event else { return }
        do {
            let bytes = try JSONEncoder().encode(action)
            guard bytes.count <= HanlinA2UIIngress.maximumMessageBytes else { return }
            let arguments = try HanlinJSONValue.decodeCanonicalJSON(bytes)
            onInteraction(.init(origin: origin, actionID: action.name, arguments: arguments), key)
        } catch { return } // Never forward raw renderer errors or invent a tool invocation.
    }

    private func consume(_ part: HanlinChatStructuredPart, runID: UUID, live: Bool) throws -> Bool {
        guard frameCount < HanlinA2UIContentLimits.maximumFrames else { throw AdmissionError.resourceLimit }
        var nextOrdering = ordering[runID] ?? HanlinChatStructuredPartSequence()
        guard try nextOrdering.admit(part) else { return false }
        let address = Address(runID: runID, messageID: part.messageID)
        guard messages[address] != nil || messages.count < HanlinA2UIContentLimits.maximumMessages else { throw AdmissionError.resourceLimit }
        var message = messages[address] ?? Message()
        guard message.parts[part.partID] != nil || message.order.count < HanlinA2UIContentLimits.maximumPartsPerMessage else { throw AdmissionError.resourceLimit }
        let bytes: Int
        switch part.payload {
        case .textDelta(let text): bytes = text.utf8.count
        case .a2uiMessage(_, let data): bytes = data.count
        }
        guard bytes <= HanlinA2UIContentLimits.maximumWireBytes - wireBytes else { throw AdmissionError.resourceLimit }
        frameCount += 1
        wireBytes += bytes
        if message.parts[part.partID] == nil { message.order.append(part.partID) }
        var requiresPublication = true
        switch part.payload {
        case .textDelta(let text):
            guard message.textBytes <= HanlinA2UIContentLimits.maximumTextBytesPerMessage - bytes else { throw AdmissionError.resourceLimit }
            let previous: String
            if let existing = message.parts[part.partID] {
                guard case .text(let value) = existing else { throw AdmissionError.changedPartKind }
                previous = value
            } else { previous = "" }
            message.parts[part.partID] = .text(previous + text)
            message.textBytes += bytes
        case .a2uiMessage(let version, let data):
            if modes[runID] == .unavailableReplay {
                if let existing = message.parts[part.partID] {
                    guard case .unavailable = existing else { throw AdmissionError.changedPartKind }
                }
                message.parts[part.partID] = .unavailable
                break
            }
            let origin = HanlinHostInteractionOrigin(session: identity, runID: runID, messageID: part.messageID, partID: part.partID)
            let key: HanlinA2UIResultKey
            let sequence: UInt64
            var isPublishedLiveSurface = false
            if let existing = message.parts[part.partID] {
                guard case .surface(let stored, let next, let failed) = existing else { throw AdmissionError.changedPartKind }
                if failed {
                    ordering[runID] = nextOrdering
                    if live { session?.revokeInteraction(origin) }
                    return false
                }
                key = stored; sequence = next
                if live,
                   let published = source?.registeredProjection(runID: runID, messageID: part.messageID),
                   let previous = published.parts.first(where: { $0.id == part.partID }),
                   case .surface(let publishedKey) = previous.content,
                   publishedKey == key {
                    isPublishedLiveSurface = true
                }
            } else {
                guard let catalogs = catalogBindings[runID],
                      let projection = store.registerModelPart(runID: runID, messageID: part.messageID,
                    partID: part.partID, presentation: live ? .live : .history,
                    catalogs: catalogs, sink: self) else { throw AdmissionError.endedRun }
                key = projection.key; sequence = 0
            }
            let result: Result<Void, HanlinA2UIResultAdmissionError>
            if version != "1.0" {
                result = .failure(.rejected(.init(.unsupportedVersion)))
            } else if data.count > HanlinA2UIIngress.maximumMessageBytes {
                result = .failure(.rejected(.init(.messageTooLarge)))
            } else if let json = String(data: data, encoding: .utf8) {
                result = store.receive(json, sequence: sequence, for: key)
            } else {
                result = .failure(.rejected(.init(.malformedEnvelope)))
            }
            let failed: Bool
            switch result {
            case .success:
                failed = false
                // Reuse is only a hint after original admission; all structural frames still publish.
                if isPublishedLiveSurface,
                   let envelope = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   envelope.count == 2,
                   envelope["version"] as? String == "1.0",
                   envelope["updateDataModel"] is [String: Any] {
                    requiresPublication = false
                }
                if live, store.projection(for: key)?.surfaceIDs.isEmpty == false {
                    do {
                        guard let originalSession = session else { throw AdmissionError.foreignSession }
                        try originalSession.admitInteraction(origin)
                        routes[key] = origin
                    } catch {
                        requiresPublication = true
                        store.seal(key)
                        routes.removeValue(forKey: key)
                        session?.revokeInteraction(origin)
                    }
                } else if live {
                    routes.removeValue(forKey: key)
                    session?.revokeInteraction(origin)
                }
            case .failure:
                failed = true
                store.seal(key)
                routes.removeValue(forKey: key)
                session?.revokeInteraction(origin)
            }
            message.parts[part.partID] = .surface(key, nextSequence: sequence + 1, failed: failed)
        }
        ordering[runID] = nextOrdering
        messages[address] = message
        if requiresPublication { publish() }
        return true
    }

    private func revoke(runID: UUID) {
        for key in routes.keys.filter({ $0.runID == runID }) {
            if let origin = routes.removeValue(forKey: key) { session?.revokeInteraction(origin) }
        }
    }

    /// Include unused catalog bindings, completion-only and rejected runs in the bound. Otherwise a long-lived caller
    /// could grow EOF/tombstone/mode sets even after the content budget has been exhausted.
    private func reserveRun(_ runID: UUID) throws {
        guard !runIDs.contains(runID) else { return }
        guard runIDs.count < HanlinA2UIContentLimits.maximumRuns else {
            resourceExhausted = true
            invalidate(identity)
            throw AdmissionError.resourceLimit
        }
        runIDs.insert(runID)
    }

    private func publish() {
        let projected = messages.compactMap { address, message -> HanlinChatContentProjection? in
            let parts = message.order.compactMap { id -> HanlinChatContentProjection.Part? in
                guard let value = message.parts[id] else { return nil }
                let content: HanlinChatContentProjection.Part.Content
                switch value {
                case .text(let text): content = .markdown(text)
                case .unavailable: content = .unavailable
                case .surface(let key, _, let failed):
                    content = failed || store.projection(for: key)?.isClosed != false ? .unavailable : .surface(key)
                }
                return .init(id: id, content: content)
            }
            return HanlinChatContentProjection(runID: address.runID, messageID: address.messageID, parts: parts, store: store)
        }
        source = HanlinChatContentProjectionSource(messages: projected)
    }
}
#endif
