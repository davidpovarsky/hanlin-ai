import CryptoKit
import Foundation

/// Loads editable text from one selected original artifact version. This consumer
/// does not issue workspace authority, mutate files or publish a new version.
enum HanlinWorkspaceArtifactTextLoading {
    struct ExactText: Equatable, Sendable {
        let value: String
        init(_ value: String) { self.value = value }
        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.value.utf8.elementsEqual(rhs.value.utf8)
        }
    }

    struct Presentation: Equatable, Sendable {
        let center: ObjectIdentifier
        let modeID: String

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.center == rhs.center && lhs.modeID.utf8.elementsEqual(rhs.modeID.utf8)
        }
    }

    struct Request: Identifiable, Sendable {
        let id = UUID()
        let presentation: Presentation
        let source: HanlinAgentArtifactDescriptor
        let openingDraft: ExactText

        init(presentation: Presentation, source: HanlinAgentArtifactDescriptor, draft: String) throws {
            try source.validate()
            guard source.removedAt == nil else { throw Failure.unavailableSource }
            self.presentation = presentation
            self.source = source
            self.openingDraft = ExactText(draft)
        }

        /// Uses the original read-all convention, including a real authorized
        /// read for an empty artifact. It does not introduce a product-size cap.
        var readLimit: Int { max(1, source.byteCount) }

        func matchesSource(_ current: HanlinAgentArtifactDescriptor?) -> Bool {
            guard let current, current.removedAt == nil else { return false }
            return current.versionReference == source.versionReference &&
                current.referenceID.utf8.elementsEqual(source.referenceID.utf8) &&
                current.owner.isSameWorkspace(as: source.owner)
        }

        func matches(presentation current: Presentation?, draft: String, usesFile: Bool) -> Bool {
            !usesFile && current == presentation && ExactText(draft) == openingDraft
        }

        func accepts(activeID: UUID?, presentation current: Presentation?,
                     draft: String, usesFile: Bool) -> Bool {
            activeID == id && matches(presentation: current, draft: draft, usesFile: usesFile)
        }
    }

    enum Failure: Error, Equatable, Sendable {
        case unavailableSource
        case incompleteRead
        case changedContent
        case invalidUTF8
    }

    /// The supplied operation is the original center.read method. It is invoked
    /// once; its sealed authorization and original file checks remain authoritative.
    /// Cancellation retires this consumer even if an underlying read finishes later.
    @MainActor
    static func load(_ request: Request,
                     read: @MainActor (Int, Int) async throws -> HanlinAgentArtifactDataSlice) async throws -> String {
        try Task.checkCancellation()
        let slice = try await read(0, request.readLimit)
        try Task.checkCancellation()
        let source = request.source
        let worker = Task.detached(priority: .userInitiated) {
            try verifiedText(slice, source: source)
        }
        return try await withTaskCancellationHandler {
            let value = try await worker.value
            try Task.checkCancellation()
            return value
        } onCancel: {
            worker.cancel()
        }
    }

    /// Runs off the presentation actor when used by load. Checks the complete
    /// returned bytes, never the displayed preview or a lossy UTF-8 replacement.
    nonisolated static func verifiedText(_ slice: HanlinAgentArtifactDataSlice,
                             source: HanlinAgentArtifactDescriptor) throws -> String {
        try Task.checkCancellation()
        try source.validate()
        guard source.removedAt == nil else { throw Failure.unavailableSource }
        guard slice.offset == 0, slice.totalBytes == source.byteCount,
              slice.data.count == source.byteCount else { throw Failure.incompleteRead }

        var hash = SHA256()
        var cursor = slice.data.startIndex
        while cursor < slice.data.endIndex {
            try Task.checkCancellation()
            let remaining = slice.data.distance(from: cursor, to: slice.data.endIndex)
            let end = slice.data.index(cursor, offsetBy: min(65_536, remaining))
            hash.update(data: slice.data[cursor..<end])
            cursor = end
        }
        let actualHash = hash.finalize().map { String(format: "%02x", $0) }.joined()
        guard actualHash.utf8.elementsEqual(source.sha256.utf8) else { throw Failure.changedContent }
        try Task.checkCancellation()
        let text = String(decoding: slice.data, as: UTF8.self)
        guard text.utf8.elementsEqual(slice.data) else { throw Failure.invalidUTF8 }
        try Task.checkCancellation()
        return text
    }
}
