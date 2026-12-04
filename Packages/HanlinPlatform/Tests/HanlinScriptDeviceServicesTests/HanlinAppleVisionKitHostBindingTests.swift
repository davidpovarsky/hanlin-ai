import Foundation
import Testing
import HanlinPlatformContracts
@testable import HanlinScriptDeviceServices

@Suite("Original VisionKit Host JSON admission")
struct HanlinAppleVisionKitHostBindingTests {
    @Test(arguments: HanlinAppleVisionKitOperation.allCases)
    func exactOriginalOperationsPreserveUnspecifiedNativeDefaults(_ operation: HanlinAppleVisionKitOperation) throws {
        let request = try HanlinAppleVisionKitHostRequest.decode(
            operationID: "visionkit." + operation.rawValue, parametersJSON: "{}")
        #expect(request.operation == operation)
        #expect(request.operationID == "visionkit." + operation.rawValue)
        switch request {
        case .capabilities: break
        case .document(let value):
            #expect(value.output == nil && value.imageFormat == nil && value.imageCompressionQuality == nil)
        case .data(let value):
            #expect(value.dataTypes == nil && value.qualityLevel == nil && value.recognizesMultipleItems == nil)
            #expect(value.isHighFrameRateTrackingEnabled == nil && value.textLanguages == nil)
        }
    }

    @Test func nativeDocumentOptionsAreAdmittedWithoutAFileDestination() throws {
        let json = #"{"operation":"scan_document","output":"images_and_pdf","imageFormat":"jpeg","imageCompressionQuality":0.8}"#
        guard case .document(let value) = try HanlinAppleVisionKitHostRequest.decode(
            operationID: "visionkit.scan_document", parametersJSON: json) else {
            Issue.record("Expected the original document request"); return
        }
        #expect(value.output == .imagesAndPDF && value.imageFormat == .jpeg)
        #expect(value.imageCompressionQuality == 0.8)
    }

    @Test func liveOptionsPreserveExplicitFalseAndExactNativeNames() throws {
        let json = #"{"dataTypes":["text","barcode"],"textLanguages":["he","en-US"],"barcodeSymbologies":["QR"],"qualityLevel":"accurate","textContentType":"emailAddress","recognizesMultipleItems":false,"isHighFrameRateTrackingEnabled":false,"isPinchToZoomEnabled":true,"isGuidanceEnabled":false,"isHighlightingEnabled":true}"#
        guard case .data(let value) = try HanlinAppleVisionKitHostRequest.decode(
            operationID: "visionkit.scan_data", parametersJSON: json) else {
            Issue.record("Expected the original live request"); return
        }
        #expect(value.textLanguages == ["he", "en-US"] && value.barcodeSymbologies == ["QR"])
        #expect(value.recognizesMultipleItems == false && value.isHighFrameRateTrackingEnabled == false)
        #expect(value.isPinchToZoomEnabled == true && value.isGuidanceEnabled == false && value.isHighlightingEnabled == true)
        #expect(value.textContentType == .emailAddress && value.qualityLevel == .accurate)
    }

    @Test(arguments: ["scan_document", "scan_data", "capabilities"])
    func suppliedOperationMustMatchTheSelectedOriginalOperation(_ operation: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleVisionKitHostRequest.decode(operationID: "visionkit." + operation,
                parametersJSON: #"{"operation":"not_the_selected_operation"}"#)
        }
    }

    @Test(arguments: [-1, 1, 2])
    func noSerializedInputResourceCanEnterTheCameraContinuation(_ count: Int) {
        #expect(throws: (any Error).self) {
            try HanlinAppleVisionKitHostRequest.decode(operationID: "visionkit.scan_document",
                parametersJSON: "{}", inputCount: count)
        }
    }

    @Test(arguments: [
        #"{"output":null}"#, #"{"output":"movie"}"#,
        #"{"imageFormat":"png","imageCompressionQuality":0.5}"#,
        #"{"imageCompressionQuality":1.01}"#, #"{"qualityLevel":"accurate"}"#,
        #"{"outputURL":"file:///tmp/untrusted.pdf"}"#, #"{"context":{"canPresentUI":true}}"#
    ])
    func documentUsesTheOriginalClosedNativeDecoder(_ json: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleVisionKitHostRequest.decode(operationID: "visionkit.scan_document", parametersJSON: json)
        }
    }

    @Test(arguments: [
        #"{"dataTypes":[]}"#, #"{"dataTypes":["text","text"]}"#,
        #"{"dataTypes":["barcode"],"textLanguages":["he"]}"#,
        #"{"dataTypes":["text"],"barcodeSymbologies":["QR"]}"#,
        #"{"recognizesMultipleItems":null}"#, #"{"isGuidanceEnabled":"false"}"#,
        #"{"textLanguages":["he","he"]}"#, #"{"maximumItemsPerSnapshot":1000}"#,
        #"{"presenter":{"userGesturePresent":true}}"#
    ])
    func liveRequestCannotReplaceNativeValidationOrTrustedPolicy(_ json: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleVisionKitHostRequest.decode(operationID: "visionkit.scan_data", parametersJSON: json)
        }
    }

    @Test(arguments: ["visionkit", "visionkit.start", "vision.scan_data", "visionkit.scan_data.extra", "VisionKit.capabilities"])
    func onlyExactOriginalOperationIDsAreAdmitted(_ operationID: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleVisionKitHostRequest.decode(operationID: operationID, parametersJSON: "{}")
        }
    }

    @Test(arguments: ["[]", "null", #""text""#, #"{"operation":null}"#, #"{"output":"pdf"}"#])
    func passiveCapabilitiesAcceptNoOptionsOrAuthority(_ json: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleVisionKitHostRequest.decode(operationID: "visionkit.capabilities", parametersJSON: json)
        }
    }

    @Test func originalUTF8WireLimitIsCheckedBeforeParsingIncludingCapabilities() throws {
        let maximum = HanlinAppleVisionKitBudget.standard.maximumRequestBytes
        let atLimit = "{}" + String(repeating: " ", count: maximum - 2)
        let admitted = try HanlinAppleVisionKitHostRequest.decode(
            operationID: "visionkit.capabilities", parametersJSON: atLimit)
        #expect(admitted.operation == .capabilities)
        let multibyte = String(repeating: "א", count: maximum / 2 + 1)
        #expect(multibyte.utf8.count == maximum + 2)
        #expect(throws: HanlinAppleVisionKitError.policyExceeded("visionkit_request_bytes")) {
            try HanlinAppleVisionKitHostRequest.decode(
                operationID: "visionkit.capabilities", parametersJSON: multibyte)
        }
    }
}
