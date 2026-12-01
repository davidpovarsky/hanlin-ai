import CryptoKit
import Foundation
import PDFKit
import UIKit
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@Suite("PDF tools use the original native service and retained files", .serialized)
@MainActor
struct HanlinApplePDFToolTests {
    @Test func installedCatalogExposesEveryPDFOperationThroughTheOriginalBroker() async throws {
        let json = try await HanlinSystemServicesBroker().invokeApple(
            operation: "apple.catalog", payloadJSON: #"{"family":"pdf"}"#,
            context: .forAgent(isFreeCode: true))
        let entries = try JSONDecoder().decode([HanlinAppleCapabilityDescriptor].self,
            from: Data(json.utf8))
        #expect(Set(entries.map(\.operationID)) ==
            Set(HanlinPDFOperation.allCases.map { "pdf." + $0.rawValue }))
        for entry in entries {
            #expect(entry.toolIDs == ["apple_pdf"])
            for consumer in ["agent", "agentFreeCode", "python", "jsc", "node",
                             "typescript", "expo", "nativescript", "builtinTool"] {
                #expect(entry.exposure[consumer] == "exposed", "\(entry.operationID):\(consumer)")
            }
        }
    }

    @Test func extractTextReadsOnlyTheAuthorizedChatAttachmentAndKeepsFullResult() async throws {
        let source = fixture()
        let result = await AppleNativeTool(kind: .pdf).execute(
            argumentsJSON: #"{"operationID":"pdf.extract_text","parameters":{"ocrMode":"never"},"inputAttachments":["document"]}"#,
            context: context(source))
        #expect(result.outcome == .succeeded, "\(result.modelText)")
        let native = try JSONDecoder().decode(HanlinPDFOperationResult.self,
            from: Data(result.modelText.utf8))
        #expect(native.text?.contains("HANLIN PDF PAGE 1") == true)
        #expect(native.text?.contains("HANLIN PDF PAGE 2") == true)
        #expect(result.isStoreEligible && result.fullResultMIMEType == "application/json")
        #expect(result.uiBlocks.first?.actions.contains {
            $0.type == .copyText && $0.text == native.text
        } == true)
    }

    @Test func exportedActualPDFIsRetainedAndVerifiedForNativePreviewAndSharing() async throws {
        let source = fixture()
        let host = try fileContext()
        let result = await HanlinHostCallContext.$current.withValue(host) {
            await AppleNativeTool(kind: .pdf).execute(
            argumentsJSON: #"{"operationID":"pdf.export","inputAttachments":["document"]}"#,
            context: context(source))
        }
        #expect(result.outcome == .succeeded, "\(result.modelText)")
        let native = try JSONDecoder().decode(HanlinPDFOperationResult.self,
            from: Data(result.modelText.utf8))
        let artifact = try #require(native.artifacts.first)
        let bytes = try #require(Data(base64Encoded: artifact.dataBase64))
        let file = try #require(result.uiBlocks.first?.children.compactMap(\.file).first)
        #expect(file.agentWorkspace == host.agentWorkspace)
        let url = try await NativeUIRetainedFileResolver.resolve(file, context: host)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        #expect(try Data(contentsOf: url) == bytes)
        #expect(file.byteCount == bytes.count)
        #expect(file.sha256 == SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        #expect(file.scope == .agent && file.area == .documents && file.ownerID == nil)
        let actual = try #require(PDFDocument(data: bytes))
        #expect(actual.pageCount == 2)
        #expect(actual.page(at: 0)?.string?.contains("HANLIN PDF PAGE 1") == true)
        let original = try #require(PDFDocument(data: source))
        #expect(original.pageCount == 2)
    }

    @Test func pageRenderingRetainsActualNativeImageWithTheSameFileContract() async throws {
        let host = try fileContext()
        let result = await HanlinHostCallContext.$current.withValue(host) {
            await AppleNativeTool(kind: .pdf).execute(
            argumentsJSON: #"{"operationID":"pdf.render_pages","parameters":{"pageNumbers":[2],"dpi":72},"inputAttachments":["document"]}"#,
            context: context(fixture()))
        }
        #expect(result.outcome == .succeeded, "\(result.modelText)")
        let native = try JSONDecoder().decode(HanlinPDFOperationResult.self,
            from: Data(result.modelText.utf8))
        let preview = try #require(native.pages.first?.image)
        let file = try #require(result.uiBlocks.first?.children.compactMap(\.file).first)
        #expect(file.agentWorkspace == host.agentWorkspace)
        let url = try await NativeUIRetainedFileResolver.resolve(file, context: host)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let bytes = try Data(contentsOf: url)
        #expect(bytes == Data(base64Encoded: preview.dataBase64))
        #expect(UIImage(data: bytes) != nil)
        #expect(file.mimeType.hasPrefix("image/"))
        #expect(native.pages.first?.pageNumber == 2)
    }

    @Test func invalidContractsFailBeforeAnyAuthorizedAttachmentRead() async {
        for arguments in [
            #"{"operationID":"pdf.extract_text","parameters":{"pageNumbers":[0]},"inputAttachments":["document"]}"#,
            #"{"operationID":"pdf.info","parameters":{"inputsBase64":["cGRm"]},"inputAttachments":["document"]}"#,
            #"{"operationID":"pdf.info","parameters":{"operation":"export"},"inputAttachments":["document"]}"#,
            #"{"operationID":"pdf.info","inputAttachments":[4]}"#
        ] {
            let result = await AppleNativeTool(kind: .pdf).execute(argumentsJSON: arguments,
                context: .init(localeIdentifier: "en", chatID: "authenticated",
                    requestID: UUID().uuidString, attachmentResolver: { _ in
                        Issue.record("Native validation must precede attachment access.")
                        return Data()
                    }))
            #expect(result.isError)
        }
    }

    @Test func unscopedResolverCannotReadAnotherChatsPDF() async {
        let source = fixture()
        let result = await AppleNativeTool(kind: .pdf).execute(
            argumentsJSON: #"{"operationID":"pdf.info","inputAttachments":["other-chat"]}"#,
            context: .init(localeIdentifier: "he", attachmentResolver: { _ in
                Issue.record("A chatless resolver cannot consume an attachment.")
                return source
            }))
        #expect(result.isError)
    }

    private func context(_ data: Data) -> NativeToolExecutionContext {
        .init(localeIdentifier: "en", chatID: "pdf-\(UUID().uuidString)",
              requestID: UUID().uuidString, attachmentResolver: { handle in
            #expect(handle == "document")
            return data
        })
    }

    private func fileContext() throws -> HanlinHostCallContext {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "apple-native-host-tests", account: "fixture",
                                 workspace: "disposable", space: UUID().uuidString),
            sceneID: UUID(), generation: UUID()))
        return .forAgent(session: session, profileID: nil, temporary: true)
    }

    private func fixture() -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
            .pdfData { context in
                for index in 1...2 {
                    context.beginPage()
                    ("HANLIN PDF PAGE \(index)" as NSString).draw(
                        at: CGPoint(x: 40, y: 70),
                        withAttributes: [.font: UIFont.systemFont(ofSize: 28),
                                         .foregroundColor: UIColor.black])
                }
            }
    }
}
