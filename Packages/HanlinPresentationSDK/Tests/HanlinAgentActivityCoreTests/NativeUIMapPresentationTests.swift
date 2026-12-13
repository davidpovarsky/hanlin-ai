import Foundation
import HanlinAgentActivityCore
import HanlinPresentationKit
import Testing

@Suite("Original native card map display compatibility")
struct NativeUIMapPresentationTests {
    @Test func originalInitializerAndOldCardsKeepAbsentMapAndOriginalActions() throws {
        // Keep a source reference to the exact original initializer labels. Adding
        // a defaulted parameter alone would remove this original signature.
        _ = NativeUIBlock.init(id:type:title:subtitle:body:footnote:systemImage:imageURL:
            embeddedImageBase64:embeddedImageMIMEType:url:items:keyValues:actions:children:
            compactLineLimit:compactItemLimit:preferredExpandedPresentation:allowsExpansion:
            file:imageAnalysis:)

        let bytes = Data(#"""
        {"id":"before-map","type":"card","title":"Original title","body":"Original body",
         "url":"https://maps.apple.com/?ll=31,35",
         "items":[],"keyValues":[{"id":"distance","key":"Distance","value":"12 m"}],
         "actions":[{"id":"open","type":"openURL","title":"Original Maps action",
                     "url":"https://maps.apple.com/?ll=31,35"}],"children":[]}
        """#.utf8)
        let card = try JSONDecoder().decode(NativeUIBlock.self, from: bytes)
        #expect(card.type == .card && card.id == "before-map")
        #expect(card.title == "Original title" && card.body == "Original body")
        #expect(card.mapPresentation == nil)
        #expect(card.actions.count == 1 && card.actions[0].id == "open")
        #expect(card.actions[0].type == .openURL
                && card.actions[0].url == "https://maps.apple.com/?ll=31,35")
        #expect(card.keyValues.first?.value == "12 m")
        let object = try #require(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(card)) as? [String: Any])
        #expect(object["mapPresentation"] == nil)
        #expect(NativeUIBlock(type: .card).mapPresentation == nil)
    }

    @Test func typedMapRoundtripsWithoutChangingCardDiscriminatorOrActionAuthority() throws {
        let first = try HanlinMapCoordinate(latitude: 31.778, longitude: 35.235)
        let second = try HanlinMapCoordinate(latitude: 31.79, longitude: 35.25)
        let content = try HanlinMapContent(points: [
            .init(id: "item/4", sourceIndex: 4, providerIdentifier: "actual-provider-id",
                  name: "ירושלים", coordinate: first),
            .init(id: "item/9", sourceIndex: 9, name: "Original second point", coordinate: second)
        ], routes: [
            .init(id: "route/2", sourceIndex: 2, distance: 123.5,
                  expectedTravelTime: 45.25, geometry: [first, second]),
            .init(id: "route/3", sourceIndex: 3, geometry: nil)
        ])
        let action = NativeUIAction(id: "actual-open", type: .openURL,
            title: "Original Maps action", url: "https://maps.apple.com/?ll=31.778,35.235")
        var card = NativeUIBlock(id: "result", type: .card, title: "Actual result",
            body: "The original textual result remains available.", actions: [action])
        let originalActions = card.actions
        card.mapPresentation = content
        let result = try JSONDecoder().decode(NativeUIBlock.self, from: JSONEncoder().encode(card))
        #expect(result == card && result.type == .card)
        #expect(result.mapPresentation == content)
        #expect(result.mapPresentation?.points.map(\.sourceIndex) == [4, 9])
        #expect(result.mapPresentation?.routes[1].geometry == nil)
        #expect(result.actions == originalActions && result.actions == [action])
        #expect(result.body == "The original textual result remains available.")
        #expect(result.file == nil && result.imageAnalysis == nil)

        let parent = NativeUIBlock(id: "parent", type: .card, children: [card])
        let restoredParent = try JSONDecoder().decode(NativeUIBlock.self,
                                                      from: JSONEncoder().encode(parent))
        #expect(restoredParent.mapPresentation == nil)
        #expect(restoredParent.children == [card])
    }

    @Test func suppliedMalformedMapCannotBypassOriginalTypedAdmission() throws {
        var original = NativeUIBlock(id: "result", type: .card, body: "Retained original text")
        original.mapPresentation = try .init(points: [
            .init(id: "place", sourceIndex: 0, name: "Original",
                  coordinate: .init(latitude: 31, longitude: 35))
        ])
        let object = try #require(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(original)) as? [String: Any])
        let originalMap = try #require(object["mapPresentation"] as? [String: Any])

        var map = originalMap
        map["version"] = 2
        var changed = object
        changed["mapPresentation"] = map
        let future = try JSONSerialization.data(withJSONObject: changed)
        #expect(throws: HanlinMapContentError.unsupportedVersion(2)) {
            try JSONDecoder().decode(NativeUIBlock.self, from: future)
        }

        var points = try #require(originalMap["points"] as? [[String: Any]])
        points[0]["coordinate"] = ["latitude": 91, "longitude": 35]
        map = originalMap
        map["points"] = points
        changed["mapPresentation"] = map
        let invalid = try JSONSerialization.data(withJSONObject: changed)
        #expect(throws: HanlinMapContentError.invalidCoordinate) {
            try JSONDecoder().decode(NativeUIBlock.self, from: invalid)
        }

        changed = object
        changed["mapPresentation"] = NSNull()
        let absent = try JSONDecoder().decode(NativeUIBlock.self,
            from: JSONSerialization.data(withJSONObject: changed))
        #expect(absent.mapPresentation == nil && absent.body == original.body)
        #expect(absent.type == .card && absent.actions == original.actions)
    }
}
