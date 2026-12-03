import CryptoKit
import Foundation
import Photos
import Testing
import UIKit
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@MainActor
@Suite("PhotoKit tools use original host contracts and actual retained resources", .serialized)
struct HanlinApplePhotosHostTests {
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

    private func verifyOriginalJPEG(fileBacked: Bool) async throws {
        // The release owner grants the disposable hosted app actual Photos access.
        // Absence of that prerequisite fails this test instead of silently skipping it.
        guard HanlinApplePhotosService.authorizationStatus(for: .readWrite) == "authorized" else {
            throw HanlinApplePhotosError.denied("hosted_fixture_requires_real_read_write_authorization")
        }
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 48), format: format).image { context in
            UIColor.systemTeal.setFill(); context.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
        }
        let bytes = try #require(image.jpegData(compressionQuality: 0.95))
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
            if stored != bytes {
                print("HANLIN_SYNTHETIC_JPEG_BEFORE_IMPORT " + bytes.base64EncodedString())
                print("HANLIN_SYNTHETIC_JPEG_AFTER_IMPORT " + stored.base64EncodedString())
            }
            #expect(stored == bytes, "PhotoKit import must preserve this synthetic JPEG byte for byte.")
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
            #expect(returnedBytes == bytes && !artifact.metadataStripped)
            let file = try #require(result.uiBlocks.first?.children.compactMap(\.file).first)
            #expect(file.agentWorkspace == host.agentWorkspace)
            let url = try await NativeUIRetainedFileResolver.resolve(file, context: host)
            retained = url
            #expect(try Data(contentsOf: url) == bytes)
            #expect(file.byteCount == bytes.count && file.mimeType == "image/jpeg")
            #expect(file.sha256 == SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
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
