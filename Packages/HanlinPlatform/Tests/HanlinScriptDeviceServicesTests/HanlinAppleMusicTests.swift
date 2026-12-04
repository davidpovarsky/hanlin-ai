import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(MusicKit)
@preconcurrency import MusicKit
#endif

@Suite(.serialized)
struct HanlinAppleMusicTests {
    @Test(arguments: [
        #"{"operation":"play","term":"surprise"}"#,
        #"{"operation":"catalog_search","term":" "}"#,
        #"{"operation":"catalog_search","term":"music","limit":0}"#,
        #"{"operation":"library_search","term":"music","offset":1}"#,
        #"{"operation":"catalog_search","term":"music","kinds":["song","song"]}"#,
        #"{"operation":"library_items","kind":"song","downloadedOnly":null}"#,
        #"{"operation":"library_item","kind":"song","identifier":""}"#,
        #"{"operation":"create_playlist","name":" "}"#,
        #"{"operation":"edit_playlist","identifier":"test"}"#,
        #"{"operation":"add_to_library","item":{"source":"catalog","kind":"artist","identifier":"test"}}"#,
        #"{"operation":"add_to_playlist","identifier":"list","item":{"source":"library","kind":"album","identifier":"test"}}"#,
        #"{"operation":"set_queue","items":[]}"#,
        #"{"operation":"set_queue","items":[{"source":"catalog","kind":"song","identifier":"test"}],"startIndex":1}"#,
        #"{"operation":"set_queue","items":[{"source":"catalog","kind":"song","identifier":"test","url":"file:///private"}]}"#,
        #"{"operation":"seek","seconds":-1}"#,
        #"{"operation":"set_repeat","repeatMode":"forever"}"#,
        #"{"operation":"authorization_status","unknown":true}"#
    ])
    func invalidRequestsFailBeforeNativeAccess(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinMusicRequest.decode(json) }
    }

    @Test
    func exactSourceIdentityAndPlaylistEditIntentSurviveRoundTrip() throws {
        let ref = HanlinMusicItemReference(source: .library, kind: .song, identifier: "i.test")
        var request = HanlinMusicRequest(operation: .editPlaylist)
        request.identifier = "p.native"; request.items = [ref, ref]
        let data = try JSONEncoder().encode(request)
        let roundTrip = try HanlinMusicRequest.decode(String(decoding: data, as: UTF8.self))
        #expect(roundTrip.items == [ref, ref])
        #expect(roundTrip.name == nil)
        request.items = []
        try request.validate()
        request.items = nil
        #expect(throws: (any Error).self) { try request.validate() }
        var invalid = HanlinMusicRequest(operation: .seek)
        invalid.seconds = .infinity
        #expect(throws: (any Error).self) { try invalid.validate() }
    }

    @Test
    func catalogSchemaMatchesNativeContractsAndExamplesAreValid() throws {
        let entries = HanlinAppleCapabilityCatalog.musicOperations
        #expect(Set(entries.map(\.operationID)) == Set(HanlinMusicOperation.allCases.map { "music." + $0.rawValue }))
        for operation in HanlinMusicOperation.allCases {
            let entry = try #require(entries.first { $0.operationID == "music." + operation.rawValue })
            let object = try entry.requestSchemaObject()
            let properties = try #require(object["properties"] as? [String: Any])
            #expect(Set(properties.keys) == operation.requestKeys)
            #expect(entry.requiredEntitlements.isEmpty)
            #expect(entry.mayRequestSystemPermission == (operation == .requestAuthorization))
            #expect(entry.requiresForeground == (operation == .requestAuthorization || operation.controlsPlayback))
            let example = try #require(entry.examples.first?.code)
            let prefix = "decode(#\""
            let start = try #require(example.range(of: prefix)?.upperBound)
            let end = try #require(example.range(of: "\"#)", range: start..<example.endIndex)?.lowerBound)
            let request = try HanlinMusicRequest.decode(String(example[start..<end]))
            #expect(request.operation == operation)
        }
    }

    @Test
    @MainActor
    func cancelledRequestNeverTouchesNativeMusicOrPrompts() async throws {
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleMusicService().execute(.init(operation: .requestAuthorization))
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    #if canImport(MusicKit) && (os(iOS) || os(macOS))
    @Test
    @MainActor
    func passiveAuthorizationMatchesOriginalNativeState() async throws {
        let before = MusicAuthorization.currentStatus
        let result = try await HanlinAppleMusicService().execute(.init(operation: .authorizationStatus))
        #expect(result.authorizationStatus == before.rawValue)
        #expect(MusicAuthorization.currentStatus == before)
        #expect(result.acknowledged == false && result.playback == nil && result.pages.isEmpty)
    }
    #endif
}
