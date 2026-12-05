import CryptoKit
import Foundation
import Photos
import Testing
import UIKit
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
@testable import HanlinScriptDeviceServices
@testable import AI_Hanlin

@MainActor
@Suite("PhotoKit tools use original host contracts and actual retained resources", .serialized)
struct HanlinApplePhotosHostTests {
    @Test(arguments: [Double(0.1), Double(Int64.max)])
    func authoredNativeSchemaNumbersPassTheUnchangedProviderProjection(_ value: Double) throws {
        let original = try HanlinAppleCapabilityCatalog.schemaData([
            "type": "object",
            "properties": ["value": ["type": "number", "exclusiveMaximum": value]],
            "additionalProperties": false
        ])
        let published = try HanlinHostSchemaValidation.providerSchema(original)
        #expect(published == original)
    }

    @Test(arguments: [UInt64(9_007_199_254_740_993), UInt64.max])
    func schemaAuthorshipDoesNotConcealUnrepresentableIntegers(_ value: UInt64) throws {
        let original = try HanlinAppleCapabilityCatalog.schemaData([
            "type": "object",
            "properties": ["value": ["type": "integer", "maximum": value]]
        ])
        let text = try #require(String(data: original, encoding: .utf8))
        #expect(text.contains(String(value)))
        #expect(throws: HanlinHostSchemaValidation.Failure.lossyProjection) {
            try HanlinHostSchemaValidation.providerSchema(original)
        }
    }

    @Test func everyAppleToolPublishesItsExactSchemaToTheProvider() throws {
        for kind in AppleNativeTool.Kind.allCases {
            let tool = AppleNativeTool(kind: kind)
            let schema = tool.openAIToolSchema()
            let function = try #require(schema["function"] as? [String: Any])
            let parameters = try #require(function["parameters"] as? [String: Any])
            let data = try JSONSerialization.data(withJSONObject: parameters, options: [.sortedKeys])
            do {
                let published = try HanlinHostSchemaValidation.providerSchema(data)
                #expect(published == data)
            } catch {
                Issue.record("Provider rejected \(tool.name): \(error)")
            }
        }
    }

    @Test func everyNativePhotoOperationIsExposedThroughTheExistingHost() async throws {
        let json = try await HanlinSystemServicesBroker().invokeApple(
            operation: "apple.catalog", payloadJSON: #"{"family":"photos"}"#,
            context: .forAgent(isFreeCode: true))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let entries = try decoder.decode([HanlinAppleCapabilityDescriptor].self, from: Data(json.utf8))
        #expect(Set(entries.map(\.operationID)) == Set(HanlinPhotosOperation.allCases.map { "photos." + $0.rawValue }))
        for entry in entries {
            #expect(entry.toolIDs == ["apple_photos"])
            for consumer in ["agent", "agentFreeCode", "node", "typescript", "python", "jsc", "expo", "nativescript", "builtinTool"] {
                #expect(entry.exposure[consumer] == "exposed", "\(entry.operationID):\(consumer)")
            }
        }
        let schema = AppleNativeTool(kind: .photos).openAIToolSchema()
        let function = try #require(schema["function"] as? [String: Any])
        let parameters = try #require(function["parameters"] as? [String: Any])
        let properties = try #require(parameters["properties"] as? [String: Any])
        let operation = try #require(properties["operationID"] as? [String: Any])
        #expect(Set(operation["enum"] as? [String] ?? []) == Set(entries.map(\.operationID)))
        #expect(properties["inputAttachments"] != nil)
    }

    @Test func invalidCreationAndWrongOperationFailBeforeReadingAnyAttachment() async {
        for arguments in [
            #"{"operationID":"photos.authorization_status","inputAttachments":["photo"]}"#,
            #"{"operationID":"photos.create_asset","parameters":{"resources":[{"type":1},{"type":1}]},"inputAttachments":["photo"]}"#,
            #"{"operationID":"photos.create_asset","parameters":{"resources":[{"type":1}],"inputsBase64":["eA=="]},"inputAttachments":["photo"]}"#,
            #"{"operationID":"photos.create_asset","parameters":{"resources":[{"type":1}],"operation":"delete_assets"},"inputAttachments":["photo"]}"#,
            #"{"operationID":"photos.create_asset","parameters":{"resources":[{"type":1}]},"inputAttachments":[2]}"#
        ] {
            let result = await AppleNativeTool(kind: .photos).execute(argumentsJSON: arguments,
                context: .init(localeIdentifier: "en", chatID: "actual-chat", requestID: UUID().uuidString,
                    attachmentResolver: { _ in
                        Issue.record("Native validation must precede reading authorized attachment bytes.")
                        return Data([1])
                    }))
            #expect(result.isError)
        }
    }

    @Test func chatlessResolverCannotImportAnotherConversationsResource() async {
        let result = await AppleNativeTool(kind: .photos).execute(
            argumentsJSON: #"{"operationID":"photos.create_asset","parameters":{"resources":[{"type":1}]},"inputAttachments":["foreign"]}"#,
            context: .init(localeIdentifier: "he", attachmentResolver: { _ in
                Issue.record("Chatless resource access must be rejected before the resolver.")
                return Data([1])
            }))
        #expect(result.isError)
    }

    @Test func statusToolReportsActualOSAuthorizationWithoutRequestingAccess() async throws {
        let result = await AppleNativeTool(kind: .photos).execute(
            argumentsJSON: #"{"operationID":"photos.authorization_status"}"#,
            context: .init(localeIdentifier: "en"))
        #expect(result.outcome == .succeeded, "\(result.modelText)")
        let response = try JSONDecoder().decode(HanlinPhotosOperationResult.self, from: Data(result.modelText.utf8))
        #expect(response.authorizationStatus == HanlinApplePhotosService.authorizationStatus(for: .readWrite))
        #expect(response.receipt == nil)
        #expect(result.isStoreEligible && !result.uiBlocks.isEmpty)
    }

    @Test func actualOriginalPhotoBytesRoundTripThroughBrokerToolAndNativePreviewFile() async throws {
        try await verifyOriginalJPEG(fileBacked: false)
    }

    @Test func originalJPEGFileImportRoundTripThroughBrokerAndPreview() async throws {
        try await verifyOriginalJPEG(fileBacked: true)
    }

    @Test func minimalUIKitJPEGTracksExactPhotoKitImportAndPreservesEveryStoredByte() async throws {
        try await verifyOriginalJPEG(fileBacked: false, minimalUIKitMetadata: true)
    }

    // Explicit EXIF 2.21 for this generated 64×48, upright, 72 dpi sRGB image.
    // Keep the JPEG scan, quantization tables, JFIF and all other segments intact.
    // The fixed TIFF offsets below are relative to the big-endian MM header.
    private func completeEXIF(_ jpeg: Data, checkingKnownExpansion: Bool) throws -> Data {
        let exif = try #require(jpeg.range(of: Data("Exif\0\0".utf8)))
        let start = exif.lowerBound - 4
        try #require(start >= 2 && jpeg[start] == 0xff && jpeg[start + 1] == 0xe1)
        let end = start + 2 + Int(jpeg[start + 2]) * 256 + Int(jpeg[start + 3])
        try #require(end >= exif.upperBound && end <= jpeg.count)
        if checkingKnownExpansion {
            // This exact UIKit APP1 already contains orientation, resolution,
            // color space and dimensions. Reject any other input metadata.
            let hash = SHA256.hash(data: jpeg[start..<end]).map { String(format: "%02x", $0) }.joined()
            try #require(hash == "4422dbcb92ec86f5c6b7ddf0b3c583138d77de15d3206a74936d3894af92f0d4")
        }
        let fields = [
            "ffe100ca4578696600004d4d002a000000080006",
            "011200030000000100010000", // orientation 1
            "011a00050000000100000056", "011b0005000000010000005e",
            "012800030000000100020000", // inches
            "021300030000000100010000", // centered YCbCr
            "876900040000000100000066", "00000000",
            "0000004800000001", "0000004800000001", // 72/1 dpi
            "0007", "900000070000000430323231", // EXIF 0221
            "910100070000000401020300", // Y, Cb, Cr
            "a00000070000000430313030", // Flashpix 0100
            "a00100030000000100010000", // sRGB
            "a00200040000000100000040", "a00300040000000100000030",
            "a40600030000000100000000", // standard scene
            "000000000000"
        ].joined()
        var segment = Data()
        var remaining = fields[...]
        while !remaining.isEmpty {
            let byte = try #require(UInt8(remaining.prefix(2), radix: 16))
            segment.append(byte)
            remaining = remaining.dropFirst(2)
        }
        try #require(segment.count == 204)
        var result = jpeg
        result.replaceSubrange(start..<end, with: segment)
        return result
    }

    private func verifyOriginalJPEG(fileBacked: Bool, minimalUIKitMetadata: Bool = false) async throws {
        // The release owner grants the disposable hosted app actual Photos access.
        // Absence of that prerequisite fails this test instead of silently skipping it.
        guard HanlinApplePhotosService.authorizationStatus(for: .readWrite) == "authorized" else {
            throw HanlinApplePhotosError.denied("hosted_fixture_requires_real_read_write_authorization")
        }
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 48), format: format).image { context in
            UIColor.systemTeal.setFill(); context.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
        }
        let rendered = try #require(image.jpegData(compressionQuality: 0.95))
        let bytes = minimalUIKitMetadata ? rendered : try completeEXIF(rendered, checkingKnownExpansion: false)
        let service = HanlinApplePhotosService()
        var create = HanlinPhotosOperationRequest(operation: .createAsset)
        create.resources = [.init(type: PHAssetResourceType.photo.rawValue,
            filename: "Hanlin-host-fixture-" + UUID().uuidString + ".jpg", contentType: "public.jpeg")]
        let source = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        if fileBacked { try bytes.write(to: source, options: .atomic) }
        defer { if fileBacked { try? FileManager.default.removeItem(at: source) } }
        print("HANLIN_SYNTHETIC_JPEG_IMPORT fileBacked=\(fileBacked)")
        let accepted = try await service.execute(create, inputs: [fileBacked ? .fileURL(source) : .data(bytes)])
        let id = try #require(accepted.receipt?.ids.first)
        print("HANLIN_PHOTOS_HOST_FIXTURE asset=" + id)
        var retained: URL?
        do {
            // Distinguish import normalization from damage in the broker or preview.
            // This fixture contains only the solid teal image generated above.
            var list = HanlinPhotosOperationRequest(operation: .listResources)
            list.assetID = id
            let resources = try await service.execute(list)
            let photo = try #require(resources.resources.first { $0.reference.type == PHAssetResourceType.photo.rawValue })
            let imported = try await service.resourceData(photo.reference)
            let stored = try #require(Data(base64Encoded: imported.dataBase64))
            var expected = bytes
            #if targetEnvironment(simulator)
            // iOS 27 photos4 A/B evidence showed a single deterministic APP1
            // expansion on importing the sparse UIKit fixture. Compare the whole
            // file to that exact transformation. No other change is permitted.
            if minimalUIKitMetadata, stored != bytes,
               ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27 {
                expected = try completeEXIF(bytes, checkingKnownExpansion: true)
                print("HANLIN_PHOTOS_IMPORT observed iOS 27 UIKit EXIF expansion")
            }
            #endif
            #expect(stored == expected)
            if !minimalUIKitMetadata { #expect(stored == bytes) }
            let arguments: [String: Any] = ["operationID": "photos.image_data", "parameters": [
                "assetID": id, "imageOptions": ["version": "original", "networkAccessAllowed": false]
            ]]
            let json = String(decoding: try JSONSerialization.data(withJSONObject: arguments), as: UTF8.self)
            let host = try fileContext()
            let result = await HanlinHostCallContext.$current.withValue(host) {
                await AppleNativeTool(kind: .photos).execute(argumentsJSON: json,
                    context: .init(localeIdentifier: "he", chatID: UUID().uuidString, requestID: UUID().uuidString))
            }
            #expect(result.outcome == .succeeded, "\(result.modelText)")
            let native = try JSONDecoder().decode(HanlinPhotosOperationResult.self, from: Data(result.modelText.utf8))
            let artifact = try #require(native.artifacts.first)
            let returnedBytes = try #require(Data(base64Encoded: artifact.dataBase64))
            #expect(returnedBytes == stored, "The broker must return the original PhotoKit resource.")
            #expect(returnedBytes == expected && !artifact.metadataStripped)
            let file = try #require(result.uiBlocks.first?.children.compactMap(\.file).first)
            #expect(file.agentWorkspace == host.agentWorkspace)
            let url = try await NativeUIRetainedFileResolver.resolve(file, context: host)
            retained = url
            let preview = try Data(contentsOf: url)
            #expect(preview == stored && preview == expected)
            if !minimalUIKitMetadata {
                #expect(returnedBytes == bytes)
                #expect(preview == bytes)
            }
            #expect(file.byteCount == expected.count && file.mimeType == "image/jpeg")
            #expect(file.sha256 == SHA256.hash(data: expected).map { String(format: "%02x", $0) }.joined())
            #expect(UIImage(contentsOfFile: url.path) != nil)
            #expect(result.isStoreEligible && result.fullResultMIMEType == "application/json")
        } catch {
            if let retained { try? FileManager.default.removeItem(at: retained.deletingLastPathComponent()) }
            do { try await removeOwned(id, service: service) }
            catch { Issue.record(error, "Cleanup failed for the printed fixture-owned Photos identifier.") }
            throw error
        }
        if let retained { try FileManager.default.removeItem(at: retained.deletingLastPathComponent()) }
        try await removeOwned(id, service: service)
    }

    private func fileContext() throws -> HanlinHostCallContext {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "apple-native-host-tests", account: "fixture",
                                 workspace: "disposable", space: UUID().uuidString),
            sceneID: UUID(), generation: UUID()))
        return .forAgent(session: session, profileID: nil, temporary: true)
    }

    private func removeOwned(_ id: String, service: HanlinApplePhotosService) async throws {
        var request = HanlinPhotosOperationRequest(operation: .deleteAssets); request.assetIDs = [id]
        let response = try await service.execute(request)
        #expect(response.receipt?.committed == true)
    }
}
