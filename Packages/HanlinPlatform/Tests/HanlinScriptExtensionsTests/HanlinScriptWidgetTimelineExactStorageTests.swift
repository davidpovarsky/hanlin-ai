import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import Testing

@Suite("Original ScriptWidget timeline exact storage", .serialized)
struct HanlinScriptWidgetTimelineExactStorageTests {
    private let firstText = "e\u{0301}\u{0323}"
    private let reorderedText = "e\u{0323}\u{0301}"

    @Test func timelineStringWriteRetainsExactBytesAcrossColdPreparation() throws {
        #expect(firstText == reorderedText)
        #expect(Array(firstText.utf8) != Array(reorderedText.utf8))
        try exerciseTimeline(initialText: firstText, replacementText: reorderedText,
                             structured: false, expectedRevision: 8)
    }

    @Test func timelineNestedJSONWriteRetainsExactBytesAcrossColdPreparation() throws {
        #expect(value(firstText, structured: true) == value(reorderedText, structured: true))
        try exerciseTimeline(initialText: firstText, replacementText: reorderedText,
                             structured: true, expectedRevision: 8)
    }

    @Test func unchangedTimelineBytesKeepTheOriginalRevisionAndNonceHistory() throws {
        try exerciseTimeline(initialText: reorderedText, replacementText: reorderedText,
                             structured: false, expectedRevision: 7)
    }

    private func exerciseTimeline(initialText: String, replacementText: String,
                                  structured: Bool, expectedRevision: UInt64) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("hanlin-widget-timeline-exact-" + UUID().uuidString,
                                    isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensions.HanlinScriptExtensionStore(root: root)
        let identity = HanlinScriptExtensions.HanlinScriptExtensionIdentity(
            installedPackageID: try .init(validating: "installed.timeline-exact"),
            packageID: try .init(validating: "package.timeline-exact"), generation: 1,
            entrypointID: "widget.main", variantID: "variant.timeline")
        let literal = String(decoding: try JSONEncoder().encode(replacementText), as: UTF8.self)
        let read = structured ? "$storage.get('value').title" : "$storage.getString('value')"
        let write = structured
            ? "$storage.set('value', {title: \(literal), items: [\(literal), null]});"
            : "$storage.setString('value', \(literal));"
        let program = HanlinWidgetProgram(engine: .scriptwidget,
            sourceSHA256: String(repeating: "a", count: 64),
            compilerSHA256: String(repeating: "b", count: 64),
            javaScript: """
                async function $main() {
                  const before = \(read);
                  \(write)
                  $render(ScriptWidget.createElement("text", {}, before));
                }
                """, actions: [], families: ["systemMedium"])
        try program.validate(engine: .scriptwidget)
        let artifact = try store.storeArtifact(data: JSONEncoder().encode(program),
            installedPackageID: identity.installedPackageID, generation: identity.generation)
        let widget = HanlinScriptExtensions.HanlinScriptWidgetSnapshot(identity: identity,
            displayName: "Timeline storage", family: "systemMedium", validUntil: .distantFuture,
            engine: .scriptwidget, payload: .scriptwidget(.init(script: "",
                scriptRef: artifact.ref, scriptSHA256: artifact.sha256)), root: .init(kind: .text))
        let instance = HanlinWidgetInstance(identity: identity, engine: .scriptwidget,
                                           displayName: "Timeline")
        let previousNonce = "previous-action-must-remain-committed"
        let originalState = HanlinWidgetInstanceState(identity: identity, engine: .scriptwidget,
            artifactSHA256: artifact.sha256, revision: 7,
            values: ["value": value(initialText, structured: structured), "untouched": .integer(17)],
            committedNonces: [previousNonce])
        try store.save(.init(schemaVersion: 2, generatedAt: .now, widgets: [widget],
            intentEntities: [], widgetInstances: [instance], widgetStates: [originalState]))

        let first = HanlinWidgetPreparation.prepare(store: store, entityID: instance.entityID,
                                                   family: "systemMedium")
        #expect(Array(try renderedText(first).utf8) == Array(initialText.utf8))
        let reopened = HanlinScriptExtensions.HanlinScriptExtensionStore(root: root)
        let afterFirst = try #require(try reopened.load()?.widgetStates.first {
            $0.identity == identity && $0.engine == .scriptwidget
        })
        #expect(afterFirst.revision == expectedRevision)
        #expect(afterFirst.committedNonces == [previousNonce])
        #expect(afterFirst.values["untouched"] == .integer(17))
        try expectStoredBytes(afterFirst.values["value"], replacementText, structured: structured)

        // The second original invocation must seed its JS storage from actual
        // cold persisted bytes. Rewriting those exact bytes must not advance it.
        let second = HanlinWidgetPreparation.prepare(store: reopened, entityID: instance.entityID,
                                                    family: "systemMedium")
        #expect(Array(try renderedText(second).utf8) == Array(replacementText.utf8))
        let cold = HanlinScriptExtensions.HanlinScriptExtensionStore(root: root)
        let afterSecond = try #require(try cold.load()?.widgetStates.first {
            $0.identity == identity && $0.engine == .scriptwidget
        })
        #expect(afterSecond.revision == expectedRevision)
        #expect(afterSecond.committedNonces == [previousNonce])
        #expect(afterSecond.values["untouched"] == .integer(17))
        try expectStoredBytes(afterSecond.values["value"], replacementText, structured: structured)
    }

    private func value(_ text: String, structured: Bool) -> HanlinValue {
        if structured {
            return .object(["title": .string(text), "items": .array([.string(text), .null])])
        }
        return .string(text)
    }

    private func expectStoredBytes(_ stored: HanlinValue?, _ expected: String,
                                   structured: Bool) throws {
        let stored = try #require(stored)
        if structured {
            guard case let .object(object) = stored,
                  case let .string(title)? = object["title"],
                  case let .array(items)? = object["items"],
                  items.count == 2, case let .string(item) = items[0] else {
                Issue.record("The original nested JSON storage shape was lost")
                return
            }
            #expect(Array(title.utf8) == Array(expected.utf8))
            #expect(Array(item.utf8) == Array(expected.utf8))
            #expect(items[1] == .null)
        } else {
            guard case let .string(text) = stored else {
                Issue.record("The original string storage type was lost")
                return
            }
            #expect(Array(text.utf8) == Array(expected.utf8))
        }
    }

    private func renderedText(_ prepared: HanlinPreparedWidget) throws -> String {
        switch prepared {
        case let .scriptwidget(node, _):
            #expect(node.tag == "text")
            guard case let .value(.string(text))? = node.children.first else {
                throw FixtureError.missingRenderedText
            }
            return text
        case let .failure(reason):
            throw FixtureError.preparationFailed(reason)
        default:
            throw FixtureError.unexpectedEngine
        }
    }

    private enum FixtureError: Error {
        case missingRenderedText
        case preparationFailed(String)
        case unexpectedEngine
    }
}
