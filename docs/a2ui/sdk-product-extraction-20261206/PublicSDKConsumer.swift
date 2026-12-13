import Foundation
import A2UICore
import HanlinA2UI
import HanlinA2UIAgentPresentation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts

// External SDK compiler witness: deliberately no app import, @testable or app feature flag.
@MainActor
func verifyPublicSDKBoundary(
    session: HanlinAgentSession, identity: HanlinHostSession,
    event: HanlinAgentEvent, completion: HanlinAgentRunCompletion,
    rendererEvent: RendererToAgentMessage,
    record: HanlinConversationRecord, catalogs: HanlinA2UICatalogConfiguration,
    key: HanlinA2UIResultKey, runID: UUID, messageID: UUID,
    part: HanlinChatStructuredPart
) throws {
    let consumer = HanlinA2UIPresentationConsumer(session: session) { _, _ in }
    let history = HanlinA2UIPresentationConsumer(readOnly: identity)
    try consumer.bindCatalogs(catalogs, forRun: runID)
    try history.bindUnavailableCatalogsForReplay(runID: runID)
    let _: HanlinHostSession = consumer.identity
    let _: HanlinChatContentProjectionSource? = consumer.source
    _ = try consumer.receive(event)
    consumer.completed(completion)
    _ = consumer.producerStreamDrained(runID: runID)
    try history.replay(record, runID: runID, messageID: messageID)
    _ = consumer.isCurrent(key)
    _ = consumer.hasRenderableModelPart(runID: runID, part: part)
    _ = consumer.discard(key)
    consumer.invalidate(identity)
    let validate: @MainActor @Sendable ([HanlinChatStructuredPart]) throws -> Void =
        HanlinA2UIPresentationConsumer.validateCompleteParts
    try validate([part])
    try HanlinA2UIPresentationConsumer.validateCompleteParts([part], catalogs: catalogs)

    let adapter = HanlinA2UIAgentPresentationAdapter(session: session) { _, _ in }
    let _: HanlinA2UIResultStore = adapter.store
    let _: HanlinA2UIAgentPresentationAdapter.AdmissionError = .foreignSession
    adapter.receive(rendererEvent, for: key)
    let _: HanlinA2UICompleteBatchValidator.Failure = .invalidFrame
    try HanlinA2UICompleteBatchValidator.validate([part], catalogs: catalogs)
}
