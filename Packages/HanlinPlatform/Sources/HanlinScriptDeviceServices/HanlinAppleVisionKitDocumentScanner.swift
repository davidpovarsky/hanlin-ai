import Foundation

#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit) && canImport(PDFKit)
import ImageIO
import UIKit
import UniformTypeIdentifiers
import VisionKit

@MainActor
final class HanlinAppleVisionKitDocumentScanner: NSObject, @MainActor VNDocumentCameraViewControllerDelegate {
    private let request: HanlinAppleVisionKitDocumentRequest
    private let budget: HanlinAppleVisionKitBudget
    private let controller: VNDocumentCameraViewController
    private let session: HanlinAppleVisionKitSession<HanlinAppleVisionKitDocumentResult>

    init(request: HanlinAppleVisionKitDocumentRequest, presentation: HanlinAppleVisionKitPresentation,
         budget: HanlinAppleVisionKitBudget) {
        self.request = request
        self.budget = budget
        controller = VNDocumentCameraViewController()
        session = HanlinAppleVisionKitSession(controller: controller, presentation: presentation)
        super.init()
        controller.delegate = self
        session.beforeDismiss = { [weak self] in self?.controller.delegate = nil }
    }

    func run() async throws -> HanlinAppleVisionKitDocumentResult {
        try await session.run(controls: .init(cancel: { [weak self] in self?.session.cancel() }))
    }

    func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
        do {
            guard try session.commitNativeCompletion() else { return }
            // VNDocumentCameraScan has no public initializer. This is always the native delegate's result.
            Task { @MainActor in
                do {
                    let result = try await Self.encodeCapturedPages(pageCount: scan.pageCount, title: scan.title,
                        imageAt: { scan.imageOfPage(at: $0) }, request: self.request, budget: self.budget,
                        requireCurrent: { try self.session.requireCurrent() })
                    try self.session.requireCurrent()
                    self.session.resolve(.success(result))
                } catch {
                    self.session.resolve(.failure(error))
                }
            }
        } catch {
            session.resolve(.failure(error))
        }
    }

    func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { session.cancel() }

    func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: any Error) {
        guard !session.hasNativeCompletion else { return }
        do {
            try session.requireCurrent()
            session.resolve(.failure(HanlinAppleVisionKitError.nativeFailure(.init(error))))
        } catch {
            session.resolve(.failure(error))
        }
    }

    /// The native callback and fixture tests share this exact conversion path. This is not a capture substitute.
    static func encodeCapturedPages(pageCount: Int, title: String, imageAt: (Int) throws -> UIImage,
                                    request: HanlinAppleVisionKitDocumentRequest,
                                    budget: HanlinAppleVisionKitBudget,
                                    requireCurrent: @MainActor () throws -> Void) async throws -> HanlinAppleVisionKitDocumentResult {
        try request.validate(budget: budget)
        try requireCurrent()
        guard pageCount > 0, pageCount <= budget.maximumDocumentPages else {
            throw HanlinAppleVisionKitError.policyExceeded("visionkit_document_page_count_after_capture")
        }
        guard title.utf8.count <= budget.maximumRequestBytes else {
            throw HanlinAppleVisionKitError.policyExceeded("visionkit_document_title_bytes")
        }
        let output = request.output ?? .imagesAndPDF
        let format = request.imageFormat ?? .jpeg
        let includeImages = output != .pdf
        let includePDF = output != .images
        var totalPixels = 0
        var totalBytes = 0
        var encodedPages: [HanlinAppleResourceInput] = []
        var pages: [HanlinAppleVisionKitDocumentPage] = []
        for index in 0..<pageCount {
            try requireCurrent()
            let encoded: (Data, Int, Int, String?) = try autoreleasepool {
                let image = try imageAt(index)
                let rawWidth = image.cgImage.map { Double($0.width) } ?? Double(image.size.width * image.scale)
                let rawHeight = image.cgImage.map { Double($0.height) } ?? Double(image.size.height * image.scale)
                guard rawWidth.isFinite, rawHeight.isFinite, rawWidth >= 1, rawHeight >= 1,
                      rawWidth < Double(Int.max), rawHeight < Double(Int.max) else {
                    throw HanlinAppleVisionKitError.policyExceeded("visionkit_document_unrepresentable_dimensions")
                }
                _ = try budget.admittingPage(width: Int(rawWidth), height: Int(rawHeight), totalPixels: totalPixels)
                let data: Data?
                switch format {
                case .jpeg: data = image.jpegData(compressionQuality: request.imageCompressionQuality ?? 0.9)
                case .png: data = image.pngData()
                }
                guard let data, !data.isEmpty else {
                    throw HanlinAppleVisionKitError.unavailable("visionkit_native_image_encoding")
                }
                // Encoded bytes are checked after Apple's encoder returns, before base64/PDF materialization.
                _ = try budget.admittingPageBytes(data.count, totalBytes: totalBytes)
                guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                      CGImageSourceGetCount(source) == 1,
                      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                      let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
                      let height = properties[kCGImagePropertyPixelHeight] as? NSNumber else {
                    throw HanlinAppleVisionKitError.unavailable("visionkit_encoded_image_metadata")
                }
                let pixelWidth = width.intValue, pixelHeight = height.intValue
                _ = try budget.admittingPage(width: pixelWidth, height: pixelHeight, totalPixels: totalPixels)
                return (data, pixelWidth, pixelHeight, image.cgImage?.colorSpace?.name.map { $0 as String })
            }
            totalPixels = try budget.admittingPage(width: encoded.1, height: encoded.2, totalPixels: totalPixels)
            totalBytes = try budget.admittingPageBytes(encoded.0.count, totalBytes: totalBytes)
            let type = format == .jpeg ? UTType.jpeg : UTType.png
            let artifact: HanlinAppleImageArtifact? = includeImages ? .init(typeIdentifier: type.identifier,
                mimeType: type.preferredMIMEType, pixelWidth: encoded.1, pixelHeight: encoded.2,
                byteCount: encoded.0.count, dataBase64: encoded.0.base64EncodedString(), fileURL: nil,
                colorSpaceName: encoded.3) : nil
            pages.append(.init(pageNumber: index + 1, pixelWidth: encoded.1, pixelHeight: encoded.2, image: artifact))
            if includePDF { encodedPages.append(.data(encoded.0)) }
            await Task.yield()
        }
        var pdf: HanlinApplePDFArtifact?
        if includePDF {
            try requireCurrent()
            var pdfRequest = HanlinPDFOperationRequest(operation: .createFromImages)
            if !title.isEmpty { pdfRequest.metadata = .init(title: title) }
            let native = try await HanlinApplePDFService().execute(pdfRequest, inputs: encodedPages)
            try requireCurrent()
            guard native.artifacts.count == 1, let artifact = native.artifacts.first,
                  artifact.pageCount == pageCount else {
                throw HanlinAppleVisionKitError.unavailable("visionkit_original_pdf_output")
            }
            guard artifact.byteCount > 0, artifact.byteCount <= budget.maximumPDFBytes else {
                throw HanlinAppleVisionKitError.policyExceeded("visionkit_pdf_bytes_after_encoding")
            }
            pdf = artifact
        }
        try requireCurrent()
        return .init(operation: .scanDocument, nativePageCount: pageCount, nativeTitle: title, pages: pages,
                     pdf: pdf, warnings: [
                        "Document-camera page and pixel limits apply after native capture; VisionKit exposes no capture page limit.",
                        "Encoded-image and PDF byte limits are checked after their native encoders return."
                     ])
    }
}
#endif
