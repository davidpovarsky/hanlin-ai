import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(UIKit)
import UIKit
#endif

@Suite("Apple PDF contracts and native document operations")
struct HanlinApplePDFTests {
    @Test(arguments: [
        #"{"operation":"info"}"#,
        #"{"operation":"info","inputsBase64":[]}"#,
        #"{"operation":"info","inputsBase64":["AA==","AA=="]}"#,
        #"{"operation":"info","inputsBase64":["AA=="],"pageNumbers":[0]}"#,
        #"{"operation":"info","inputsBase64":["AA=="],"pageNumbers":[1,1]}"#,
        #"{"operation":"info","inputsBase64":["AA=="],"pageRange":{"start":2,"end":1}}"#,
        #"{"operation":"info","inputsBase64":["AA=="],"pageNumbers":[1],"pageRange":{"start":1,"end":2}}"#,
        #"{"operation":"rotate_pages","inputsBase64":["AA=="],"rotationDegrees":45}"#,
        #"{"operation":"reorder_pages","inputsBase64":["AA=="]}"#,
        #"{"operation":"search","inputsBase64":["AA=="],"query":""}"#,
        #"{"operation":"render_pages","inputsBase64":["AA=="],"dpi":0}"#,
        #"{"operation":"render_pages","inputsBase64":["AA=="],"maximumPixelDimension":0}"#,
        #"{"operation":"split","inputsBase64":["AA=="],"pageGroups":[[]]}"#,
        #"{"operation":"split","inputsBase64":["AA=="],"pageGroups":[[1]],"pageNumbers":[1]}"#,
        #"{"operation":"info","inputsBase64":["AA=="],"passwords":[]}"#,
        #"{"operation":"export","inputsBase64":["AA=="],"outputUserPassword":"reader"}"#,
        #"{"operation":"export","inputsBase64":["AA=="],"outputOwnerPassword":""}"#,
        #"{"operation":"export","inputsBase64":["AA=="],"outputOwnerPassword":"owner","outputPermissions":256}"#,
        #"{"operation":"set_bookmarks","inputsBase64":["AA=="],"bookmarks":[{"title":"Wrong","pageNumber":0}]}"#,
        #"{"operation":"set_bookmarks","inputsBase64":["AA=="],"bookmarks":[{"title":"Wrong","url":"https://example.invalid"}]}"#,
        #"{"operation":"extract_text","inputsBase64":["AA=="],"ocrMode":null}"#
    ])
    func malformedInputFailsBeforeParsingOrWriting(json: String) {
        #expect(throws: (any Error).self) { try HanlinPDFOperationRequest.decode(json) }
    }

    @Test
    func passwordsMayBeExplicitlyAbsentPerInputButSourcesCannotBeAmbiguous() throws {
        let request = try HanlinPDFOperationRequest.decode(
            #"{"operation":"merge","inputsBase64":["AA==","AA=="],"passwords":[null,"reader"],"allowUnencryptedOutput":false}"#)
        #expect(request.passwords?.count == 2)
        #expect(request.passwords?[0] == nil)
        #expect(throws: (any Error).self) { try request.validate(externalInputCount: 2) }
        let bookmark = try HanlinPDFOperationRequest.decode(
            #"{"operation":"set_bookmarks","bookmarks":[{"title":"תחילה","pageNumber":1}]}"#, externalInputCount: 1)
        #expect(bookmark.bookmarks?.first?.children.isEmpty == true)
        #expect(bookmark.bookmarks?.first?.isOpen == false)
        var large = HanlinPDFOperationRequest(operation: .info)
        large.limit = 1_000_000
        large.offset = 100_000
        try large.validate(externalInputCount: 1)
    }

    @Test
    func catalogKeepsPagesUnitsSecretsAndExactOperationFields() throws {
        for operation in HanlinPDFOperation.allCases {
            let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "pdf." + operation.rawValue))
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any])
            let properties = try #require(schema["properties"] as? [String: Any])
            #expect(Set(properties.keys) == operation.requestKeys)
            #expect(descriptor.limitations.contains { $0.contains("one-based") })
            if let passwords = properties["passwords"] as? [String: Any] {
                #expect(passwords["writeOnly"] as? Bool == true)
            }
        }
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        #expect(declarations.contains("HanlinApplePDFBookmarkInput"))
        #expect(declarations.contains("HanlinApplePDFPageResult"))
    }

    #if canImport(PDFKit)
    @Test
    func pageSelectionHasNoOffByOneOrZeroPageRangeTrap() throws {
        var request = HanlinPDFOperationRequest(operation: .info)
        #expect(try HanlinApplePDFService.selectedPages(request, count: 0) == [])
        request.pageRange = .init(start: 2, end: 4)
        #expect(try HanlinApplePDFService.selectedPages(request, count: 4) == [2, 3, 4])
        #expect(throws: HanlinApplePDFError.pageOutOfRange(4)) {
            try HanlinApplePDFService.selectedPages(request, count: 3)
        }
        request.pageRange = nil; request.pageNumbers = [3, 1]
        #expect(try HanlinApplePDFService.selectedPages(request, count: 3) == [3, 1])
    }

    @Test
    func cancellationPrecedesNativePDFParsing() async throws {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinApplePDFService().execute(.init(operation: .info), inputs: [.data(Data([0]))])
        }
        do {
            _ = try await task.value
            Issue.record("Cancelled PDF work must not parse or create artifacts")
        } catch is CancellationError {}
    }
    #endif

    #if canImport(UIKit) && canImport(PDFKit)
    @Test @MainActor
    func nativeTextSearchReorderRotateAndSourcePreservation() async throws {
        let source = Self.textPDF()
        let service = HanlinApplePDFService()
        let info = try await service.execute(.init(operation: .info), inputs: [.data(source)])
        #expect(info.inputDocuments.first?.pageCount == 2)
        #expect(info.pages.map(\.pageNumber) == [1, 2])
        var extraction = HanlinPDFOperationRequest(operation: .extractText)
        extraction.pageRange = .init(start: 2, end: 2); extraction.ocrMode = .never
        let text = try await service.execute(extraction, inputs: [.data(source)])
        #expect(text.text?.contains("SECOND PAGE") == true)
        #expect(text.text?.contains("FIRST PAGE") == false)
        #expect(text.pages.first?.textSource == "textLayer")
        var search = HanlinPDFOperationRequest(operation: .search); search.query = "FIRST"
        let matches = try await service.execute(search, inputs: [.data(source)])
        #expect(matches.matches.first?.locations.first?.pageNumber == 1)
        #expect((matches.matches.first?.locations.first?.bounds.width ?? 0) > 0)
        var order = HanlinPDFOperationRequest(operation: .reorderPages); order.pageNumbers = [2, 1]
        let reordered = try await service.execute(order, inputs: [.data(source)])
        let reorderedDocument = try #require(PDFDocument(data: Self.pdfData(reordered)))
        #expect(reorderedDocument.page(at: 0)?.string?.contains("SECOND PAGE") == true)
        var rotate = HanlinPDFOperationRequest(operation: .rotatePages)
        rotate.pageNumbers = [1]; rotate.rotationDegrees = 90
        let rotated = try await service.execute(rotate, inputs: [.data(source)])
        let rotatedDocument = try #require(PDFDocument(data: Self.pdfData(rotated)))
        #expect(rotatedDocument.page(at: 0)?.rotation == 90)
        let original = try #require(PDFDocument(data: source))
        #expect(original.page(at: 0)?.rotation == 0)
        #expect(original.page(at: 0)?.string?.contains("FIRST PAGE") == true)
    }

    @Test @MainActor
    func authorizedFileIsSnapshottedAndNeverOverwritten() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hanlin-pdf-fixture-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let originalURL = directory.appendingPathComponent("original.pdf")
        let source = Self.textPDF()
        try source.write(to: originalURL)
        var rotate = HanlinPDFOperationRequest(operation: .rotatePages)
        rotate.pageNumbers = [2]; rotate.rotationDegrees = 180
        let changed = try await HanlinApplePDFService().execute(rotate, inputs: [.fileURL(originalURL)])
        #expect(try Data(contentsOf: originalURL) == source)
        let result = try #require(PDFDocument(data: Self.pdfData(changed)))
        #expect(result.page(at: 1)?.rotation == 180)
        let unchanged = try #require(PDFDocument(url: originalURL))
        #expect(unchanged.page(at: 1)?.rotation == 0)
    }

    @Test @MainActor
    func nativeSplitMergeAndBookmarkRoundTrip() async throws {
        let source = Self.textPDF()
        let service = HanlinApplePDFService()
        var bookmark = HanlinPDFOperationRequest(operation: .setBookmarks)
        bookmark.bookmarks = [.init(title: "Start", pageNumber: 1, isOpen: true, children: [.init(title: "Second", pageNumber: 2)])]
        let bookmarked = try await service.execute(bookmark, inputs: [.data(source)])
        let bookmarkedData = try Self.pdfData(bookmarked)
        let tree = try await service.execute(.init(operation: .bookmarks), inputs: [.data(bookmarkedData)])
        if tree.bookmarks.first?.pageNumber != 1 || tree.bookmarks.first?.isOpen != true {
            HanlinAppleNativeDiagnostics.outlines(source: source, serviceOutput: bookmarkedData)
        }
        #expect(tree.bookmarks.first?.pageNumber == 1)
        #expect(tree.bookmarks.first?.isOpen == true)
        #expect(tree.bookmarks.first?.children.first?.pageNumber == 2)
        var split = HanlinPDFOperationRequest(operation: .split); split.pageGroups = [[2], [1, 2]]
        let pieces = try await service.execute(split, inputs: [.data(bookmarkedData)])
        #expect(pieces.artifacts.map(\.pageCount) == [1, 2])
        let firstArtifact = try #require(pieces.artifacts.first)
        let secondArtifact = try #require(pieces.artifacts.last)
        let first = try #require(Data(base64Encoded: firstArtifact.dataBase64))
        let second = try #require(Data(base64Encoded: secondArtifact.dataBase64))
        let merged = try await service.execute(.init(operation: .merge), inputs: [.data(first), .data(second)])
        let document = try #require(PDFDocument(data: Self.pdfData(merged)))
        #expect(document.pageCount == 3)
        #expect(document.page(at: 0)?.string?.contains("SECOND PAGE") == true)
        #expect(document.page(at: 1)?.string?.contains("FIRST PAGE") == true)
        let mergedTree = try await service.execute(.init(operation: .bookmarks), inputs: [.data(Self.pdfData(merged))])
        #expect(mergedTree.bookmarks.count == 2)
        #expect(mergedTree.bookmarks.first?.pageNumber == nil)
        #expect(mergedTree.bookmarks.first?.children.first?.pageNumber == 1)
        #expect(mergedTree.bookmarks.last?.pageNumber == 2)
        #expect(mergedTree.bookmarks.last?.children.first?.pageNumber == 3)
    }

    @Test @MainActor
    func nativeEncryptedDocumentRequiresPasswordAndCannotSilentlyLoseEncryption() async throws {
        let service = HanlinApplePDFService()
        var request = HanlinPDFOperationRequest(operation: .export)
        request.outputOwnerPassword = "fixture-owner"; request.outputUserPassword = "fixture-reader"
        request.outputPermissions = 255
        let encrypted = try await service.execute(request, inputs: [.data(Self.textPDF())])
        #expect(encrypted.artifacts.first?.isEncrypted == true)
        let bytes = try Self.pdfData(encrypted)
        let locked = try await service.execute(.init(operation: .info), inputs: [.data(bytes)])
        #expect(locked.inputDocuments.first?.isLocked == true)
        #expect(locked.inputDocuments.first?.pageCount == nil)
        do {
            _ = try await service.execute(.init(operation: .extractText), inputs: [.data(bytes)])
            Issue.record("Locked extraction must require a password")
        } catch HanlinApplePDFError.passwordRequired(1) {}
        var read = HanlinPDFOperationRequest(operation: .extractText)
        read.passwords = ["fixture-reader"]; read.ocrMode = .never
        let text = try await service.execute(read, inputs: [.data(bytes)])
        #expect(text.text?.contains("FIRST PAGE") == true)
        var copy = HanlinPDFOperationRequest(operation: .export); copy.passwords = ["fixture-reader"]
        do {
            let result = try await service.execute(copy, inputs: [.data(bytes)])
            #expect(result.artifacts.first?.isEncrypted == true)
        } catch HanlinApplePDFError.explicitEncryptionChoiceRequired {
            // Native export can either preserve encryption or require an explicit
            // output security choice. Neither path may silently return plaintext.
        }
    }

    @Test @MainActor
    func scannedImagePDFActuallyUsesSharedNativeVisionOCR() async throws {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1300, height: 240), format: format).image { context in
            UIColor.white.setFill(); context.fill(CGRect(x: 0, y: 0, width: 1300, height: 240))
            ("SCAN HANLIN 4321" as NSString).draw(at: CGPoint(x: 50, y: 70),
                withAttributes: [.font: UIFont.systemFont(ofSize: 92, weight: .bold), .foregroundColor: UIColor.black])
        }
        let imageData = try #require(image.pngData())
        var create = HanlinPDFOperationRequest(operation: .createFromImages)
        create.imagePageSize = .init(width: 650, height: 120)
        create.imageCompressionQuality = 1
        let service = HanlinApplePDFService()
        let document = try await service.execute(create, inputs: [.data(imageData)])
        let pdf = try Self.pdfData(document)
        var extract = HanlinPDFOperationRequest(operation: .extractText)
        extract.ocrMode = .always; extract.ocrLanguages = ["en-US"]; extract.ocrUsesLanguageCorrection = false
        let result = try await service.execute(extract, inputs: [.data(pdf)])
        #expect(result.pages.first?.textSource == "ocr")
        #expect(result.text?.contains("SCAN HANLIN 4321") == true)
        #expect(result.pages.first?.ocrObservations?.isEmpty == false)
        var render = HanlinPDFOperationRequest(operation: .renderPages); render.dpi = 72
        let rendered = try await service.execute(render, inputs: [.data(pdf)])
        #expect(rendered.pages.first?.image?.pixelWidth == 650)
        #expect(rendered.pages.first?.image?.pixelHeight == 120)
    }

    @MainActor
    private static func textPDF() -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
            for text in ["FIRST PAGE HANLIN", "SECOND PAGE HANLIN"] {
                context.beginPage()
                (text as NSString).draw(at: CGPoint(x: 50, y: 70),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 32), .foregroundColor: UIColor.black])
            }
        }
    }

    private static func pdfData(_ result: HanlinPDFOperationResult) throws -> Data {
        let artifact = try #require(result.artifacts.first)
        return try #require(Data(base64Encoded: artifact.dataBase64))
    }
    #endif
}
