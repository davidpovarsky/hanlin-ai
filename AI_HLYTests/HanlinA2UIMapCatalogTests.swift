#if HANLIN_A2UI_POC && canImport(UIKit) && canImport(MapKit)
import A2UICore
import A2UISwiftUI
import Foundation
import HanlinPresentationKit
import SwiftUI
import Synchronization
import Testing
@testable import HanlinA2UI

@Suite("Original A2UI map catalog", .serialized)
@MainActor
struct HanlinA2UIMapCatalogTests {
    @Test func requiresExactAdmissionAndRejectsUndeclaredAuthority() throws {
        let installed = try HanlinMapCatalog.makeExtension()
        #expect(installed.reference == PresentationReference("hanlin.a2ui.maps", version: 1))
        #expect(installed.componentNames == ["Map"])
        let configuration = try HanlinA2UICatalogConfiguration(extensions: [installed])
        let bytes = try configuration.rendererCapabilitiesJSON(includeInlineCatalogs: true)
        let envelope = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        let version = try #require(envelope["1.0"] as? [String: Any])
        let catalogs = try #require(version["inlineCatalogs"] as? [[String: Any]])
        let map = try #require(catalogs.first { $0["catalogId"] as? String == HanlinMapCatalog.catalogID })
        #expect((map["components"] as? [String: Any])?.keys.sorted() == ["Map"])

        let standard = HanlinA2UISession(onEvent: { _ in })
        defer { standard.close() }
        guard case let .failure(rejection) = standard.receive(createSurface) else {
            Issue.record("An uninstalled Map catalog bypassed the original admission."); return
        }
        #expect(rejection.failure == .unsupportedCatalog && standard.surfaceIDs.isEmpty)

        var action = component()
        action["onSelect"] = ["event": ["name": "must-not-run"]]
        var location = component()
        location["showsUserLocation"] = true
        var literalSelection = component()
        literalSelection["selectedId"] = "first"
        var provider = component()
        provider["points"] = [["id": "first", "name": "Actual source",
            "latitude": 31.7, "longitude": 35.2, "providerIdentifier": "not-granted"]]
        var stringNumber = component()
        stringNumber["points"] = [["id": "first", "name": "Actual source",
            "latitude": "31.7", "longitude": 35.2]]
        var incompleteRoute = component()
        incompleteRoute["routes"] = [["id": "route", "geometry": [
            ["latitude": 31.7, "longitude": 35.2]
        ]]]
        let invalidHeights = [119.0, 641.0, 1e308].map { height in
            var value = component()
            value["height"] = height
            return value
        }
        for invalid in [action, location, literalSelection, provider, stringNumber, incompleteRoute] + invalidHeights {
            let session = try makeSession()
            defer { session.close() }
            try session.receive(createSurface).get()
            let result = session.receive(try encoded(["version": "1.0", "updateComponents": [
                "surfaceId": "map", "components": [invalid]]]))
            guard case let .failure(rejection) = result else {
                Issue.record("An undeclared Map shape or authority was admitted."); continue
            }
            #expect(rejection.failure == .sdkValidation)
        }
    }

    @Test func preservesWholeGeometryOriginalPositionsAndMissingMeasurements() throws {
        let session = try makeSession()
        defer { session.close() }
        try load(session)
        let node = try mapNode(session), identity = node.identity
        let vertices = (0..<1_103).map { index in
            ["latitude": 31.0 + Double(index) / 100_000,
             "longitude": 35.0 + Double(index) / 100_000]
        }
        var source = component()
        source["routes"] = [
            ["id": "whole-route", "name": ["@path": "/routeName"],
             "distance": 0, "expectedTravelTime": NSNull(), "geometry": vertices],
            ["id": "no-geometry", "distance": 0],
            ["id": "explicit-null", "name": NSNull(), "distance": NSNull(),
             "expectedTravelTime": NSNull(), "geometry": NSNull()]
        ]
        let frame = try encoded(["version": "1.0", "updateComponents": [
            "surfaceId": "map", "components": [source]]])
        try #require(frame.utf8.count < HanlinA2UIIngress.maximumMessageBytes,
                     "This complete source must fit the unchanged original transport budget.")
        try session.receive(frame).get()
        try session.validateCompleteGraphs()
        let content = try #require(HanlinA2UIMapContent(node: node))
        #expect(content.map.points.map(\.id) == ["first", "second"])
        #expect(content.map.points.map(\.sourceIndex) == [0, 1])
        #expect(content.map.points.allSatisfy { $0.providerIdentifier == nil })
        #expect(content.map.routes.map(\.id) == ["whole-route", "no-geometry", "explicit-null"])
        #expect(content.map.routes.map(\.sourceIndex) == [0, 1, 2])
        #expect(content.map.routes[0].name == "Actual route / מסלול")
        #expect(content.map.routes[0].distance == 0 && content.map.routes[0].expectedTravelTime == nil)
        #expect(content.map.routes[1].distance == 0 && content.map.routes[1].geometry == nil)
        #expect(content.map.routes[2].distance == nil && content.map.routes[2].geometry == nil)
        let geometry = try #require(content.map.routes[0].geometry)
        #expect(geometry.count == vertices.count)
        for (index, coordinate) in geometry.enumerated() {
            #expect(coordinate.latitude == vertices[index]["latitude"])
            #expect(coordinate.longitude == vertices[index]["longitude"])
        }
        #expect(node.identity == identity)
        #expect(content.height == 240)
        for height in [120.0, 640.0] {
            source["height"] = height
            try replace(session, component: source)
            let resized = try #require(HanlinA2UIMapContent(node: node))
            #expect(resized.height == height)
            #expect(resized.map == content.map,
                    "Bounding only view geometry must preserve every source point and route vertex.")
        }
        let native = Dictionary(uniqueKeysWithValues:
            session.catalogConfiguration.nativeCatalogs(locale: Locale(identifier: "he")).map { ($0.id, $0) })
        #expect(Surface.implementation(for: node, using: native)?.name == "Map")
        #expect(Surface.render(node: node, using: native) != nil)
    }

    @Test func boundValuesKeepRealTypesBoundsAndNullWithoutCoercion() throws {
        let session = try makeSession()
        defer { session.close() }
        try load(session)
        let node = try mapNode(session), identity = node.identity
        let invalid: [Any] = ["31.7", true, ["private": "must-not-display"], [31.7], NSNull(), 91]
        for value in invalid {
            try update(session, path: "/latitude", value: value)
            #expect(HanlinA2UIMapContent(node: node) == nil,
                    "Wrongly typed or out-of-range coordinates must not be coerced or dropped.")
            #expect(node.identity == identity)
        }
        try update(session, path: "/latitude", value: 31.78)
        for value in [false, ["private": "must-not-display"], ["hidden"], 17] as [Any] {
            try update(session, path: "/label", value: value)
            #expect(HanlinA2UIMapContent(node: node) == nil)
        }
        try update(session, path: "/label", value: "Recovered / מקור")
        #expect(HanlinA2UIMapContent(node: node)?.map.points[1].name == "Recovered / מקור")

        for value in ["5", false, ["private": "must-not-display"], -1] as [Any] {
            try update(session, path: "/distance", value: value)
            #expect(HanlinA2UIMapContent(node: node) == nil)
        }
        try update(session, path: "/distance", value: NSNull())
        #expect(HanlinA2UIMapContent(node: node) == nil,
                "The original path-null update deletes the required bound route value.")
        try replaceRootField(session, key: "distance", value: NSNull())
        let nullDistance = try #require(HanlinA2UIMapContent(node: node))
        #expect(nullDistance.map.routes[0].distance == nil)
        try update(session, path: "/distance", value: 0)
        #expect(HanlinA2UIMapContent(node: node)?.map.routes[0].distance == 0)
        try update(session, path: "/routeName", value: ["private": "must-not-display"])
        #expect(HanlinA2UIMapContent(node: node) == nil)
        try update(session, path: "/routeName", value: NSNull())
        #expect(HanlinA2UIMapContent(node: node) == nil,
                "An unresolved optional route binding is distinct from a stored JSON null.")
        try replaceRootField(session, key: "routeName", value: NSNull())
        let nullName = try #require(HanlinA2UIMapContent(node: node))
        #expect(nullName.map.routes[0].name == nil)

        for value in [false, 17, ["private": "must-not-display"], ["first"]] as [Any] {
            try update(session, path: "/selected", value: value)
            #expect(HanlinA2UIMapContent(node: node) == nil,
                    "Only absent, null or a real string can represent optional selection.")
        }
        try update(session, path: "/selected", value: NSNull())
        let clearedModel = try #require(session.surface("map")).dataModel
        #expect(clearedModel.get("/selected") == nil)
        let absentSelection = try #require(HanlinA2UIMapContent(node: node))
        #expect(absentSelection.selectedId == nil)

        var absent = component()
        absent["points"] = [["id": "unresolved", "name": "Actual source",
            "latitude": ["@path": "/not-present"], "longitude": 35.2]]
        try replace(session, component: absent)
        #expect(HanlinA2UIMapContent(node: node) == nil,
                "An absent binding is not a real null, zero coordinate or fabricated point.")
        try replace(session, component: component())
        #expect(HanlinA2UIMapContent(node: node) != nil && node.identity == identity)
    }

    @Test func localSelectionUsesOriginalModelAndOnlyExplicitBasicButtonEmitsAction() async throws {
        let events = AsyncStream<RendererToAgentMessage>.makeStream(bufferingPolicy: .bufferingNewest(8))
        let observed = Mutex<[RendererToAgentMessage]>([])
        let session = try makeSession { event in
            observed.withLock { $0.append(event) }
            events.continuation.yield(event)
        }
        defer { session.close(); events.continuation.finish() }
        try load(session, mixed: true)
        let root = try #require(session.surface("map")?.rootNode)
        let map = try mapNode(session)
        let button = try #require(root.children(for: "children").first { $0.id == "submit" })
        #expect(root.catalogID == HanlinA2UIIngress.catalogID)
        #expect(map.catalogID == HanlinMapCatalog.catalogID)
        #expect(button.catalogID == HanlinA2UIIngress.catalogID)
        let content = try #require(HanlinA2UIMapContent(node: map))
        let candidateBinding = content.selectionBinding(node: map, canInteract: { true })
        let binding = try #require(candidateBinding)
        binding.wrappedValue = "second"
        #expect(binding.wrappedValue == "second")
        binding.wrappedValue = nil
        #expect(binding.wrappedValue == nil)
        let clearedModel = try #require(session.surface("map")).dataModel
        #expect(clearedModel.get("/selected") == nil,
                "The original local binding clears its source slot without making the Map unavailable.")
        let cleared = try #require(HanlinA2UIMapContent(node: map))
        #expect(cleared.selectedId == nil)
        try update(session, path: "/selected", value: "first")
        #expect(binding.wrappedValue == "first")
        try await Task.sleep(for: .milliseconds(100))
        #expect(observed.withLock { $0.isEmpty },
                "Selection, source cleanup and an external update must dispatch zero actions.")

        let action = try #require(button.action(for: "action", userActivation: true))
        action()
        let event = try await nextEvent(events.stream)
        guard case let .action(chosen) = event else {
            Issue.record("Expected the original explicit Button event."); return
        }
        #expect(chosen.name == "confirm_map_point")
        #expect(chosen.surfaceID == "map" && chosen.sourceComponentID == "submit")
        #expect(chosen.context["selected"]?.stringValue == "first")
        #expect(observed.withLock { $0.count } == 1,
                "The original Button, not the Map, owns the single explicit event.")
    }

    @Test func retainedBindingRejectsChangedFullSourcePathAndRetiredMount() throws {
        let session = try makeSession()
        defer { session.close() }
        try load(session)
        let node = try mapNode(session), identity = node.identity
        let context = LeafContext()
        let original = try #require(HanlinA2UIMapContent(node: node))
        let stalePoint = try #require(original.selectionBinding(node: node) { context.active })
        try update(session, path: "/latitude", value: 31.781)
        stalePoint.wrappedValue = "second"
        let afterPointChange = try #require(HanlinA2UIMapContent(node: node))
        #expect(afterPointChange.selectedId == nil)

        let beforeRoute = try #require(HanlinA2UIMapContent(node: node))
        let staleRoute = try #require(beforeRoute.selectionBinding(node: node) { context.active })
        var changed = component()
        changed["routes"] = [["id": "route", "geometry": [
            ["latitude": 31.7, "longitude": 35.2],
            ["latitude": 31.9, "longitude": 35.4]
        ]]]
        try replace(session, component: changed)
        staleRoute.wrappedValue = "second"
        let afterRouteChange = try #require(HanlinA2UIMapContent(node: node))
        #expect(afterRouteChange.selectedId == nil)

        let beforeOrder = try #require(HanlinA2UIMapContent(node: node))
        let staleOrder = try #require(beforeOrder.selectionBinding(node: node) { context.active })
        changed["points"] = Array(points().reversed())
        try replace(session, component: changed)
        staleOrder.wrappedValue = "second"
        let afterOrderChange = try #require(HanlinA2UIMapContent(node: node))
        #expect(afterOrderChange.selectedId == nil)
        #expect(afterOrderChange.map.points.map(\.id) == ["second", "first"])

        let beforePath = try #require(HanlinA2UIMapContent(node: node))
        let stalePath = try #require(beforePath.selectionBinding(node: node) { context.active })
        changed["selectedId"] = ["@path": "/otherSelected"]
        try replace(session, component: changed)
        stalePath.wrappedValue = "second"
        let current = try #require(HanlinA2UIMapContent(node: node))
        #expect(current.selectionPath == "/otherSelected" && current.selectedId == nil)
        let live = try #require(current.selectionBinding(node: node) { context.active })
        live.wrappedValue = "not-a-source-point"
        context.active = false
        live.wrappedValue = "second"
        let afterRetirement = try #require(HanlinA2UIMapContent(node: node))
        #expect(afterRetirement.selectedId == nil)
        #expect(node.identity == identity)

        let replacement = try makeSession()
        defer { replacement.close() }
        try load(replacement)
        let replacementNode = try mapNode(replacement)
        #expect(replacementNode.id == node.id && replacementNode.identity != node.identity)
        let wrongOwnerCandidate = current.selectionBinding(node: replacementNode, canInteract: { true })
        let wrongOwner = try #require(wrongOwnerCandidate)
        wrongOwner.wrappedValue = "second"
        let replacementContent = try #require(HanlinA2UIMapContent(node: replacementNode))
        #expect(replacementContent.selectedId == nil)
    }

    @Test func historyAndClosedSessionsKeepOriginalDisabledAndEventBoundary() async throws {
        let observed = Mutex<[RendererToAgentMessage]>([])
        let session = try makeSession(presentation: .history) { event in
            observed.withLock { $0.append(event) }
        }
        defer { session.close() }
        try load(session, mixed: true)
        let node = try mapNode(session)
        let content = try #require(HanlinA2UIMapContent(node: node))
        let binding = try #require(content.selectionBinding(node: node) {
            !session.isInputSealed && !session.isClosed
        })
        // The original history owner seals input before its disabled Surface is shown.
        session.seal()
        binding.wrappedValue = "second"
        let sealedContent = try #require(HanlinA2UIMapContent(node: node))
        #expect(sealedContent.selectedId == nil)
        let root = try #require(session.surface("map")?.rootNode)
        let button = try #require(root.children(for: "children").first { $0.id == "submit" })
        let action = try #require(button.action(for: "action", userActivation: true))
        action()
        try await Task.sleep(for: .milliseconds(100))
        #expect(observed.withLock { $0.isEmpty })
        session.close()
        binding.wrappedValue = "first"
        #expect(session.isClosed)
        #expect(observed.withLock { $0.isEmpty })
    }

    @MainActor
    private final class LeafContext { var active = true }

    private var createSurface: String {
        #"{"version":"1.0","createSurface":{"surfaceId":"map","catalogId":"https://hanlin.ai/a2ui/catalogs/maps/v1"}}"#
    }

    private func makeSession(
        presentation: HanlinA2UISession.Presentation = .live,
        onEvent: @escaping @Sendable (RendererToAgentMessage) -> Void = { _ in }
    ) throws -> HanlinA2UISession {
        .init(presentation: presentation,
            catalogs: try .init(extensions: [HanlinMapCatalog.makeExtension()]), onEvent: onEvent)
    }

    private func points() -> [[String: Any]] {
        [
            ["id": "first", "name": "Zero source", "latitude": 0, "longitude": 0],
            ["id": "second", "name": ["@path": "/label"],
             "latitude": ["@path": "/latitude"], "longitude": 35.23]
        ]
    }

    private func component(id: String = "root") -> [String: Any] {
        ["id": id, "component": "Map", "@catalogId": HanlinMapCatalog.catalogID,
         "points": points(), "selectedId": ["@path": "/selected"],
         "routes": [["id": "route", "name": ["@path": "/routeName"],
                     "distance": ["@path": "/distance"]]]]
    }

    private func load(_ session: HanlinA2UISession, mixed: Bool = false) throws {
        try session.receive(createSurface).get()
        try update(session, path: "/", value: [
            "selected": NSNull(), "otherSelected": NSNull(), "label": "Bound point / מקור",
            "latitude": 31.78, "distance": 5, "routeName": "Actual route / מסלול"
        ])
        if mixed {
            try session.receive(encoded(["version": "1.0", "updateComponents": [
                "surfaceId": "map", "components": [
                    ["id": "root", "component": "Column", "@catalogId": HanlinA2UIIngress.catalogID,
                     "children": ["map_view", "submit"]],
                    component(id: "map_view"),
                    ["id": "submit", "component": "Button", "@catalogId": HanlinA2UIIngress.catalogID,
                     "child": "submit_label", "action": ["event": [
                        "name": "confirm_map_point", "context": ["selected": ["@path": "/selected"]]]]],
                    ["id": "submit_label", "component": "Text", "@catalogId": HanlinA2UIIngress.catalogID,
                     "text": "Confirm selected point"]
                ]
            ]])).get()
        } else {
            try replace(session, component: component())
        }
        try session.validateCompleteGraphs()
    }

    private func mapNode(_ session: HanlinA2UISession) throws -> Node {
        let root = try #require(session.surface("map")?.rootNode)
        if root.type == "Map" { return root }
        return try #require(root.children(for: "children").first { $0.id == "map_view" })
    }

    private func update(_ session: HanlinA2UISession, path: String, value: Any) throws {
        try session.receive(encoded(["version": "1.0", "updateDataModel": [
            "surfaceId": "map", "path": path, "value": value]])).get()
    }

    /// A path-null update deletes a slot in the original SDK. Replacing the
    /// actual enclosing object preserves a literal nested null without bypassing ingress.
    private func replaceRootField(_ session: HanlinA2UISession, key: String, value: Any) throws {
        let surface = try #require(session.surface("map"))
        let bytes = try JSONEncoder().encode(surface.dataModel.data)
        var root = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        root[key] = value
        try update(session, path: "/", value: root)
    }

    private func replace(_ session: HanlinA2UISession, component: [String: Any]) throws {
        try session.receive(encoded(["version": "1.0", "updateComponents": [
            "surfaceId": "map", "components": [component]]])).get()
    }

    private func encoded(_ object: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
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
