#if canImport(SwiftUI) && canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
import SwiftUI
import Observation
import HanlinPresentationKit
import HanlinRichUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// One presentation can contain a task and several independent reminder
/// documents. Each keeps its identity; this controller only joins their save
/// acknowledgements. Give an independent editor draft its own controller.
@MainActor @Observable
public final class HanlinRichDocumentController {
    private final class Entry {
        weak var session: HanlinRichDocumentSession?
        init(_ session: HanlinRichDocumentSession) { self.session = session }
    }
    @ObservationIgnored private var sessions: [UUID: Entry] = [:]
    private var replacementRevision: UInt64 = 0
    private var detachedDocumentErrors: [PresentationMessageIdentity: String] = [:]
    package let inputScope = OpenUICommitScope()
    public private(set) var isCommitting = false

    public init() {}

    /// Include this in dirty/discard/interactive-dismiss and auto-save status.
    /// It also remains true if a visible edit exceeds the document's limits.
    public var hasPendingChanges: Bool {
        _ = replacementRevision
        return inputScope.hasPendingChanges || !detachedDocumentErrors.isEmpty
            || sessions.values.contains { $0.session?.error != nil }
    }

    /// Waits for a first mount and until the original interpreters deliver their current input
    /// snapshots and every synchronous `onChange` callback has completed. Hosts
    /// then read the latest binding and await their existing persistence queue.
    ///
    /// Call from explicit Done/Save/close actions, never from `perform`: a host
    /// action awaiting this bridge would otherwise create a deadlock. Such calls
    /// fail immediately. Errors keep the draft open; Cancel may discard it.
    public func commitPendingChanges() async throws {
        guard !isCommitting else { throw OpenUICommitError.alreadyCommitting }
        guard detachedDocumentErrors.isEmpty else { throw OpenUICommitError.closed }
        guard !inputScope.hasHostActions else { throw OpenUICommitError.actionInProgress }
        let deadline = ContinuousClock().now.advanced(by: .seconds(15))
        isCommitting = true
        defer { isCommitting = false }
        // Commit marked text before taking the input frontier. These are the
        // platform's existing responder operations, not an input implementation.
        #if canImport(UIKit)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #else
        NSApp?.keyWindow?.makeFirstResponder(nil)
        #endif
        let revision = replacementRevision
        let current = sessions.values.compactMap(\.session)
        let sessionRevisions = current.map { ($0.id, $0.replacementRevision) }
        try validate(current)
        let expectedParts = Set(current.flatMap { session in
            session.document.parts.compactMap { part -> OpenUICommitPart? in
                guard case .openUI = part.payload else { return nil }
                return .init(identity: part.identity, partID: part.id)
            }
        })
        try await inputScope.commitPendingChanges(expectedParts: expectedParts, until: deadline) { [weak self] in
            guard let self else { throw OpenUICommitError.closed }
            guard revision == replacementRevision,
                  current.count == sessions.values.compactMap(\.session).count,
                  sessionRevisions.allSatisfy({ id, value in sessions[id]?.session?.replacementRevision == value })
            else { throw OpenUICommitError.replaced }
            try validate(current)
        }
        try Task.checkCancellation()
        try validate(current)
    }

    /// Explicit Undo/Redo/reset or an authoritative replacement may intentionally
    /// restore an earlier emitted value. Assign the host's binding/history and
    /// call this method with that value. It replaces matching displayed sessions
    /// without firing `onChange` or creating a new host undo/persistence entry.
    /// It also invalidates an in-flight save of the old content.
    public func replaceDocument(_ document: HanlinRichDocument) throws {
        _ = try document.encodedJSON()
        replacementRevision &+= 1
        detachedDocumentErrors.removeValue(forKey: document.identity)
        inputScope.discardDetachedChanges(for: document.identity)
        for session in sessions.values.compactMap(\.session) where session.document.identity == document.identity {
            session.receive(document, replacing: true)
        }
    }

    func attach(_ session: HanlinRichDocumentSession) {
        if sessions[session.id]?.session === session { return }
        sessions[session.id] = Entry(session)
        replacementRevision &+= 1
        inputScope.refresh()
    }

    func detach(_ session: HanlinRichDocumentSession) {
        if let error = session.error { detachedDocumentErrors[session.document.identity] = error }
        if sessions.removeValue(forKey: session.id) != nil { replacementRevision &+= 1 }
        inputScope.invalidatePendingReadiness(OpenUICommitError.closed)
    }

    private func validate(_ sessions: [HanlinRichDocumentSession]) throws {
        for session in sessions {
            if let error = session.error { throw OpenUICommitError.invalidState(error) }
            _ = try session.document.encodedJSON()
        }
    }
}
#endif
