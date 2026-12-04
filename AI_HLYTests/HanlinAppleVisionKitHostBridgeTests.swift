#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
import CryptoKit
import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
import UIKit
@testable import AI_Hanlin

/// These tests publish explicit native DTO fixtures through the original
/// FileService in unique app scopes. They do not capture camera input.
@MainActor
@Suite("VisionKit original Host publication and authority", .serialized)
struct HanlinAppleVisionKitHostBridgeTests {
    private func context(operations: Set<String>? = nil, allowsAppleAPI: Bool = true) throws -> HanlinHostCallContext {
        let app = try HanlinAppID(validating: "visionkit-host-tests-" + UUID().uuidString.lowercased())
        let original = HanlinHostCallContext.forMiniApp(appID: app, origin: .system,
            capabilities: ["camera", "files"], canPresentUI: true)
        return .init(subject: original.subject, origin: original.origin, appID: original.appID,
            installedPackageID: original.installedPackageID, appSessionID: original.appSessionID,
            runtimeSessionID: original.runtimeSessionID, effectiveCapabilities: original.effectiveCapabilities,
            storageScope: original.storageScope, runtimeWorkspaceIdentifier: original.runtimeWorkspaceIdentifier,
            userGesturePresent: original.userGesturePresent, canPresentUI: original.canPresentUI,
            allowsAppleAPI: allowsAppleAPI, appleOperationIDs: operations)
    }

    private func filesRoot(_ context: HanlinHostCallContext) async throws -> URL {
        try await HanlinFileService.physicalURL(for: "AppleScans", area: .documents,
            scope: context.storageScope, context: context)
    }

    private func publishedFiles(_ root: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(at: root,
            includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
        return enumerator.compactMap { $0 as? URL }.filter {
            ((try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false)
                && !$0.lastPathComponent.hasPrefix(".")
        }
    }

    private func fixture(pages: Int = 1, includePDF: Bool = false, defect: String? = nil)
        throws -> (HanlinAppleVisionKitDocumentResult, Data, Data?) {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 3), format: format).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 3))
        }
        let png = try #require(image.pngData())
        var pageValues: [[String: Any]] = []
        for index in 0..<pages {
            var artifact: [String: Any] = [
                "typeIdentifier": "public.png", "mimeType": "image/png",
                "pixelWidth": 4, "pixelHeight": 3, "byteCount": png.count,
                "dataBase64": png.base64EncodedString()
            ]
            if index == pages - 1 {
                switch defect {
                case "base64": artifact["dataBase64"] = "not-base64"
                case "path": artifact["fileURL"] = "/private/untrusted.png"
                case "byteCount": artifact["byteCount"] = png.count + 1
                case "dimensions": artifact["pixelWidth"] = 400
                case "mime": artifact["mimeType"] = "application/pdf"
                default: break
                }
            }
            pageValues.append(["pageNumber": index + 1, "pixelWidth": 4, "pixelHeight": 3, "image": artifact])
        }
        var object: [String: Any] = [
            "operation": "scan_document", "nativePageCount": pages,
            "nativeTitle": "../../title-is-never-a-path", "pages": pageValues, "warnings": []
        ]
        var pdf: Data?
        if includePDF {
            let encoded = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 32, height: 24))
                .pdfData { renderer in
                    for _ in 0..<pages {
                        renderer.beginPage()
                        image.draw(in: CGRect(x: 0, y: 0, width: 32, height: 24))
                    }
                }
            pdf = encoded
            object["pdf"] = [
                "fileName": "../../native-name-is-never-a-path.pdf", "mimeType": "application/pdf",
                "dataBase64": encoded.base64EncodedString(), "byteCount": encoded.count,
                "pageCount": pages, "isEncrypted": false
            ] as [String: Any]
        }
        let native = try JSONDecoder().decode(HanlinAppleVisionKitDocumentResult.self,
            from: JSONSerialization.data(withJSONObject: object))
        return (native, png, pdf)
    }

    private func assertCatalogIntegration() throws {
        // This is a real integration dependency, not a test-only descriptor injection.
        // The source leaf deliberately does not mutate the central global catalog.
        _ = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "visionkit.scan_document"),
            "Run this original App gate only after the authorized central VisionKit catalog integration.")
    }

    @Test func headlessCallerIsRejectedBeforeAnyNativePresentation() async throws {
        var presentations = 0
        let presentation = HanlinAppleVisionKitPresentation(requireCurrent: {}, present: { _, _ in
            presentations += 1
        }, dismiss: { _ in })
        let broker = HanlinSystemServicesBroker()
        await #expect(throws: HanlinHostServiceError.self) {
            try await broker.scanVisionKitDocument(.init(), presentation: presentation, context: .forAgent())
        }
        await #expect(throws: HanlinHostServiceError.self) {
            try await broker.scanVisionKitData(.init(), presentation: presentation, context: .forAgent())
        }
        #expect(presentations == 0)
    }

    @Test(arguments: [false, true])
    func originalApplePolicyIsCheckedBeforeNativeConstruction(_ allowsAPI: Bool) async throws {
        let owner = try context(operations: ["visionkit.capabilities"], allowsAppleAPI: allowsAPI)
        let broker = HanlinSystemServicesBroker()
        do {
            try broker.requireVisionKitAuthority(operationID: "visionkit.scan_document", writesFiles: true, context: owner)
            Issue.record("An excluded original Apple operation was admitted")
        } catch HanlinHostServiceError.capabilityNotGranted(let operation) {
            #expect(operation == "visionkit.scan_document")
        }
        #expect(!owner.userGesturePresent)
    }

    @Test func originalFileServicePublishesImageAndPDFWithExactScopedReceipts() async throws {
        try assertCatalogIntegration()
        let owner = try context(), root = try await filesRoot(owner)
        defer { try? FileManager.default.removeItem(at: root) }
        let (native, png, pdf) = try fixture(includePDF: true)
        let result = await HanlinSystemServicesBroker().publishVisionKitDocument(native, context: owner, requireCurrent: {})
        #expect(result.nativeCaptureCompleted && !result.resultWithheld && !result.automaticRetryAllowed)
        #expect(result.expectedOutputCount == 2 && result.hostOutputs.count == 2)
        for output in result.hostOutputs {
            let file = try #require(output.file)
            let expected: Data
            if output.kind == .image { expected = png }
            else { expected = try #require(pdf) }
            #expect(output.committed && output.publicationDurable != nil && output.publicationError == nil)
            #expect(!output.automaticRetryAllowed && file.scope == .app && file.ownerID == owner.appID?.rawValue)
            #expect(file.virtualPath.hasPrefix("AppleScans/") && !file.virtualPath.contains(".."))
            #expect(file.fileName == (output.kind == .image ? "page-1.png" : "scan.pdf"))
            let url = try await HanlinFileService.physicalURL(for: file.virtualPath, area: .documents,
                scope: owner.storageScope, context: owner)
            let bytes = try Data(contentsOf: url)
            #expect(bytes == expected && file.byteCount == expected.count)
            #expect(file.sha256 == SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
            let snapshot = try await HanlinFileService.openReadSnapshot(virtualPath: file.virtualPath,
                area: .documents, context: owner, expectedByteCount: file.byteCount, expectedSHA256: file.sha256)
            try await HanlinFileService.requireReadSnapshotCurrent(snapshot)
            try snapshot.handle.close()
        }
        #expect(publishedFiles(root).count == 2)
    }

    @Test func secondOutputFailureRetainsTheFirstActualCommittedFile() async throws {
        try assertCatalogIntegration()
        let owner = try context(), root = try await filesRoot(owner)
        defer { try? FileManager.default.removeItem(at: root) }
        let (native, png, _) = try fixture(pages: 2, defect: "base64")
        let result = await HanlinSystemServicesBroker().publishVisionKitDocument(native, context: owner, requireCurrent: {})
        #expect(result.expectedOutputCount == 2 && result.hostOutputs.count == 2)
        #expect(result.hostOutputs[0].committed && !result.hostOutputs[1].committed)
        #expect(result.hostOutputs[1].file == nil && result.hostOutputs[1].publicationError != nil)
        #expect(result.hostOutputs.allSatisfy { !$0.automaticRetryAllowed } && !result.automaticRetryAllowed)
        let files = publishedFiles(root)
        #expect(files.count == 1)
        let first = try #require(files.first)
        let bytes = try Data(contentsOf: first)
        #expect(bytes == png)
    }

    @Test func revocationAfterActualAtomicWriteWithholdsLocatorButKeepsCommitAcknowledgement() async throws {
        try assertCatalogIntegration()
        let owner = try context(), root = try await filesRoot(owner)
        defer { try? FileManager.default.removeItem(at: root) }
        let (native, png, _) = try fixture()
        var observedPublishedFile = false
        let result = await HanlinSystemServicesBroker().publishVisionKitDocument(native, context: owner, requireCurrent: {
            // Revocation is triggered by the real published output, not a call-count substitute.
            if !publishedFiles(root).isEmpty {
                observedPublishedFile = true
                throw HanlinAppleVisionKitRoute.Failure.invalidSession
            }
        })
        #expect(observedPublishedFile && result.resultWithheld && result.nativeResult == nil)
        #expect(result.nativeCaptureCompleted && !result.automaticRetryAllowed)
        let receipt = try #require(result.hostOutputs.first)
        #expect(receipt.committed && receipt.file == nil && receipt.publicationError == nil)
        #expect(receipt.publicationDurable != nil && !receipt.automaticRetryAllowed)
        let files = publishedFiles(root)
        #expect(files.count == 1)
        let url = try #require(files.first)
        let bytes = try Data(contentsOf: url)
        #expect(bytes == png)
        let wire = String(decoding: try JSONEncoder().encode(result), as: UTF8.self)
        #expect(!wire.contains("virtualPath") && !wire.contains(png.base64EncodedString()))
    }

    @Test(arguments: ["path", "byteCount", "dimensions", "mime"])
    func inconsistentNativeArtifactCannotReachTheOriginalWriter(_ defect: String) async throws {
        try assertCatalogIntegration()
        let owner = try context(), root = try await filesRoot(owner)
        defer { try? FileManager.default.removeItem(at: root) }
        let (native, _, _) = try fixture(defect: defect)
        let result = await HanlinSystemServicesBroker().publishVisionKitDocument(native, context: owner, requireCurrent: {})
        #expect(!result.resultWithheld && result.expectedOutputCount == 1)
        #expect(result.hostOutputs.count == 1 && result.hostOutputs.first?.committed == false)
        #expect(result.hostOutputs.first?.file == nil && result.hostOutputs.first?.publicationError != nil)
        #expect(publishedFiles(root).isEmpty)
    }

    @Test func revokedOwnerBeforePublicationGetsNoArtifactOrWrite() async throws {
        let owner = try context(), root = try await filesRoot(owner)
        defer { try? FileManager.default.removeItem(at: root) }
        let (native, _, _) = try fixture()
        let result = await HanlinSystemServicesBroker().publishVisionKitDocument(native, context: owner,
            requireCurrent: { throw HanlinAppleVisionKitRoute.Failure.invalidSession })
        #expect(result.resultWithheld && result.nativeResult == nil && result.hostOutputs.isEmpty)
        #expect(result.nativeCaptureCompleted && !result.automaticRetryAllowed && publishedFiles(root).isEmpty)
    }

    @Test func prepublicationCancellationDoesNotEraseTheNativeCompletionBoundary() async throws {
        let owner = try context(), root = try await filesRoot(owner)
        defer { try? FileManager.default.removeItem(at: root) }
        let (native, _, _) = try fixture()
        let broker = HanlinSystemServicesBroker()
        let work = Task { @MainActor in
            await broker.publishVisionKitDocument(native, context: owner, requireCurrent: { try Task.checkCancellation() })
        }
        work.cancel()
        let result = await work.value
        #expect(result.nativeCaptureCompleted && result.resultWithheld && result.hostOutputs.isEmpty)
        #expect(!result.automaticRetryAllowed && publishedFiles(root).isEmpty && !Task.isCancelled)
    }
}
#endif
