#if canImport(SwiftUI)
import Foundation
import HanlinA2UI
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts

/// Public consumption of the original SDK's canonical A2UI presentation.
///
/// Retain this consumer beside the existing HanlinAgentSession. Forward the same
/// owner's events, completion, successful stream drain and invalidation explicitly;
/// construction never replaces Session callbacks or starts another operation.
/// Render the public projection with the original HanlinA2UI views.
@MainActor
public final class HanlinA2UIPresentationConsumer {
    private let adapter: HanlinA2UIAgentPresentationAdapter

    public init(
        session: HanlinAgentSession,
        onInteraction: @escaping @MainActor @Sendable (
            HanlinHostInteractionRequest, HanlinA2UI.HanlinA2UIResultKey
        ) -> Void
    ) {
        adapter = HanlinA2UIAgentPresentationAdapter(
            session: session, onInteraction: onInteraction
        )
    }

    /// Canonical history has display provenance only and retains no live Session.
    public init(readOnly identity: HanlinHostSession) {
        adapter = HanlinA2UIAgentPresentationAdapter(readOnly: identity)
    }

    /// Bind the host's installed catalog snapshot once, before this run's first live or replayed
    /// part. First legacy use freezes standard. This adds no Host or interaction authority.
    public func bindCatalogs(_ catalogs: HanlinA2UICatalogConfiguration, forRun runID: UUID) throws {
        try adapter.bindCatalogs(catalogs, forRun: runID)
    }

    /// Preserve an unavailable saved catalog profile without substituting current catalogs.
    /// This is valid only for a read-only consumer before the run's first replayed part.
    public func bindUnavailableCatalogsForReplay(runID: UUID) throws {
        try adapter.bindUnavailableCatalogsForReplay(runID: runID)
    }

    public var identity: HanlinHostSession { adapter.identity }

    /// Reads the original observable source. No second snapshot/cache is maintained.
    /// A SwiftUI body or Observation tracking closure observes the adapter's own
    /// publication when it reads this computed property.
    public var source: HanlinA2UI.HanlinChatContentProjectionSource? { adapter.source }

    /// A true result means canonical content was admitted, not that a visible
    /// root component already exists. Use hasRenderableModelPart for that fact.
    @discardableResult
    public func receive(_ event: HanlinAgentEvent) throws -> Bool {
        try adapter.receive(event)
    }

    /// Successful producer completion may precede buffered consumer events.
    /// Forward it without sealing the stream; cancellation/failure revoke now.
    public func completed(_ completion: HanlinAgentRunCompletion) {
        adapter.completed(completion)
    }

    /// Call from the same consumer after its successful stream loop has drained.
    @discardableResult
    public func producerStreamDrained(runID: UUID) -> Bool {
        adapter.producerStreamDrained(runID: runID)
    }

    /// Retires presentation only. The original owner separately cancels/drains its
    /// Session and persistence. A different identity cannot retire this consumer.
    public func invalidate(_ originalSession: HanlinHostSession) {
        adapter.invalidate(originalSession)
    }

    public func replay(
        _ record: HanlinConversationRecord, runID: UUID, messageID: UUID
    ) throws {
        try adapter.replay(record, runID: runID, messageID: messageID)
    }

    /// Recheck the original generation before queued action handoff. This is not
    /// tool permission or a substitute for the Session's current Host admission.
    public func isCurrent(_ key: HanlinA2UI.HanlinA2UIResultKey) -> Bool {
        adapter.isCurrent(key)
    }

    /// Explicit owner deletion, independent of inline/expanded view visibility.
    @discardableResult
    public func discard(_ key: HanlinA2UI.HanlinA2UIResultKey) -> Bool {
        adapter.discard(key)
    }

    public func hasRenderableModelPart(
        runID: UUID, part: HanlinChatStructuredPart
    ) -> Bool {
        adapter.hasRenderableModelPart(runID: runID, part: part)
    }

    /// Pass this callback to the original HanlinNativeStructuredResponse initializer.
    /// Validation uses the unchanged official processor/graph/lifetime policy with
    /// disposable scratch owners. It never registers a live result or admits actions.
    public static func validateCompleteParts(
        _ parts: [HanlinChatStructuredPart]
    ) throws {
        try HanlinA2UICompleteBatchValidator.validate(parts)
    }

    public static func validateCompleteParts(
        _ parts: [HanlinChatStructuredPart], catalogs: HanlinA2UICatalogConfiguration
    ) throws {
        try HanlinA2UICompleteBatchValidator.validate(parts, catalogs: catalogs)
    }
}
#endif
