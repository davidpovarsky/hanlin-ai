import Foundation
import CoreGraphics
import CoreText
import ImageIO
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

private actor DocumentAttachmentReadProbe {
    var count = 0
    func read() -> Data { count += 1; return Data([1, 2, 3]) }
}

@Suite("Original Vision document tool and MiniApp adapters", .serialized)
@MainActor
struct HanlinAppleVisionDocumentToolTests {
    @Test
    func nativeDocumentUsesTheScopedAttachmentAndExistingResultRendering() async throws {
        let bytes = try documentFixture()
        let result = await AppleNativeTool(kind: .vision).execute(argumentsJSON:
            #"{"operationID":"vision.recognize_document","parameters":{"recognitionLanguages":["en-US"],"usesLanguageCorrection":false},"imageAttachment":"issued-document"}"#,
            context: .init(localeIdentifier: "en", chatID: "vision-document-" + UUID().uuidString,
                requestID: UUID().uuidString, attachmentResolver: { handle in
                    #expect(handle == "issued-document")
                    return bytes
                }))
        #expect(result.outcome == .succeeded, "\(result.modelText)")
        let native = try JSONDecoder().decode(HanlinVisionOperationResult.self, from: Data(result.modelText.utf8))
        try assertInventory(native)
        #expect(result.uiBlocks.first?.body == native.text)
        #expect(result.uiBlocks.first?.actions.contains { $0.type == .copyText && $0.text == native.text } == true)
        #expect(result.isStoreEligible && result.fullResultMIMEType == "application/json")
    }

    @Test
    func swiftExpoAndNativeScriptCallTheOriginalNativeDocumentService() async throws {
        let bytes = try documentFixture()
        let parameters = #"{"imageBase64":"\#(bytes.base64EncodedString())","recognitionLanguages":["en-US"],"usesLanguageCorrection":false}"#
        let invocation = #"{"operationID":"vision.recognize_document","parameters":\#(parameters)}"#
        let appID = try HanlinAppID(validating: "document-" + UUID().uuidString.lowercased())
        let swift = SwiftMiniAppHostServicesAdapter(appID: appID, capabilities: ["vision"])
        let swiftJSON = try await swift.invokeApple(operationID: "vision.recognize_document", parametersJSON: parameters)
        try assertInventory(JSONDecoder().decode(HanlinVisionOperationResult.self, from: Data(swiftJSON.utf8)))

        let expo = ExpoHostServicesAdapter(appID: appID, grantedCapabilities: ["vision"])
        let expoJSON = try await expo.invoke(operation: "apple.invoke", payloadJSON: invocation)
        try assertInventory(JSONDecoder().decode(HanlinVisionOperationResult.self, from: Data(expoJSON.utf8)))

        let native = NativeScriptHostServicesAdapter(appID: appID, grantedCapabilities: ["vision"])
        let nativeJSON: String = try await withCheckedThrowingContinuation { continuation in
            native.sendRequest("hanlin.host-services", action: "apple.invoke", capability: "vision",
                payloadJSON: invocation) { response, error in
                if let response { continuation.resume(returning: response) }
                else {
                    continuation.resume(throwing: NSError(domain: "NativeDocumentFixture", code: 1,
                        userInfo: [NSLocalizedDescriptionKey: error ?? "Missing native document response"]))
                }
            }
        }
        try assertInventory(JSONDecoder().decode(HanlinVisionOperationResult.self, from: Data(nativeJSON.utf8)))
    }

    @Test
    func invalidDocumentFieldsAndMissingChatAuthorityNeverReadAttachments() async {
        let reads = DocumentAttachmentReadProbe()
        let scoped = NativeToolExecutionContext(localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in await reads.read() })
        for arguments in [
            #"{"operationID":"vision.document_capabilities","imageAttachment":"issued-document"}"#,
            #"{"operationID":"vision.recognize_document","parameters":{"recognitionLevel":"accurate"},"imageAttachment":"issued-document"}"#,
            #"{"operationID":"vision.recognize_document","parameters":{"imageBase64":"AQID"},"imageAttachment":"issued-document"}"#,
            #"{"operationID":"vision.recognize_document","imageAttachment":"issued-document","comparisonImageAttachment":"comparison"}"#,
            #"{"operationID":"vision.recognize_document","parameters":{"region":null},"imageAttachment":"issued-document"}"#
        ] {
            let result = await AppleNativeTool(kind: .vision).execute(argumentsJSON: arguments, context: scoped)
            #expect(result.isError)
        }
        let unauthorized = await AppleNativeTool(kind: .vision).execute(argumentsJSON:
            #"{"operationID":"vision.recognize_document","imageAttachment":"unissued-document"}"#,
            context: .init(localeIdentifier: "en", attachmentResolver: { _ in await reads.read() }))
        #expect(unauthorized.isError)
        #expect(await reads.count == 0)
    }

    @Test
    func documentDiscoveryRespectsTheOriginalAppleCapabilityBoundary() async throws {
        let result = await AppleNativeTool(kind: .vision).execute(argumentsJSON:
            #"{"operationID":"vision.document_capabilities"}"#, context: .init(localeIdentifier: "en"))
        #expect(result.outcome == .succeeded, "\(result.modelText)")
        let native = try JSONDecoder().decode(HanlinVisionOperationResult.self, from: Data(result.modelText.utf8))
        #expect(native.operation == .documentCapabilities && native.image == nil && native.documents == nil)
        #expect(native.supportedLanguages?.isEmpty == false)
        let original = HanlinHostCallContext.forAgent(isFreeCode: true)
        let denied = HanlinHostCallContext(subject: original.subject, origin: original.origin,
            appID: original.appID, installedPackageID: original.installedPackageID,
            appSessionID: original.appSessionID, runtimeSessionID: original.runtimeSessionID,
            effectiveCapabilities: original.effectiveCapabilities, storageScope: original.storageScope,
            runtimeWorkspaceIdentifier: original.runtimeWorkspaceIdentifier,
            userGesturePresent: original.userGesturePresent, canPresentUI: original.canPresentUI,
            allowsAppleAPI: false, allowsAppleFreeCode: false)
        let broker = HanlinSystemServicesBroker()
        let catalog = try await broker.invokeApple(operation: "apple.catalog",
            payloadJSON: #"{"family":"vision","consumer":"agent"}"#, context: denied)
        #expect(try JSONDecoder().decode([HanlinAppleCapabilityDescriptor].self, from: Data(catalog.utf8)).isEmpty)
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "vision.document_capabilities", context: denied)
        }
    }

    private func assertInventory(_ result: HanlinVisionOperationResult) throws {
        #expect(result.operation == .recognizeDocument)
        let table = try #require(result.documents?.flatMap { $0.content.tables }.first {
            $0.rows.flatMap { $0 }.contains { $0.content.text.text.contains("Apples") }
        })
        #expect(table.rowCount == 3 && table.columnCount == 3)
        let values = [["Product", "Count", "Color"], ["Apples", "12", "Red"], ["Pears", "7", "Green"]]
        for row in 0..<3 {
            for column in 0..<3 {
                let cell = try #require(table.rows.flatMap { $0 }.first {
                    $0.rowStart == row && $0.rowEnd == row && $0.columnStart == column && $0.columnEnd == column
                })
                #expect(cell.content.text.text.trimmingCharacters(in: .whitespacesAndNewlines) == values[row][column])
            }
        }
        #expect(result.text?.contains("Inventory Report") == true)
    }

    /// Actual CoreText glyphs and CoreGraphics grid, encoded by ImageIO.
    /// The expected text/cells are never injected into the native observation.
    private func documentFixture(orientation: Int = 1) throws -> Data {
        let bitmap = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        let context = try #require(CGContext(data: nil, width: 1280, height: 900, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmap.rawValue))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1280, height: 900))
        context.setStrokeColor(CGColor(gray: 0, alpha: 1))
        context.setLineWidth(3)
        for x in [80, 500, 800, 1200] {
            context.move(to: CGPoint(x: CGFloat(x), y: 290)); context.addLine(to: CGPoint(x: CGFloat(x), y: 650))
        }
        for y in [290, 410, 530, 650] {
            context.move(to: CGPoint(x: 80, y: CGFloat(y))); context.addLine(to: CGPoint(x: 1200, y: CGFloat(y)))
        }
        context.strokePath()
        func draw(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat = 42) {
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, size, nil),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes) as CFAttributedString)
            context.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(line, context)
        }
        draw("Inventory Report", x: 80, y: 760, size: 54)
        let values = [["Product", "Count", "Color"], ["Apples", "12", "Red"], ["Pears", "7", "Green"]]
        for (row, texts) in values.enumerated() {
            for (column, text) in texts.enumerated() {
                draw(text, x: CGFloat([110, 530, 830][column]), y: CGFloat(570 - row * 120))
            }
        }
        draw("Native document analysis.", x: 80, y: 200, size: 32)
        draw("1. Keep the original image.", x: 80, y: 140, size: 32)
        draw("2. Read every table cell.", x: 80, y: 90, size: 32)
        var image = try #require(context.makeImage())
        if orientation == 6 {
            let rotated = try #require(CGContext(data: nil, width: 900, height: 1280, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmap.rawValue))
            rotated.translateBy(x: 900, y: 0)
            rotated.rotate(by: .pi / 2)
            rotated.draw(image, in: CGRect(x: 0, y: 0, width: 1280, height: 900))
            image = try #require(rotated.makeImage())
        }
        let bytes = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return bytes as Data
    }
}
