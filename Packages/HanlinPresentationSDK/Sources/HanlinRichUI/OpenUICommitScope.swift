#if canImport(SwiftUI) && canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
import Foundation
import Observation
import HanlinPresentationKit
import HanlinLocalization

package enum OpenUICommitError: Error, LocalizedError {
    case notReady, closed, replaced, changedDuringCommit, actionInProgress, alreadyCommitting, timedOut
    case invalidState(String)
    package var errorDescription: String? {
        switch self {
        case .notReady: String(localized: HanlinLocalization.resource("The content is still loading. Your edits have been kept. Try saving again.", table: "RichDocumentLocalizable"))
        case .closed: String(localized: HanlinLocalization.resource("The content was closed before its edits could be saved.", table: "RichDocumentLocalizable"))
        case .replaced: String(localized: HanlinLocalization.resource("The content changed while it was being saved. Review it and save again.", table: "RichDocumentLocalizable"))
        case .changedDuringCommit: String(localized: HanlinLocalization.resource("More content was edited while saving. Your edits have been kept. Save again.", table: "RichDocumentLocalizable"))
        case .actionInProgress: String(localized: HanlinLocalization.resource("An action is still running. Wait for it to finish before saving.", table: "RichDocumentLocalizable"))
        case .alreadyCommitting: String(localized: HanlinLocalization.resource("The content is already being saved.", table: "RichDocumentLocalizable"))
        case .timedOut: String(localized: HanlinLocalization.resource("The content did not confirm its edits. Your draft is still open. Try saving again.", table: "RichDocumentLocalizable"))
        case .invalidState(let reason): reason
        }
    }
}

package struct OpenUICommitPart: Hashable {
    package let identity: PresentationMessageIdentity
    package let partID: String
    package init(identity: PresentationMessageIdentity, partID: String) {
        self.identity = identity; self.partID = partID
    }
}

@MainActor
package protocol OpenUICommitParticipant: AnyObject {
    var commitID: UUID { get }
    var commitPart: OpenUICommitPart? { get }
    var commitGeneration: Int { get }
    var hasPendingInput: Bool { get }
    var hostActionCount: Int { get }
    var isReadyForCommit: Bool { get }
    var commitReadinessError: String? { get }
    func commitPendingInput(until deadline: ContinuousClock.Instant) async throws
    func discardPendingInput()
}

#if DEBUG
/// Read-only scalar observations for the original native component tests.
/// These values contain no program, document state, asset or participant owner.
struct OpenUIInputDiagnosticSnapshot: Codable, Sendable {
    let commitID: UUID
    let partID: String?
    let commitGeneration: Int
    let hasPendingInput: Bool
    let hostActionCount: Int
    let isReadyForCommit: Bool
    let commitReadinessError: String?
    let latestEditSequence: Int?
    let acknowledgedEditSequence: Int?
    let rendererGeneration: Int?
    let runtimeError: String?
    let runtimeIsReady: Bool?
    let hasDocumentFailure: Bool?

    @MainActor init(_ participant: any OpenUICommitParticipant) {
        commitID = participant.commitID
        partID = participant.commitPart?.partID
        commitGeneration = participant.commitGeneration
        hasPendingInput = participant.hasPendingInput
        hostActionCount = participant.hostActionCount
        isReadyForCommit = participant.isReadyForCommit
        commitReadinessError = participant.commitReadinessError
        let runtime = participant as? OpenUIBridgeModel
        latestEditSequence = runtime?.nativeInput.latestEditSequence
        acknowledgedEditSequence = runtime?.nativeInput.acknowledgedEditSequence
        rendererGeneration = runtime?.rendererGeneration?.generation
        runtimeError = runtime?.error
        runtimeIsReady = runtime?.isReady
        hasDocumentFailure = runtime?.hasDocumentFailure
    }
}

struct OpenUIRuntimeDiagnosticSnapshot: Codable, Sendable {
    let input: OpenUIInputDiagnosticSnapshot
    let coordinatorReady: Bool
    let coordinatorInvalidated: Bool
    let hasCurrentNavigation: Bool
    let awaitingDocumentReady: Bool
    let updateSequence: Int
    let target: String
    let policy: String
    let mediaPolicy: String
}

/// The existing WK delegate returns a value immediately; no runtime reference
/// or control capability is exposed to a diagnostic caller.
@MainActor
protocol OpenUIRuntimeDiagnosticProviding: AnyObject {
    var openUIRuntimeDiagnosticSnapshot: OpenUIRuntimeDiagnosticSnapshot { get }
}
#endif

/// Transport coordination for the original mounted interpreters. It never
/// derives field values, creates a snapshot, or performs a host action.
@MainActor @Observable
public final class OpenUICommitScope {
    private final class Entry {
        weak var participant: (any OpenUICommitParticipant)?
        init(_ participant: any OpenUICommitParticipant) { self.participant = participant }
    }
    @ObservationIgnored private var entries: [UUID: Entry] = [:]
    @ObservationIgnored private var membershipRevision: UInt64 = 0
    @ObservationIgnored private var detachedPendingParts: Set<OpenUICommitPart> = []
    @ObservationIgnored private var hasUnscopedDetachedInput = false
    @MainActor private struct ReadySnapshot {
        let participants: [any OpenUICommitParticipant]
        let membership: UInt64
        let generations: [UUID: Int]
    }
    private struct ReadinessRequest {
        let id: UUID
        let expectedParts: Set<OpenUICommitPart>
        let validate: @MainActor () throws -> Void
        let continuation: CheckedContinuation<ReadySnapshot, any Error>
        let timeout: Task<Void, Never>
    }
    @ObservationIgnored private var readiness: ReadinessRequest?
    public private(set) var hasPendingChanges = false
    public private(set) var isCommitting = false

    public init() {}

    #if DEBUG
    /// Samples weak members synchronously without refreshing, committing,
    /// retaining participants in the result, or changing any original guard.
    func inputDiagnosticSnapshot() -> [OpenUIInputDiagnosticSnapshot] {
        entries.keys.sorted { $0.uuidString < $1.uuidString }.compactMap { id in
            entries[id]?.participant.map { OpenUIInputDiagnosticSnapshot($0) }
        }
    }
    #endif

    /// Waits for the original mounted OpenUI parts and their current input ACKs.
    /// Pass the exact parts displayed with this scope and the same state owner.
    /// Markdown parts have no input participant. Identity and part IDs are never
    /// derived from the current page, tool name or a replacement conversation.
    ///
    /// An explicit Save/Done action first completes native marked text, then
    /// calls this method, then persists its existing state only after success.
    /// As with the original document controller, never call it from `perform`:
    /// a Host action cannot wait for its own bridge acknowledgement.
    ///
    /// `validate` must recheck the actual mount/profile/owner. The original scope
    /// invokes it before freezing readiness and before/after acknowledgements.
    /// A failure leaves the original state and pending input available to the host;
    /// it does not authorize persistence, discard, reload or action replay.
    public func commitPendingChanges(for parts: [MessageRichPart],
        validating validate: @escaping @MainActor () throws -> Void) async throws {
        let expected = Set(parts.compactMap { part -> OpenUICommitPart? in
            guard case .openUI = part.payload else { return nil }
            return .init(identity: part.identity, partID: part.id)
        })
        try await commitPendingChanges(expectedParts: expected, validating: validate)
    }

    package var registeredParts: Set<OpenUICommitPart> {
        Set(entries.values.compactMap { $0.participant?.commitPart })
    }
    package var hasHostActions: Bool { entries.values.contains { ($0.participant?.hostActionCount ?? 0) > 0 } }

    package func attach(_ participant: any OpenUICommitParticipant) {
        if let current = entries[participant.commitID]?.participant, current === participant { return }
        entries[participant.commitID] = Entry(participant)
        membershipRevision &+= 1
        refresh()
    }

    package func detach(_ participant: any OpenUICommitParticipant) {
        invalidatePendingReadiness(OpenUICommitError.closed)
        if participant.hasPendingInput {
            if let part = participant.commitPart { detachedPendingParts.insert(part) }
            else { hasUnscopedDetachedInput = true }
        }
        if entries.removeValue(forKey: participant.commitID) != nil { membershipRevision &+= 1 }
        refresh()
    }

    package func discardDetachedChanges(for identity: PresentationMessageIdentity) {
        invalidatePendingReadiness(OpenUICommitError.replaced)
        detachedPendingParts = detachedPendingParts.filter { $0.identity != identity }
        for participant in entries.values.compactMap(\.participant) where participant.commitPart?.identity == identity {
            participant.discardPendingInput()
        }
        refresh()
    }

    package func refresh() {
        hasPendingChanges = hasUnscopedDetachedInput || !detachedPendingParts.isEmpty
            || entries.values.contains { $0.participant?.hasPendingInput == true }
        checkReadiness()
    }

    /// A first mount may still be registering its original interpreters. Wait
    /// for their readiness events, then freeze membership and generations. The
    /// same deadline bounds registration, loading and every acknowledgement.
    package func commitPendingChanges(expectedParts: Set<OpenUICommitPart> = [],
        until deadline: ContinuousClock.Instant = ContinuousClock().now.advanced(by: .seconds(15)),
        validating validate: @escaping @MainActor () throws -> Void = {}) async throws {
        guard !isCommitting else { throw OpenUICommitError.alreadyCommitting }
        guard detachedPendingParts.isEmpty, !hasUnscopedDetachedInput else { throw OpenUICommitError.closed }
        // In particular, do not wait on the JS action whose perform callback is
        // asking to commit: that would form a native/JS acknowledgement cycle.
        guard !hasHostActions else { throw OpenUICommitError.actionInProgress }
        isCommitting = true
        defer { isCommitting = false; refresh() }
        let snapshot = try await waitUntilReady(expectedParts: expectedParts, until: deadline, validating: validate)
        try Task.checkCancellation()
        try validate()
        try validateSnapshot(snapshot)
        for participant in snapshot.participants {
            try Task.checkCancellation()
            guard ContinuousClock().now < deadline else { throw OpenUICommitError.timedOut }
            try validate()
            try validateSnapshot(snapshot)
            try await participant.commitPendingInput(until: deadline)
            guard ContinuousClock().now < deadline else { throw OpenUICommitError.timedOut }
        }
        try Task.checkCancellation()
        try validate()
        try validateSnapshot(snapshot)
        guard snapshot.participants.allSatisfy({ !$0.hasPendingInput }) else { throw OpenUICommitError.changedDuringCommit }
    }

    package func invalidatePendingReadiness(_ error: any Error) {
        guard let request = readiness else { return }
        finishReadiness(request.id, .failure(error))
    }

    private func validateSnapshot(_ snapshot: ReadySnapshot) throws {
        guard snapshot.membership == membershipRevision,
              snapshot.participants.allSatisfy({ snapshot.generations[$0.commitID] == $0.commitGeneration })
        else { throw OpenUICommitError.replaced }
        guard !hasHostActions else { throw OpenUICommitError.actionInProgress }
        for participant in snapshot.participants where !participant.isReadyForCommit {
            if let error = participant.commitReadinessError { throw OpenUICommitError.invalidState(error) }
            throw OpenUICommitError.notReady
        }
    }

    private func ready(expectedParts: Set<OpenUICommitPart>,
                       validating validate: @MainActor () throws -> Void) throws -> ReadySnapshot? {
        try validate()
        guard detachedPendingParts.isEmpty, !hasUnscopedDetachedInput else { throw OpenUICommitError.closed }
        guard !hasHostActions else { throw OpenUICommitError.actionInProgress }
        let participants = entries.values.compactMap(\.participant)
        for participant in participants where !participant.isReadyForCommit {
            if let error = participant.commitReadinessError { throw OpenUICommitError.invalidState(error) }
        }
        guard expectedParts.isSubset(of: registeredParts), participants.allSatisfy(\.isReadyForCommit) else { return nil }
        return .init(participants: participants, membership: membershipRevision,
            generations: Dictionary(uniqueKeysWithValues: participants.map { ($0.commitID, $0.commitGeneration) }))
    }

    private func waitUntilReady(expectedParts: Set<OpenUICommitPart>, until deadline: ContinuousClock.Instant,
        validating validate: @escaping @MainActor () throws -> Void) async throws -> ReadySnapshot {
        try Task.checkCancellation()
        guard ContinuousClock().now < deadline else { throw OpenUICommitError.timedOut }
        if let snapshot = try ready(expectedParts: expectedParts, validating: validate) { return snapshot }
        let id = UUID()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<ReadySnapshot, any Error>) in
                let timeout = Task { @MainActor [weak self] in
                    do { try await ContinuousClock().sleep(until: deadline) }
                    catch { return }
                    self?.finishReadiness(id, .failure(OpenUICommitError.timedOut))
                }
                readiness = .init(id: id, expectedParts: expectedParts, validate: validate,
                    continuation: continuation, timeout: timeout)
                checkReadiness()
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.finishReadiness(id, .failure(CancellationError())) }
        }
    }

    private func checkReadiness() {
        guard let request = readiness else { return }
        do {
            if let snapshot = try ready(expectedParts: request.expectedParts, validating: request.validate) {
                finishReadiness(request.id, .success(snapshot))
            }
        } catch { finishReadiness(request.id, .failure(error)) }
    }

    private func finishReadiness(_ id: UUID, _ result: Result<ReadySnapshot, any Error>) {
        guard let request = readiness, request.id == id else { return }
        readiness = nil
        request.timeout.cancel()
        request.continuation.resume(with: result)
    }
}
#endif
