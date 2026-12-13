import Foundation
import Testing
@testable import HanlinScriptDeviceServices

#if canImport(Photos) && canImport(ImageIO)
import Photos
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

@Suite("PhotoKit original input admission", .serialized)
struct HanlinApplePhotosInputAdmissionTests {
    private func budget(inline: Int = 4, totalInline: Int = 8, file: Int = 32,
                        total: Int = 64, count: Int = 4, overhead: Int = 4_096) -> HanlinAppleMediaInputBudget {
        .init(maximumInlineInputByteCount: inline, maximumTotalInlineInputByteCount: totalInline,
            maximumFileInputByteCount: file, maximumTotalSnapshotByteCount: total,
            maximumInputCount: count, maximumRequestOverheadByteCount: overhead)
    }

    private func request(_ count: Int, inline: [String]? = nil) -> HanlinPhotosOperationRequest {
        var value = HanlinPhotosOperationRequest(operation: .createAsset)
        value.resources = (0..<count).map { .init(type: $0 == 0 ? PHAssetResourceType.photo.rawValue : PHAssetResourceType.pairedVideo.rawValue) }
        value.inputsBase64 = inline
        return value
    }

    private func expectFailure(_ reason: String, _ body: () throws -> Void) {
        do { try body(); Issue.record("Expected admission failure: \(reason)") }
        catch { #expect(String(describing: error).contains(reason)) }
    }

    private func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("photos-admission-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }

    private func png() throws -> Data {
        let space = CGColorSpaceCreateDeviceRGB()
        let context = try #require(CGContext(data: nil, width: 8, height: 6, bitsPerComponent: 8,
            bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.2, green: 0.6, blue: 0.8, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 6))
        let image = try #require(context.makeImage())
        let bytes = NSMutableData()
        let output = try #require(CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(output, image, nil)
        #expect(CGImageDestinationFinalize(output))
        return bytes as Data
    }

    private func bytes(_ snapshot: HanlinAppleResourceSnapshot) throws -> Data {
        switch snapshot.input {
        case .data(let data): return data
        case .fileURL(let url): return try Data(contentsOf: url)
        }
    }

    @Test(arguments: [false, true])
    func wireAdmissionPrecedesParsingAndPreservesExactBoundary(_ external: Bool) throws {
        let policy = budget(overhead: 256)
        let json = external
            ? #"{"operation":"create_asset","resources":[{"type":1}]}"#
            : #"{"operation":"create_asset","resources":[{"type":1}],"inputsBase64":["AQ=="]}"#
        let maximum = external ? policy.maximumRequestOverheadByteCount : try policy.maximumRequestByteCount()
        let exact = json + String(repeating: " ", count: maximum - json.utf8.count)
        let value = try HanlinPhotosOperationRequest.decode(exact, externalInputCount: external ? 1 : 0, inputBudget: policy)
        #expect(value.operation == .createAsset)
        expectFailure("request_byte_limit_exceeded") {
            _ = try HanlinPhotosOperationRequest.decode(exact + " ", externalInputCount: external ? 1 : 0, inputBudget: policy)
        }
        expectFailure("request_byte_limit_exceeded") {
            _ = try HanlinPhotosOperationRequest.decode(String(repeating: "?", count: maximum + 1),
                externalInputCount: external ? 1 : 0, inputBudget: policy)
        }
    }

    @Test(arguments: ["caption", "keywords", "queryIDs", "resourceFilename", "changeToken", "arrayCount"])
    func typedMetadataIsBoundedBeforeEncodingOrTokenDecode(_ field: String) {
        let huge = String(repeating: "אב🙂", count: 80)
        var value = HanlinPhotosOperationRequest(operation: .authorizationStatus)
        switch field {
        case "caption", "keywords":
            value.operation = .updateAssets; value.assetIDs = ["asset"]
            var fields = HanlinPhotosAssetFields()
            if field == "caption" { fields.caption = huge } else { fields.keywordsToAdd = [huge] }
            value.fields = fields
        case "queryIDs":
            value.operation = .queryAssets
            var query = HanlinPhotosQuery(); query.assetIDs = [huge]; value.query = query
        case "resourceFilename":
            value = request(1, inline: ["AQ=="])
            value.resources?[0].filename = huge
        case "changeToken": value.operation = .changes; value.changeTokenBase64 = huge
        default: value.operation = .changes; value.objectTypes = Array(repeating: "", count: 129)
        }
        expectFailure("request_overhead_byte_limit_exceeded") { try value.validate(inputBudget: budget(overhead: 128)) }
    }

    @Test func inlineBase64SlashesRemainPayloadAtExactMetadataBoundary() throws {
        let payload = Data([255, 255, 255])
        let encoded = payload.base64EncodedString()
        #expect(encoded == "////")
        let value = request(1, inline: [encoded])
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let canonical = try encoder.encode(value)
        let overhead = canonical.count - encoded.utf8.count
        let defaultBytes = try JSONEncoder().encode(value).count
        print("PHOTOS_SLASH_BOUNDARY canonicalBytes=\(canonical.count) defaultBytes=\(defaultBytes) inlineBytes=\(encoded.utf8.count) metadataBytes=\(overhead)")
        let policy = budget(inline: payload.count, totalInline: payload.count,
            file: payload.count, total: payload.count, count: 1, overhead: overhead)
        try value.validate(inputBudget: policy)
        let decoded = try HanlinPhotosOperationRequest.decode(String(decoding: canonical, as: UTF8.self),
            inputBudget: policy)
        #expect(decoded.inputsBase64 == [encoded])
        expectFailure("request_byte_limit_exceeded") {
            try value.validate(inputBudget: budget(inline: payload.count, totalInline: payload.count,
                file: payload.count, total: payload.count, count: 1, overhead: overhead - 1))
        }
    }

    @Test func exactSerializedOverheadIncludesJSONEscaping() {
        var value = HanlinPhotosOperationRequest(operation: .createAlbum)
        value.title = String(repeating: "A\n", count: 20)
        let policy = budget(inline: 64, totalInline: 128, total: 256, count: 8, overhead: 64)
        expectFailure("request_overhead_byte_limit_exceeded") { try value.validate(inputBudget: policy) }
    }

    @Test(arguments: ["AQ==", "AQID", "AQIDBA==", "AQIDBAU=", "!!!=", "", "AQ==\n", "AQ"])
    func originalFoundationBase64ValidityAndPaddingRemainAuthoritative(_ encoded: String) throws {
        let value = request(1, inline: [encoded]), policy = budget()
        let decoded = Data(base64Encoded: encoded)
        let admitted = decoded.map { !$0.isEmpty && $0.count <= 4 } ?? false
        if admitted {
            try value.validate(inputBudget: policy)
            let snapshots = try HanlinApplePhotosInputAdmission.prepareSnapshots(value, inputs: [], inputBudget: policy)
            defer { snapshots.forEach { $0.cleanup() } }
            let snapshot = try #require(snapshots.first)
            let actual = try bytes(snapshot)
            #expect(actual == decoded)
        } else {
            #expect(throws: (any Error).self) { try value.validate(inputBudget: policy) }
        }
    }

    @Test(arguments: [2, 3, 4])
    func paddedInlineInputsUseActualAggregateDecodedBytes(_ count: Int) throws {
        let value = request(count, inline: Array(repeating: "AQ==", count: count))
        let policy = budget(inline: 1, totalInline: 2, total: 4)
        if count == 2 {
            try value.validate(inputBudget: policy)
            let snapshots = try HanlinApplePhotosInputAdmission.prepareSnapshots(value, inputs: [], inputBudget: policy)
            defer { snapshots.forEach { $0.cleanup() } }
            #expect(snapshots.count == 2)
            let actual = try snapshots.map(bytes)
            #expect(actual == [Data([1]), Data([1])])
        } else {
            #expect(throws: (any Error).self) { try value.validate(inputBudget: policy) }
            #expect(throws: (any Error).self) {
                _ = try HanlinApplePhotosInputAdmission.prepareSnapshots(value, inputs: [], inputBudget: policy)
            }
        }
    }

    @Test(arguments: ["inlineCount", "externalCount", "resourcesCount", "jsonBudget", "mixedSources"])
    func sourceCountsAndOriginalJSONAuthorityArePreserved(_ mode: String) throws {
        let policy = budget(count: 2)
        switch mode {
        case "inlineCount":
            let value = request(1, inline: ["AQ==", "AQ==", "AQ=="])
            expectFailure("input_count_limit_exceeded") { try value.validate(inputBudget: policy) }
        case "externalCount":
            expectFailure("input_count_limit_exceeded") {
                _ = try HanlinPhotosOperationRequest.decode("?", externalInputCount: 3, inputBudget: policy)
            }
        case "resourcesCount":
            let value = request(3)
            expectFailure("input_count_limit_exceeded") { try value.validate(externalInputCount: 1, inputBudget: policy) }
        case "jsonBudget":
            #expect(throws: (any Error).self) {
                _ = try HanlinPhotosOperationRequest.decode(#"{"operation":"authorization_status","inputBudget":{"maximumInputCount":999999}}"#,
                    inputBudget: policy)
            }
        default:
            let value = request(1, inline: ["AQ=="])
            expectFailure("choose_exactly_one_input_source_per_resource") { try value.validate(externalInputCount: 1, inputBudget: policy) }
        }
    }

    @Test(arguments: ["inline", "data", "file", "mixed"])
    func repeatedAndMixedSourcesChargeActualSnapshotsAndPreserveNativeImage(_ mode: String) throws {
        let data = try png(), dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = dir.appendingPathComponent("original.png"); try data.write(to: source)
        let policy = budget(inline: data.count, totalInline: data.count * 2, file: data.count, total: data.count * 2, count: 2)
        let value = request(2, inline: mode == "inline" ? [data.base64EncodedString(), data.base64EncodedString()] : nil)
        let inputs: [HanlinAppleResourceInput]
        switch mode {
        case "inline": inputs = []
        case "data": inputs = [.data(data), .data(data)]
        case "file": inputs = [.fileURL(source), .fileURL(source)]
        default: inputs = [.data(data), .fileURL(source)]
        }
        try value.validate(externalInputCount: inputs.count, inputBudget: policy)
        let snapshots = try HanlinApplePhotosInputAdmission.prepareSnapshots(value, inputs: inputs, inputBudget: policy)
        defer { snapshots.forEach { $0.cleanup() } }
        #expect(snapshots.count == 2)
        var privateFiles: [URL] = []
        for snapshot in snapshots {
            let actual = try bytes(snapshot)
            #expect(actual == data)
            let imageSource = try #require(CGImageSourceCreateWithData(actual as CFData, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(imageSource, 0, nil))
            #expect(image.width == 8 && image.height == 6)
            if case .fileURL(let url) = snapshot.input {
                #expect(url != source && url.pathExtension == "png"); privateFiles.append(url)
            }
        }
        #expect(Set(privateFiles).count == privateFiles.count)
        let original = try Data(contentsOf: source)
        #expect(original == data)
        #expect(PHAssetCreationRequest.supportsAssetResourceTypes([NSNumber(value: PHAssetResourceType.photo.rawValue)]))
    }

    @Test(arguments: [false, true])
    func exhaustedBudgetRejectsNextMissingFileBeforeOpeningIt(_ firstIsFile: Bool) throws {
        let data = try png(), dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = dir.appendingPathComponent("original.png"); try data.write(to: source)
        let missing = dir.appendingPathComponent("must-not-be-opened.png")
        let inputs: [HanlinAppleResourceInput] = [firstIsFile ? .fileURL(source) : .data(data), .fileURL(missing)]
        let policy = budget(inline: data.count, totalInline: data.count, file: data.count, total: data.count, count: 2)
        expectFailure("input_byte_budget_exhausted") {
            _ = try HanlinApplePhotosInputAdmission.prepareSnapshots(request(2), inputs: inputs, inputBudget: policy)
        }
        #expect(!FileManager.default.fileExists(atPath: missing.path))
    }

    @Test func partialRemainingBudgetReachesTheOriginalCoordinatedCopy() throws {
        let data = try png(), dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = dir.appendingPathComponent("original.png"); try data.write(to: source)
        let policy = budget(inline: data.count, totalInline: data.count, file: data.count, total: data.count * 2 - 1, count: 2)
        expectFailure("apple_resource_byte_limit_exceeded") {
            _ = try HanlinApplePhotosInputAdmission.prepareSnapshots(request(2), inputs: [.data(data), .fileURL(source)], inputBudget: policy)
        }
        let unchanged = try Data(contentsOf: source)
        #expect(unchanged == data)
    }

    @Test(arguments: [false, true])
    func individualByteLimitIsAppliedBeforeOriginalSnapshot(_ file: Bool) throws {
        let data = try png(), dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = dir.appendingPathComponent("original.png"); try data.write(to: source)
        let policy = budget(inline: data.count - 1, totalInline: data.count * 2, file: data.count - 1, total: data.count * 2)
        expectFailure("apple_resource_byte_limit_exceeded") {
            _ = try HanlinApplePhotosInputAdmission.prepareSnapshots(request(1), inputs: [file ? .fileURL(source) : .data(data)], inputBudget: policy)
        }
    }

    @Test(arguments: [false, true])
    func priorSnapshotsAreCleanedAfterLaterFailureOrCancellation(_ cancel: Bool) throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let suffix = UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10)
        let firstExtension = "pa" + suffix, secondExtension = "pb" + suffix
        let first = dir.appendingPathComponent("first." + firstExtension)
        let second = dir.appendingPathComponent("second." + secondExtension)
        try Data([1, 2, 3, 4]).write(to: first)
        try Data(repeating: 9, count: cancel ? 4 : 8).write(to: second)
        var observed = Set<URL>()
        do {
            _ = try HanlinApplePhotosInputAdmission.prepareSnapshots(request(2), inputs: [.fileURL(first), .fileURL(second)],
                inputBudget: budget(file: 4, total: 8, count: 2), checkCancellation: {
                    let files = try FileManager.default.contentsOfDirectory(at: FileManager.default.temporaryDirectory,
                        includingPropertiesForKeys: nil)
                    let owned = files.filter { $0.pathExtension == firstExtension || $0.pathExtension == secondExtension }
                    observed.formUnion(owned)
                    if cancel && owned.contains(where: { $0.pathExtension == secondExtension }) { throw CancellationError() }
                })
            Issue.record("Expected failure after an original snapshot was prepared")
        } catch {
            if cancel { #expect(error is CancellationError) }
            else { #expect(String(describing: error).contains("apple_resource_byte_limit_exceeded")) }
        }
        #expect(observed.count == (cancel ? 2 : 1))
        #expect(observed.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
        let firstBytes = try Data(contentsOf: first)
        let secondBytes = try Data(contentsOf: second)
        #expect(firstBytes == Data([1, 2, 3, 4]))
        #expect(secondBytes == Data(repeating: 9, count: cancel ? 4 : 8))
    }

    @Test func cancellationStopsTheOriginalPublicServiceBeforePhotoLibraryAccess() async {
        let value = request(1), policy = budget()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try await HanlinApplePhotosService().execute(value,
                    inputs: [.fileURL(URL(fileURLWithPath: "/does-not-exist/photos-cancelled-input"))], inputBudget: policy)
                return false
            } catch { return error is CancellationError }
        }
        #expect(await task.value)
    }

    @Test func existingPublicSignaturesForwardWithoutChangingCallerScope() throws {
        let decode: (String, Int) throws -> HanlinPhotosOperationRequest = HanlinPhotosOperationRequest.decode
        let trustedDecode: (String, Int, HanlinAppleMediaInputBudget) throws -> HanlinPhotosOperationRequest = HanlinPhotosOperationRequest.decode
        let json = #"{"operation":"query_assets","query":{"assetIDs":[],"limit":1000001,"offset":1000001}}"#
        let original = try decode(json, 0), explicit = try trustedDecode(json, 0, .standard)
        #expect(original.query?.assetIDs == [] && explicit.query?.assetIDs == [])
        #expect(original.query?.limit == explicit.query?.limit && explicit.query?.limit == 1_000_001)
        let validate: (Int) throws -> Void = original.validate
        let trustedValidate: (Int, HanlinAppleMediaInputBudget) throws -> Void = original.validate
        try validate(0); try trustedValidate(0, .standard)
        let service = HanlinApplePhotosService()
        let execute: (HanlinPhotosOperationRequest, [HanlinAppleResourceInput], (@Sendable (HanlinApplePhotosProgress) -> Void)?) async throws -> HanlinPhotosOperationResult = service.execute
        let trustedExecute: (HanlinPhotosOperationRequest, [HanlinAppleResourceInput], HanlinAppleMediaInputBudget, (@Sendable (HanlinApplePhotosProgress) -> Void)?) async throws -> HanlinPhotosOperationResult = service.execute
        _ = execute; _ = trustedExecute
        #expect(HanlinPhotosOperation.allCases.count == 22)
    }

    @Test(arguments: ["zero", "encodedOverflow", "paddingOverflow"])
    func invalidTrustedPolicyCannotReachPhotosParsing(_ mode: String) {
        let policy: HanlinAppleMediaInputBudget
        switch mode {
        case "zero": policy = budget(inline: 0)
        case "encodedOverflow": policy = budget(totalInline: .max, total: .max)
        default: policy = budget(count: .max)
        }
        let reason = mode == "zero" ? "positive_input_budget_required" : "input_budget_arithmetic_overflow"
        expectFailure(reason) { _ = try HanlinPhotosOperationRequest.decode("?", inputBudget: policy) }
        expectFailure(reason) { try HanlinPhotosOperationRequest(operation: .authorizationStatus).validate(inputBudget: policy) }
    }
}
#endif
