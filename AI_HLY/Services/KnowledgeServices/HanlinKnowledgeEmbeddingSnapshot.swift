import Foundation

/// Value checks used by the existing Knowledge editor before its original saves.
/// These checks neither persist data nor provide cross-process compare-and-swap.
struct HanlinKnowledgeEmbeddingSnapshot: Sendable {
    struct Binding: Equatable, Sendable {
        let recordID: UUID
        let recordIdentity: ObjectIdentifier
        let contextIdentity: ObjectIdentifier?
    }

    /// String equality alone treats canonically equivalent Unicode as equal.
    /// This wrapper also lets the editor observe changes to the exact source bytes.
    struct ExactText: Equatable, Sendable {
        let value: String

        init(_ value: String) {
            self.value = value
        }

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.value.utf8.elementsEqual(rhs.value.utf8)
        }
    }

    struct DraftState: Sendable {
        var binding: Binding
        var presentedBinding: Binding?
        var persistedContent: String
        var visibleContent: String
        var isLiveRecord: Bool
    }

    struct DraftBaseline: Sendable {
        let binding: Binding
        let content: String

        enum SaveError: Error {
            case changed
            case unavailable
        }

        enum Admission: Equatable {
            case save
            case changed
            case unavailable
        }

        func admission(in state: DraftState) -> Admission {
            guard state.isLiveRecord,
                  binding.contextIdentity != nil,
                  state.binding == binding,
                  state.presentedBinding == state.binding else {
                return .unavailable
            }
            guard ExactText(state.persistedContent) == ExactText(content) ||
                    ExactText(state.persistedContent) == ExactText(state.visibleContent) else {
                return .changed
            }
            // Admission is not proof of persistence. The caller must still call
            // the original save, including retries after an earlier save failed.
            return .save
        }

        /// The caller supplies its existing synchronous mutation and save.
        /// A failed save leaves this value unchanged and never skips a retry.
        func saving(in state: DraftState, commit: () throws -> Void) throws -> Self {
            switch admission(in: state) {
            case .changed: throw SaveError.changed
            case .unavailable: throw SaveError.unavailable
            case .save: break
            }
            try commit()
            return Self(binding: state.binding, content: state.visibleContent)
        }
    }

    struct CurrentState: Sendable {
        var activeRunID: UUID?
        var binding: Binding
        var presentedBinding: Binding?
        var persistedContent: String
        var visibleContent: String
        var selectedModelID: UUID?
        var isLiveRecord: Bool
        var isCancelled: Bool
    }

    enum PublicationDecision: Equatable {
        case publish
        case superseded
        case incomplete
    }

    let runID: UUID
    let binding: Binding
    let content: String
    let modelID: UUID

    /// A finishing task may only clear state belonging to its own presentation.
    func ownsRun(in state: CurrentState) -> Bool {
        state.activeRunID == runID && state.presentedBinding == binding
    }

    func isCurrent(in state: CurrentState) -> Bool {
        ownsRun(in: state) &&
            state.isLiveRecord &&
            !state.isCancelled &&
            binding.contextIdentity != nil &&
            state.binding == binding &&
            state.selectedModelID == modelID &&
            ExactText(state.persistedContent) == ExactText(content) &&
            ExactText(state.visibleContent) == ExactText(content)
    }

    func publicationDecision(
        in state: CurrentState,
        chunkCount: Int,
        embeddingCount: Int
    ) -> PublicationDecision {
        guard isCurrent(in: state) else { return .superseded }
        guard embeddingCount == chunkCount else { return .incomplete }
        return .publish
    }

    /// Admission and the original publication stay in one synchronous turn.
    /// Superseded or incomplete results never enter the supplied mutation.
    func publishing(
        in state: CurrentState,
        chunkCount: Int,
        embeddingCount: Int,
        commit: () throws -> Void
    ) throws -> PublicationDecision {
        let decision = publicationDecision(
            in: state, chunkCount: chunkCount, embeddingCount: embeddingCount
        )
        if decision == .publish {
            try commit()
        }
        return decision
    }
}
