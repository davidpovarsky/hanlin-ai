import Foundation
import Testing
import HanlinPresentationKit
import HanlinRichUI
@testable import HanlinChatUI

@MainActor
struct HanlinRichDocumentSessionTests {
    private func makeDocument() throws -> HanlinRichDocument {
        try OpenUICatalogs.richDocument(appID: "document-save-proof", containerID: UUID(), documentID: UUID(),
            source: "Contact details", plainText: "Contact details")
    }

    @Test func aDelayedOwnSnapshotDoesNotReplaceTheLiveSession() throws {
        for full in ["David Cohen", "דוד כהן", "Cafe\u{301} 👩🏽‍💻"] {
            let session = HanlinRichDocumentSession(document: try makeDocument())
            var emitted: [HanlinRichDocument] = []
            session.onChange = { emitted.append($0) }
            let liveState = session.state
            liveState.set(.string(String(full.prefix(3))), for: "$contact")
            let older = try #require(emitted.last)
            liveState.set(.string(full), for: "$contact")
            let latest = try #require(emitted.last)

            // A SwiftUI parent can deliver an earlier onChange value after a
            // newer native state callback. It is an echo, not a new document.
            session.receive(older)
            let retainedFirstState = session.state === liveState
            #expect(retainedFirstState)
            #expect(session.document.snapshot.values["$contact"] == .string(full))
            session.receive(latest)
            let retainedLatestState = session.state === liveState
            #expect(retainedLatestState)
            #expect(session.document.snapshot.values["$contact"] == .string(full))
        }
    }

    @Test func aStringBackedHostCanRetainTheExactRendererValueAcrossItsCodecBoundary() throws {
        let session = HanlinRichDocumentSession(document: try makeDocument())
        var richContent = ""
        var cachedRendererDocument: HanlinRichDocument?
        session.onChange = { next in
            do {
                let normalized = try next.updatingSnapshot(next.snapshot)
                cachedRendererDocument = normalized
                richContent = try normalized.encodedJSON()
            } catch { Issue.record("Host normalization unexpectedly failed") }
        }
        let liveState = session.state
        liveState.set(.string("Persisted "), for: "$contact")
        let encodedPrefix = richContent
        let decodedPrefix = try HanlinRichDocument.decodeJSON(encodedPrefix)
        let cachedPrefix = try #require(cachedRendererDocument)
        let renderedPrefix = try cachedPrefix.encodedJSON() == encodedPrefix ? cachedPrefix : decodedPrefix
        liveState.set(.string("Persisted answer"), for: "$contact")

        session.receive(renderedPrefix)
        let retainedState = session.state === liveState
        #expect(retainedState)
        #expect(session.document.snapshot.values["$contact"] == .string("Persisted answer"))
        #expect(try HanlinRichDocument.decodeJSON(richContent).snapshot.values["$contact"] == .string("Persisted answer"))
    }

    @Test func aGenuineDecodedExternalDocumentRemainsAuthoritative() throws {
        let session = HanlinRichDocumentSession(document: try makeDocument())
        session.state.set(.string("Earlier"), for: "$contact")
        let encodedEarlier = try session.document.encodedJSON()
        session.state.set(.string("Later"), for: "$contact")
        let previousState = session.state
        session.receive(try HanlinRichDocument.decodeJSON(encodedEarlier))
        let replacedState = session.state !== previousState
        #expect(replacedState)
        #expect(session.document.snapshot.values["$contact"] == .string("Earlier"))
    }

    @Test func changingTheSourceOfAnEmittedValueIsAnIntentionalReplacement() throws {
        let session = HanlinRichDocumentSession(document: try makeDocument())
        session.state.set(.string("Contact"), for: "$contact")
        var changed = session.document
        changed.source += "\nNew authored section"
        let previousState = session.state
        session.receive(changed)
        let replacedState = session.state !== previousState
        #expect(replacedState)
        #expect(session.document.source == changed.source)
    }

    @Test func transientEmissionDoesNotChangeWireBytesOrSemanticEquality() throws {
        let session = HanlinRichDocumentSession(document: try makeDocument())
        session.state.set(.string("Full content"), for: "$contact")
        let emitted = session.document
        let json = try emitted.encodedJSON()
        let decoded = try HanlinRichDocument.decodeJSON(json)
        let equal = emitted == decoded
        #expect(equal)
        #expect(emitted.hashValue == decoded.hashValue)
        let fields = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect(Set(fields.keys) == ["schemaVersion", "source", "plainText", "plainTextBaseBytes", "snapshot"])
        #expect(!json.contains("presentationEmission"))
    }

    @Test func explicitUndoOfAnEarlierEmissionReplacesWithoutANewOnChangeEntry() throws {
        let controller = HanlinRichDocumentController()
        let session = HanlinRichDocumentSession(document: try makeDocument())
        controller.attach(session)
        var count = 0
        session.onChange = { _ in count += 1 }
        session.state.set(.string("Earlier"), for: "$contact")
        let earlier = session.document
        session.state.set(.string("Later"), for: "$contact")
        let oldState = session.state
        let before = count
        try controller.replaceDocument(earlier)
        #expect(count == before)
        let replaced = session.state !== oldState
        #expect(replaced)
        #expect(session.document.snapshot.values["$contact"] == .string("Earlier"))
        // A callback already in flight from the replaced store cannot re-enter.
        oldState.set(.string("Late old input"), for: "$contact")
        #expect(session.document.snapshot.values["$contact"] == .string("Earlier"))
        #expect(count == before)
        // Initial hydration / first save need no already-mounted session.
        try HanlinRichDocumentController().replaceDocument(earlier)
    }

    @Test func invalidVisibleInputRemainsEditableAndBlocksCommitUntilCorrected() async throws {
        let controller = HanlinRichDocumentController()
        let session = HanlinRichDocumentSession(document: try makeDocument())
        controller.attach(session)
        let original = session.document
        session.state.set(.string(String(repeating: "a", count: HanlinRichDocument.maximumStateBytes + 1)), for: "$contact")
        #expect(session.error != nil)
        let originalPreserved = session.document == original
        #expect(originalPreserved)
        #expect(session.state.values["$contact"]?.string?.count == HanlinRichDocument.maximumStateBytes + 1)
        #expect(controller.hasPendingChanges)
        var failed = false
        do { try await controller.commitPendingChanges() } catch { failed = true }
        #expect(failed)
        session.state.set(.string("Corrected"), for: "$contact")
        #expect(session.error == nil)
        #expect(session.document.snapshot.values["$contact"] == .string("Corrected"))
        #expect(!controller.hasPendingChanges)
    }

    @Test func rejectedRendererInputCanReturnToTheExactBaselineWithoutRollingBackASibling() throws {
        let session = HanlinRichDocumentSession(document: try makeDocument())
        let baseline: [String: PresentationValue] = ["$contact": .string("Original"), "$sibling": .string("Old sibling")]
        session.state.merge(baseline)
        session.state.set(.string("Newer sibling"), for: "$sibling")
        let liveState = session.state
        let durable = session.document
        var rejected = baseline
        rejected["$contact"] = .string(String(repeating: "a", count: HanlinRichDocument.maximumStateBytes + 1))
        var failed = false
        do {
            try liveState.mergeRendererState(rejected, previous: baseline, validating: session.validateRendererSnapshot)
        } catch { failed = true }
        #expect(failed)
        let unchanged = session.document == durable
        #expect(unchanged)
        #expect(liveState.values["$contact"] == .string("Original"))
        #expect(liveState.values["$sibling"] == .string("Newer sibling"))
        // This is the original bridge merge path, not set(): the invalid edit
        // was never acknowledged, and deletion returns to next == previous.
        try liveState.mergeRendererState(baseline, previous: baseline, validating: session.validateRendererSnapshot)
        #expect(session.error == nil)
        #expect(session.document.snapshot.values["$contact"] == .string("Original"))
        #expect(session.document.snapshot.values["$sibling"] == .string("Newer sibling"))
        let sameStore = session.state === liveState
        #expect(sameStore)
    }
}
