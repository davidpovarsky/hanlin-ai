import Foundation
import Testing
@testable import HanlinScriptDeviceServices

#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
import AVFoundation
import ImageIO
import PDFKit
import UIKit
import VisionKit
#endif

@Suite("Original VisionKit contracts, conversion and lifecycle")
@MainActor
struct HanlinAppleVisionKitTests {
    @Test(arguments: [
        #"{"operation":"scan_document","maximumDocumentPages":999}"#,
        #"{"operation":"scan_document","canPresentUI":true}"#,
        #"{"operation":"scan_document","output":null}"#,
        #"{"operation":"scan_document","imageFormat":"png","imageCompressionQuality":0.4}"#,
        #"{"operation":"scan_data","autoStart":true}"#,
        #"{"operation":"scan_data","sessionOwner":"model-supplied"}"#,
        #"{"operation":"scan_data","dataTypes":["barcode"],"textLanguages":["he"]}"#,
        #"{"operation":"scan_data","dataTypes":["text","text"]}"#
    ])
    func closedRequestsRejectAuthorityAndInapplicableOptions(_ json: String) throws {
        if json.contains("scan_document") {
            #expect(throws: (any Error).self) { try HanlinAppleVisionKitDocumentRequest.decode(json) }
        } else {
            #expect(throws: (any Error).self) { try HanlinAppleVisionKitDataRequest.decode(json) }
        }
    }

    @Test
    func explicitNativeChoicesSurviveDecoding() throws {
        let document = try HanlinAppleVisionKitDocumentRequest.decode(#"{"operation":"scan_document","output":"pdf","imageFormat":"jpeg","imageCompressionQuality":0.23}"#)
        #expect(document.output == .pdf)
        #expect(document.imageFormat == .jpeg)
        #expect(document.imageCompressionQuality == 0.23)
        let data = try HanlinAppleVisionKitDataRequest.decode(#"{"operation":"scan_data","dataTypes":["text","barcode"],"textLanguages":["he-IL"],"textContentType":"url","barcodeSymbologies":["QR"],"qualityLevel":"accurate","recognizesMultipleItems":true,"isHighFrameRateTrackingEnabled":false,"isPinchToZoomEnabled":false,"isGuidanceEnabled":false,"isHighlightingEnabled":true}"#)
        #expect(data.dataTypes == [.text, .barcode])
        #expect(data.textLanguages == ["he-IL"])
        #expect(data.textContentType == .url)
        #expect(data.barcodeSymbologies == ["QR"])
        #expect(data.qualityLevel == .accurate)
        #expect(data.recognizesMultipleItems == true)
        #expect(data.isHighFrameRateTrackingEnabled == false)
        #expect(data.isPinchToZoomEnabled == false)
        #expect(data.isGuidanceEnabled == false)
        #expect(data.isHighlightingEnabled == true)
    }

    @Test(arguments: [" ", "א"])
    func wireAdmissionPrecedesJSONParsing(_ character: String) throws {
        let budget = HanlinAppleVisionKitBudget(maximumRequestBytes: 8)
        let json = String(repeating: character, count: 9)
        #expect(throws: HanlinAppleVisionKitError.policyExceeded("visionkit_request_bytes")) {
            try HanlinAppleVisionKitDocumentRequest.decode(json, budget: budget)
        }
        #expect(throws: HanlinAppleVisionKitError.policyExceeded("visionkit_request_bytes")) {
            try HanlinAppleVisionKitDataRequest.decode(json, budget: budget)
        }
        let exact = #"{"operation":"scan_document"}"#
        let decoded = try HanlinAppleVisionKitDocumentRequest.decode(exact,
            budget: .init(maximumRequestBytes: exact.utf8.count))
        #expect(decoded.operation == .scanDocument)
    }

    @Test(arguments: [0, -1, Int.min])
    func trustedBudgetRejectsNonpositiveLimits(_ invalid: Int) {
        #expect(throws: HanlinAppleVisionKitError.invalidRequest("visionkit_positive_trusted_budget")) {
            try HanlinAppleVisionKitBudget(maximumDocumentPages: invalid).validate()
        }
    }

    @Test
    func pixelAndByteAdmissionIsOverflowSafe() throws {
        let budget = HanlinAppleVisionKitBudget(maximumPixelDimension: Int.max, maximumPixelsPerPage: Int.max,
            maximumTotalPixels: Int.max, maximumEncodedBytesPerPage: Int.max, maximumTotalEncodedBytes: Int.max)
        #expect(throws: HanlinAppleVisionKitError.policyExceeded("visionkit_document_pixels")) {
            try budget.admittingPage(width: Int.max, height: 2, totalPixels: 0)
        }
        #expect(throws: HanlinAppleVisionKitError.policyExceeded("visionkit_document_pixels")) {
            try budget.admittingPage(width: 2, height: 2, totalPixels: Int.max - 3)
        }
        let lastPixel = try budget.admittingPage(width: 1, height: 1, totalPixels: Int.max - 1)
        let lastByte = try budget.admittingPageBytes(1, totalBytes: Int.max - 1)
        #expect(lastPixel == Int.max)
        #expect(lastByte == Int.max)
        #expect(throws: HanlinAppleVisionKitError.policyExceeded("visionkit_document_encoded_bytes")) {
            try budget.admittingPageBytes(2, totalBytes: Int.max - 1)
        }
    }

    @Test(arguments: HanlinAppleVisionKitOperation.allCases)
    func familySchemasAreClosedAndResolveEveryReference(_ operation: HanlinAppleVisionKitOperation) throws {
        let entry = try #require(HanlinAppleCapabilityCatalog.visionKitDescriptors.first {
            $0.operationID == "visionkit." + operation.rawValue
        })
        let requestObject = try JSONSerialization.jsonObject(with: Data(entry.requestSchemaJSON.utf8))
        let responseObject = try JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8))
        let request = try #require(requestObject as? [String: Any])
        let response = try #require(responseObject as? [String: Any])
        #expect(request["additionalProperties"] as? Bool == false)
        #expect(response["additionalProperties"] as? Bool == false)
        let properties = try #require(request["properties"] as? [String: Any])
        #expect(properties["budget"] == nil)
        #expect(properties["canPresentUI"] == nil)
        #expect(properties["sessionOwner"] == nil)
        #expect(entry.exposure["sdk"] == "notExposed")
        #expect(entry.mayRequestSystemPermission == (operation != .capabilities))
        #expect(entry.requiresForeground == (operation != .capabilities))
        if operation != .capabilities {
            #expect(entry.allowedContexts == ["mainApplication"])
            #expect(entry.usageDescriptions == ["NSCameraUsageDescription"])
        }
        let definitions = response["$defs"] as? [String: Any] ?? [:]
        func inspect(_ value: Any) {
            if let object = value as? [String: Any] {
                if let reference = object["$ref"] as? String {
                    #expect(reference.hasPrefix("#/$defs/"))
                    #expect(definitions[String(reference.dropFirst(8))] != nil)
                }
                object.values.forEach(inspect)
            } else if let array = value as? [Any] { array.forEach(inspect) }
        }
        inspect(response)
        try Self.exportRaw(Data(entry.requestSchemaJSON.utf8), name: entry.operationID + ".request.schema.json")
        try Self.exportRaw(Data(entry.responseSchemaJSON.utf8), name: entry.operationID + ".response.schema.json")
    }

    @Test
    func nativeFailureRetainsDomainAndCode() throws {
        let failure = HanlinAppleVisionKitNativeFailure(NSError(domain: "VisionKit.fixture", code: 27,
            userInfo: [NSLocalizedDescriptionKey: String(repeating: "x", count: 3_000)]))
        #expect(failure.domain == "VisionKit.fixture")
        #expect(failure.code == 27)
        #expect(failure.message.count == 2_048)
        let decoded = try JSONDecoder().decode(HanlinAppleVisionKitNativeFailure.self, from: JSONEncoder().encode(failure))
        #expect(decoded == failure)
    }

    private static func exportRaw(_ data: Data, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["HANLIN_VISIONKIT_SCHEMA_OUTPUT"] else { return }
        let url = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try data.write(to: url.appendingPathComponent(name), options: .atomic)
    }

    #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
    @Test(arguments: [HanlinAppleVisionKitDocumentOutput.images, .pdf, .imagesAndPDF])
    func nativePageConversionUsesOriginalImageAndPDFTypes(_ output: HanlinAppleVisionKitDocumentOutput) async throws {
        let images = [Self.image(.red), Self.image(.blue)]
        let original = try images.map { try #require($0.pngData()) }
        var reads: [Int] = []
        let result = try await HanlinAppleVisionKitDocumentScanner.encodeCapturedPages(pageCount: 2, title: "מסמך Native 27",
            imageAt: { index in reads.append(index); return images[index] },
            request: .init(output: output, imageFormat: output == .pdf ? .png : .jpeg,
                           imageCompressionQuality: output == .pdf ? nil : 0.72),
            budget: .standard, requireCurrent: {})
        #expect(reads == [0, 1])
        #expect(result.nativePageCount == 2)
        #expect(result.pages.map(\.pageNumber) == [1, 2])
        #expect(result.nativeTitle == "מסמך Native 27")
        for (index, page) in result.pages.enumerated() {
            #expect(page.pixelWidth == 160 && page.pixelHeight == 100)
            if output != .pdf {
                let artifact = try #require(page.image)
                let encoded = try #require(artifact.dataBase64)
                let bytes = try #require(Data(base64Encoded: encoded))
                #expect(bytes.count == artifact.byteCount)
                let source = try #require(CGImageSourceCreateWithData(bytes as CFData, nil))
                let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
                #expect(decoded.width == artifact.pixelWidth && decoded.height == artifact.pixelHeight)
                #expect(artifact.fileURL == nil)
            } else { #expect(page.image == nil) }
            let after = try #require(images[index].pngData())
            #expect(after == original[index])
        }
        if output != .images {
            let artifact = try #require(result.pdf)
            let bytes = try #require(Data(base64Encoded: artifact.dataBase64))
            let document = try #require(PDFDocument(data: bytes))
            #expect(bytes.count == artifact.byteCount)
            #expect(document.pageCount == 2)
            #expect(document.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String == result.nativeTitle)
        } else { #expect(result.pdf == nil) }
        try Self.exportRaw(JSONEncoder().encode(result), name: "visionkit.scan_document.fixture-" + output.rawValue + ".json")
    }

    @Test(arguments: [0, 3, Int.max])
    func postCapturePageBoundsRejectBeforeReadingImages(_ nativeCount: Int) async {
        var reads = 0
        await #expect(throws: HanlinAppleVisionKitError.policyExceeded("visionkit_document_page_count_after_capture")) {
            try await HanlinAppleVisionKitDocumentScanner.encodeCapturedPages(pageCount: nativeCount, title: "",
                imageAt: { _ in reads += 1; return Self.image(.red) }, request: .init(),
                budget: .init(maximumDocumentPages: 2), requireCurrent: {})
        }
        #expect(reads == 0)
    }

    @Test(arguments: ["imageBytes", "pdfBytes", "owner"])
    func conversionLimitsAndRevocationRejectHandoff(_ kind: String) async throws {
        let image = Self.image(.green)
        var checks = 0
        let budget = HanlinAppleVisionKitBudget(maximumEncodedBytesPerPage: kind == "imageBytes" ? 1 : 16_777_216,
                                               maximumPDFBytes: kind == "pdfBytes" ? 1 : 67_108_864)
        await #expect(throws: (any Error).self) {
            try await HanlinAppleVisionKitDocumentScanner.encodeCapturedPages(pageCount: 1, title: "",
                imageAt: { _ in image }, request: .init(output: .imagesAndPDF), budget: budget,
                requireCurrent: { checks += 1; if kind == "owner" && checks >= 3 { throw FixtureError.revoked } })
        }
        #expect(checks >= 2)
    }

    @available(iOS 16.0, *)
    @Test(arguments: ["items", "perItem", "aggregate", "unlimited"])
    func boundedSnapshotRetainsNativeCoordinateValues(_ kind: String) throws {
        let points = HanlinAppleVisionKitQuadrilateral(topLeft: .init(x: -4.25, y: 10.5), topRight: .init(x: 520.75, y: 11),
            bottomRight: .init(x: 519, y: 50), bottomLeft: .init(x: -3, y: 49))
        let viewport = HanlinAppleVisionKitViewport(x: 0, y: 0, width: 400, height: 700)
        let ids = [UUID(), UUID(), UUID()]
        let budget = HanlinAppleVisionKitBudget(maximumItemsPerSnapshot: kind == "items" ? 1 : 3,
            maximumPayloadBytesPerItem: kind == "perItem" ? 1 : 100,
            maximumPayloadBytesPerSnapshot: kind == "aggregate" ? 4 : 100)
        var reads = 0
        let snapshot = try HanlinAppleVisionKitDataScanner.makeSnapshot(nativeItemCount: 3, sequence: 7, viewport: viewport,
            budget: budget) { index in
                reads += 1
                return .init(id: ids[index], kind: .text, bounds: points, confidence: 0.75,
                             transcript: "אב", payloadStringValue: nil, symbology: nil)
            }
        #expect(snapshot.coordinateSpace == "scannerViewPoints")
        #expect(snapshot.viewport == viewport)
        #expect(snapshot.nativeItemCount == 3)
        #expect(snapshot.sequence == 7)
        #expect(reads == (kind == "items" ? 1 : 3))
        let expected = kind == "unlimited" ? 3 : (kind == "perItem" ? 0 : 1)
        #expect(snapshot.items.count == expected)
        #expect(snapshot.omittedItemCount == 3 - expected)
        #expect(snapshot.isIncomplete == (expected != 3))
        for (index, item) in snapshot.items.enumerated() {
            #expect(item.id == ids[index])
            #expect(item.bounds == points)
            #expect(item.transcript == "אב")
        }
        if kind == "items" { #expect(snapshot.limits == [.itemCount]) }
        if kind == "perItem" { #expect(snapshot.limits == [.itemPayloadBytes]) }
        if kind == "aggregate" { #expect(snapshot.limits == [.totalPayloadBytes]) }
        if kind == "unlimited" { #expect(snapshot.limits.isEmpty) }
        let result = HanlinAppleVisionKitDataResult(operation: .scanData, nativeDidStart: true,
            nativeSnapshotReceived: true, snapshot: snapshot)
        try Self.exportRaw(JSONEncoder().encode(result), name: "visionkit.scan_data.fixture-" + kind + ".json")
    }

    @Test
    func cancellationJoinsOutstandingPresentationAndDismissesOnce() async throws {
        let began = Gate(), release = Gate()
        var events: [String] = []
        var dismisses = 0
        let presentation = HanlinAppleVisionKitPresentation(requireCurrent: {}, present: { _, _ in
            events.append("present")
            began.open()
            await release.wait()
            events.append("presentReturned")
        }, dismiss: { _ in dismisses += 1; events.append("dismiss") })
        let session = HanlinAppleVisionKitSession<Int>(controller: UIViewController(), presentation: presentation)
        let running = Task { @MainActor in try await session.run(controls: .init(cancel: { session.cancel() })) }
        await began.wait()
        running.cancel()
        release.open()
        let result = await running.result
        guard case .failure(let error) = result else { Issue.record("Cancellation unexpectedly succeeded"); return }
        #expect(error is CancellationError)
        #expect(events == ["present", "presentReturned", "dismiss"])
        #expect(dismisses == 1)
        session.cancel()
        await Task.yield()
        #expect(dismisses == 1)
    }

    @Test
    func committedNativeOutcomeSurvivesCancellationAndJoinsDismissal() async throws {
        let presented = Gate(), dismissBegan = Gate(), releaseDismiss = Gate()
        var dismisses = 0
        var returned = false
        let presentation = HanlinAppleVisionKitPresentation(requireCurrent: {}, present: { _, _ in presented.open() },
            dismiss: { _ in dismisses += 1; dismissBegan.open(); await releaseDismiss.wait() })
        let session = HanlinAppleVisionKitSession<Int>(controller: UIViewController(), presentation: presentation)
        let running = Task { @MainActor in
            defer { returned = true }
            return try await session.run(controls: .init(cancel: { session.cancel() }))
        }
        await presented.wait()
        let committed = try session.commitNativeCompletion()
        #expect(committed)
        session.resolve(.success(27))
        running.cancel()
        await dismissBegan.wait()
        #expect(!returned)
        releaseDismiss.open()
        let value = try await running.value
        #expect(value == 27)
        #expect(returned)
        #expect(dismisses == 1)
    }

    @Test
    func nativeCompletionPrecedesALatePresentationFailure() async throws {
        let began = Gate(), release = Gate(), unwound = Gate()
        var dismisses = 0
        let presentation = HanlinAppleVisionKitPresentation(requireCurrent: {}, present: { _, _ in
            began.open()
            await release.wait()
            unwound.open()
            throw CancellationError()
        }, dismiss: { _ in dismisses += 1 })
        let session = HanlinAppleVisionKitSession<Int>(controller: UIViewController(), presentation: presentation)
        let running = Task { @MainActor in try await session.run(controls: .init(cancel: { session.cancel() })) }
        await began.wait()
        let committed = try session.commitNativeCompletion()
        #expect(committed)
        running.cancel()
        release.open()
        await unwound.wait()
        await Task.yield()
        #expect(!session.isResolved)
        session.resolve(.success(42))
        let value = try await running.value
        #expect(value == 42)
        #expect(dismisses == 1)
    }

    @Test
    func ownerRevocationDuringDismissalPreventsResultDelivery() async throws {
        let presented = Gate(), dismissBegan = Gate(), release = Gate()
        var current = true
        let presentation = HanlinAppleVisionKitPresentation(requireCurrent: { if !current { throw FixtureError.revoked } },
            present: { _, _ in presented.open() }, dismiss: { _ in dismissBegan.open(); await release.wait() })
        let session = HanlinAppleVisionKitSession<Int>(controller: UIViewController(), presentation: presentation)
        let running = Task { @MainActor in try await session.run(controls: .init(cancel: { session.cancel() })) }
        await presented.wait()
        _ = try session.commitNativeCompletion()
        session.resolve(.success(99))
        await dismissBegan.wait()
        current = false
        release.open()
        let result = await running.result
        guard case .failure(let error) = result else { Issue.record("Revoked owner received captured output"); return }
        #expect(error as? FixtureError == .revoked)
    }

    @available(iOS 16.0, *)
    @Test(arguments: [false, true])
    func revokedOriginalHostCannotPresentEitherScanner(_ live: Bool) async {
        var presents = 0
        let presentation = HanlinAppleVisionKitPresentation(requireCurrent: { throw FixtureError.revoked },
            present: { _, _ in presents += 1 }, dismiss: { _ in })
        await #expect(throws: FixtureError.revoked) {
            if live { _ = try await HanlinAppleVisionService().scanData(.init(), presentation: presentation) }
            else { _ = try await HanlinAppleVisionService().scanDocument(.init(), presentation: presentation) }
        }
        #expect(presents == 0)
    }

    @Test
    func capabilityInspectionDoesNotRequestCameraAuthorization() throws {
        let before = AVCaptureDevice.authorizationStatus(for: .video)
        let value = try HanlinAppleVisionService().visionKitCapabilities()
        let after = AVCaptureDevice.authorizationStatus(for: .video)
        #expect(before == after)
        #expect(value.documentCameraHasNativePageLimit == false)
        #expect(value.requiresExplicitPresentation)
        #expect(value.liveScannerRequiresExplicitStart)
        try Self.exportRaw(JSONEncoder().encode(value), name: "visionkit.capabilities.fixture-native.json")
    }

    private static func image(_ color: UIColor) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: 160, height: 100), format: format).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 160, height: 100))
            UIColor.white.setFill()
            context.fill(CGRect(x: 13, y: 17, width: 29, height: 31))
        }
    }

    private enum FixtureError: Error, Equatable { case revoked }

    @MainActor
    private final class Gate {
        private var isOpen = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        func wait() async {
            if isOpen { return }
            await withCheckedContinuation { waiters.append($0) }
        }
        func open() {
            guard !isOpen else { return }
            isOpen = true
            let values = waiters
            waiters.removeAll()
            values.forEach { $0.resume() }
        }
    }
    #endif
}
