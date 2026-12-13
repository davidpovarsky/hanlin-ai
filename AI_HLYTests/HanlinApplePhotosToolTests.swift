import Foundation
import Testing
import HanlinScriptDeviceServices
#if canImport(Photos) && canImport(UIKit)
import Photos
import UIKit
import ImageIO
import UniformTypeIdentifiers

/// Real PhotoKit mutations in the original hosted app. The build owner grants
/// this disposable simulator app readWrite Photos access before running this
/// suite. Permission failure is a failed prerequisite, never a skipped test.
@MainActor
@Suite("Hosted PhotoKit native acceptance", .serialized)
struct HanlinApplePhotosToolTests {
    @Test
    func nativeResourceMetadataAlbumsHistoryAndCancellationRoundTrip() async throws {
        #expect(HanlinApplePhotosService.authorizationStatus(for: .readWrite) == "authorized")
        guard HanlinApplePhotosService.authorizationStatus(for: .readWrite) == "authorized" else {
            throw HanlinApplePhotosError.denied("hosted_fixture_requires_real_read_write_authorization")
        }
        let fixture = HanlinPhotosAcceptanceFixture()
        do {
            try await fixture.run()
        } catch {
            do { try await fixture.cleanup() }
            catch { Issue.record(error, "Native Photos fixture cleanup failed; inspect only the printed owned IDs.") }
            throw error
        }
        try await fixture.cleanup()
    }
}

@MainActor
private final class HanlinPhotosAcceptanceFixture {
    let marker = "Hanlin PhotoKit acceptance " + UUID().uuidString
    let service = HanlinApplePhotosService()
    var ownedAssets: [String] = []
    var ownedAlbums: [String] = []

    func run() async throws {
        let initial = try await service.execute(.init(operation: .currentChangeToken))
        let token = try #require(initial.changeTokenBase64)
        let originalBytes = try imageData(color: .systemBlue)
        let secondBytes = try imageData(color: .systemOrange)
        let source = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        try originalBytes.write(to: source, options: .atomic)
        defer { try? FileManager.default.removeItem(at: source) }

        let first = try await create(.fileURL(source), filename: marker + "-first.jpg")
        let second = try await create(.data(secondBytes), filename: marker + "-second.jpg")
        let sourceAfter = try Data(contentsOf: source)
        #expect(sourceAfter == originalBytes, "PhotoKit import must preserve the authorized source file.")

        var emptyScope = HanlinPhotosQuery()
        emptyScope.assetIDs = []; emptyScope.albumIDs = []
        let empty = try HanlinApplePhotosService.queryAssets(emptyScope)
        #expect(empty.assets.isEmpty && empty.totalCount == 0)

        var scope = HanlinPhotosQuery(); scope.assetIDs = [first, second]; scope.includeExtendedMetadata = true
        scope.limit = 1; scope.offset = 1
        let page = try HanlinApplePhotosService.queryAssets(scope)
        #expect(page.totalCount == 2 && page.assets.count == 1 && page.offset == 1)

        var list = HanlinPhotosOperationRequest(operation: .listResources); list.assetID = first
        let resources = try await service.execute(list)
        let originalResource = try #require(resources.resources.first { $0.reference.type == PHAssetResourceType.photo.rawValue })
        #expect(originalResource.reference.contentType == UTType.jpeg.identifier)
        #expect(originalResource.pixelWidth == 80 && originalResource.pixelHeight == 60)

        var thumbnail = HanlinPhotosOperationRequest(operation: .image); thumbnail.assetID = first
        var options = HanlinPhotosImageOptions(); options.width = 32; options.height = 32
        options.networkAccessAllowed = false; thumbnail.imageOptions = options
        var nativeImage = HanlinPhotosOperationRequest(operation: .imageData); nativeImage.assetID = first
        var nativeOptions = HanlinPhotosImageOptions(); nativeOptions.version = .original; nativeImage.imageOptions = nativeOptions

        async let previewResult = service.execute(thumbnail)
        async let nativeResult = service.execute(nativeImage)
        async let originalResult = service.resourceData(originalResource.reference)
        let (preview, native, original) = try await (previewResult, nativeResult, originalResult)
        let originalData = try #require(Data(base64Encoded: original.dataBase64))
        #expect(originalData == originalBytes, "Original resource export must preserve every byte.")
        #expect(!original.metadataStripped)
        let previewArtifact = try #require(preview.artifacts.first)
        #expect(previewArtifact.metadataStripped && previewArtifact.orientation == 1)
        #expect((previewArtifact.pixelWidth ?? 0) <= 32 && (previewArtifact.pixelHeight ?? 0) <= 32)
        let previewData = try #require(Data(base64Encoded: previewArtifact.dataBase64))
        let previewSource = try #require(CGImageSourceCreateWithData(previewData as CFData, nil))
        let previewProperties = try #require(CGImageSourceCopyPropertiesAtIndex(previewSource, 0, nil) as? [CFString: Any])
        #expect(previewProperties[kCGImagePropertyGPSDictionary] == nil)
        let nativeArtifact = try #require(native.artifacts.first)
        #expect(nativeArtifact.pixelWidth == 80 && nativeArtifact.pixelHeight == 60)
        #expect(!nativeArtifact.metadataStripped)
        let nativeBytes = try #require(Data(base64Encoded: nativeArtifact.dataBase64))
        #expect(nativeBytes == originalData)
        #expect(nativeArtifact.byteCount == originalData.count)
        #expect(nativeArtifact.mimeType == "image/jpeg")

        let cancellation = HanlinPhotosFixtureCancellation()
        let cancelledRead = Task {
            try await service.streamResource(originalResource.reference) { _ in cancellation.cancel() }
        }
        cancellation.install { cancelledRead.cancel() }
        do {
            _ = try await cancelledRead.value
            Issue.record("A resource cancelled from its first real native data callback completed successfully.")
        } catch { #expect(error is CancellationError) }
        #expect(cancellation.wasCalled)
        let afterCancellation = try await service.resourceData(originalResource.reference)
        #expect(afterCancellation.byteCount == originalBytes.count)

        var stale = originalResource.reference; stale.assetRevision += 1
        do {
            _ = try await service.resourceData(stale)
            Issue.record("A stale resource reference read native bytes.")
        } catch let error as HanlinApplePhotosError {
            if case .staleReference = error {} else { Issue.record(error) }
        }

        var update = HanlinPhotosOperationRequest(operation: .updateAssets); update.assetIDs = [first]
        var fields = HanlinPhotosAssetFields()
        fields.favorite = true; fields.caption = marker + " updated"; fields.rating = 4
        fields.keywordsToAdd = [marker]; update.fields = fields
        let changed = try await service.execute(update)
        #expect(changed.receipt?.committed == true)
        var get = HanlinPhotosOperationRequest(operation: .getAsset); get.assetID = first; get.includeExtendedMetadata = true
        let updated = try await service.execute(get)
        let updatedAsset = try #require(updated.assets.first)
        #expect(updatedAsset.favorite && updatedAsset.rating == 4)
        #expect(updatedAsset.caption == marker + " updated")
        #expect(updatedAsset.keywords?.contains(marker) == true)

        var createAlbum = HanlinPhotosOperationRequest(operation: .createAlbum)
        createAlbum.title = marker; createAlbum.assetIDs = [first, second]
        let createdAlbum = try await service.execute(createAlbum)
        let album = try #require(createdAlbum.receipt?.ids.first)
        ownedAlbums.append(album)
        print("HANLIN_PHOTOS_FIXTURE album=" + album)
        #expect(createdAlbum.receipt?.committed == true)

        var reorder = HanlinPhotosOperationRequest(operation: .reorderAlbum)
        reorder.albumID = album; reorder.assetIDs = [second, first]
        let reordered = try await service.execute(reorder)
        #expect(reordered.receipt?.committed == true)
        let nativeAlbum = try #require(PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [album], options: nil).firstObject)
        let nativeMembers = PHAsset.fetchAssets(in: nativeAlbum, options: nil)
        var order: [String] = []
        nativeMembers.enumerateObjects { asset, _, _ in order.append(asset.localIdentifier) }
        #expect(order == [second, first], "Read actual native album ordering independently of the service's metadata sort.")

        var remove = HanlinPhotosOperationRequest(operation: .removeFromAlbum)
        remove.albumID = album; remove.assetIDs = [first]
        let removed = try await service.execute(remove)
        #expect(removed.receipt?.committed == true)
        #expect(PHAsset.fetchAssets(withLocalIdentifiers: [first], options: nil).count == 1)

        var history = HanlinPhotosOperationRequest(operation: .changes)
        history.changeTokenBase64 = token; history.objectTypes = ["asset", "assetCollection"]
        let changes = try await service.execute(history)
        let inserted = Set(changes.changes.filter { $0.objectType == "asset" }.flatMap(\.insertedIDs))
        #expect(inserted.contains(first) && inserted.contains(second))
        #expect(changes.changeTokenBase64 != nil)

        // Cancellation precedes entry into the real mutation service. The
        // already-cancelled task must not admit a duplicate native creation.
        let gate = AsyncStream<Void>.makeStream()
        var blockedCreate = HanlinPhotosOperationRequest(operation: .createAsset)
        blockedCreate.resources = [.init(type: PHAssetResourceType.photo.rawValue, filename: marker + "-cancelled.jpg", contentType: UTType.jpeg.identifier)]
        let cancelledWrite = Task {
            for await _ in gate.stream { break }
            return try await service.execute(blockedCreate, inputs: [.data(originalBytes)])
        }
        cancelledWrite.cancel(); gate.continuation.finish()
        do {
            _ = try await cancelledWrite.value
            Issue.record("Cancelled creation was admitted.")
        } catch { #expect(error is CancellationError) }
    }

    private func create(_ input: HanlinAppleResourceInput, filename: String) async throws -> String {
        var request = HanlinPhotosOperationRequest(operation: .createAsset)
        request.resources = [.init(type: PHAssetResourceType.photo.rawValue, filename: filename, contentType: UTType.jpeg.identifier)]
        var fields = HanlinPhotosAssetFields(); fields.caption = marker; request.fields = fields
        let result = try await service.execute(request, inputs: [input])
        let id = try #require(result.receipt?.ids.first)
        ownedAssets.append(id)
        print("HANLIN_PHOTOS_FIXTURE asset=" + id)
        #expect(result.receipt?.committed == true)
        return id
    }

    func cleanup() async throws {
        // IDs come only from this fixture's accepted creation receipts. Never
        // search, enumerate or delete unrelated library content during cleanup.
        if !ownedAlbums.isEmpty {
            var request = HanlinPhotosOperationRequest(operation: .deleteAlbums); request.albumIDs = ownedAlbums
            let result = try await service.execute(request)
            #expect(result.receipt?.committed == true)
            ownedAlbums.removeAll()
        }
        if !ownedAssets.isEmpty {
            let removedIDs = ownedAssets
            var request = HanlinPhotosOperationRequest(operation: .deleteAssets); request.assetIDs = removedIDs
            let result = try await service.execute(request)
            #expect(result.receipt?.committed == true)
            #expect(PHAsset.fetchAssets(withLocalIdentifiers: removedIDs, options: nil).count == 0)
            ownedAssets.removeAll()
        }
    }

    private func imageData(color: UIColor) throws -> Data {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 60), format: format).image { context in
            color.setFill(); context.fill(CGRect(x: 0, y: 0, width: 80, height: 60))
            UIColor.white.setFill(); context.fill(CGRect(x: 20, y: 15, width: 40, height: 30))
        }
        let pixels = try #require(image.cgImage)
        let bytes = NSMutableData()
        let encoder = try #require(CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil))
        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.95,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 31.77, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 35.21, kCGImagePropertyGPSLongitudeRef: "E"
            ],
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: marker]
        ]
        CGImageDestinationAddImage(encoder, pixels, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(encoder))
        return bytes as Data
    }
}

private final class HanlinPhotosFixtureCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var action: (@Sendable () -> Void)?
    private var cancelled = false
    var wasCalled: Bool { lock.withLock { cancelled } }
    func install(_ value: @escaping @Sendable () -> Void) {
        let run = lock.withLock { () -> Bool in action = value; return cancelled }
        if run { value() }
    }
    func cancel() {
        let value = lock.withLock { () -> (@Sendable () -> Void)? in cancelled = true; return action }
        value?()
    }
}
#endif
