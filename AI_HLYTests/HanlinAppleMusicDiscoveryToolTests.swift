import Foundation
import Testing
import HanlinScriptDeviceServices
import HanlinAgentActivityCore
#if canImport(AI_Hanlin)
@testable import AI_Hanlin
#else
@testable import HanlinMusicDiscoveryPresentation
#endif

@MainActor
@Suite("Original typed music discovery presentation")
struct HanlinAppleMusicDiscoveryToolTests {
    private typealias Block = HanlinAgentActivityCore.NativeUIBlock
    private let ui = HanlinAppleMusicDiscoveryPresentation(locale: Locale(identifier: "en_US_POSIX"))

    @Test
    func nativeMusicDatesURLsAndCatalogIdentitiesStayDistinct() throws {
        let item = musicItem(source: "catalog", url: "https://music.apple.com/il/album/native/123?i=456")
        var library = musicItem(source: "library", url: nil); library["releaseDate"] = "2026-12-04T12:30:00Z"
        let result: HanlinMusicResult = try dto(["operation": "catalog_search", "acknowledged": false, "warnings": [],
            "pages": [["kind": "song", "items": [item, library], "hasNextBatch": false]]])
        let children = all(ui.music(result))
        let rows = try #require(children.first { $0.type == .searchResults }?.items)
        #expect(rows.count == 2 && rows[0].id != rows[1].id)
        #expect(rows[0].title == "שיר מקורי" && rows[1].title == "שיר מקורי")
        #expect(rows[0].url == "https://music.apple.com/il/album/native/123?i=456")
        #expect(rows[1].url == nil)
        #expect(rows[0].actions.filter { $0.type == .openURL }.map(\.url) == [rows[0].url])
        #expect(rows[1].actions.allSatisfy { $0.type != .openURL })
        #expect(rows[1].body?.contains("2026") == true)
        #expect(result.pages[0].items[1].releaseDate != nil)
    }

    @Test
    func musicAcknowledgmentAndWarningArePreservedWithoutClaimingPlayback() throws {
        let result: HanlinMusicResult = try dto(["operation": "play", "acknowledged": true,
            "pages": [], "warnings": ["Native acknowledgment preceded cancellation."]])
        let block = try #require(ui.music(result).first)
        #expect(block.body == "Apple accepted the requested operation.")
        #expect(block.footnote == "Native acknowledgment preceded cancellation.")
        #expect(block.children.isEmpty)
        #expect(actions([block]).allSatisfy { $0.type != .nativeAppAction })
    }

    @Test
    func queueIdentifiersNeverCreateCatalogLinks() throws {
        let entry: [String: Any] = ["id": "queue-only-id", "title": "Queued", "nativeItemID": "999",
            "nativeItemKind": "song", "artworkURL": "https://example.com/native-artwork.jpg"]
        let result: HanlinMusicResult = try dto(["operation": "playback_status", "acknowledged": false,
            "pages": [], "warnings": [], "playback": ["status": "paused", "isPreparedToPlay": true,
                "entries": [entry], "currentEntry": entry, "seconds": 9.25]])
        let rendered = ui.music(result)
        #expect(actions(rendered).allSatisfy { $0.type != .openURL && $0.type != .nativeAppAction })
        #expect(actions(rendered).contains { $0.text == "queue-only-id" })
        #expect(all(rendered).flatMap(\.keyValues).contains { $0.key == "Playback status" && $0.value == "paused" })
    }

    @Test
    func nativeEmptyMusicPageAndPaginationStayVisible() throws {
        let result: HanlinMusicResult = try dto(["operation": "library_items", "acknowledged": false, "warnings": [],
            "pages": [["kind": "playlist", "items": [], "hasNextBatch": true, "nextOffset": 40]]])
        let rendered = ui.music(result)
        #expect(rendered.first?.body == "No music items were returned.")
        let page = try #require(all(rendered).first { $0.type == .searchResults })
        #expect(page.items.isEmpty)
        #expect(page.footnote == "More native results are available.")
        #expect(page.keyValues.contains { $0.key == "Next offset" && $0.value == "40" })
    }

    @Test
    func shazamRetainsOnlyNativeLinksAndCustomIdentity() throws {
        var item = shazamItem()
        let nativeURL = "https://music.apple.com/il/song/returned-native/456"
        item["appleMusicURL"] = nativeURL
        let result: HanlinShazamResult = try dto(shazamResult(item: item))
        let rendered = ui.shazam(result)
        let links = actions(rendered).filter { $0.type == .openURL }
        #expect(links.map(\.url) == [nativeURL])
        #expect(actions(rendered).contains { $0.text == "מזהה-קטלוג-פרטי" })
        #expect(all(rendered).flatMap(\.items).contains { $0.title == "זיהוי מקורי" })
        item.removeValue(forKey: "appleMusicURL")
        let noURL: HanlinShazamResult = try dto(shazamResult(item: item))
        // Even actual Apple Music/Shazam IDs are never expanded into guessed URLs.
        #expect(actions(ui.shazam(noURL)).allSatisfy { $0.type != .openURL })
    }

    @Test
    func shazamArtifactsAreNeverRenderedAsBase64() throws {
        let payload = Data("native binary output must not become a card body".utf8).base64EncodedString()
        let result: HanlinShazamResult = try dto(["operation": "generate_signature", "warnings": [],
            "signature": ["dataBase64": payload, "durationSeconds": 3.75],
            "slices": [["dataBase64": payload, "durationSeconds": 1.25]], "customCatalogBase64": payload])
        let rendered = ui.shazam(result)
        let encoded = String(decoding: try JSONEncoder().encode(rendered), as: UTF8.self)
        #expect(!encoded.contains(payload) && !encoded.contains("dataBase64") && !encoded.contains("customCatalogBase64"))
        #expect(all(rendered).flatMap(\.keyValues).contains { $0.key == "Signature duration" && $0.value.contains("3.75") })
        #expect(all(rendered).contains { $0.title == "Native signature slices" && $0.items.count == 1 })
    }

    @Test
    func shazamNoMatchStaysEmpty() throws {
        let result: HanlinShazamResult = try dto(["operation": "match_audio", "warnings": [], "slices": [],
            "match": ["status": "no_match", "queryDurationSeconds": 4, "catalog": catalog(), "items": []]])
        let rendered = ui.shazam(result)
        #expect(rendered[0].body == "No music match was returned.")
        #expect(all(rendered).flatMap(\.items).isEmpty)
        #expect(actions(rendered).allSatisfy { $0.type != .openURL })
    }

    @Test
    func allSixMusicAnalysesKeepNativeTimesAndSpecialValues() throws {
        let t = nativeTime(), range: [String: Any] = ["start": nativeTime(), "duration": nativeTime(value: "300", epoch: "0", seconds: 1)]
        let timed: [String: Any] = ["time": t, "value": ["finiteValue": 0.5]]
        let result: HanlinMusicUnderstandingResult = try dto(["operation": "analyze",
            "requestedAnalyses": ["instrument_activity", "loudness", "pace", "rhythm", "structure", "key"],
            "result": [
                "instrumentActivity": ["ranges": ["native-instrument": [range]], "activity": ["native-instrument": [timed]]],
                "loudness": ["integrated": ["time": t, "value": ["specialValue": "negative_infinity"]],
                             "peak": ["time": t, "value": ["specialValue": "positive_infinity"]],
                             "momentary": [timed], "shortTerm": []],
                "pace": [["range": range, "value": ["specialValue": "not_a_number"]]],
                "rhythm": ["beats": [t], "bars": [], "beatsPerMinute": ["finiteValue": 120]],
                "structure": ["sections": [range], "segments": [], "phrases": []],
                "key": [["range": range, "tonic": "C", "mode": "major"]]
            ]])
        let rendered = ui.musicUnderstanding(result), blocks = all(rendered)
        for name in ["Instrument activity", "Loudness", "Native pace", "Rhythm", "Musical structure", "Musical key"] {
            #expect(blocks.contains { $0.title == name })
        }
        #expect(blocks.flatMap(\.keyValues).contains { $0.key == "Integrated loudness" && $0.value == "−∞" })
        #expect(blocks.flatMap(\.keyValues).contains { $0.key == "Peak loudness" && $0.value == "+∞" })
        #expect(blocks.flatMap(\.items).contains { $0.title == "NaN" })
        #expect(actions(rendered).contains { $0.text?.contains("9007199254740993/300") == true && $0.text?.contains("epoch=9007199254740995") == true })
        #expect(actions(rendered).allSatisfy { $0.type != .openURL && $0.type != .previewFile })
    }

    @Test
    func missingAnalysisAndEmptyNativeObservationsStayDistinct() throws {
        let result: HanlinMusicUnderstandingResult = try dto(["operation": "analyze", "requestedAnalyses": ["pace", "rhythm"],
            "result": ["pace": []]])
        let blocks = all(ui.musicUnderstanding(result))
        #expect(blocks.contains { $0.title == "Native pace" && $0.body == "No native observations were returned." })
        #expect(blocks.contains { $0.title == "Rhythm" && $0.body == "Apple did not return a result for this requested analysis." })
    }

    @Test
    func nativeObservationPreviewIsBoundedAndReportsTotal() throws {
        let result: HanlinMusicUnderstandingResult = try dto(["operation": "analyze", "requestedAnalyses": ["rhythm"],
            "result": ["rhythm": ["beats": Array(repeating: nativeTime(), count: 70), "bars": []]]])
        let beats = try #require(all(ui.musicUnderstanding(result)).first { $0.title == "Beats" })
        #expect(beats.items.count == 64)
        #expect(beats.footnote == "Showing 64 of 70 native observations.")
        #expect(beats.keyValues.contains { $0.key == "Native observations" && $0.value == "70" })
        #expect(result.result?.rhythm?.beats.count == 70)
    }

    @Test
    func capabilityPresenceDoesNotPromiseModelReadiness() throws {
        let result: HanlinMusicUnderstandingResult = try dto(["operation": "capabilities", "requestedAnalyses": [],
            "capabilities": ["apiAvailable": true, "declaredAnalyses": ["loudness"], "minimumOSVersion": "27.0",
                "modelReadiness": "notExposedByNativeAPI"]])
        let block = try #require(ui.musicUnderstanding(result).first)
        #expect(block.body == "Model readiness is not reported by Apple.")
        #expect(block.keyValues.contains { $0.key == "Native API available" && $0.value == "Yes" })
        #expect(block.actions.isEmpty)
    }

    @Test
    func videoEmptyHighlightsRetainLevelsAndSourceIdentity() throws {
        let range: [String: Any] = ["start": nativeTime(), "duration": nativeTime(value: "300", epoch: "0", seconds: 1)]
        let result: HanlinMediaIntelligenceResult = try dto(["operation": "highlights", "sourceIdentifier": "וידאו-מקורי",
            "highlights": [], "levels": [["timeRange": range, "nativeLevel": "0.25", "finiteLevel": 0.25]]])
        let rendered = ui.mediaIntelligence(result)
        #expect(rendered[0].body == "Apple returned no highlight ranges for this video.")
        #expect(all(rendered).contains { $0.title == "Native highlight levels" && $0.items.count == 1 && $0.items[0].title == "0.25" })
        #expect(actions(rendered).contains { $0.text == "וידאו-מקורי" })
        #expect(actions(rendered).allSatisfy { $0.type != .openURL && $0.type != .previewFile })
    }

    @Test
    func issuedSourceReferenceIsUsedVerbatimAndNeverDerivedFromIdentifier() throws {
        let file = HanlinAgentActivityCore.NativeUIFileReference(virtualPath: "authorized/original.mov",
            fileName: "original.mov", mimeType: "video/quicktime", byteCount: 37542, sha256: String(repeating: "a", count: 64))
        let result: HanlinMediaIntelligenceResult = try dto(["operation": "key_frame", "sourceIdentifier": "not-a-path-or-handle",
            "keyFrame": nativeTime(value: "0", epoch: "0", seconds: 0)])
        #expect(actions(ui.mediaIntelligence(result)).allSatisfy { $0.type != .previewFile })
        let rendered = ui.mediaIntelligence(result, sourceFile: file)
        #expect(actions(rendered).filter { $0.type == .previewFile || $0.type == .shareFile }.allSatisfy { $0.file == file })
        #expect(actions(rendered).filter { $0.type == .previewFile }.count == 1)
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(result)) as? [String: Any])
        json["hostSourceFile"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(file))
        let encoded = String(decoding: try JSONSerialization.data(withJSONObject: json), as: UTF8.self)
        #expect(try HanlinAppleMusicDiscoveryPresentation.sourceFile(encoded) == file)
        #expect(actions(rendered).contains { $0.text?.contains("0/300 s") == true })
    }

    @Test(arguments: ["javascript:alert(1)", "data:text/plain,untrusted", "file:///private/media.mov"])
    func unsafeURLSchemesDoNotBecomeOpenOrArtworkActions(_ url: String) throws {
        var item = musicItem(source: "catalog", url: url); item["artworkURL"] = url
        let result: HanlinMusicResult = try dto(["operation": "catalog_item", "acknowledged": false,
            "warnings": [], "pages": [], "item": item])
        let rendered = ui.music(result)
        #expect(actions(rendered).allSatisfy { $0.type != .openURL })
        #expect(all(rendered).flatMap(\.items).allSatisfy { $0.url == nil && $0.imageURL == nil })
    }

    @Test(arguments: [-0.125, 0.000123, 0.125, 1.875])
    func musicDateTransportPreservesNativeFractions(seconds: Double) throws {
        var input: HanlinMusicResult = try dto([
            "operation": "catalog_item", "acknowledged": false,
            "warnings": ["Native warning"], "pages": [],
            "item": musicItem(source: "catalog", url: "https://music.apple.com/il/song/native/456")
        ])
        var item = try #require(input.item)
        let release = Date(timeIntervalSinceReferenceDate: seconds)
        let added = Date(timeIntervalSinceReferenceDate: seconds + 3_600)
        item.releaseDate = release
        item.libraryAddedDate = added
        item.hasLyrics = false
        input.item = item

        let encoded = try HanlinAppleJSONValueTransport.encodedDTOData(input)
        let decoded: HanlinMusicResult = try HanlinAppleMusicDiscoveryPresentation.decode(
            String(decoding: encoded, as: UTF8.self))
        let returned = try #require(decoded.item)
        let returnedRelease = try #require(returned.releaseDate)
        let returnedAdded = try #require(returned.libraryAddedDate)
        #expect(abs(returnedRelease.timeIntervalSince(release)) < 0.000_001)
        #expect(abs(returnedAdded.timeIntervalSince(added)) < 0.000_001)
        #expect(returned.reference == item.reference)
        #expect(returned.url == item.url && returned.hasLyrics == false)
        #expect(returned.durationSeconds == item.durationSeconds)
        #expect(decoded.warnings == input.warnings && decoded.acknowledged == false)
        let rendered = ui.music(decoded)
        #expect(rendered.first?.footnote == "Native warning")
        #expect(actions(rendered).filter { $0.type == .openURL }.map(\.url) == [item.url])

        // Keep the original defect observable: the old whole-second encoder
        // loses a represented native fraction before presentation receives it.
        let legacy = JSONEncoder()
        legacy.dateEncodingStrategy = .iso8601
        let legacyDecoded: HanlinMusicResult = try HanlinAppleMusicDiscoveryPresentation.decode(
            String(decoding: try legacy.encode(input), as: UTF8.self))
        let legacyDate = try #require(legacyDecoded.item?.releaseDate)
        #expect(abs(legacyDate.timeIntervalSince(release)) > 0.000_01)
    }

    @Test(arguments: ["2001-01-01T00:00:00Z", "2026-12-04T12:30:00+02:00"])
    func musicDateTransportRetainsLegacyISOInput(text: String) throws {
        var item = musicItem(source: "library", url: nil)
        item["releaseDate"] = text
        let data = try JSONSerialization.data(withJSONObject: [
            "operation": "library_item", "acknowledged": false,
            "warnings": [], "pages": [], "item": item
        ] as [String: Any])
        let legacy = JSONDecoder()
        legacy.dateDecodingStrategy = .iso8601
        let expected = try legacy.decode(HanlinMusicResult.self, from: data)
        let decoded: HanlinMusicResult = try HanlinAppleMusicDiscoveryPresentation.decode(
            String(decoding: data, as: UTF8.self))
        #expect(decoded.item?.releaseDate == expected.item?.releaseDate)
        #expect(decoded.item?.libraryAddedDate == nil)
        #expect(decoded.item?.reference == expected.item?.reference)
        #expect(actions(ui.music(decoded)).allSatisfy { $0.type != .openURL })
    }

    @Test(arguments: [false, true])
    func musicDateTransportRejectsMalformedOrNumericDates(numeric: Bool) throws {
        var item = musicItem(source: "catalog", url: nil)
        item["releaseDate"] = numeric ? 123.5 as Any : "not-a-date" as Any
        let data = try JSONSerialization.data(withJSONObject: [
            "operation": "catalog_item", "acknowledged": false,
            "warnings": [], "pages": [], "item": item
        ] as [String: Any])
        #expect(throws: (any Error).self) {
            let _: HanlinMusicResult = try HanlinAppleMusicDiscoveryPresentation.decode(
                String(decoding: data, as: UTF8.self))
        }
    }

    private func dto<T: Decodable>(_ value: [String: Any]) throws -> T {
        try HanlinAppleMusicDiscoveryPresentation.decode(String(decoding: JSONSerialization.data(withJSONObject: value), as: UTF8.self))
    }
    private func all(_ blocks: [Block]) -> [Block] { blocks + blocks.flatMap { all($0.children) } }
    private func actions(_ blocks: [Block]) -> [HanlinAgentActivityCore.NativeUIAction] {
        all(blocks).flatMap { $0.actions + $0.items.flatMap(\.actions) }
    }
    private func musicItem(source: String, url: String?) -> [String: Any] {
        var value: [String: Any] = ["reference": ["source": source, "kind": "song", "identifier": "same-native-id"],
            "title": "שיר מקורי", "subtitle": "אמן · Artist", "genreNames": ["native genre"], "durationSeconds": 123.5]
        if let url { value["url"] = url }
        return value
    }
    private func catalog() -> [String: Any] { ["source": "custom", "minimumQueryDurationSeconds": 3, "maximumQueryDurationSeconds": 12] }
    private func shazamItem() -> [String: Any] {
        ["customIdentifier": "מזהה-קטלוג-פרטי", "shazamID": "123", "appleMusicID": "456", "title": "זיהוי מקורי",
         "artist": "אמן מקורי", "genres": [], "explicitContent": false, "matchOffsetSeconds": 1.5,
         "predictedCurrentMatchOffsetSeconds": 1.75, "frequencySkew": 0, "confidence": 0.875]
    }
    private func shazamResult(item: [String: Any]) -> [String: Any] {
        ["operation": "match_signature", "warnings": [], "slices": [],
         "match": ["status": "match", "queryDurationSeconds": 4, "catalog": catalog(), "items": [item]]]
    }
    private func nativeTime(value: String = "9007199254740993", epoch: String = "9007199254740995", seconds: Double = 30_023_997_515_803.31) -> [String: Any] {
        ["value": value, "timescale": 300, "epoch": epoch, "flags": 1, "kind": "numeric", "seconds": seconds]
    }
}
