#if HANLIN_A2UI_POC && canImport(UIKit) && canImport(Charts)
import A2UICore
import A2UISwiftUI
import Foundation
import HanlinPresentationKit
import SwiftUI
import Synchronization
import Testing
@testable import HanlinA2UI

@Suite("Original A2UI chart catalog", .serialized)
@MainActor
struct HanlinA2UIChartCatalogTests {
    @Test func catalogRequiresExplicitAdmissionAndDeclaredSelectionBinding() throws {
        let installed = try HanlinChartCatalog.makeExtension()
        #expect(installed.reference == PresentationReference("hanlin.a2ui.charts", version: 1))
        #expect(installed.componentNames == ["DataChart"])
        let configuration = try HanlinA2UICatalogConfiguration(extensions: [installed])
        let capabilities = try configuration.rendererCapabilitiesJSON(includeInlineCatalogs: true)
        let envelope = try #require(try JSONSerialization.jsonObject(with: capabilities) as? [String: Any])
        let version = try #require(envelope["1.0"] as? [String: Any])
        let catalogs = try #require(version["inlineCatalogs"] as? [[String: Any]])
        let chart = try #require(catalogs.first { $0["catalogId"] as? String == HanlinChartCatalog.catalogID })
        #expect((chart["components"] as? [String: Any])?.keys.sorted() == ["DataChart"])
        let standard = HanlinA2UISession(onEvent: { _ in })
        defer { standard.close() }
        guard case let .failure(rejection) = standard.receive(createSurface) else {
            Issue.record("An uninstalled chart catalog bypassed original admission."); return
        }
        #expect(rejection.failure == .unsupportedCatalog && standard.surfaceIDs.isEmpty)

        var noBinding = component()
        noBinding.removeValue(forKey: "selectedId")
        var literalBinding = component()
        literalBinding["selectedId"] = "bound"
        var unknownKind = component()
        unknownKind["kind"] = "radar"
        var hiddenLabel = component()
        hiddenLabel["points"] = [[
            "id": "hidden", "seriesID": "source", "seriesLabel": "Source",
            "label": ["private": "must-not-display"], "value": 3
        ]]
        var inventedAction = component()
        inventedAction["onSelect"] = ["tool": "must-not-run"]
        for invalid in [noBinding, literalBinding, unknownKind, hiddenLabel, inventedAction] {
            let session = try makeSession()
            defer { session.close() }
            try session.receive(createSurface).get()
            let frame = try encoded(["version": "1.0", "updateComponents": [
                "surfaceId": "chart", "components": [invalid]]])
            guard case let .failure(rejection) = session.receive(frame) else {
                Issue.record("An undeclared chart shape or action was admitted."); continue
            }
            #expect(rejection.failure == .sdkValidation)
        }
    }

    @Test func chartBindingsPreserveRealTypedValuesAndSourceIdentity() throws {
        let session = try makeSession()
        defer { session.close() }
        try load(session)
        let node = try #require(session.surface("chart")?.rootNode)
        let identity = node.identity
        let content = try #require(HanlinA2UIDataChartContent(node: node))
        #expect(content.points.map(\.id) == ["zero", "bound", "missing"])
        #expect(content.points.map(\.sourceIndex) == [0, 1, 2])
        #expect(content.points.map(\.value) == [0, -7.5, nil])
        #expect(HanlinDataChartProjection(kind: content.kind, points: content.points).rejectedPointCount == 1)

        let invalidNumbers: [Any] = ["12", true, ["private": "must-not-display"], ["hidden"], NSNull()]
        for value in invalidNumbers {
            try update(session, path: "/amount", value: value)
            let changed = try #require(HanlinA2UIDataChartContent(node: node))
            #expect(changed.points[0].value == 0)
            #expect(changed.points[1].value == nil, "A bound wrong type must not turn into numeric data")
            #expect(changed.points.map(\.sourceIndex) == [0, 1, 2])
            #expect(HanlinDataChartProjection(kind: changed.kind, points: changed.points).rejectedPointCount == 2)
            #expect(node.identity == identity)
        }
        try update(session, path: "/label", value: ["private": "must-not-display"])
        #expect(HanlinA2UIDataChartContent(node: node) == nil,
                "Required visible labels must not serialize an object payload")
        try update(session, path: "/label", value: "Recovered source label")
        try update(session, path: "/amount", value: 42)
        let recovered = try #require(HanlinA2UIDataChartContent(node: node))
        #expect(recovered.points[1].label == "Recovered source label" && recovered.points[1].value == 42)
        #expect(node.identity == identity)

        for kind in HanlinDataChartKind.allCases {
            var frame = component()
            frame["kind"] = kind.rawValue
            try replace(session, component: frame)
            let current = try #require(HanlinA2UIDataChartContent(node: node))
            #expect(current.kind == kind && node.identity == identity)
            let catalogs = Dictionary(uniqueKeysWithValues:
                session.catalogConfiguration.nativeCatalogs(locale: Locale(identifier: "he")).map { ($0.id, $0) })
            #expect(Surface.implementation(for: node, using: catalogs)?.name == "DataChart")
            #expect(Surface.render(node: node, using: catalogs) != nil)
        }
    }

    @Test func explicitSelectionWritesOriginalNullableBindingBeforeDeclaredEvent() async throws {
        let events = AsyncStream<RendererToAgentMessage>.makeStream(bufferingPolicy: .bufferingNewest(8))
        let observed = Mutex<[RendererToAgentMessage]>([])
        let session = try makeSession { event in
            observed.withLock { $0.append(event) }
            events.continuation.yield(event)
        }
        defer { session.close(); events.continuation.finish() }
        try load(session)
        let node = try #require(session.surface("chart")?.rootNode)
        let content = try #require(HanlinA2UIDataChartContent(node: node))
        // This is the production binding used only by the native chart's
        // explicit select/clear setter, with an admitted leaf context.
        let candidateBinding = content.selectionBinding(node: node, canInteract: { true })
        let binding = try #require(candidateBinding)
        #expect(binding.wrappedValue == nil)
        _ = HanlinDataChartProjection(kind: content.kind, points: content.points, hiddenGroupIDs: ["source"])
        #expect(observed.withLock { $0.isEmpty })

        binding.wrappedValue = "bound"
        let event = try await nextEvent(events.stream)
        guard case let .action(selected) = event else {
            Issue.record("Expected the original resolved selection event."); return
        }
        #expect(selected.name == "chart_select")
        #expect(selected.surfaceID == "chart" && selected.sourceComponentID == "root")
        #expect(selected.context["selected"]?.stringValue == "bound")
        #expect(selected.context["source"]?.stringValue == "actual-source")
        #expect(binding.wrappedValue == "bound")

        binding.wrappedValue = nil
        let clear = try await nextEvent(events.stream)
        guard case let .action(cleared) = clear else {
            Issue.record("Expected the original clear event."); return
        }
        #expect(cleared.name == "chart_select" && cleared.context["selected"] == .null)
        #expect(binding.wrappedValue == nil)
        let clearedModel = try #require(session.surface("chart")).dataModel
        #expect(clearedModel.get("/selected") == nil,
                "The original nullable setter removes the source slot.")
        let clearedContent = try #require(HanlinA2UIDataChartContent(node: node))
        #expect(clearedContent.selectedId == nil && clearedContent.selectionPath == "/selected")
        binding.wrappedValue = nil
        try update(session, path: "/selected", value: "zero")
        #expect(binding.wrappedValue == "zero")
        try await Task.sleep(for: .milliseconds(100))
        #expect(observed.withLock { $0.count } == 2,
                "Repeated clear, data update and filter projection must not emit an action")
    }

    @Test func retainedSelectionRejectsChangedPointActionPathAndRetiredLeaf() async throws {
        let observed = Mutex<[RendererToAgentMessage]>([])
        let session = try makeSession { event in observed.withLock { $0.append(event) } }
        defer { session.close() }
        try load(session)
        let node = try #require(session.surface("chart")?.rootNode)
        let identity = node.identity
        let context = LeafContext()
        let initial = try #require(HanlinA2UIDataChartContent(node: node))
        let stale = try #require(initial.selectionBinding(node: node) { context.active })
        try update(session, path: "/amount", value: 99)
        stale.wrappedValue = "bound"
        #expect(HanlinA2UIDataChartContent(node: node)?.selectedId == nil,
                "A stable ID alone must not admit a callback for changed source values")

        let afterValue = try #require(HanlinA2UIDataChartContent(node: node))
        let beforeReorder = try #require(afterValue.selectionBinding(node: node) { context.active })
        var reordered = component()
        reordered["points"] = [points()[1], points()[0], points()[2]]
        try replace(session, component: reordered)
        beforeReorder.wrappedValue = "bound"
        #expect(HanlinA2UIDataChartContent(node: node)?.selectedId == nil,
                "Source positions are part of the displayed snapshot")
        #expect(node.identity == identity)

        let afterOrder = try #require(HanlinA2UIDataChartContent(node: node))
        let beforeAction = try #require(afterOrder.selectionBinding(node: node) { context.active })
        reordered["onSelect"] = action(name: "different_route")
        try replace(session, component: reordered)
        beforeAction.wrappedValue = "bound"
        #expect(HanlinA2UIDataChartContent(node: node)?.selectedId == nil,
                "A retained callback must not adopt a changed declared action")

        let afterAction = try #require(HanlinA2UIDataChartContent(node: node))
        let beforePath = try #require(afterAction.selectionBinding(node: node) { context.active })
        reordered["selectedId"] = ["@path": "/otherSelected"]
        try replace(session, component: reordered)
        beforePath.wrappedValue = "bound"
        let afterPath = try #require(HanlinA2UIDataChartContent(node: node))
        #expect(afterPath.selectionPath == "/otherSelected" && afterPath.selectedId == nil)
        let current = try #require(afterPath.selectionBinding(node: node) { context.active })
        current.wrappedValue = "not-a-source-point"
        context.active = false
        current.wrappedValue = "bound"
        #expect(HanlinA2UIDataChartContent(node: node)?.selectedId == nil)
        try await Task.sleep(for: .milliseconds(100))
        #expect(observed.withLock { $0.isEmpty },
                "Changed source/action/binding, invalid identity and a retired leaf cannot dispatch")
    }

    @Test func selectionBindingKeepsActualStringNullTypesAndLocalOnlyMode() throws {
        let session = try makeSession()
        defer { session.close() }
        try load(session)
        let node = try #require(session.surface("chart")?.rootNode)
        let invalidSelections: [Any] = [12, false, ["private": "must-not-display"], ["bound"]]
        for value in invalidSelections {
            try update(session, path: "/selected", value: value)
            #expect(HanlinA2UIDataChartContent(node: node) == nil)
        }
        try update(session, path: "/selected", value: NSNull())
        let clearedModel = try #require(session.surface("chart")).dataModel
        #expect(clearedModel.get("/selected") == nil)
        let clearedContent = try #require(HanlinA2UIDataChartContent(node: node))
        #expect(clearedContent.selectedId == nil)
        #expect(clearedContent.selectionPath == "/selected")
        try update(session, path: "/selected", value: "bound")
        #expect(HanlinA2UIDataChartContent(node: node)?.selectedId == "bound")
        var local = component()
        local.removeValue(forKey: "selectedId")
        local.removeValue(forKey: "onSelect")
        try replace(session, component: local)
        let content = try #require(HanlinA2UIDataChartContent(node: node))
        #expect(content.selectionPath == nil && content.action == nil)
        let localOnlyBinding = content.selectionBinding(node: node, canInteract: { true })
        #expect(localOnlyBinding == nil,
                "The shared native chart retains its own local selection without a declared binding")

        let unresolved = try makeSession()
        defer { unresolved.close() }
        try unresolved.receive(createSurface).get()
        try update(unresolved, path: "/", value: ["label": "Actual label", "amount": 3])
        try replace(unresolved, component: component())
        let unresolvedSurface = try #require(unresolved.surface("chart"))
        let unresolvedNode = try #require(unresolvedSurface.rootNode)
        #expect(unresolvedSurface.dataModel.get("/selected") == nil)
        let absentSelection = try #require(HanlinA2UIDataChartContent(node: unresolvedNode))
        #expect(absentSelection.selectedId == nil && absentSelection.selectionPath == "/selected",
                "The optional selection may start absent, matching the original setter's clear semantics.")
        try update(unresolved, path: "/label", value: NSNull())
        #expect(HanlinA2UIDataChartContent(node: unresolvedNode) == nil,
                "An absent required label still makes the original chart source unavailable.")
    }

    @Test func sealedAndClosedOriginalSessionsCannotReplayActionsIntoAnotherSession() async throws {
        let observed = Mutex<[RendererToAgentMessage]>([])
        let session = try makeSession { event in observed.withLock { $0.append(event) } }
        defer { session.close() }
        try load(session)
        let node = try #require(session.surface("chart")?.rootNode)
        let content = try #require(HanlinA2UIDataChartContent(node: node))
        let candidateBinding = content.selectionBinding(node: node, canInteract: { true })
        let binding = try #require(candidateBinding)
        binding.wrappedValue = "bound"
        session.seal() // Retire even the original event callback already queued on MainActor.
        try await Task.sleep(for: .milliseconds(100))
        #expect(observed.withLock { $0.isEmpty })
        session.close()
        let replacement = try makeSession(presentation: .history) { event in observed.withLock { $0.append(event) } }
        defer { replacement.close() }
        try load(replacement)
        let replacementNode = try #require(replacement.surface("chart")?.rootNode)
        #expect(replacementNode.id == node.id && replacementNode.identity != node.identity)
        binding.wrappedValue = "zero"
        let wrongOwnerCandidate = content.selectionBinding(node: replacementNode, canInteract: { true })
        let wrongOwner = try #require(wrongOwnerCandidate)
        wrongOwner.wrappedValue = "bound"
        #expect(HanlinA2UIDataChartContent(node: replacementNode)?.selectedId == nil)
        replacement.seal()
        replacementNode.action(for: "onSelect", userActivation: true)?()
        try await Task.sleep(for: .milliseconds(100))
        #expect(observed.withLock { $0.isEmpty },
                "Original session/relay retirement remains the outbound action authority")
    }

    @MainActor
    private final class LeafContext {
        var active = true
    }

    private var createSurface: String {
        #"{"version":"1.0","createSurface":{"surfaceId":"chart","catalogId":"https://hanlin.ai/a2ui/catalogs/charts/v1"}}"#
    }

    private func makeSession(
        presentation: HanlinA2UISession.Presentation = .live,
        onEvent: @escaping @Sendable (RendererToAgentMessage) -> Void = { _ in }
    ) throws -> HanlinA2UISession {
        let catalogs = try HanlinA2UICatalogConfiguration(extensions: [HanlinChartCatalog.makeExtension()])
        return HanlinA2UISession(presentation: presentation, catalogs: catalogs, onEvent: onEvent)
    }

    private func points() -> [[String: Any]] {
        [
            ["id": "zero", "seriesID": "source", "seriesLabel": "Source", "label": "Real zero", "value": 0],
            ["id": "bound", "seriesID": "source", "seriesLabel": "Source", "label": ["@path": "/label"],
             "value": ["@path": "/amount"], "x": 8],
            ["id": "missing", "seriesID": "source", "seriesLabel": "Source", "label": "Missing value"]
        ]
    }

    private func action(name: String = "chart_select") -> [String: Any] {
        ["event": ["name": name, "context": [
            "selected": ["@path": "/selected"], "source": "actual-source"]]]
    }

    private func component() -> [String: Any] {
        ["id": "root", "component": "DataChart", "kind": "bar",
         "title": "Actual source chart", "points": points(),
         "selectedId": ["@path": "/selected"], "onSelect": action()]
    }

    private func load(_ session: HanlinA2UISession) throws {
        try session.receive(createSurface).get()
        try update(session, path: "/", value: [
            "selected": NSNull(), "otherSelected": NSNull(), "label": "Bound source", "amount": -7.5
        ])
        try replace(session, component: component())
        try session.validateCompleteGraphs()
    }

    private func update(_ session: HanlinA2UISession, path: String, value: Any) throws {
        try session.receive(encoded(["version": "1.0", "updateDataModel": [
            "surfaceId": "chart", "path": path, "value": value]])).get()
    }

    private func replace(_ session: HanlinA2UISession, component: [String: Any]) throws {
        try session.receive(encoded(["version": "1.0", "updateComponents": [
            "surfaceId": "chart", "components": [component]]])).get()
    }

    private func encoded(_ frame: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: frame, options: [.sortedKeys]), as: UTF8.self)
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
