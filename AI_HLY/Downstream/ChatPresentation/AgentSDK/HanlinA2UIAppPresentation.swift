#if HANLIN_A2UI_POC
import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import Observation
import SwiftUI
import A2UICore
import HanlinA2UI
import HanlinPresentationKit
import HanlinRichUI

/// Resolves only the host-installed, explicitly selected immutable profile. The model
/// cannot provide a catalog list, and replay passes the original saved run profile.
@MainActor
struct HanlinA2UIAppCatalogSelection {
    enum Failure: Error, Equatable { case profileUnavailable, missingHost }
    let reference: PresentationReference?
    let configuration: HanlinA2UICatalogConfiguration
    let capabilityBytes: Data
    let instructions: String

    static func resolve(profile: HanlinAgentProfile?, session: HanlinHostSession?) throws -> Self {
        let reference: PresentationReference?
        switch (profile?.presentationProfileID, profile?.presentationProfileVersion) {
        case (nil, nil): reference = nil
        case let (id?, version?): reference = .init(id, version: version)
        default: throw Failure.profileUnavailable
        }
        let configuration: HanlinA2UICatalogConfiguration
        if let reference {
            guard let session else { throw Failure.missingHost }
            let host = try OpenUICatalogs.host(appID: session.context.namespace.app, motion: true, motionV2: true)
            _ = try ProfileResolver.resolve(host: host, conversationID: session.conversationID,
                assignment: .init(conversationID: session.conversationID, profile: reference))
            switch reference {
            case OpenUICatalogs.nativeRichProfileReference,
                 OpenUICatalogs.motionProfileReference, OpenUICatalogs.motionV2ProfileReference:
                configuration = try .init(extensions: [
                    HanlinRichCatalog.makeExtension(), HanlinChartCatalog.makeExtension()
                ])
            case OpenUICatalogs.nativeRichMapsProfileReference:
                configuration = try .init(extensions: [
                    HanlinRichCatalog.makeExtension(), HanlinChartCatalog.makeExtension(),
                    HanlinMapCatalog.makeExtension()
                ])
            case PresentationReference("hanlin.standard", version: 1),
                 PresentationReference("hanlin.research", version: 1):
                configuration = .standard
            default: throw Failure.profileUnavailable
            }
        } else {
            // Old records and unassigned profiles keep their original Basic/Media meaning.
            configuration = .standard
        }
        let bytes = try configuration.rendererCapabilitiesJSON(includeInlineCatalogs: true)
        var instructions = HanlinMediaCatalog.modelGuidance
        if reference == OpenUICatalogs.nativeRichProfileReference
            || reference == OpenUICatalogs.nativeRichMapsProfileReference
            || reference == OpenUICatalogs.motionProfileReference
            || reference == OpenUICatalogs.motionV2ProfileReference {
            instructions += "\n\n" + HanlinRichCatalog.modelGuidance + "\n\n" + HanlinChartCatalog.modelGuidance
        }
        if reference == OpenUICatalogs.nativeRichMapsProfileReference {
            instructions += "\n\n" + HanlinMapCatalog.modelGuidance
        }
        if reference == OpenUICatalogs.motionProfileReference || reference == OpenUICatalogs.motionV2ProfileReference {
            // Motion names belong to OpenUI. A2UI advertises only installed original builders.
            instructions += "\n\nMotion components use the OpenUI catalog. For A2UI messages use only the installed schemas serialized below."
        }
        instructions += "\n\nThe following original renderer capabilities are the complete host-approved A2UI configuration for this run. Use only these exact catalog IDs and schemas.\n"
            + String(decoding: bytes, as: UTF8.self)
        return Self(reference: reference, configuration: configuration,
                    capabilityBytes: bytes, instructions: instructions)
    }
}

/// Strongly retained by the existing ChatView; the SDK owner holds only its weak protocol seam.
/// All mutations occur in owner callbacks or explicit UI lifecycle, never in View.body.
@MainActor @Observable
final class HanlinA2UIAppPresentation: HanlinAppAgentPresentationConsumer, HanlinA2UIResultEventSink {
    struct PendingAction {
        let request: HanlinHostInteractionRequest
        let key: HanlinA2UIResultKey
        let binding: HanlinAppAgentRowBinding
    }
    enum BindingError: Error, Equatable { case mismatch, ambiguous, resourceLimit, preparationConflict }
    private struct Row: Hashable { let rowID: UUID; let uiRunID: UUID }
    private struct BoundRow {
        let binding: HanlinAppAgentRowBinding
        let profile: HanlinAgentProfile?
        /// Nil is an explicitly unavailable saved configuration, never a standard fallback.
        let selection: HanlinA2UIAppCatalogSelection?
    }
    private struct Preparation {
        let session: HanlinHostSession
        let reference: HanlinAppAgentRowReference
        let profile: HanlinAgentProfile?
        let selection: HanlinA2UIAppCatalogSelection
    }

    private var live: HanlinA2UIAgentPresentationAdapter?
    private var voiceSourceInvalidated = false
    private var history: HanlinA2UIAgentPresentationAdapter?
    private var rows: [Row: BoundRow] = [:]
    @ObservationIgnored private var preparation: Preparation?
    private var historicalRows: Set<Row> = []
    private(set) var pendingAction: PendingAction?
    @ObservationIgnored private weak var session: HanlinAgentSession?
    private var toolStore = HanlinA2UIResultStore()
    private var toolKeys: [UUID: HanlinA2UIResultKey] = [:]
    private var toolRoutes: [HanlinA2UIResultKey: HanlinHostInteractionOrigin] = [:]
    private var toolReceipts: [String: HanlinHostResultEvent] = [:]
    private(set) var toolSource: HanlinA2UIResultProjectionSource?
    @ObservationIgnored private var synchronizedToolStatus: [UUID: AgentActivityStatus] = [:]
    @ObservationIgnored private var latestVisibleModelOutput: (runID: UUID, messageID: UUID, partID: UUID, sequence: UInt64)?

    var modelInstructions: String? {
        guard let preparation, preparation.session == session?.identity else { return HanlinMediaCatalog.modelGuidance }
        return preparation.selection.instructions
    }

    func preparePresentation(session original: HanlinHostSession,
                             reference: HanlinAppAgentRowReference,
                             profile: HanlinAgentProfile?) throws {
        guard session?.identity == original, live?.identity == original,
              reference.messageID == reference.rowID else { throw BindingError.mismatch }
        if let preparation {
            guard preparation.session == original, preparation.reference == reference,
                  preparation.profile == profile else { throw BindingError.preparationConflict }
            return
        }
        let selection = try HanlinA2UIAppCatalogSelection.resolve(profile: profile, session: original)
        preparation = .init(session: original, reference: reference, profile: profile, selection: selection)
    }

    func discardPreparedPresentation(session original: HanlinHostSession,
                                     reference: HanlinAppAgentRowReference) {
        guard preparation?.session == original, preparation?.reference == reference else { return }
        preparation = nil
    }

    func hostResult(_ result: HanlinHostResultEvent) {
        guard result.call.session == session?.identity, toolReceipts.count < 256 else { return }
        toolReceipts[result.call.runID.uuidString + ":" + result.call.providerCallID] = result
    }

    /// Original transcript payloads supply result/call identity. The Host receipt supplies live
    /// authority. Historical payloads are rendered read-only and never manufacture a receipt.
    func synchronizeTools(_ run: AgentRun, isLive: Bool) {
        var registeredResult = false
        var awaitsLiveReceipt = false
        for item in run.transcriptItems where item.kind == .userVisibleToolResult {
            guard toolKeys[item.id] == nil, toolKeys.count < 128,
                  let callID = item.callID,
                  let payload = item.embeddedResultPayload, payload.isOfficialA2UIResult else { continue }
            let row = rows.values.first { $0.binding.reference.uiRunID == run.id }
            let binding = row?.binding
            let receipt = binding.flatMap { toolReceipts[$0.canonicalRunID.uuidString + ":" + callID] }
            if isLive && receipt == nil {
                awaitsLiveReceipt = true
                continue
            }
            let catalogs: HanlinA2UICatalogConfiguration
            if let row {
                // An unavailable saved profile remains in the existing unavailable-result
                // presentation. It cannot register a standard processor or restore actions.
                guard let selection = row.selection else { continue }
                catalogs = selection.configuration
            } else {
                // Legacy UI-only history has no canonical profile snapshot.
                guard !isLive else { continue }
                catalogs = .standard
            }
            guard let frames = payload.officialA2UIMessages(catalogs: catalogs),
                  let projection = toolStore.register(runID: run.id, resultID: item.id, callID: callID,
                presentation: isLive ? .live : .history, catalogs: catalogs, sink: self) else { continue }
            let key = projection.key
            var admitted = true
            for (sequence, frame) in frames.enumerated() {
                if case .failure = toolStore.receive(String(decoding: frame, as: UTF8.self), sequence: UInt64(sequence), for: key) {
                    admitted = false; break
                }
            }
            toolKeys[item.id] = key
            registeredResult = true
            if admitted, isLive, let receipt, let binding, let session,
               let origin = try? session.admitHostResultInteraction(receipt, messageID: binding.reference.messageID) {
                toolRoutes[key] = origin
            } else { toolStore.seal(key) }
        }
        if synchronizedToolStatus[run.id] != run.status || registeredResult {
            // The original durable Host receipt may arrive after the UI marks the
            // run completed. Do not permanently close registration before that
            // authentic receipt; failed/cancelled runs still seal immediately.
            if run.status == .completed && !awaitsLiveReceipt { toolStore.finishRun(run.id) }
            if run.status == .cancelled || run.status == .failed { toolStore.sealRun(run.id) }
            synchronizedToolStatus[run.id] = run.status
        }
        // This source is a stable lookup into the observable store. Its identity
        // changes only when registrations change, never for an answer token.
        // The admission loop still checks late real receipts on every event.
        if registeredResult {
            toolSource = HanlinA2UIResultProjectionSource(store: toolStore, keys: Array(toolKeys.values))
        }
    }

    func receive(_ event: RendererToAgentMessage, for key: HanlinA2UIResultKey) {
        guard let origin = toolRoutes[key], origin.session == session?.identity,
              toolStore.projection(for: key)?.isReadOnly == false,
              toolStore.projection(for: key)?.isReceivingFinished == true,
              case .action(let action) = event else { return }
        do {
            let bytes = try JSONEncoder().encode(action)
            guard bytes.count <= HanlinA2UIIngress.maximumMessageBytes else { return }
            enqueue(.init(origin: origin, actionID: action.name,
                arguments: try HanlinJSONValue.decodeCanonicalJSON(bytes)), key: key)
        } catch { return }
    }

    func installed(session: HanlinAgentSession) {
        guard self.session !== session else { return }
        if let previous = live?.identity,
           previous.conversationID != session.identity.conversationID || previous.context.namespace != session.identity.context.namespace {
            if let history { history.invalidate(history.identity) }
            history = nil; rows = [:]; historicalRows = []
            toolStore.discardAll(); toolStore = HanlinA2UIResultStore()
            toolKeys = [:]; toolRoutes = [:]; toolReceipts = [:]; toolSource = nil
            synchronizedToolStatus = [:]
        }
        if let live { live.invalidate(live.identity) }
        pendingAction = nil
        preparation = nil
        self.session = session
        voiceSourceInvalidated = false
        live = HanlinA2UIAgentPresentationAdapter(session: session) { [weak self] request, key in
            self?.enqueue(request, key: key)
        }
    }

    func validateCompleteParts(_ parts: [HanlinChatStructuredPart]) throws {
        try HanlinA2UICompleteBatchValidator.validate(parts, catalogs: preparation?.selection.configuration ?? .standard)
    }

    func receive(_ event: HanlinAgentEvent, binding: HanlinAppAgentRowBinding) throws {
        latestVisibleModelOutput = nil
        guard binding.session == event.session, binding.canonicalRunID == event.runID,
              binding.reference.messageID == binding.reference.rowID,
              session?.identity == binding.session, live?.identity == binding.session else { throw BindingError.mismatch }
        if case .structuredPart(let part) = event.event {
            guard part.messageID == binding.reference.messageID else { throw BindingError.mismatch }
        }
        let row = Row(rowID: binding.reference.rowID, uiRunID: binding.reference.uiRunID)
        if let previous = rows[row], previous.binding != binding { throw BindingError.ambiguous }
        guard !rows.values.contains(where: {
            $0.binding.canonicalRunID == binding.canonicalRunID && $0.binding != binding
        }) else { throw BindingError.ambiguous }
        guard rows[row] != nil || rows.count < 256 else { throw BindingError.resourceLimit }
        if rows[row] == nil {
            let selected: HanlinA2UIAppCatalogSelection
            let profile: HanlinAgentProfile?
            if let preparation {
                guard preparation.session == binding.session, preparation.reference == binding.reference else {
                    throw BindingError.mismatch
                }
                selected = preparation.selection
                profile = preparation.profile
            } else {
                // Compatibility for an original owner that does not yet call preparation.
                selected = try HanlinA2UIAppCatalogSelection.resolve(profile: nil, session: binding.session)
                profile = nil
            }
            try live?.bindCatalogs(selected.configuration, forRun: binding.canonicalRunID)
            rows[row] = BoundRow(binding: binding, profile: profile, selection: selected)
        }
        let admitted = try live?.receive(event) == true
        if admitted, case .structuredPart(let part) = event.event,
           live?.hasRenderableModelPart(runID: event.runID, part: part) == true {
            latestVisibleModelOutput = (event.runID, part.messageID, part.partID, part.sequence)
        }
    }

    func hasVisibleModelOutput(_ event: HanlinAgentEvent) -> Bool {
        guard event.session == session?.identity, case .structuredPart(let part) = event.event,
              let receipt = latestVisibleModelOutput,
              receipt.runID == event.runID, receipt.messageID == part.messageID,
              receipt.partID == part.partID, receipt.sequence == part.sequence else { return false }
        return live?.hasRenderableModelPart(runID: event.runID, part: part) == true
    }

    func completed(_ completion: HanlinAgentRunCompletion) {
        guard live?.identity == completion.session else { return }
        live?.completed(completion)
        switch completion.outcome {
        case .completed: break
        case .cancelled, .failed: clearPreparation(forRun: completion.runID)
        }
    }

    func invalidated(_ original: HanlinHostSession) {
        guard live?.identity == original else { return }
        voiceSourceInvalidated = true
        pendingAction = nil
        if preparation?.session == original { preparation = nil }
        for (key, origin) in toolRoutes where origin.session == original {
            toolStore.seal(key)
            session?.revokeInteraction(origin)
        }
        toolRoutes = toolRoutes.filter { $0.value.session != original }
        live?.invalidate(original)
    }

    func producerStreamDrained(runID: UUID) {
        _ = live?.producerStreamDrained(runID: runID)
        clearPreparation(forRun: runID)
    }

    private func clearPreparation(forRun runID: UUID) {
        guard let preparation, rows.values.contains(where: {
            $0.binding.canonicalRunID == runID && $0.binding.session == preparation.session
                && $0.binding.reference == preparation.reference
        }) else { return }
        self.preparation = nil
    }

    func replay(_ record: HanlinConversationRecord, bindings: [HanlinAppAgentRowBinding]) throws {
        try record.validate()
        var restored: [Row: BoundRow] = [:]
        var combined = rows
        for binding in bindings {
            guard binding.session.conversationID == record.conversationID,
                  binding.session.context.namespace == record.namespace,
                  binding.reference.messageID == binding.reference.rowID else { throw BindingError.mismatch }
            let row = Row(rowID: binding.reference.rowID, uiRunID: binding.reference.uiRunID)
            let profile = record.agentProfileSnapshots?[binding.canonicalRunID]
            if let previous = restored[row],
               previous.binding != binding || previous.profile != profile { throw BindingError.ambiguous }
            if let previous = combined[row],
               previous.binding != binding || previous.profile != profile { throw BindingError.ambiguous }
            guard !combined.values.contains(where: {
                $0.binding.canonicalRunID == binding.canonicalRunID && $0.binding != binding
            }) else { throw BindingError.ambiguous }
            let selected = try? HanlinA2UIAppCatalogSelection.resolve(profile: profile, session: binding.session)
            let bound = BoundRow(binding: binding, profile: profile, selection: selected)
            restored[row] = bound
            combined[row] = bound
        }
        guard combined.count <= 256 else { throw BindingError.resourceLimit }
        // A separate bounded reader leaves the live adapter's run budget available for new
        // turns. Older history retains the existing Markdown fallback and canonical storage.
        let recent = Array(bindings.suffix(HanlinA2UIContentLimits.maximumRuns))
        let reader = recent.last.map { HanlinA2UIAgentPresentationAdapter(readOnly: $0.session) }
        var committed = false
        defer { if !committed, let reader { reader.invalidate(reader.identity) } }
        var visible: Set<Row> = []
        var boundRuns: Set<UUID> = []
        for binding in recent {
            let row = Row(rowID: binding.reference.rowID, uiRunID: binding.reference.uiRunID)
            if boundRuns.insert(binding.canonicalRunID).inserted {
                if let selected = restored[row]?.selection {
                    try reader?.bindCatalogs(selected.configuration, forRun: binding.canonicalRunID)
                } else {
                    try reader?.bindUnavailableCatalogsForReplay(runID: binding.canonicalRunID)
                }
            }
            try reader?.replay(record, runID: binding.canonicalRunID, messageID: binding.reference.messageID)
            visible.insert(Row(rowID: binding.reference.rowID, uiRunID: binding.reference.uiRunID))
        }
        if let history { history.invalidate(history.identity) }
        history = reader
        historicalRows = visible
        rows = combined
        committed = true
    }

    /// Only the active registered model projection can supply voice text.
    /// Its plainText joins markdown parts and omits surfaces and unavailable parts.
    func liveVoiceText(uiRunID: UUID, rowID: UUID) -> String? {
        guard !voiceSourceInvalidated,
              let binding = rows[Row(rowID: rowID, uiRunID: uiRunID)]?.binding,
              let live, live.identity == binding.session, session?.identity == binding.session else { return nil }
        return live.source?.registeredProjection(runID: binding.canonicalRunID,
                                                 messageID: binding.reference.messageID)?.plainText
    }

    func projection(uiRunID: UUID?, rowID: UUID, text: String) -> HanlinChatContentProjection? {
        guard let uiRunID, let binding = rows[Row(rowID: rowID, uiRunID: uiRunID)]?.binding else { return nil }
        if live?.identity == binding.session,
           let result = live?.source?.projection(runID: binding.canonicalRunID,
                                                messageID: binding.reference.messageID, text: text) { return result }
        guard historicalRows.contains(Row(rowID: rowID, uiRunID: uiRunID)) else { return nil }
        return history?.source?.projection(runID: binding.canonicalRunID, messageID: binding.reference.messageID, text: text)
    }

    func hasStructuredContent(uiRunID: UUID, rowID: UUID, text: String) -> Bool {
        projection(uiRunID: uiRunID, rowID: rowID, text: text)?.parts.contains {
            switch $0.content { case .surface, .unavailable: true; case .markdown: false }
        } == true
    }

    /// Select the existing original row for the APIManager's text fallback. This is an
    /// immutable identity lookup; it neither reconstructs nor produces that fallback text.
    func hasCanonicalParts(uiRunID: UUID, rowID: UUID) -> Bool {
        let row = Row(rowID: rowID, uiRunID: uiRunID)
        guard let binding = rows[row]?.binding else { return false }
        if live?.identity == binding.session,
           live?.source?.registeredProjection(runID: binding.canonicalRunID, messageID: binding.reference.messageID) != nil { return true }
        return historicalRows.contains(row)
            && history?.source?.registeredProjection(runID: binding.canonicalRunID, messageID: binding.reference.messageID) != nil
    }

    func isCurrent(_ action: PendingAction) -> Bool {
        let binding = action.binding
        if case .tool = action.key.origin {
            return rows[Row(rowID: binding.reference.rowID, uiRunID: binding.reference.uiRunID)]?.binding == binding
                && session?.identity == binding.session && toolRoutes[action.key] == action.request.origin
                && action.key.runID == binding.reference.uiRunID
                && toolStore.projection(for: action.key)?.isReadOnly == false
                && toolStore.projection(for: action.key)?.isReceivingFinished == true
        }
        return rows[Row(rowID: binding.reference.rowID, uiRunID: binding.reference.uiRunID)]?.binding == binding
            && session?.identity == binding.session && action.request.origin.session == binding.session
            && action.request.origin.runID == binding.canonicalRunID
            && action.request.origin.messageID == binding.reference.messageID
            && action.key.runID == binding.canonicalRunID
            && action.key.origin == .model(messageID: binding.reference.messageID)
            && action.key.resultID == action.request.origin.partID
            && live?.store.projection(for: action.key)?.isReceivingFinished == true
            && live?.isCurrent(action.key) == true
    }

    func takePendingAction() -> PendingAction? {
        guard let action = pendingAction else { return nil }
        pendingAction = nil
        return isCurrent(action) ? action : nil
    }

    func discard(_ action: PendingAction) {
        guard isCurrent(action) else { return }
        if case .tool = action.key.origin {
            _ = toolStore.discard(action.key)
            toolRoutes.removeValue(forKey: action.key)
            session?.revokeInteraction(action.request.origin)
        } else { _ = live?.discard(action.key) }
        if pendingAction?.key == action.key { pendingAction = nil }
    }

    private func enqueue(_ request: HanlinHostInteractionRequest, key: HanlinA2UIResultKey) {
        guard pendingAction == nil,
              let binding = rows.values.first(where: {
                  $0.binding.session == request.origin.session && $0.binding.canonicalRunID == request.origin.runID
                      && $0.binding.reference.messageID == request.origin.messageID
              })?.binding else { return }
        let action = PendingAction(request: request, key: key, binding: binding)
        guard isCurrent(action) else { return }
        pendingAction = action
    }
}

extension EnvironmentValues {
    @Entry var hanlinA2UIAppPresentation: HanlinA2UIAppPresentation? = nil
}
#endif
