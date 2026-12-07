import Foundation
import Observation

/// Owns one editor's pending prompt and its matching one-use Undo value.
/// SwiftUI owns the task; invalidation revokes writes before cancellation arrives.
@MainActor @Observable
final class HanlinAgentPromptAutofill {
    struct Snapshot: Equatable {
        let context: ObjectIdentifier
        let row: ObjectIdentifier?
        let profileID: UUID
        let name: String
        let instructions: String

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.context == rhs.context && lhs.row == rhs.row && lhs.profileID == rhs.profileID
                && lhs.name.utf8.elementsEqual(rhs.name.utf8)
                && lhs.instructions.utf8.elementsEqual(rhs.instructions.utf8)
        }

        func replacingInstructions(with instructions: String) -> Self {
            .init(context: context, row: row, profileID: profileID,
                  name: name, instructions: instructions)
        }
    }

    struct Request {
        let id: UUID
        let snapshot: Snapshot
    }

    private struct Undo {
        let current: Snapshot
        let original: String
    }

    private(set) var request: Request?
    private var startedRequestID: UUID?
    private var undo: Undo?

    var isRunning: Bool { request != nil }

    @discardableResult
    func begin(_ snapshot: Snapshot) -> Request? {
        guard request == nil else { return nil }
        undo = nil
        let next = Request(id: UUID(), snapshot: snapshot)
        request = next
        startedRequestID = nil
        return next
    }

    func invalidate() {
        request = nil
        startedRequestID = nil
        undo = nil
    }

    func canUndo(for current: Snapshot?) -> Bool {
        guard let current, let undo else { return false }
        return request == nil && undo.current == current
    }

    func takeUndo(for current: Snapshot) -> String? {
        guard canUndo(for: current), let undo else { return nil }
        self.undo = nil
        return undo.original
    }

    func run(
        _ candidate: Request,
        current: @MainActor () -> Snapshot?,
        operation: @MainActor (String) async throws -> String,
        apply: @MainActor (String) -> Void,
        reportError: @MainActor (Error) -> Void
    ) async {
        guard request?.id == candidate.id, startedRequestID != candidate.id else { return }
        startedRequestID = candidate.id
        defer {
            if request?.id == candidate.id {
                request = nil
                startedRequestID = nil
            }
        }
        do {
            try Task.checkCancellation()
            guard current() == candidate.snapshot else { return }
            let generated = try await operation(candidate.snapshot.name)
            try Task.checkCancellation()
            guard request?.id == candidate.id, current() == candidate.snapshot else { return }
            undo = Undo(current: candidate.snapshot.replacingInstructions(with: generated),
                        original: candidate.snapshot.instructions)
            apply(generated)
        } catch {
            guard !Task.isCancelled, request?.id == candidate.id,
                  current() == candidate.snapshot else { return }
            reportError(error)
        }
    }
}
