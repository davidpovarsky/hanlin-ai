#if canImport(SwiftUI) && canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
import Foundation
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
    #if canImport(UIKit)
    private final class InputHostEntry {
        weak var view: UIView?
        init(_ view: UIView) { self.view = view }
    }
    @ObservationIgnored private var inputHosts: [ObjectIdentifier: InputHostEntry] = [:]
    #endif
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
        finishInputOnMountedHosts()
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

    /// Authoring first crosses the host's existing binding. A synchronous native
    /// reject, Undo/reload or retirement cannot then be overwritten by this
    /// editor's old value, even when the new owner has identical document bytes.
    func applyAuthoredDocument(_ next: HanlinRichDocument,
                               to binding: Binding<HanlinRichDocument>,
                               validateBinding: @MainActor () throws -> Void,
                               applyDocument: (@MainActor (HanlinRichDocument) throws -> Void)? = nil) throws {
        let revision = replacementRevision
        let current = sessions.values.compactMap(\.session)
        let sessionRevisions = current.map { ($0.id, $0.replacementRevision) }
        try validateBinding()
        let proposedBytes = try Self.authoringReadbackBytes(next)
        if let applyDocument { try applyDocument(next) }
        else { binding.wrappedValue = next }
        let accepted = binding.wrappedValue
        try validateBinding()
        guard revision == replacementRevision,
              current.count == sessions.values.compactMap(\.session).count,
              sessionRevisions.allSatisfy({ id, value in sessions[id]?.session?.replacementRevision == value }),
              accepted == next,
              try Self.authoringReadbackBytes(accepted) == proposedBytes else { throw OpenUICommitError.replaced }
        try replaceDocument(next)
    }

    /// The original Codable contract contains these Sets. Only their iteration
    /// order is irrelevant; user arrays, keys and Unicode bytes stay exact.
    private static let authoringSetPaths: Set<String> = [
        "snapshot.expandedActivityIDs",
        "snapshot.profile.capabilities", "snapshot.profile.renderTargets",
        "snapshot.profile.profile.capabilities", "snapshot.profile.profile.renderTargets",
        "snapshot.profile.catalogs.*.renderTargets",
        "snapshot.profile.catalogs.*.componentDefinitions.*.requirements.platforms",
        "snapshot.profile.catalogs.*.componentDefinitions.*.requirements.renderTargets",
        "snapshot.profile.catalogs.*.componentDefinitions.*.requirements.requiredHostCapabilities",
        "snapshot.profile.catalogs.*.componentDefinitions.*.requirements.accessibility.requiredBehaviors",
    ]

    private static func authoringReadbackBytes(_ document: HanlinRichDocument) throws -> Data {
        func orderedSets(_ value: Any, path: [String] = []) -> Any {
            if let object = value as? [String: Any] {
                return object.reduce(into: [String: Any]()) { result, item in
                    result[item.key] = orderedSets(item.value, path: path + [item.key])
                }
            }
            if let array = value as? [Any] {
                if authoringSetPaths.contains(path.joined(separator: ".")),
                   let strings = array as? [String] {
                    return strings.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
                }
                return array.map { orderedSets($0, path: path + ["*"]) }
            }
            return value
        }
        let original = Data(try document.encodedJSON().utf8)
        let object = try JSONSerialization.jsonObject(with: original)
        return try JSONSerialization.data(withJSONObject: orderedSets(object),
            options: [.sortedKeys, .withoutEscapingSlashes])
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

    #if canImport(UIKit)
    // The original rendered surfaces register their own native mount. Keeping
    // only weak views neither retains a closed host nor reaches another scene.
    func registerInputHost(_ view: UIView) {
        inputHosts[ObjectIdentifier(view)] = InputHostEntry(view)
    }

    func unregisterInputHost(_ view: UIView) {
        let identity = ObjectIdentifier(view)
        guard inputHosts[identity]?.view === view else { return }
        inputHosts.removeValue(forKey: identity)
    }

    private func finishInputOnMountedHosts() {
        inputHosts = inputHosts.filter { $0.value.view != nil }
        var windows: [ObjectIdentifier: UIWindow] = [:]
        for host in inputHosts.values {
            if let window = host.view?.window { windows[ObjectIdentifier(window)] = window }
        }
        // Commit the active native composition before ending editing. UIKit
        // can resign a responder while retaining its marked text range.
        func firstResponder(in view: UIView) -> UIView? {
            if view.isFirstResponder { return view }
            for child in view.subviews {
                if let responder = firstResponder(in: child) { return responder }
            }
            return nil
        }
        for window in windows.values {
            // An earlier window's input callback may have detached this mount.
            guard inputHosts.values.contains(where: { $0.view?.window === window }) else { continue }
            if let responder = firstResponder(in: window),
               responder.window === window,
               let input = responder as? any UITextInput,
               input.markedTextRange != nil {
                input.unmarkText()
            }
            // Native input callbacks can detach a mount synchronously. Keep
            // responder authority tied to an original host still in this window.
            guard inputHosts.values.contains(where: { $0.view?.window === window }) else { continue }
            window.endEditing(false)
        }
    }
    #endif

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
