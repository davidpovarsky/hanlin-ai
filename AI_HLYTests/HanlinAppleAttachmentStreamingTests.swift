import CryptoKit
import Foundation
import PDFKit
import Speech
import Testing
import UIKit
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

private actor LegacyAppleAttachmentReadCounter {
    var count = 0
    func read() -> Data { count += 1; return Data() }
}

/// Actual native parsers and the original scoped registry/file service are used.
/// These hosted tests are separate from real-provider/consumer-app E2E evidence.
@Suite("Apple tools consume original streamed attachment leases", .serialized)
@MainActor
struct HanlinAppleAttachmentStreamingTests {
    private func session() throws -> HanlinHostSession {
        let id = UUID()
        return .init(conversationID: id, context: .init(namespace: try .init(
            app: "hanlin-native-attachment-tests", account: UUID().uuidString,
            workspace: "streamed-inputs", space: id.uuidString), sceneID: UUID(), generation: UUID()))
    }

    private func pdf() -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 250)).pdfData { writer in
            for number in 1...2 {
                writer.beginPage()
                ("Original page \(number)" as NSString).draw(at: CGPoint(x: 20, y: 30),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 15)])
            }
        }
    }

    @Test func fileBackedPDFUsesOriginalSnapshotWithoutLegacyByteResolver() async throws {
        let identity = try session(), registry = AuthorizedAttachmentRegistry()
        let host = HanlinHostCallContext.forAgent(session: identity, profileID: nil, temporary: true)
        let source = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        try pdf().write(to: source)
        defer { try? FileManager.default.removeItem(at: source) }
        #expect(PDFDocument(url: source)?.pageCount == 2)
        let metadata = try await registry.registerFile(source, mediaType: "application/pdf",
            chatID: identity.conversationID.uuidString, requestID: "original-turn", context: host, validateAuthority: {})
        let reference = try await registry.reference(forLegacyHandle: metadata.handle, session: identity, requestID: "original-turn")
        let file = try await registry.fileAccess(reference: reference, session: identity, validateAuthority: {})
        try FileManager.default.removeItem(at: source)
        let legacy = LegacyAppleAttachmentReadCounter()
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: identity.conversationID.uuidString,
            requestID: "original-turn", attachmentResolver: { _ in await legacy.read() },
            attachmentFileResolver: { handle in
                guard handle == metadata.handle else { throw HanlinHostError.invalidArguments }
                return file
            })
        let json = String(decoding: try JSONSerialization.data(withJSONObject: [
            "operationID": "pdf.info", "inputAttachments": [metadata.handle]]), as: UTF8.self)
        let result = await HanlinHostCallContext.$current.withValue(host) {
            await AppleNativeTool(kind: .pdf).execute(argumentsJSON: json, context: context)
        }
        #expect(!result.isError)
        let native = try JSONDecoder().decode(HanlinPDFOperationResult.self, from: Data(result.modelText.utf8))
        #expect(native.inputDocuments.first?.pageCount == 2)
        #expect(await legacy.count == 0)
        try await file.requireCurrentAuthority()
        await registry.clearAll()
    }

    @Test func revokedTypedLeaseNeverFallsBackToLegacyLookup() async throws {
        let identity = try session(), registry = AuthorizedAttachmentRegistry()
        let reference = try await registry.importData(pdf(), mediaType: "application/pdf", session: identity)
        let file = try await registry.fileAccess(reference: reference, session: identity, validateAuthority: {})
        let handle = file.metadata.handle
        await registry.revoke(handle: handle)
        let legacy = LegacyAppleAttachmentReadCounter()
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: identity.conversationID.uuidString,
            requestID: identity.id.uuidString, attachmentResolver: { _ in await legacy.read() },
            attachmentFileResolver: { _ in file })
        let json = String(decoding: try JSONSerialization.data(withJSONObject: [
            "operationID": "pdf.info", "inputAttachments": [handle]]), as: UTF8.self)
        let result = await AppleNativeTool(kind: .pdf).execute(argumentsJSON: json, context: context)
        #expect(result.isError)
        #expect(await legacy.count == 0)
        do { try await file.requireCurrentAuthority(); Issue.record("A revoked lease remained authorized") } catch {}
        await registry.clearAll()
    }

    @Test func typedResourcesAreValidatedBeforeNativePermissionsOrFileIO() async throws {
        let identity = try session()
        let host = HanlinHostCallContext.forAgent(session: identity, profileID: nil, temporary: true)
        let before = SFSpeechRecognizer.authorizationStatus()
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".missing")
        for operation in ["system.information", "translation.supported_languages",
                          "speech.authorization_status", "sound_analysis.classifier_info"] {
            do {
                _ = try await AgentHostServicesAdapter.invokeApple(operationID: operation,
                    context: host, inputs: [.fileURL(missing)])
                Issue.record("An operation accepted an inapplicable resource: \(operation)")
            } catch {}
        }
        #expect(SFSpeechRecognizer.authorizationStatus() == before)
        #expect(!FileManager.default.fileExists(atPath: missing.path))
    }

    @Test func visionRetainsExactOriginalImageThroughTheStreamWriter() async throws {
        let identity = try session(), registry = AuthorizedAttachmentRegistry()
        let host = HanlinHostCallContext.forAgent(session: identity, profileID: nil, temporary: true)
        let bytes = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 96)).pngData { renderer in
            UIColor.white.setFill(); renderer.fill(CGRect(x: 0, y: 0, width: 128, height: 96))
            UIColor.black.setFill(); renderer.fill(CGRect(x: 24, y: 20, width: 80, height: 56))
        }
        let reference = try await registry.importData(bytes, mediaType: "image/png", session: identity)
        let file = try await registry.fileAccess(reference: reference, session: identity, validateAuthority: {})
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: identity.conversationID.uuidString,
            requestID: identity.id.uuidString, attachmentFileResolver: { _ in file })
        let json = String(decoding: try JSONSerialization.data(withJSONObject: [
            "operationID": "vision." + HanlinVisionOperationRequest(operation: .rectangles).operation.rawValue,
            "imageAttachment": file.metadata.handle]), as: UTF8.self)
        let result = await HanlinHostCallContext.$current.withValue(host) {
            await AppleNativeTool(kind: .vision).execute(argumentsJSON: json, context: context)
        }
        #expect(!result.isError)
        let sourceFiles = result.uiBlocks.compactMap { $0.imageAnalysis?.sourceFile }
        let retained = try #require(sourceFiles.first)
        let actual = try await HanlinHostServicesBroker.shared.readFile(virtualPath: retained.virtualPath,
            area: .documents, context: host)
        #expect(actual == bytes && retained.byteCount == bytes.count)
        #expect(retained.sha256 == SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        await registry.clearAll()
        try await HanlinFileService.removeOwnedFile(virtualPath: retained.virtualPath, area: .documents, context: host)
    }
}
