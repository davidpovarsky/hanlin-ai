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
    func commitPendingInput() async throws
    func discardPendingInput()
}

/// Transport coordination for the original mounted interpreters. It never
/// derives field values, creates a snapshot, or performs a host action.
@MainActor @Observable
package final class OpenUICommitScope {
    private final class Entry {
        weak var participant: (any OpenUICommitParticipant)?
        init(_ participant: any OpenUICommitParticipant) { self.participant = participant }
    }
    @ObservationIgnored private var entries: [UUID: Entry] = [:]
    @ObservationIgnored private var membershipRevision: UInt64 = 0
    @ObservationIgnored private var detachedPendingParts: Set<OpenUICommitPart> = []
    @ObservationIgnored private var hasUnscopedDetachedInput = false
    package private(set) var hasPendingChanges = false
    package private(set) var isCommitting = false

    package init() {}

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
        if participant.hasPendingInput {
            if let part = participant.commitPart { detachedPendingParts.insert(part) }
            else { hasUnscopedDetachedInput = true }
        }
        if entries.removeValue(forKey: participant.commitID) != nil { membershipRevision &+= 1 }
        refresh()
    }

    package func discardDetachedChanges(for identity: PresentationMessageIdentity) {
        detachedPendingParts = detachedPendingParts.filter { $0.identity != identity }
        for participant in entries.values.compactMap(\.participant) where participant.commitPart?.identity == identity {
            participant.discardPendingInput()
        }
        refresh()
    }

    package func refresh() {
        hasPendingChanges = hasUnscopedDetachedInput || !detachedPendingParts.isEmpty
            || entries.values.contains { $0.participant?.hasPendingInput == true }
    }

    package func commitPendingChanges() async throws {
        guard !isCommitting else { throw OpenUICommitError.alreadyCommitting }
        guard detachedPendingParts.isEmpty, !hasUnscopedDetachedInput else { throw OpenUICommitError.closed }
        let participants = entries.values.compactMap(\.participant)
        // In particular, do not wait on the JS action whose perform callback is
        // asking to commit: that would form a native/JS acknowledgement cycle.
        guard participants.allSatisfy({ $0.hostActionCount == 0 }) else { throw OpenUICommitError.actionInProgress }
        let membership = membershipRevision
        let generations = Dictionary(uniqueKeysWithValues: participants.map { ($0.commitID, $0.commitGeneration) })
        isCommitting = true
        defer { isCommitting = false; refresh() }
        for participant in participants {
            try Task.checkCancellation()
            guard membership == membershipRevision else { throw OpenUICommitError.replaced }
            try await participant.commitPendingInput()
        }
        try Task.checkCancellation()
        guard membership == membershipRevision else { throw OpenUICommitError.replaced }
        guard participants.allSatisfy({ generations[$0.commitID] == $0.commitGeneration }) else { throw OpenUICommitError.replaced }
        guard participants.allSatisfy({ !$0.hasPendingInput }) else { throw OpenUICommitError.changedDuringCommit }
    }
}
#endif
