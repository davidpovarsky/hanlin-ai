import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("Music playlist edit schema")
struct HanlinAppleMusicPlaylistEditSchemaTests {
    @Test
    func playlistEditSchemaRequiresAChangeAndPreservesExplicitEmptyEdits() throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "music.edit_playlist"))
        let schema = try descriptor.requestSchemaObject()
        let alternatives = try #require(schema["anyOf"] as? [[String: Any]])
        let fields = ["name", "description", "authorDisplayName", "items"]
        #expect(alternatives.count == fields.count)
        for (alternative, field) in zip(alternatives, fields) {
            #expect(Set(alternative.keys) == ["required"])
            #expect(alternative["required"] as? [String] == [field])
        }
        let required = try #require(schema["required"] as? [String])
        #expect(Set(required) == ["operation", "identifier"])
        #expect(schema["oneOf"] == nil)

        var unchanged = HanlinMusicRequest(operation: .editPlaylist)
        unchanged.identifier = "p.native"
        let unchangedJSON = try json(unchanged)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("music_playlist_edit_required")) {
            try HanlinMusicRequest.decode(unchangedJSON)
        }

        for field in fields {
            var edited = unchanged
            switch field {
            case "name": edited.name = "Renamed"
            case "description": edited.description = ""
            case "authorDisplayName": edited.authorDisplayName = ""
            default: edited.items = []
            }
            let decoded = try HanlinMusicRequest.decode(json(edited))
            #expect(decoded.operation == .editPlaylist)
            #expect(decoded.identifier == edited.identifier)
            #expect(decoded.name == edited.name)
            #expect(decoded.description == edited.description)
            #expect(decoded.authorDisplayName == edited.authorDisplayName)
            #expect(decoded.items == edited.items)
        }

        var combined = unchanged
        combined.name = "Renamed"
        combined.description = ""
        let decodedCombined = try HanlinMusicRequest.decode(json(combined))
        #expect(decodedCombined.name == "Renamed" && decodedCombined.description == "")

        let create = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "music.create_playlist"))
        let createSchema = try create.requestSchemaObject()
        #expect(createSchema["anyOf"] == nil)
    }

    private func json(_ request: HanlinMusicRequest) throws -> String {
        String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
    }
}
