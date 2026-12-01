import Foundation
import UIKit
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@Suite("Apple Vision through original tool and host boundaries", .serialized)
@MainActor
struct HanlinAppleVisionToolTests {
    @Test func installedCatalogExposesEveryVisionOperationToTheExistingConsumers() async throws {
        let broker = HanlinSystemServicesBroker()
        let context = HanlinHostCallContext.forAgent(isFreeCode: true)
        let json = try await broker.invokeApple(operation: "apple.catalog",
            payloadJSON: #"{"family":"vision"}"#, context: context)
        let entries = try JSONDecoder().decode([HanlinAppleCapabilityDescriptor].self, from: Data(json.utf8))
        #expect(Set(entries.map(\.operationID)) == Set(HanlinVisionOperation.allCases.map { "vision." + $0.rawValue }))
        for entry in entries {
            #expect(entry.toolIDs == ["apple_vision"])
            for consumer in ["agent", "agentFreeCode", "python", "jsc", "node", "typescript", "expo", "nativescript", "builtinTool"] {
                #expect(entry.exposure[consumer] == "exposed", "\(entry.operationID):\(consumer)")
            }
        }
    }

    @Test func genuineOCRUsesAnAuthorizedAttachmentAndRendersRecognizedText() async throws {
        let data = try textImage()
        let tool = AppleNativeTool(kind: .vision)
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: "vision-\(UUID().uuidString)",
            requestID: UUID().uuidString, attachmentResolver: { handle in
                #expect(handle == "authorized-image")
                return data
            })
        let result = await tool.execute(argumentsJSON:
            #"{"operationID":"vision.recognize_text","parameters":{"recognitionLanguages":["en-US"],"recognitionLevel":"accurate"},"imageAttachment":"authorized-image"}"#,
            context: context)
        #expect(result.outcome == .succeeded, "\(result.modelText)")
        let native = try JSONDecoder().decode(HanlinVisionOperationResult.self, from: Data(result.modelText.utf8))
        #expect(native.text?.contains("HANLIN APPLE VISION") == true)
        #expect(result.uiBlocks.first?.body == native.text)
        #expect(result.uiBlocks.first?.actions.contains(where: { $0.type == .copyText && $0.text == native.text }) == true)
        #expect(result.isStoreEligible && result.fullResultMIMEType == "application/json")
        #expect(!native.observations.isEmpty)
    }

    @Test func attachmentResolverCannotBypassTheOriginalChatScope() async throws {
        let data = try textImage()
        let result = await AppleNativeTool(kind: .vision).execute(
            argumentsJSON: #"{"operationID":"vision.recognize_text","imageAttachment":"another-chat-image"}"#,
            context: .init(localeIdentifier: "en", attachmentResolver: { _ in
                Issue.record("An unauthenticated chat must not call its supplied attachment resolver.")
                return data
            }))
        #expect(result.isError)
    }

    @Test func conflictingImageSourcesAreRejectedBeforeAttachmentRead() async {
        let result = await AppleNativeTool(kind: .vision).execute(
            argumentsJSON: #"{"operationID":"vision.recognize_text","parameters":{"imageBase64":"aW1hZ2U="},"imageAttachment":"image"}"#,
            context: .init(localeIdentifier: "en", chatID: "authenticated", requestID: UUID().uuidString,
                attachmentResolver: { _ in
                    Issue.record("An ambiguous image source must not be read.")
                    return Data()
                }))
        #expect(result.isError)
    }

    @Test func discoveryRunsThroughTheSameToolWithoutAnImageOrPermissionPrompt() async throws {
        let result = await AppleNativeTool(kind: .vision).execute(
            argumentsJSON: #"{"operationID":"vision.supported_languages"}"#,
            context: .init(localeIdentifier: "en"))
        #expect(result.outcome == .succeeded, "\(result.modelText)")
        let native = try JSONDecoder().decode(HanlinVisionOperationResult.self, from: Data(result.modelText.utf8))
        #expect(native.supportedLanguages?.isEmpty == false)
        #expect(native.image == nil)
    }

    private func textImage() throws -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 180))
        return try #require(renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 180))
            ("HANLIN APPLE VISION 2026" as NSString).draw(at: CGPoint(x: 35, y: 50),
                withAttributes: [.font: UIFont.systemFont(ofSize: 64), .foregroundColor: UIColor.black])
        }.pngData())
    }
}
