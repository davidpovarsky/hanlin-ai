import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("Music item kind schema")
struct HanlinAppleMusicItemKindSchemaTests {
    @Test(arguments: [
        HanlinMusicOperation.createPlaylist, .editPlaylist, .addToPlaylist,
        .addToLibrary, .setQueue, .insertQueue
    ])
    func advertisedItemKindsMatchThePublicMutationContract(_ operation: HanlinMusicOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "music." + operation.rawValue))
        let schema = try descriptor.requestSchemaObject()
        let properties = try #require(schema["properties"] as? [String: Any])
        let referenceSchema: [String: Any]
        if operation == .addToLibrary || operation == .addToPlaylist {
            referenceSchema = try #require(properties["item"] as? [String: Any])
        } else {
            let arraySchema = try #require(properties["items"] as? [String: Any])
            referenceSchema = try #require(arraySchema["items"] as? [String: Any])
        }
        let referenceProperties = try #require(referenceSchema["properties"] as? [String: Any])
        let kindSchema = try #require(referenceProperties["kind"] as? [String: Any])
        let advertisedKinds = try #require(kindSchema["enum"] as? [String])
        let playlistOnly = [HanlinMusicOperation.createPlaylist, .editPlaylist, .addToPlaylist].contains(operation)
        let expectedKinds = playlistOnly ? ["song"] : ["song", "album", "playlist"]
        #expect(advertisedKinds == expectedKinds)

        for rawKind in advertisedKinds {
            let kind = try #require(HanlinMusicKind(rawValue: rawKind))
            let item = HanlinMusicItemReference(source: .library, kind: kind, identifier: "i.test")
            var request = HanlinMusicRequest(operation: operation)
            if operation == .createPlaylist { request.name = "Hanlin playlist" }
            if operation == .editPlaylist || operation == .addToPlaylist {
                request.identifier = "p.native"
            }
            if operation == .addToLibrary || operation == .addToPlaylist {
                request.item = item
            } else {
                request.items = [item]
            }
            let json = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
            let decoded = try HanlinMusicRequest.decode(json)
            #expect(decoded.operation == operation)
            #expect(decoded.item == request.item)
            #expect(decoded.items == request.items)
        }
    }
}
