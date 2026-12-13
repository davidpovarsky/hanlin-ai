import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(MusicKit)
@preconcurrency import MusicKit
#endif

@Suite(.serialized)
struct HanlinAppleMusicInputAdmissionTests {
    private func budget(wire: Int = 4_096, string: Int = 64,
                        total: Int = 256, elements: Int = 16) -> HanlinAppleMusicInputBudget {
        .init(maximumRequestJSONBytes: wire, maximumStringUTF8Bytes: string,
              maximumTotalStringUTF8Bytes: total, maximumCollectionElements: elements)
    }

    private func expectMusicError(_ reason: String, _ body: () throws -> Void) {
        do {
            try body()
            Issue.record("Expected music_\(reason)")
        } catch HanlinAppleDeviceServiceError.invalidRequest(let value) {
            #expect(value == "music_" + reason)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test(arguments: 0..<8)
    func invalidPoliciesFailBeforeParsingEncodingAndTrimming(_ index: Int) {
        let invalid = index.isMultiple(of: 2) ? 0 : -1
        let policy = budget(wire: index / 2 == 0 ? invalid : 4_096,
                            string: index / 2 == 1 ? invalid : 64,
                            total: index / 2 == 2 ? invalid : 256,
                            elements: index / 2 == 3 ? invalid : 16)
        expectMusicError("invalid_input_budget") { try policy.validateWireByteCount(0) }
        expectMusicError("invalid_input_budget") { _ = try HanlinMusicRequest.decode("{", inputBudget: policy) }
        var request = HanlinMusicRequest(operation: .seek)
        request.seconds = .nan
        expectMusicError("invalid_input_budget") { try request.validate(inputBudget: policy) }
        let item = HanlinMusicItemReference(source: .library, kind: .song, identifier: " ")
        expectMusicError("invalid_input_budget") { try item.validate(inputBudget: policy) }
    }

    @Test
    func publicWireValidatorAcceptsExactAndRejectsNegativeOrExcessCounts() throws {
        let policy = budget(wire: 32)
        try policy.validateWireByteCount(0)
        try policy.validateWireByteCount(32)
        expectMusicError("request_json_byte_limit") { try policy.validateWireByteCount(33) }
        expectMusicError("request_json_byte_limit") { try policy.validateWireByteCount(-1) }
        try budget(wire: .max).validateWireByteCount(.max)
    }

    @Test(arguments: ["{bad", "é{", "🎵{"])
    func wireLimitPrecedesMalformedJSON(_ json: String) {
        expectMusicError("request_json_byte_limit") {
            _ = try HanlinMusicRequest.decode(json, inputBudget: budget(wire: json.utf8.count - 1))
        }
        #expect(throws: (any Error).self) {
            try HanlinMusicRequest.decode(json, inputBudget: budget(wire: json.utf8.count))
        }
    }

    @Test
    func exactRawUTF8BoundaryPreservesNativeIdentifier() throws {
        var request = HanlinMusicRequest(operation: .catalogItem)
        request.kind = .song; request.identifier = "é🎵"
        let encoded = try JSONEncoder().encode(request)
        let json = String(decoding: encoded, as: UTF8.self)
        let policy = budget(wire: encoded.count, string: 6, total: 6)
        let decoded = try HanlinMusicRequest.decode(json, inputBudget: policy)
        #expect(decoded.identifier == "é🎵")
        expectMusicError("request_json_byte_limit") {
            _ = try HanlinMusicRequest.decode(json + " ", inputBudget: policy)
        }
    }

    @Test(arguments: ["term", "identifier", "name", "description", "authorDisplayName", "item", "items"])
    func eachCallerStringIsBoundBeforeTrimAndEncoding(_ field: String) throws {
        let text = "\t🎵\n"
        var request: HanlinMusicRequest
        switch field {
        case "term": request = .init(operation: .catalogSearch); request.term = text
        case "identifier": request = .init(operation: .catalogItem); request.kind = .song; request.identifier = text
        case "name": request = .init(operation: .createPlaylist); request.name = text
        case "description": request = .init(operation: .editPlaylist); request.identifier = "p"; request.description = text
        case "authorDisplayName": request = .init(operation: .editPlaylist); request.identifier = "p"; request.authorDisplayName = text
        case "item":
            request = .init(operation: .addToLibrary)
            request.item = .init(source: .catalog, kind: .song, identifier: text)
        default:
            request = .init(operation: .setQueue)
            request.items = [.init(source: .library, kind: .song, identifier: text)]
        }
        let accepted = budget(string: 6)
        try request.validate(inputBudget: accepted)
        expectMusicError("string_utf8_byte_limit") { try request.validate(inputBudget: budget(string: 5)) }
        let data = try JSONEncoder().encode(request)
        let json = String(decoding: data, as: UTF8.self)
        expectMusicError("string_utf8_byte_limit") { _ = try HanlinMusicRequest.decode(json, inputBudget: budget(string: 5)) }
    }

    @Test
    func aggregateUTF8ChargesRepeatedValuesAndSeparateFields() throws {
        var request = HanlinMusicRequest(operation: .editPlaylist)
        request.identifier = "p"; request.name = "n"; request.description = "é"; request.authorDisplayName = "ab"
        let item = HanlinMusicItemReference(source: .library, kind: .song, identifier: "🎵")
        request.items = [item, item]
        try request.validate(inputBudget: budget(string: 4, total: 14))
        expectMusicError("total_string_utf8_byte_limit") { try request.validate(inputBudget: budget(string: 4, total: 13)) }
        let data = try JSONEncoder().encode(request)
        expectMusicError("total_string_utf8_byte_limit") {
            _ = try HanlinMusicRequest.decode(String(decoding: data, as: UTF8.self), inputBudget: budget(string: 4, total: 13))
        }
    }

    @Test(arguments: ["kinds", "items", "mixed"])
    func typedCollectionsAreCountedBeforeElementWalk(_ field: String) {
        var request = HanlinMusicRequest(operation: .setQueue)
        let empty = HanlinMusicItemReference(source: .catalog, kind: .song, identifier: "")
        if field == "kinds" {
            request = .init(operation: .catalogSearch); request.term = "p"
            request.kinds = [.song, .album, .artist]
        } else if field == "items" { request.items = [empty, empty, empty] }
        else { request.item = empty; request.items = [empty, empty] }
        expectMusicError("collection_element_limit") { try request.validate(inputBudget: budget(elements: 2)) }
    }

    @Test(arguments: ["kinds", "items", "mixed"])
    func rawArrayCountsPrecedeTypedElementBridging(_ field: String) {
        let json: String
        switch field {
        case "kinds": json = #"{"operation":"catalog_search","term":"p","kinds":[0,0,0]}"#
        case "items": json = #"{"operation":"set_queue","items":[0,0,0]}"#
        default: json = #"{"operation":"set_queue","item":{},"items":[0,0]}"#
        }
        expectMusicError("collection_element_limit") { _ = try HanlinMusicRequest.decode(json, inputBudget: budget(elements: 2)) }
        #expect(throws: (any Error).self) { try HanlinMusicRequest.decode(json, inputBudget: budget(elements: 3)) }
    }

    @Test
    func emptyStringsCannotBypassElementAdmission() {
        var request = HanlinMusicRequest(operation: .setQueue)
        let empty = HanlinMusicItemReference(source: .catalog, kind: .song, identifier: "")
        request.items = [empty, empty, empty]
        expectMusicError("collection_element_limit") { try request.validate(inputBudget: budget(elements: 2)) }
        expectMusicError("empty_identifier") { try request.validate(inputBudget: budget(elements: 3)) }
    }

    @Test
    func escapedSerializedBytesHaveAnIndependentExactBoundary() throws {
        var request = HanlinMusicRequest(operation: .createPlaylist)
        request.name = "a"; request.description = "\\\n\"/\u{0000}"
        let data = try JSONEncoder().encode(request)
        let textBytes = 1 + (request.description?.utf8.count ?? 0)
        #expect(data.count > textBytes)
        let exact = budget(wire: data.count, string: textBytes, total: textBytes)
        try request.validate(inputBudget: exact)
        let decoded = try HanlinMusicRequest.decode(String(decoding: data, as: UTF8.self), inputBudget: exact)
        #expect(decoded.description == request.description)
        expectMusicError("request_json_byte_limit") {
            try request.validate(inputBudget: budget(wire: data.count - 1, string: textBytes, total: textBytes))
        }
    }

    @Test
    func nestedAndStandaloneReferencesHonorTrustedPolicy() throws {
        let item = HanlinMusicItemReference(source: .library, kind: .song, identifier: "é🎵")
        let accepted = budget(string: 6, total: 6, elements: 1)
        try item.validate(inputBudget: accepted)
        var request = HanlinMusicRequest(operation: .setQueue); request.items = [item]
        try request.validate(inputBudget: accepted)
        expectMusicError("string_utf8_byte_limit") { try item.validate(inputBudget: budget(string: 5)) }
        expectMusicError("string_utf8_byte_limit") { try request.validate(inputBudget: budget(string: 5)) }
    }

    @Test
    func identityOrderDuplicatesAndEmptyEditIntentSurviveAdmission() throws {
        let library = HanlinMusicItemReference(source: .library, kind: .song, identifier: "same")
        let catalog = HanlinMusicItemReference(source: .catalog, kind: .song, identifier: "same")
        var request = HanlinMusicRequest(operation: .editPlaylist)
        request.identifier = "p"; request.items = [library, catalog, library]
        let data = try JSONEncoder().encode(request)
        let decoded = try HanlinMusicRequest.decode(String(decoding: data, as: UTF8.self),
                                                    inputBudget: budget(string: 4, total: 13, elements: 3))
        #expect(decoded.items == [library, catalog, library])
        #expect(decoded.name == nil)
        request.items = []
        try request.validate(inputBudget: budget(string: 1, total: 1, elements: 1))
        request.items = nil
        expectMusicError("playlist_edit_required") { try request.validate(inputBudget: budget()) }
    }

    @Test
    func nativePagingValuesAndOptionalDefaultsAreNotCollectionBudgets() throws {
        var request = HanlinMusicRequest(operation: .catalogSearch)
        request.term = "p"; request.limit = .max; request.offset = .max
        let policy = budget(wire: 512, string: 1, total: 1, elements: 1)
        try request.validate(inputBudget: policy)
        let data = try JSONEncoder().encode(request)
        let decoded = try HanlinMusicRequest.decode(String(decoding: data, as: UTF8.self), inputBudget: policy)
        #expect(decoded.limit == Int.max && decoded.offset == Int.max && decoded.kinds == nil)
        var library = HanlinMusicRequest(operation: .libraryItems); library.kind = .song
        try library.validate(inputBudget: policy)
        #expect(library.downloadedOnly == nil && library.limit == nil && library.offset == nil)
        library.downloadedOnly = false
        let libraryData = try JSONEncoder().encode(library)
        let libraryDecoded = try HanlinMusicRequest.decode(String(decoding: libraryData, as: UTF8.self), inputBudget: policy)
        #expect(libraryDecoded.downloadedOnly == false)
    }

    @Test
    func remainingCountersCannotOverflowOrAcceptNegativeCharges() throws {
        var admission = try HanlinAppleMusicInputAdmission(budget: budget(total: .max, elements: .max))
        try admission.chargeCollection(.max)
        try admission.chargeCollection(0)
        #expect(admission.remainingCollectionElements == 0)
        expectMusicError("collection_element_limit") { try admission.chargeCollection(1) }
        expectMusicError("collection_element_limit") { try admission.chargeCollection(.max) }
        expectMusicError("collection_element_limit") { try admission.chargeCollection(-1) }
        #expect(admission.remainingCollectionElements == 0)
        try admission.chargeString("🎵")
        #expect(admission.remainingStringUTF8Bytes == Int.max - 4)
        try admission.chargeString(nil)
        try admission.chargeString("")
        #expect(admission.remainingStringUTF8Bytes == Int.max - 4)
    }

    @Test(arguments: 0..<6)
    func originalUnknownNullAndSemanticRejectionsRemain(_ index: Int) {
        let values = [
            (#"{"operation":"play","inputBudget":{}}"#, "unknown_or_irrelevant_field"),
            (#"{"operation":"catalog_search","term":null}"#, "explicit_null_not_supported"),
            (#"{"operation":"add_to_library","item":{"source":"catalog","kind":"song","identifier":"a","url":"x"}}"#, "unknown_or_irrelevant_field"),
            (#"{"operation":"catalog_search","term":" "}"#, "empty_term"),
            (#"{"operation":"set_queue","items":[]}"#, "playable_items_required"),
            (#"{"operation":"seek","seconds":-1}"#, "finite_nonnegative_seconds_required")
        ]
        let value = values[index]
        expectMusicError(value.1) { _ = try HanlinMusicRequest.decode(value.0, inputBudget: budget()) }
    }

    @Test
    @MainActor
    func originalAndRequiredBudgetFunctionReferencesRemainAvailable() throws {
        let decode: (String) throws -> HanlinMusicRequest = HanlinMusicRequest.decode
        let decodeWithBudget: (String, HanlinAppleMusicInputBudget) throws -> HanlinMusicRequest = HanlinMusicRequest.decode(_:inputBudget:)
        let request = try decode(#"{"operation":"authorization_status"}"#)
        let validate: () throws -> Void = request.validate
        let validateWithBudget: (HanlinAppleMusicInputBudget) throws -> Void = request.validate(inputBudget:)
        try validate(); try validateWithBudget(budget())
        let required = try decodeWithBudget(#"{"operation":"authorization_status"}"#, budget())
        #expect(required.operation == request.operation)
        let item = HanlinMusicItemReference(source: .catalog, kind: .song, identifier: "a")
        let validateItem: () throws -> Void = item.validate
        let validateItemWithBudget: (HanlinAppleMusicInputBudget) throws -> Void = item.validate(inputBudget:)
        try validateItem(); try validateItemWithBudget(budget())
        let execute: @MainActor (HanlinMusicRequest) async throws -> HanlinMusicResult = HanlinAppleMusicService().execute
        let executeWithBudget: @MainActor (HanlinMusicRequest, HanlinAppleMusicInputBudget) async throws -> HanlinMusicResult = HanlinAppleMusicService().execute(_:inputBudget:)
        _ = execute; _ = executeWithBudget
    }

    @Test(arguments: HanlinMusicOperation.allCases)
    @MainActor
    func everyOperationRejectsInvalidPolicyBeforeNativeMusic(_ operation: HanlinMusicOperation) async {
        do {
            _ = try await HanlinAppleMusicService().execute(.init(operation: operation), inputBudget: budget(wire: 0))
            Issue.record("Invalid policy reached native Music operation \(operation)")
        } catch HanlinAppleDeviceServiceError.invalidRequest(let value) {
            #expect(value == "music_invalid_input_budget")
        } catch { Issue.record("Unexpected error: \(error)") }
    }

    @Test
    @MainActor
    func cancelledRequiredBudgetCallDoesNotValidateOrPrompt() async throws {
        let invalid = budget(wire: 0)
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleMusicService().execute(.init(operation: .requestAuthorization), inputBudget: invalid)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    #if canImport(MusicKit) && (os(iOS) || os(macOS))
    @Test
    @MainActor
    func requiredBudgetPassiveAuthorizationMatchesOriginalNativeState() async throws {
        let before = MusicAuthorization.currentStatus
        let result = try await HanlinAppleMusicService().execute(.init(operation: .authorizationStatus), inputBudget: budget())
        #expect(result.authorizationStatus == before.rawValue)
        #expect(MusicAuthorization.currentStatus == before)
        #expect(result.acknowledged == false && result.playback == nil && result.pages.isEmpty)
    }
    #endif
}
