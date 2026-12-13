import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original Shazam raw reference admission")
struct HanlinAppleShazamRequestAdmissionTests {
    private static func budget(count: Int) -> HanlinAppleMediaInputBudget {
        .init(maximumInlineInputByteCount: 64, maximumTotalInlineInputByteCount: 128,
              maximumFileInputByteCount: 64, maximumTotalSnapshotByteCount: 256,
              maximumInputCount: count, maximumRequestOverheadByteCount: 16_384)
    }

    /// These bytes are a request-validation fixture, not a native SHSignature.
    /// No test invokes a Shazam service, catalog, matching, or network operation.
    private static func row(_ index: Int) -> [String: Any] {
        ["identifier": "ref-\(index)", "signatureBase64": "AQ==",
         "title": "כותרת \(index)", "subtitle": "row-\(index)", "artist": "Hanlin"]
    }

    private static func raw(_ references: Any) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: [
            "operation": "create_catalog", "references": references
        ], options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }

    private static func reason(_ body: () throws -> Void) -> String? {
        do {
            try body()
            return nil
        } catch HanlinAppleDeviceServiceError.invalidRequest(let reason) {
            return reason
        } catch {
            return "unexpected_error: \(error)"
        }
    }

    @Test(arguments: [1, 2, 4])
    func exactCustomCountPreservesReferenceOrderAndMetadata(count: Int) throws {
        let order = Array((0..<count).reversed())
        let json = try Self.raw(order.map(Self.row))
        let result = try HanlinShazamRequest.decode(json, inputBudget: Self.budget(count: count))
        let references = try #require(result.references)
        #expect(references.map(\.identifier) == order.map { "ref-\($0)" })
        let titles: [String?] = order.map { "כותרת \($0)" }
        let subtitles: [String?] = order.map { "row-\($0)" }
        #expect(references.map(\.title) == titles)
        #expect(references.map(\.subtitle) == subtitles)
        #expect(references.allSatisfy { $0.signatureBase64 == "AQ==" && $0.artist == "Hanlin" })
        #expect(result.operation == .createCatalog)
        #expect(!result.usesNetwork)
    }

    @Test(arguments: [0, 1, 2])
    func excessiveMalformedRowsStopBeforeTypedArrayBridge(shape: Int) throws {
        let rows: [Any]
        switch shape {
        case 0: rows = [1, 2]
        case 1: rows = [NSNull(), NSNull()]
        default: rows = [[Any](), [Any]()]
        }
        let json = try Self.raw(rows)
        let error = Self.reason {
            _ = try HanlinShazamRequest.decode(json, inputBudget: Self.budget(count: 1))
        }
        #expect(error == "media_input_count_limit_exceeded")
    }

    @Test(arguments: [0, 1, 2])
    func excessiveObjectRowsStopBeforeRowKeysAndCodable(shape: Int) throws {
        let badRow: [String: Any]
        switch shape {
        case 0: badRow = ["unknown": 1]
        case 1: badRow = ["identifier": "bad", "signatureBase64": NSNull()]
        default: badRow = [:]
        }
        let json = try Self.raw([Self.row(0), badRow])
        let error = Self.reason {
            _ = try HanlinShazamRequest.decode(json, inputBudget: Self.budget(count: 1))
        }
        #expect(error == "media_input_count_limit_exceeded")
    }

    @Test(arguments: ["false", "1", "\"rows\"", "{}", "[1]", "[null]", "[[]]"])
    func admittedCountKeepsOriginalArrayShapeError(fragment: String) {
        let json = #"{"operation":"create_catalog","references":"# + fragment + "}"
        let error = Self.reason {
            _ = try HanlinShazamRequest.decode(json, inputBudget: Self.budget(count: 1))
        }
        #expect(error == "shazam_invalid_references")
    }

    @Test(arguments: [0, 1, 2, 3, 4])
    func admittedArrayKeepsOriginalEmptyNullKeyIdentityAndBase64Errors(choice: Int) throws {
        var first = Self.row(0)
        let rows: [[String: Any]]
        let expected: String
        switch choice {
        case 0:
            rows = []
            expected = "shazam_references_required"
        case 1:
            first["title"] = NSNull()
            rows = [first]
            expected = "shazam_explicit_null_not_supported"
        case 2:
            first["extra"] = 1
            rows = [first]
            expected = "shazam_unknown_or_irrelevant_field"
        case 3:
            rows = [first, first]
            expected = "shazam_unique_reference_identifiers_required"
        default:
            first["signatureBase64"] = "??"
            rows = [first]
            expected = "shazam_reference_signature_requires_nonempty_base64"
        }
        let json = try Self.raw(rows)
        let error = Self.reason {
            _ = try HanlinShazamRequest.decode(json, inputBudget: Self.budget(count: 2))
        }
        #expect(error == expected)
    }

    @Test
    func rawAndTypedExcessCountUseSameOriginalError() throws {
        let policy = Self.budget(count: 1)
        var request = HanlinShazamRequest(operation: .createCatalog)
        request.references = [
            .init(identifier: "ref-0", signatureBase64: "AQ=="),
            .init(identifier: "ref-1", signatureBase64: "AQ==")
        ]
        let typed = Self.reason { try request.validate(inputBudget: policy) }
        let json = try Self.raw([Self.row(0), Self.row(1)])
        let raw = Self.reason { _ = try HanlinShazamRequest.decode(json, inputBudget: policy) }
        #expect(typed == "media_input_count_limit_exceeded")
        #expect(raw == typed)
    }

    @Test(arguments: [1, 2])
    func externalAudioReservationRetainsTypedCountAndOperationPrecedence(count: Int) throws {
        let policy = Self.budget(count: 2)
        var request = HanlinShazamRequest(operation: .createCatalog)
        request.references = (0..<count).map {
            .init(identifier: "ref-\($0)", signatureBase64: "AQ==")
        }
        let typed = Self.reason {
            try request.validate(externalAudioProvided: true, inputBudget: policy)
        }
        let json = try Self.raw((0..<count).map(Self.row))
        let raw = Self.reason {
            _ = try HanlinShazamRequest.decode(json, externalAudioProvided: true, inputBudget: policy)
        }
        // create_catalog never consumes audio. The original typed admission
        // nevertheless reserves the supplied slot before that semantic error.
        let expected = count == 1 ? "shazam_audio_not_used_by_operation" : "media_input_count_limit_exceeded"
        #expect(typed == expected)
        #expect(raw == typed)
    }

    @Test(arguments: [64, 65])
    func originalStandardReferenceCountHasExactBoundary(count: Int) throws {
        let json = try Self.raw((0..<count).map(Self.row))
        if count == 64 {
            let result = try HanlinShazamRequest.decode(json)
            #expect(result.references?.count == 64)
            #expect(result.references?.last?.identifier == "ref-63")
        } else {
            let error = Self.reason { _ = try HanlinShazamRequest.decode(json) }
            #expect(error == "media_input_count_limit_exceeded")
        }
    }

    @Test(arguments: [0, -1, Int.max])
    func invalidPolicyStopsBeforeExternalSlotSubtraction(count: Int) throws {
        let json = try Self.raw([Self.row(0)])
        let error = Self.reason {
            _ = try HanlinShazamRequest.decode(json, externalAudioProvided: true,
                                               inputBudget: Self.budget(count: count))
        }
        let expected = count == Int.max ? "media_input_budget_arithmetic_overflow" : "media_positive_input_budget_required"
        #expect(error == expected)
    }

    @Test(arguments: ["catalog_info", "generate_signature"])
    func irrelevantReferencesStillFailOriginalTopLevelAdmission(operation: String) {
        let json = #"{"operation":""# + operation + #"","references":[1,2]}"#
        let error = Self.reason {
            _ = try HanlinShazamRequest.decode(json, inputBudget: Self.budget(count: 1))
        }
        #expect(error == "shazam_unknown_or_irrelevant_field")
    }
}
