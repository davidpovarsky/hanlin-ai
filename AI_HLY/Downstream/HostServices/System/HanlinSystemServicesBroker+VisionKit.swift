#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import UIKit

/// A returned FileService receipt, not a second writer or a serialized resource grant.
struct HanlinAppleVisionKitHostOutput: Codable, Sendable {
    enum Kind: String, Codable, Sendable { case image, pdf }
    let kind: Kind
    let pageNumber: Int?
    let committed: Bool
    let file: NativeUIFileReference?
    let publicationDurable: Bool?
    let publicationError: String?
    let automaticRetryAllowed: Bool

    func withholdingLocator() -> Self {
        .init(kind: kind, pageNumber: pageNumber, committed: committed, file: nil,
              publicationDurable: publicationDurable, publicationError: nil, automaticRetryAllowed: false)
    }
}

struct HanlinAppleVisionKitDocumentHostResult: Codable, Sendable {
    /// Withheld when the original UI owner was revoked after native completion/publication.
    let nativeResult: HanlinAppleVisionKitDocumentResult?
    let nativeCaptureCompleted: Bool
    let expectedOutputCount: Int
    let hostOutputs: [HanlinAppleVisionKitHostOutput]
    let resultWithheld: Bool
    let automaticRetryAllowed: Bool
}

extension HanlinSystemServicesBroker {
    @MainActor
    func visionKitCapabilities(context: HanlinHostCallContext) throws -> HanlinAppleVisionKitCapabilities {
        try requireCapability("camera", in: context)
        try requireAppleOperation("visionkit.capabilities", context: context)
        try Task.checkCancellation()
        return try HanlinAppleVisionService().visionKitCapabilities()
    }

    @MainActor
    func scanVisionKitDocument(_ request: HanlinAppleVisionKitDocumentRequest,
        presentation: HanlinAppleVisionKitPresentation, context: HanlinHostCallContext
    ) async throws -> HanlinAppleVisionKitDocumentHostResult {
        try request.validate()
        try Task.checkCancellation()
        try requireVisionKitAuthority(operationID: "visionkit.scan_document", writesFiles: true, context: context)
        let current = visionKitPresentation(presentation, operationID: "visionkit.scan_document",
                                           writesFiles: true, context: context)
        let native = try await HanlinAppleVisionService().scanDocument(request, presentation: current)
        // A completed native scan is not repeated if publication fails or cancellation arrives late.
        return await publishVisionKitDocument(native, context: context, requireCurrent: current.requireCurrent)
    }

    @MainActor
    func scanVisionKitData(_ request: HanlinAppleVisionKitDataRequest,
        presentation: HanlinAppleVisionKitPresentation, context: HanlinHostCallContext,
        progress: (@MainActor @Sendable (HanlinAppleVisionKitDataSnapshot) -> Void)? = nil
    ) async throws -> HanlinAppleVisionKitDataResult {
        try request.validate()
        try Task.checkCancellation()
        try requireVisionKitAuthority(operationID: "visionkit.scan_data", writesFiles: false, context: context)
        let current = visionKitPresentation(presentation, operationID: "visionkit.scan_data",
                                           writesFiles: false, context: context)
        let result = try await HanlinAppleVisionService().scanData(request, presentation: current, progress: progress)
        try current.requireCurrent()
        return result
    }

    nonisolated func requireVisionKitAuthority(operationID: String, writesFiles: Bool,
                                                context: HanlinHostCallContext) throws {
        try requireCapability("camera", in: context)
        guard context.canPresentUI else {
            throw HanlinHostServiceError.invalidCallerContext("Scanning requires the original active visible UI context.")
        }
        try requireAppleOperation(operationID, context: context)
        if writesFiles { try requireCapability("files", in: context) }
    }

    @MainActor
    private func visionKitPresentation(_ presentation: HanlinAppleVisionKitPresentation,
        operationID: String, writesFiles: Bool, context: HanlinHostCallContext
    ) -> HanlinAppleVisionKitPresentation {
        let require: @MainActor @Sendable () throws -> Void = {
            try self.requireVisionKitAuthority(operationID: operationID, writesFiles: writesFiles, context: context)
            try presentation.requireCurrent()
        }
        return .init(requireCurrent: require, present: { controller, controls in
            try require()
            try await presentation.present(controller, controls)
            try require()
        }, dismiss: { controller in
            // Dismissal must run even when the originating owner is no longer current.
            await presentation.dismiss(controller)
        })
    }

    /// Only a completed native DTO reaches this function. The native service owns capture/encoding.
    /// Tests may use explicit DTO fixtures to exercise the original FileService effect boundary.
    @MainActor
    func publishVisionKitDocument(_ native: HanlinAppleVisionKitDocumentResult,
        context: HanlinHostCallContext, requireCurrent: @escaping @MainActor @Sendable () throws -> Void
    ) async -> HanlinAppleVisionKitDocumentHostResult {
        let count = native.pages.filter { $0.image != nil }.count + (native.pdf == nil ? 0 : 1)
        let directory = "AppleScans/" + UUID().uuidString.lowercased()
        var outputs: [HanlinAppleVisionKitHostOutput] = []
        let policy = HanlinAppleVisionKitBudget.standard

        func finish(withheld: Bool) -> HanlinAppleVisionKitDocumentHostResult {
            .init(nativeResult: withheld ? nil : native, nativeCaptureCompleted: true,
                expectedOutputCount: count,
                hostOutputs: withheld ? outputs.map { $0.withholdingLocator() } : outputs,
                resultWithheld: withheld, automaticRetryAllowed: false)
        }
        do {
            try requireCurrent()
            try requireVisionKitAuthority(operationID: "visionkit.scan_document", writesFiles: true, context: context)
        } catch { return finish(withheld: true) }

        var allImagesSucceeded = true
        for page in native.pages {
            guard let artifact = page.image else { continue }
            do {
                try requireCurrent()
                guard artifact.fileURL == nil, let encoded = artifact.dataBase64,
                      ["public.jpeg", "public.png"].contains(artifact.typeIdentifier),
                      artifact.pixelWidth == page.pixelWidth, artifact.pixelHeight == page.pixelHeight else {
                    throw HanlinHostServiceError.invalidRequest("The original scan image has no matching inline artifact.")
                }
                let suffix = artifact.typeIdentifier == "public.png" ? "png" : "jpg"
                let mime = suffix == "png" ? "image/png" : "image/jpeg"
                guard artifact.mimeType == nil || artifact.mimeType == mime else {
                    throw HanlinHostServiceError.invalidRequest("The original scan image MIME type does not match its encoding.")
                }
                let data = try Self.visionKitArtifactBytes(encoded, byteCount: artifact.byteCount,
                                                          maximum: policy.maximumEncodedBytesPerPage)
                let file = try await Self.publishVisionKitBytes(data, fileName: "page-\(page.pageNumber)." + suffix,
                    directory: directory, mimeType: mime, context: context, requireCurrent: requireCurrent)
                outputs.append(.init(kind: .image, pageNumber: page.pageNumber, committed: true,
                    file: file.reference, publicationDurable: file.receipt.publicationDurable,
                    publicationError: nil, automaticRetryAllowed: false))
            } catch {
                outputs.append(.init(kind: .image, pageNumber: page.pageNumber, committed: false,
                    file: nil, publicationDurable: nil,
                    publicationError: AgentDiagnosticsRedactor.sanitize(error.localizedDescription),
                    automaticRetryAllowed: false))
                allImagesSucceeded = false
                break
            }
        }
        if allImagesSucceeded, let pdf = native.pdf {
            do {
                try requireCurrent()
                guard pdf.mimeType == "application/pdf", pdf.pageCount == native.nativePageCount else {
                    throw HanlinHostServiceError.invalidRequest("The original scan PDF has inconsistent native metadata.")
                }
                let data = try Self.visionKitArtifactBytes(pdf.dataBase64, byteCount: pdf.byteCount,
                                                          maximum: policy.maximumPDFBytes)
                let file = try await Self.publishVisionKitBytes(data, fileName: "scan.pdf",
                    directory: directory, mimeType: "application/pdf", context: context, requireCurrent: requireCurrent)
                outputs.append(.init(kind: .pdf, pageNumber: nil, committed: true, file: file.reference,
                    publicationDurable: file.receipt.publicationDurable, publicationError: nil, automaticRetryAllowed: false))
            } catch {
                outputs.append(.init(kind: .pdf, pageNumber: nil, committed: false, file: nil,
                    publicationDurable: nil, publicationError: AgentDiagnosticsRedactor.sanitize(error.localizedDescription),
                    automaticRetryAllowed: false))
            }
        }
        do { try requireCurrent() }
        catch { return finish(withheld: true) }
        return finish(withheld: false)
    }

    nonisolated private static func visionKitArtifactBytes(_ encoded: String, byteCount: Int,
                                                            maximum: Int) throws -> Data {
        guard byteCount > 0, byteCount <= maximum,
              encoded.utf8.count <= 4 * ((byteCount + 2) / 3),
              let data = Data(base64Encoded: encoded), data.count == byteCount,
              data.base64EncodedString() == encoded else {
            throw HanlinHostServiceError.invalidRequest("The original scan artifact does not match its bounded byte count.")
        }
        return data
    }

    private struct VisionKitPublishedFile: Sendable {
        let reference: NativeUIFileReference
        let receipt: HanlinFilePublicationReceipt
    }

    nonisolated private static func publishVisionKitBytes(_ data: Data, fileName: String,
        directory: String, mimeType: String, context: HanlinHostCallContext,
        requireCurrent: @escaping @MainActor @Sendable () throws -> Void
    ) async throws -> VisionKitPublishedFile {
        let path = directory + "/" + fileName
        // One already-bounded native artifact, not a producer task or an accumulating stream.
        let stream = AsyncThrowingStream<Data, Error> { continuation in
            continuation.yield(data)
            continuation.finish()
        }
        let receipt = try await HanlinFileService.writeStream(stream, virtualPath: path,
            area: .documents, context: context, expectedByteCount: data.count,
            validateAuthority: { try await requireCurrent() })
        // writeStream returned only after atomic publication. Do not throw beyond that boundary.
        let ownership: (NativeUIFileScope, String?) = switch context.storageScope {
        case .app(let id): (.app, id.rawValue)
        case .package(let id): (.package, id.rawValue)
        case .agent: (.agent, nil)
        case .system: (.system, nil)
        case .shared: (.shared, nil)
        }
        let file = NativeUIFileReference(virtualPath: path, area: .documents,
            scope: ownership.0, ownerID: ownership.1, fileName: fileName, mimeType: mimeType,
            byteCount: receipt.byteCount, sha256: receipt.sha256,
            agentWorkspace: ownership.0 == .agent ? context.agentWorkspace : nil)
        return .init(reference: file, receipt: receipt)
    }
}
#endif
