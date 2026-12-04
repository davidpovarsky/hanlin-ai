#if HANLIN_A2UI_POC && canImport(UIKit)
import A2UICore
import A2UISwiftUI
import BasicCatalogSwiftUI
import Foundation
import HanlinPresentationKit
import SwiftUI
import Synchronization
import Testing
@testable import HanlinA2UI

@Suite("Original A2UI rich catalog", .serialized)
@MainActor
struct HanlinA2UIRichCatalogTests {
    @Test func installsExactOriginalSchemasAndBuildersWithoutChangingStandardAdmission() throws {
        let installed = try HanlinRichCatalog.makeExtension()
        #expect(installed.reference == PresentationReference("hanlin.a2ui.rich", version: 1))
        #expect(installed.componentNames == ["DataTable", "Diff", "Mermaid", "YouTubePreview"])
        let configuration = try HanlinA2UICatalogConfiguration(extensions: [installed])
        let native = try #require(configuration.nativeCatalogs(locale: Locale(identifier: "he"))
            .first { $0.id == HanlinRichCatalog.catalogID })
        #expect(native.components.keys.sorted() == installed.componentNames)

        let capabilities = try configuration.rendererCapabilitiesJSON(includeInlineCatalogs: true)
        let root = try #require(try JSONSerialization.jsonObject(with: capabilities) as? [String: Any])
        let version = try #require(root["1.0"] as? [String: Any])
        let catalogs = try #require(version["inlineCatalogs"] as? [[String: Any]])
        let rich = try #require(catalogs.first { $0["catalogId"] as? String == HanlinRichCatalog.catalogID })
        #expect((rich["components"] as? [String: Any])?.keys.sorted() == installed.componentNames)
        // The original v1 serializer omits reserved system functions from inline schemas.
        #expect(native.functions.keys.sorted() == ["@index"])
        #expect(rich["functions"] == nil)

        let standard = HanlinA2UISession(onEvent: { _ in })
        defer { standard.close() }
        guard case let .failure(rejection) = standard.receive(createSurface) else {
            Issue.record("An uninstalled rich catalog bypassed original admission."); return
        }
        #expect(rejection.failure == .unsupportedCatalog && standard.surfaceIDs.isEmpty)
    }

    @Test func tableKeepsOriginalBindingsChildIdentityAndActionContextThroughLocalProjection() async throws {
        let events = AsyncStream<RendererToAgentMessage>.makeStream(bufferingPolicy: .bufferingNewest(8))
        let observed = Mutex<[RendererToAgentMessage]>([])
        let session = try makeSession { event in
            observed.withLock { $0.append(event) }
            events.continuation.yield(event)
        }
        defer { session.close(); events.continuation.finish() }
        try loadTable(session)
        let root = try #require(session.surface("rich")?.rootNode)
        let rootIdentity = root.identity
        let content = try #require(HanlinA2UIDataTableContent(node: root))
        #expect(content.columns.map(\.sourceIndex) == [0, 1, 2])
        #expect(content.rows.map(\.id) == ["row-first", "row-second"])
        #expect(content.rows.map(\.sourceIndex) == [0, 1])
        let projection = HanlinDataTableProjection(columns: content.columns, rows: content.rows,
            sort: .init(columnID: "amount", direction: .ascending), pageIndex: 0, pageSize: 1)
        #expect(projection.rows.map(\.id) == ["row-second"])
        let displayed = try #require(projection.rows.first)
        let actionColumn = content.columns[2]
        guard case let .child(field)? = content.cell(row: displayed, column: actionColumn),
              case let .child(button)? = content.cell(row: content.rows[0], column: actionColumn) else {
            Issue.record("The adapter replaced original rich child nodes."); return
        }
        #expect(field.id == "field" && button.id == "submit")
        let fieldIdentity = field.identity
        let buttonIdentity = button.identity
        let hidden = HanlinDataTableProjection(columns: content.columns, rows: content.rows, query: "private-value")
        #expect(hidden.rows.isEmpty, "Rich control values must not become table search metadata")
        #expect(observed.withLock { $0.isEmpty }, "Projection must not dispatch a tool or action")

        A2UITextField(node: field).valueBinding.wrappedValue = "ערך מקומי"
        try receive(session, ["version": "1.0", "updateDataModel": [
            "surfaceId": "rich", "path": "/label", "value": "בית"]])
        let updated = try #require(HanlinA2UIDataTableContent(node: root))
        #expect(root.identity == rootIdentity)
        #expect(updated.rows[1].cells[0].sortValue == .string("בית"))
        guard case let .child(updatedField)? = updated.cell(row: updated.rows[1], column: updated.columns[2]),
              case let .child(updatedButton)? = updated.cell(row: updated.rows[0], column: updated.columns[2]) else {
            Issue.record("A data update lost original rich children."); return
        }
        #expect(updatedField.identity == fieldIdentity && updatedButton.identity == buttonIdentity)
        #expect(updatedField.string(for: "value") == "ערך מקומי")
        let action = try #require(updatedButton.action(for: "action", userActivation: true))
        #expect(action.sourceComponentID == "submit")
        action()
        let event = try await nextEvent(events.stream)
        guard case let .action(emitted) = event else {
            Issue.record("Expected the original resolved action, got \(event)"); return
        }
        #expect(emitted.name == "select")
        #expect(emitted.surfaceID == "rich" && emitted.sourceComponentID == "submit")
        #expect(emitted.context["row"]?.stringValue == "row-first")
        #expect(emitted.context["current"]?.stringValue == "ערך מקומי")
    }

    @Test func boundCompositeAndNullCellsNeverExposeEncodedPayloads() throws {
        let session = try makeSession()
        defer { session.close() }
        try loadTable(session)
        try receive(session, ["version": "1.0", "updateDataModel": [
            "surfaceId": "rich", "path": "/label", "value": ["hidden": "secret-payload"]]])
        let root = try #require(session.surface("rich")?.rootNode)
        let bound = try #require(HanlinA2UIDataTableContent(node: root))
        #expect(bound.rows[1].cells[0] == .empty)
        #expect(HanlinDataTableProjection(columns: bound.columns, rows: bound.rows, query: "secret-payload").rows.isEmpty)
        try receive(session, ["version": "1.0", "updateComponents": [
            "surfaceId": "rich", "components": [[
                "id": "root", "component": "DataTable",
                "columns": [["id": "value", "title": "Value"]],
                "rows": [["id": "empty", "cells": [["value": NSNull()]]]]
            ]]]])
        let null = try #require(HanlinA2UIDataTableContent(node: root))
        #expect(null.rows[0].cells == [.empty])
    }

    @Test func invalidTableShapesCannotSupplyHiddenPayloadsOrUndeclaredActions() throws {
        let invalidCells: [[String: Any]] = [
            ["value": "ambiguous", "child": "field"],
            ["value": ["hidden": "secret"]],
            ["value": ["secret", "array"]]
        ]
        for cell in invalidCells {
            let session = try makeSession()
            defer { session.close() }
            try session.receive(createSurface).get()
            let frame = try encoded(["version": "1.0", "updateComponents": [
                "surfaceId": "rich", "components": [[
                    "id": "root", "component": "DataTable",
                    "columns": [["id": "value", "title": "Value"]],
                    "rows": [["id": "row", "cells": [cell]]]
                ]]]])
            guard case let .failure(rejection) = session.receive(frame) else {
                Issue.record("Unsupported table cell was admitted."); continue
            }
            #expect(rejection.failure == .sdkValidation)
        }
        let session = try makeSession()
        defer { session.close() }
        try session.receive(createSurface).get()
        let undeclared = try encoded(["version": "1.0", "updateComponents": [
            "surfaceId": "rich", "components": [[
                "id": "root", "component": "DataTable",
                "columns": [["id": "value", "title": "Value"]], "rows": [],
                "onSelect": ["tool": "must-not-run"]
            ]]]])
        guard case let .failure(rejection) = session.receive(undeclared) else {
            Issue.record("Table admitted an undeclared action surface."); return
        }
        #expect(rejection.failure == .sdkValidation)
    }

    @Test func codePreviewsUseOriginalSurfaceBindingsAndExactSource() throws {
        let session = try makeSession()
        defer { session.close() }
        try session.receive(createSurface).get()
        let diagram = "flowchart TD\n A[שלום] --> B[Source]"
        let diff = "--- a/מקור.swift\n+++ b/מקור.swift\n@@ -1 +1 @@\n-old\n+new"
        try receive(session, ["version": "1.0", "updateDataModel": [
            "surfaceId": "rich", "path": "/", "value": ["diagram": diagram, "diff": diff]]])
        try receive(session, ["version": "1.0", "updateComponents": [
            "surfaceId": "rich", "components": [
                ["id": "root", "component": "Column", "@catalogId": HanlinA2UIIngress.catalogID,
                 "children": ["diagram", "diff"]],
                ["id": "diagram", "component": "Mermaid", "@catalogId": HanlinRichCatalog.catalogID,
                 "source": ["@path": "/diagram"]],
                ["id": "diff", "component": "Diff", "@catalogId": HanlinRichCatalog.catalogID,
                 "source": ["@path": "/diff"]]
            ]]])
        try session.validateCompleteGraphs()
        let root = try #require(session.surface("rich")?.rootNode)
        let nodes = root.children(for: "children")
        #expect(nodes.map(\.type) == ["Mermaid", "Diff"])
        #expect(nodes.map { HanlinA2UICodePreview(node: $0, kind: $0.type.lowercased(), onTrace: nil).source } == [diagram, diff])
        let identities = nodes.map(\.identity)
        let catalogs = Dictionary(uniqueKeysWithValues:
            session.catalogConfiguration.nativeCatalogs(locale: Locale(identifier: "he")).map { ($0.id, $0) })
        for node in nodes {
            #expect(Surface.implementation(for: node, using: catalogs)?.name == node.type)
            #expect(Surface.render(node: node, using: catalogs) != nil)
        }
        try receive(session, ["version": "1.0", "updateDataModel": [
            "surfaceId": "rich", "path": "/diagram", "value": diagram + "\n B --> C[Updated]"]])
        #expect(root.children(for: "children").map(\.identity) == identities)
        #expect(HanlinA2UICodePreview(node: nodes[0], kind: "mermaid", onTrace: nil).source == diagram + "\n B --> C[Updated]")
        #expect(HanlinA2UICodePreview(node: nodes[1], kind: "diff", onTrace: nil).source == diff)
    }



    @Test func requiredTitlesAndCodeKeepStringTypesWithoutApplyingMediaSizeCaps() throws {
        let session = try makeSession()
        defer { session.close() }
        try session.receive(createSurface).get()
        let initialSource = "flowchart TD\n A[שלום] --> B[Result]"
        try receive(session, ["version": "1.0", "updateDataModel": [
            "surfaceId": "rich", "path": "/", "value": ["title": "Original title", "code": initialSource]]])
        try receive(session, ["version": "1.0", "updateComponents": [
            "surfaceId": "rich", "components": [
                ["id": "root", "component": "Column", "@catalogId": HanlinA2UIIngress.catalogID,
                 "children": ["table", "code"]],
                ["id": "table", "component": "DataTable", "@catalogId": HanlinRichCatalog.catalogID,
                 "columns": [["id": "value", "title": ["@path": "/title"]]],
                 "rows": [["id": "row", "cells": [["value": "Visible value"]]]]],
                ["id": "code", "component": "Mermaid", "@catalogId": HanlinRichCatalog.catalogID,
                 "source": ["@path": "/code"]]
            ]]])
        try session.validateCompleteGraphs()
        let root = try #require(session.surface("rich")?.rootNode)
        let table = try #require(root.children(for: "children").first { $0.id == "table" })
        let code = try #require(root.children(for: "children").first { $0.id == "code" })
        let identities = root.children(for: "children").map(\.identity)
        let preview = HanlinA2UICodePreview(node: code, kind: "mermaid", onTrace: nil)
        #expect(HanlinA2UIDataTableContent(node: table)?.columns.first?.title == "Original title")
        #expect(preview.source == initialSource)

        let invalid: [Any] = [["hidden": "must-not-render"], ["must-not-render"], 12, false, NSNull()]
        for value in invalid {
            try receive(session, ["version": "1.0", "updateDataModel": [
                "surfaceId": "rich", "path": "/", "value": ["title": value, "code": value]]])
            #expect(HanlinA2UIDataTableContent(node: table) == nil,
                    "A required column title must not expose encoded JSON or coerce another type")
            #expect(preview.source == nil,
                    "The original code preview must receive actual source, not stringified payloads")
            #expect(root.children(for: "children").map(\.identity) == identities)
        }

        let longSource = "flowchart TD\n A[שלום] --> B[" + String(repeating: "original ", count: 400) + "]"
        #expect(longSource.utf8.count > 2048)
        try receive(session, ["version": "1.0", "updateDataModel": [
            "surfaceId": "rich", "path": "/", "value": ["title": "Recovered title", "code": longSource]]])
        let recovered = try #require(HanlinA2UIDataTableContent(node: table))
        #expect(recovered.columns.first?.title == "Recovered title")
        #expect(recovered.rows[0].cells[0].sortValue == .string("Visible value"))
        #expect(preview.source == longSource, "The YouTube metadata cap must not truncate real code source")
        #expect(root.children(for: "children").map(\.identity) == identities)
    }

    @Test func youTubePreviewUsesSourceMetadataAndStableOriginalVideoIdentity() throws {
        let events = Mutex<[RendererToAgentMessage]>([])
        let session = try makeSession { event in events.withLock { $0.append(event) } }
        defer { session.close() }
        try session.receive(createSurface).get()
        try receive(session, ["version": "1.0", "updateDataModel": [
            "surfaceId": "rich", "path": "/", "value": [
                "video": "https://youtu.be/abcDEF123_-",
                "poster": "https://example.com/poster-one.png",
                "caption": "  תיאור מהמקור  "
            ]]])
        try receive(session, ["version": "1.0", "updateComponents": [
            "surfaceId": "rich", "components": [[
                "id": "root", "component": "YouTubePreview",
                "url": ["@path": "/video"], "posterUrl": ["@path": "/poster"],
                "caption": ["@path": "/caption"]
            ]]]])
        try session.validateCompleteGraphs()
        let node = try #require(session.surface("rich")?.rootNode)
        let identity = node.identity
        let original = try #require(HanlinA2UIYouTubePreviewContent(node: node))
        #expect(original.video.id == "abcDEF123_-")
        #expect(original.video.sourceURL.absoluteString == "https://www.youtube.com/watch?v=abcDEF123_-")
        #expect(original.preview.posterURL?.absoluteString == "https://example.com/poster-one.png")
        #expect(original.preview.caption == "תיאור מהמקור")
        let catalogs = Dictionary(uniqueKeysWithValues:
            session.catalogConfiguration.nativeCatalogs(locale: Locale(identifier: "he")).map { ($0.id, $0) })
        #expect(Surface.implementation(for: node, using: catalogs)?.name == "YouTubePreview")
        #expect(Surface.render(node: node, using: catalogs) != nil)

        try receive(session, ["version": "1.0", "updateDataModel": [
            "surfaceId": "rich", "path": "/poster", "value": "https://example.com/poster-two.png"]])
        try receive(session, ["version": "1.0", "updateDataModel": [
            "surfaceId": "rich", "path": "/caption", "value": "Updated source caption"]])
        let updated = try #require(HanlinA2UIYouTubePreviewContent(node: node))
        #expect(node.identity == identity && updated.video == original.video)
        #expect(updated.preview.posterURL?.absoluteString == "https://example.com/poster-two.png")
        #expect(updated.preview.caption == "Updated source caption")
        #expect(events.withLock { $0.isEmpty }, "Metadata projection must not dispatch an agent action")

        try receive(session, ["version": "1.0", "updateComponents": [
            "surfaceId": "rich", "components": [[
                "id": "root", "component": "YouTubePreview", "url": ["@path": "/video"]
            ]]]])
        let absent = try #require(HanlinA2UIYouTubePreviewContent(node: node))
        #expect(node.identity == identity && absent.video == original.video)
        #expect(absent.preview.posterURL == nil && absent.preview.caption == nil,
                "The adapter must not fabricate a poster or caption")
    }

    @Test func youTubePreviewRejectsMalformedSuppliedMetadataWithoutStringifyingIt() throws {
        let session = try makeSession()
        defer { session.close() }
        try session.receive(createSurface).get()
        try receive(session, ["version": "1.0", "updateComponents": [
            "surfaceId": "rich", "components": [[
                "id": "root", "component": "YouTubePreview",
                "url": "https://youtu.be/abcDEF123_-",
                "posterUrl": ["@path": "/poster"], "caption": ["@path": "/caption"]
            ]]]])
        let node = try #require(session.surface("rich")?.rootNode)
        #expect(HanlinA2UIYouTubePreviewContent(node: node) == nil,
                "Supplied unresolved metadata must not be treated as absent")
        let invalidCaptions: [Any] = [
            42, true, ["hidden": "private-payload"], ["private-payload"], NSNull(),
            String(repeating: "א", count: 1025)
        ]
        for caption in invalidCaptions {
            try receive(session, ["version": "1.0", "updateDataModel": [
                "surfaceId": "rich", "path": "/", "value": ["poster": "", "caption": caption]]])
            #expect(HanlinA2UIYouTubePreviewContent(node: node) == nil)
        }
        for poster in ["http://example.com/poster.png", "file:///tmp/poster.png", "https://127.0.0.1/poster.png"] {
            try receive(session, ["version": "1.0", "updateDataModel": [
                "surfaceId": "rich", "path": "/", "value": ["poster": poster, "caption": "Source caption"]]])
            #expect(HanlinA2UIYouTubePreviewContent(node: node) == nil)
        }
        try receive(session, ["version": "1.0", "updateDataModel": [
            "surfaceId": "rich", "path": "/", "value": ["poster": "", "caption": "  \n "]]])
        let empty = try #require(HanlinA2UIYouTubePreviewContent(node: node))
        #expect(empty.preview.posterURL == nil && empty.preview.caption == nil)
    }

    @Test func historyKeepsNestedTableActionsReadOnly() async throws {
        let events = Mutex<[RendererToAgentMessage]>([])
        let session = try makeSession(presentation: .history) { event in events.withLock { $0.append(event) } }
        defer { session.close() }
        try loadTable(session)
        session.seal()
        let root = try #require(session.surface("rich")?.rootNode)
        let content = try #require(HanlinA2UIDataTableContent(node: root))
        guard case let .child(button)? = content.cell(row: content.rows[0], column: content.columns[2]) else {
            Issue.record("Expected the original nested button."); return
        }
        let action = try #require(button.action(for: "action", userActivation: true))
        action()
        #expect(events.withLock { $0.isEmpty })
        try await Task.sleep(for: .milliseconds(100))
        #expect(events.withLock { $0.isEmpty }, "History must not dispatch the retained nested action")
    }

    private var createSurface: String {
        #"{"version":"1.0","createSurface":{"surfaceId":"rich","catalogId":"https://hanlin.ai/a2ui/catalogs/rich/v1"}}"#
    }

    private func makeSession(
        presentation: HanlinA2UISession.Presentation = .live,
        onEvent: @escaping @Sendable (RendererToAgentMessage) -> Void = { _ in }
    ) throws -> HanlinA2UISession {
        let configuration = try HanlinA2UICatalogConfiguration(extensions: [HanlinRichCatalog.makeExtension()])
        return HanlinA2UISession(presentation: presentation, catalogs: configuration, onEvent: onEvent)
    }

    private func loadTable(_ session: HanlinA2UISession) throws {
        try session.receive(createSurface).get()
        try receive(session, ["version": "1.0", "updateDataModel": [
            "surfaceId": "rich", "path": "/", "value": ["label": "אלפא", "privateValue": "private-value"]]])
        try receive(session, ["version": "1.0", "updateComponents": [
            "surfaceId": "rich", "components": [
                ["id": "root", "component": "DataTable", "pageSize": 1,
                 "columns": [["id": "name", "title": "Name"], ["id": "amount", "title": "Amount"], ["id": "action", "title": "Action"]],
                 "rows": [
                    ["id": "row-first", "cells": [["value": "Zulu"], ["value": 12], ["child": "submit"]]],
                    ["id": "row-second", "cells": [["value": ["@path": "/label"]], ["value": 2], ["child": "field"]]]
                 ]],
                ["id": "field", "component": "TextField", "@catalogId": HanlinA2UIIngress.catalogID,
                 "label": "Private field", "value": ["@path": "/privateValue"]],
                ["id": "submit", "component": "Button", "@catalogId": HanlinA2UIIngress.catalogID,
                 "child": "submit_label", "action": ["event": ["name": "select",
                    "context": ["row": "row-first", "current": ["@path": "/privateValue"]]]]],
                ["id": "submit_label", "component": "Text", "@catalogId": HanlinA2UIIngress.catalogID, "text": "Open"]
            ]]])
        try session.validateCompleteGraphs()
    }

    private func receive(_ session: HanlinA2UISession, _ frame: [String: Any]) throws {
        try session.receive(encoded(frame)).get()
    }

    private func encoded(_ value: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]), as: UTF8.self)
    }

    private enum EventWaitError: Error { case ended, deadline }

    private func nextEvent(_ stream: AsyncStream<RendererToAgentMessage>) async throws -> RendererToAgentMessage {
        try await withThrowingTaskGroup(of: RendererToAgentMessage.self) { group in
            defer { group.cancelAll() }
            group.addTask {
                for await event in stream { return event }
                throw EventWaitError.ended
            }
            group.addTask {
                try await Task.sleep(for: .seconds(2))
                throw EventWaitError.deadline
            }
            guard let event = try await group.next() else { throw EventWaitError.ended }
            return event
        }
    }
}
#endif
