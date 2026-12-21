import Foundation
import Testing
@testable import HanlinMiniAppsBridge

@Suite("Byte-exact Bridge payload admission")
struct MiniAppBridgeExactPayloadTests {
    private let first = "a\u{0301}\u{0323}"
    private let reordered = "a\u{0323}\u{0301}"

    private func fixture() throws -> (URL, MiniAppBridgeStore) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("bridge-exact-payload-\(UUID().uuidString)")
        return (root, try MiniAppBridgeStore(containerURL: root))
    }

    private func request(id: UUID = UUID(), text: String,
                         metadata: [String: String] = [:]) -> MiniAppInvocation {
        .init(id: id, appID: "hanlin.exact-payload", actionID: "edit",
              source: .init(appID: "org.otzaria.app", displayName: "אוצריא",
                            documentID: "document-1", revision: "17",
                            metadata: metadata),
              inputs: [.init(kind: .text, text: text, typeIdentifier: "public.utf8-plain-text")],
              operation: .replaceSelection,
              callbacks: .init(success: URL(string: "maktabah://miniapps-result?document=1")),
              createdAt: Date(timeIntervalSinceReferenceDate: 123_456.123456789))
    }

    @Test func canonicallyEquivalentDifferentRequestCannotReuseDurableIdentity() throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(first == reordered, "The regression requires Swift canonical equality.")
        #expect(Data(first.utf8) != Data(reordered.utf8))
        let original = request(text: first)
        let conflicting = request(id: original.id, text: reordered)
        #expect(original == conflicting, "Synthesized equality alone does not bind wire bytes.")
        try store.enqueue(original)
        let cold = try MiniAppBridgeStore(containerURL: root)
        #expect(throws: MiniAppBridgeError.duplicateIdentity) { try cold.enqueue(conflicting) }
        let retained = try #require(try cold.request(id: original.id))
        #expect(Data(try #require(retained.inputs.first?.text).utf8) == Data(first.utf8))
        #expect(try cold.pendingRequests().map(\.id) == [original.id])
        try cold.enqueue(original)
        #expect(try cold.result(id: original.id) == nil)
    }

    @Test func canonicallyEquivalentDifferentResultCannotAcknowledgeAnotherPayload() throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = request(text: "original")
        try store.enqueue(original)
        let firstResult = MiniAppResult(requestID: original.id, operation: .replaceSelection,
                                       items: [.init(kind: .text, text: first)])
        let conflicting = MiniAppResult(requestID: original.id, operation: .replaceSelection,
                                       items: [.init(kind: .text, text: reordered)])
        #expect(firstResult == conflicting)
        #expect(Data(firstResult.text.utf8) != Data(conflicting.text.utf8))
        try store.complete(firstResult)
        let cold = try MiniAppBridgeStore(containerURL: root)
        #expect(throws: MiniAppBridgeError.conflictingResult) { try cold.complete(conflicting) }
        #expect(Data(try #require(try cold.result(id: original.id)).text.utf8) == Data(first.utf8))
        #expect(try cold.pendingResults(sourceAppID: original.source.appID).count == 1)
        try cold.complete(firstResult)
        #expect(try cold.acknowledgeResult(id: original.id, sourceAppID: original.source.appID))
        #expect(throws: MiniAppBridgeError.conflictingResult) { try cold.complete(conflicting) }
        #expect(try cold.pendingResults(sourceAppID: original.source.appID).isEmpty)
    }

    @Test func byteChangedSelectionWithSameUTF16RangeIsRejected() throws {
        let prefix = "שלום 🙂 "
        let suffix = " סוף"
        let original = prefix + first + suffix
        let changed = prefix + reordered + suffix
        #expect(original == changed)
        #expect(original.utf16.count == changed.utf16.count)
        #expect(Data(original.utf8) != Data(changed.utf8))
        let selection = MiniAppTextSelection(location: prefix.utf16.count,
                                            length: first.utf16.count, text: first)
        let result = MiniAppResult(requestID: UUID(), operation: .replaceSelection,
                                   items: [.init(kind: .text, text: "עריכה")])
        #expect(throws: MiniAppBridgeError.selectionChanged) {
            try MiniAppTextEditing.applying(result, to: changed, selection: selection)
        }
        let actual = try MiniAppTextEditing.applying(result, to: original, selection: selection)
        #expect(Data(actual.utf8) == Data((prefix + "עריכה" + suffix).utf8))
        let cancelled = MiniAppResult(requestID: result.requestID, status: .cancelled,
                                      operation: .replaceSelection, items: result.items)
        #expect(Data(try MiniAppTextEditing.applying(cancelled, to: changed,
                                                    selection: selection).utf8) == Data(changed.utf8))
    }

    @Test func exactRetriesPreserveFractionalDateTypedValuesAndDictionaryOrderIndependence() throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        var metadata: [String: String] = [:]
        for (key, value) in [("z", "last"), ("A", "upper"), ("a", "lower"), ("אב", "עברית🙂")] {
            metadata[key] = value
        }
        var reversed: [String: String] = [:]
        for (key, value) in [("אב", "עברית🙂"), ("a", "lower"), ("A", "upper"), ("z", "last")] {
            reversed[key] = value
        }
        let original = request(text: first, metadata: metadata)
        let identical = request(id: original.id, text: first, metadata: reversed)
        try store.enqueue(original)
        let record = store.rootURL.appendingPathComponent("requests")
            .appendingPathComponent(original.id.uuidString.lowercased()).appendingPathExtension("json")
        let originalBytes = try Data(contentsOf: record)
        let cold = try MiniAppBridgeStore(containerURL: root)
        try cold.enqueue(identical)
        #expect(try Data(contentsOf: record) == originalBytes)
        let retained = try #require(try cold.request(id: original.id))
        #expect(retained.createdAt.timeIntervalSinceReferenceDate.bitPattern
                == original.createdAt.timeIntervalSinceReferenceDate.bitPattern)
        let file = MiniAppContent(kind: .file, attachmentID: UUID(),
                                  typeIdentifier: "public.data", name: "מקור.bin")
        let items: [MiniAppContent] = [.init(kind: .text, text: first), file,
                                      .init(kind: .url, url: URL(string: "https://example.com/a%20b?x=1"))]
        let result = MiniAppResult(requestID: original.id, operation: .replaceDocument,
                                   items: items, message: "נשמר", metadata: metadata)
        try cold.complete(result)
        let completedBytes = try Data(contentsOf: record)
        try cold.complete(.init(requestID: original.id, operation: .replaceDocument,
                                items: items, message: "נשמר", metadata: reversed))
        #expect(try Data(contentsOf: record) == completedBytes)
        var differentKind = items
        differentKind[0] = .init(kind: .json, text: first)
        #expect(throws: MiniAppBridgeError.conflictingResult) {
            try cold.complete(.init(requestID: original.id, operation: .replaceDocument,
                                    items: differentKind, message: "נשמר", metadata: metadata))
        }
        #expect(Data(try #require(try cold.result(id: original.id)).text.utf8) == Data(first.utf8))
    }
}

extension MiniAppBridgeExactPayloadTests {
    @Test func insertRejectsChangedSelectionBytesAndPreservesExistingAdmission() throws {
        let prefix = "א 🙂 "
        let suffix = " סוף"
        let selected = "שלום"
        let insertion = " חדש"
        let original = prefix + selected + suffix
        let changed = prefix + "אחרר" + suffix
        let selection = MiniAppTextSelection(location: prefix.utf16.count,
                                            length: selected.utf16.count, text: selected)
        let result = MiniAppResult(requestID: UUID(), operation: .insert,
                                   items: [.init(kind: .text, text: insertion)])
        #expect(original.utf16.count == changed.utf16.count)
        #expect(throws: MiniAppBridgeError.selectionChanged) {
            try MiniAppTextEditing.applying(result, to: changed, selection: selection)
        }

        let canonicalOriginal = prefix + first + suffix
        let canonicalChanged = prefix + reordered + suffix
        #expect(canonicalOriginal == canonicalChanged)
        #expect(canonicalOriginal.utf16.count == canonicalChanged.utf16.count)
        #expect(Data(canonicalOriginal.utf8) != Data(canonicalChanged.utf8))
        let canonicalSelection = MiniAppTextSelection(location: prefix.utf16.count,
                                                     length: first.utf16.count, text: first)
        #expect(throws: MiniAppBridgeError.selectionChanged) {
            try MiniAppTextEditing.applying(result, to: canonicalChanged,
                                            selection: canonicalSelection)
        }

        let inserted = try MiniAppTextEditing.applying(result, to: original, selection: selection)
        #expect(Data(inserted.utf8) == Data((prefix + selected + insertion + suffix).utf8))
        let canonicalInserted = try MiniAppTextEditing.applying(result, to: canonicalOriginal,
                                                                selection: canonicalSelection)
        #expect(Data(canonicalInserted.utf8) == Data((prefix + first + insertion + suffix).utf8))
        let appended = try MiniAppTextEditing.applying(result, to: original, selection: nil)
        #expect(Data(appended.utf8) == Data((original + insertion).utf8))
        let caret = MiniAppTextSelection(location: prefix.utf16.count, length: 0, text: "")
        let caretInserted = try MiniAppTextEditing.applying(result, to: original, selection: caret)
        #expect(Data(caretInserted.utf8) == Data((prefix + insertion + selected + suffix).utf8))

        let invalid = MiniAppTextSelection(location: -1, length: selected.utf16.count,
                                           text: "not the selected text")
        #expect(throws: MiniAppBridgeError.invalidSelection) {
            try MiniAppTextEditing.applying(result, to: changed, selection: invalid)
        }
        for status in [MiniAppResult.Status.cancelled, .error] {
            let ignored = MiniAppResult(requestID: result.requestID, status: status,
                                        operation: .insert, items: result.items)
            for captured in [selection, invalid] {
                let unchanged = try MiniAppTextEditing.applying(ignored, to: changed,
                                                                selection: captured)
                #expect(Data(unchanged.utf8) == Data(changed.utf8))
            }
        }
    }
}
